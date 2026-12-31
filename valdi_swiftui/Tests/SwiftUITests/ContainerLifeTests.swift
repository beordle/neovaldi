import Foundation
import Testing
@testable import SwiftUI

/// What comes and goes with a page, a tab or a bar, and what their parts know and keep.
@MainActor struct ContainerLifeTests {
    static let phone = CGSize(width: 400, height: 800), wide = CGSize(width: 1000, height: 700)
    @MainActor final class Log { var lines: [String] = [] }
    struct Noted: View {
        let name: String, log: Log
        var body: some View { Text(verbatim: name).onAppear { log.lines.append("\(name)+") }.onDisappear { log.lines.append("\(name)-") } }
    }

    // MARK: Going

    @Test func aStackTakesItsPagesAlong() async {
        struct Page: View {
            let log: Log
            @State var shows = true
            var body: some View {
                VStack {
                    Button("leave") { shows = false }
                    if shows {
                        NavigationStack(path: .constant([1])) {
                            Noted(name: "root", log: log).navigationDestination(for: Int.self) { _ in
                                Noted(name: "page", log: log).toolbar { Noted(name: "item", log: log) }
                                    // Longer than the whole run: other tests may hold the main actor for minutes.
                                    .task { do { try await Task.sleep(for: .seconds(86_400)) } catch { log.lines.append("cancelled") } }
                            }
                        }
                    }
                }
            }
        }
        let log = Log(), screen = Screen(Self.phone) { Page(log: log) }
        // The page lies over the root from the start.
        #expect(Set(log.lines) == ["page+", "item+"])
        await Task.yield()
        log.lines = []
        screen.send("onTap", to: "leave")
        for _ in 0..<200 where !log.lines.contains("cancelled") { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(log.lines.sorted() == ["cancelled", "item-", "page-"])
    }
    @Test func aTabViewTakesItsAccessoryAlong() {
        struct Page: View {
            let log: Log
            @State var shows = true
            var body: some View {
                VStack {
                    Button("leave") { shows = false }
                    if shows { TabView { Tab("one", systemImage: "house") { Noted(name: "a", log: log) } }.tabViewBottomAccessory { Noted(name: "more", log: log) } }
                }
            }
        }
        let log = Log(), screen = Screen(Self.phone) { Page(log: log) }
        screen.send("onTap", to: "leave")
        #expect(log.lines.sorted() == ["a+", "a-", "more+", "more-"])
    }

    // MARK: Coming

    @Test func aCoveredPageDisappearsAndComesBack() {
        struct Page: View {
            let log: Log
            @State var path: [Int] = []
            @State var shows = false
            var body: some View {
                NavigationStack(path: $path) {
                    VStack { Noted(name: "root", log: log); Button("value") { path = [1] }; Button("view") { shows = true } }
                        .navigationDestination(for: Int.self) { _ in VStack { Noted(name: "page", log: log); Button("back") { path = [] } } }
                        .navigationDestination(isPresented: $shows) { VStack { Noted(name: "shown", log: log); Button("away") { shows = false } } }
                }
            }
        }
        let log = Log(), screen = Screen(Self.phone) { Page(log: log) }
        func lines() -> Set<String> { defer { log.lines = [] }; return Set(log.lines) }
        #expect(lines() == ["root+"])
        for (there, back, name) in [("value", "back", "page"), ("view", "away", "shown")] {
            screen.send("onTap", to: there)
            #expect(lines() == ["\(name)+", "root-"])
            // A finger brings it in sight, and lets go.
            func drag(_ x: Double, _ state: Int) {
                let page = screen.all.last { $0.attributes["onDrag"] != nil }!
                screen.session.event(element: page.id, name: "onDrag", arguments: #"[{"deltaX":\#(x),"deltaY":2,"state":\#(state)}]"#)
                screen.session.update()
            }
            drag(0, 0); drag(20, 1)
            #expect(lines() == ["root+"])
            drag(30, 2)
            #expect(lines() == ["root-"])
            screen.send("onTap", to: back)
            #expect(lines() == ["\(name)-", "root+"])
        }
    }
    @Test func onlyTheChosenPageAppears() {
        struct Older: View {
            let log: Log
            @State var chosen = 0
            var body: some View { TabView(selection: $chosen) { ForEach(0..<3) { index in Noted(name: "p\(index)", log: log).tabItem { Text(verbatim: "tab \(index)") } } } }
        }
        let log = Log(), screen = Screen(Self.phone) { Older(log: log) }
        #expect(log.lines == ["p0+"])
        screen.send("onTap", to: "tab 2")
        #expect(log.lines == ["p0+", "p0-", "p2+"])

        // Without tags and a selection, and in sections that come and go.
        struct Plain: View { let log: Log; var body: some View { TabView { Noted(name: "a", log: log).tabItem { Text(verbatim: "A") }; Group { if true { Noted(name: "b", log: log).tabItem { Text(verbatim: "B") } } } } } }
        let plainLog = Log(), plain = Screen(Self.phone) { Plain(log: plainLog) }
        plain.send("onTap", to: "B")
        #expect(plainLog.lines == ["a+", "a-", "b+"])
    }
    @Test func pagesAppearAsTheyAreTurned() {
        struct Pages: View {
            let log: Log
            @State var chosen = 0
            var body: some View { TabView(selection: $chosen) { ForEach(0..<5) { Noted(name: "p\($0)", log: log).tag($0) } }.tabViewStyle(.page) }
        }
        let log = Log(), screen = Screen(Self.phone) { Pages(log: log) }
        #expect(log.lines == ["p0+"] && screen.texts.contains("p1"))
        let pages = screen.all.first { $0.attributes["pagingEnabled"] as? Bool == true }!
        screen.session.event(element: pages.id, name: "onScrollEnd", arguments: #"[{"x":400,"y":0}]"#)
        screen.session.update()
        #expect(log.lines == ["p0+", "p0-", "p1+"])
    }
    @Test func aTabInAHiddenTabHasNotAppeared() {
        struct Tabs: View {
            let log: Log
            var body: some View { TabView { Noted(name: "a", log: log).tabItem { Text(verbatim: "A") }; TabView { Noted(name: "in", log: log).tabItem { Text(verbatim: "C") } }.tabItem { Text(verbatim: "B") } } }
        }
        let log = Log(), screen = Screen(Self.phone) { Tabs(log: log) }
        #expect(log.lines == ["a+"])
        screen.send("onTap", to: "B")
        #expect(log.lines == ["a+", "a-", "in+"])
    }

    // MARK: Parts with properties of their own

    struct Items: ToolbarContent {
        @Environment(\.dismiss) var dismiss
        @Environment(\.horizontalSizeClass) var width
        @State var n = 0
        var body: some ToolbarContent {
            ToolbarItem { Button { n += 1; if n == 2 { dismiss() } } label: { Text(verbatim: "n \(n) \(width == .compact)") } }
            ToolbarSpacer()
        }
    }
    @Test func contentsOfAToolbarHaveStateAndEnvironment() {
        struct Page: View {
            @State var shows = true
            var body: some View {
                Text(verbatim: "below").sheet(isPresented: $shows) { NavigationStack { Text(verbatim: "sheet").toolbar { Items(); ToolbarItem(placement: .topBarLeading) { Text(verbatim: "other") } } } }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        #expect(screen.texts.contains("n 0 true") && screen.texts.contains("other"))
        screen.send("onTap", to: "n 0 true")
        #expect(screen.texts.contains("n 1 true"))
        screen.send("onTap", to: "n 1 true")
        #expect(screen.texts == ["below"])
    }
    @Test func eachPartKeepsItsOwnState() {
        struct Counter: ToolbarContent {
            let name: String
            @State var n = 0
            var body: some ToolbarContent { ToolbarItem { Button("\(name) \(n)") { n += 1 } } }
        }
        struct Page: View {
            @State var names = ["a", "b"]
            var body: some View { NavigationStack { Button("more") { names.insert("c", at: 0) }.toolbar { ForEach(names, id: \.self) { Counter(name: $0) } } } }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "b 0")
        screen.send("onTap", to: "more")
        #expect(Set(screen.texts) == ["more", "a 0", "b 1", "c 0"])
    }
    @Test func anItemOfABarKeepsItsStateWhenOneComesBeforeIt() {
        struct Counter: View { let name: String; @State var n = 0; var body: some View { Button("\(name) \(n)") { n += 1 } } }
        struct Page: View {
            @State var edits = false
            @State var names = ["c"]
            var body: some View {
                NavigationStack {
                    Button("edit") { edits = true; names = ["d", "c"] }.toolbar {
                        if edits { ToolbarItem { Counter(name: "a") } }
                        ToolbarItem { Counter(name: "b") }
                        ForEach(names, id: \.self) { name in ToolbarItem(placement: .topBarLeading) { Counter(name: name) } }
                    }
                }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "b 0")
        screen.send("onTap", to: "c 0")
        screen.send("onTap", to: "edit")
        #expect(Set(screen.texts) == ["edit", "a 0", "b 1", "c 1", "d 0"])
    }
    @Test func aTabOfItsOwnHasStateAndEnvironment() {
        struct Mine: TabContent {
            @Environment(\.horizontalSizeClass) var width
            @State var n = 5
            var body: some TabContent<Int> { Tab("mine \(n)", systemImage: "house", value: 1) { Button("page \(n) \(width == .compact)") { n += 1 } } }
        }
        struct Tabs: View { @State var chosen = 1; var body: some View { TabView(selection: $chosen) { Mine().badge(3); Tab("two", systemImage: "gear", value: 2) {} } } }
        let screen = Screen(Self.phone) { Tabs() }
        screen.send("onTap", to: "page 5 true")
        #expect(screen.texts.contains("page 6 true") && screen.texts.contains("mine 6") && screen.texts.contains("3"))
    }
    @Test func tabsOfACollection() {
        struct Tabs: View { @State var chosen = 2; var body: some View { TabView(selection: $chosen) { ForEach([1, 2, 3], id: \.self) { n in Tab("tab \(n)", systemImage: "house", value: n) { Text(verbatim: "page \(n)") } } } } }
        let screen = Screen(Self.phone) { Tabs() }
        #expect(screen.texts.contains("page 2") && !screen.texts.contains("page 1"))
        screen.send("onTap", to: "tab 3")
        #expect(screen.texts.contains("page 3"))
    }
    @Test func rowsAndColumnsOfATableHaveThemToo() {
        struct Person: Identifiable { let id: Int }
        struct Row: TableRowContent {
            let person: Person
            @State var isOut = false
            @Environment(\.isEnabled) var isEnabled
            var tableRowBody: some TableRowContent<Person> { TableRow(Person(id: person.id * (isOut ? 10 : 1))).contextMenu { Button("out") { isOut = true } } }
        }
        struct Names: TableColumnContent {
            @Environment(\.horizontalSizeClass) var width
            var tableColumnBody: some TableColumnContent<Person, Never> { TableColumn("Name") { Text(verbatim: "\($0.id) \(width == .regular)") } }
        }
        let screen = Screen(Self.wide) { Table(of: Person.self) { Names() } rows: { Row(person: Person(id: 1)); Row(person: Person(id: 2)) } }
        #expect(screen.texts == ["Name", "1 true", "2 true"])
        screen.send("onLongPress", to: "2 true", #"{"state":0}"#)
        screen.send("onTap", to: "out")
        #expect(screen.texts.prefix(3) == ["Name", "1 true", "20 true"])
    }

    // MARK: Editing

    @Test func theButtonInTheBarEditsTheListOfThePage() {
        struct Fruits: View {
            @State var fruits = ["Apple", "Banana"]
            var body: some View { NavigationView { List { ForEach(fruits, id: \.self) { Text(verbatim: $0) }.onDelete { fruits.remove(atOffsets: $0) } }.navigationTitle("Fruits").toolbar { EditButton() } } }
        }
        let screen = Screen(Self.phone) { Fruits() }
        #expect(!screen.all.contains { ($0.attributes["accessibilityLabel"] as? String)?.hasPrefix("移除") == true })
        screen.send("onTap", to: "编辑")
        #expect(screen.all.filter { ($0.attributes["accessibilityLabel"] as? String)?.hasPrefix("移除") == true }.count == 2)
        screen.send("onTap", to: "完成")
        #expect(!screen.all.contains { ($0.attributes["accessibilityLabel"] as? String)?.hasPrefix("移除") == true })
    }
    @Test func aPageReadsWhetherItIsEditedAndOthersAreNot() {
        struct Named: View {
            let name: String
            @Environment(\.editMode) var mode
            var body: some View { Text(verbatim: "\(name) \(mode?.wrappedValue.isEditing == true)"); EditButton() }
        }
        struct Page: View {
            @State var path = [1]
            @State var shows = false
            var body: some View {
                NavigationStack(path: $path) { VStack { Named(name: "root"); Button("sheet") { shows = true } }.navigationDestination(for: Int.self) { _ in VStack { Named(name: "page"); Button("back") { path = [] } } } }
                    .sheet(isPresented: $shows) { Named(name: "sheet") }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        #expect(screen.texts.contains("root false") && screen.texts.contains("page false"))
        let buttons = screen.all.filter { $0.attributes["value"] as? String == "编辑" }
        #expect(buttons.count == 2)
        screen.send("onTap", toNamed: "编辑", "{}", 1)
        #expect(screen.texts.contains("root false") && screen.texts.contains("page true"))
        screen.send("onTap", to: "back")
        screen.send("onTap", to: "编辑")
        screen.send("onTap", to: "sheet")
        #expect(screen.texts.contains("root true") && screen.texts.contains("sheet false"))
    }

    // MARK: Older code

    @Test func olderCodeLeavesByItsPresentationMode() {
        struct Sheet: View {
            @Environment(\.presentationMode) var mode
            var body: some View { Button("leave \(mode.wrappedValue.isPresented)") { mode.wrappedValue.dismiss() } }
        }
        struct Page: View { @State var shows = true; @Environment(\.presentationMode) var mode; var body: some View { Text(verbatim: "in \(mode.wrappedValue.isPresented)").sheet(isPresented: $shows) { Sheet() } } }
        let screen = Screen(Self.phone) { Page() }
        #expect(screen.texts.contains("in false"))
        screen.send("onTap", to: "leave true")
        #expect(screen.texts == ["in false"])
    }
    @Test func theRefreshOfAListIsNotThatOfItsSheet() {
        struct Sheet: View { @Environment(\.refresh) var refresh; var body: some View { Text(verbatim: "refresh \(refresh != nil)") } }
        let screen = Screen(Self.phone) { List { Text(verbatim: "row") }.sheet(isPresented: .constant(true)) { Sheet() }.refreshable {} }
        #expect(screen.texts.contains("refresh false"))
    }
}
