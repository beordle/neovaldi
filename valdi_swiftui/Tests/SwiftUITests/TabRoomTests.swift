import Foundation
import Testing
@testable import SwiftUI

/// Every tab can be reached and read, however narrow the window is, and however many there are.
@MainActor struct TabRoomTests {
    static let titles: [String: [String]] = [
        "zh": ["首页", "消息", "收藏", "打印队列", "设置", "材料", "历史记录", "设备", "统计", "帮助", "社区", "关于"],
        "en": ["Home", "Inbox", "Files", "Print Queue", "Settings", "Filaments", "History", "Devices", "Statistics", "Help", "Community", "About"],
        "de": ["Startseite", "Benachrichtigungen", "Druckerwarteschlange", "Einstellungen", "Filamente", "Verlauf", "Ger\u{e4}teverwaltung", "Statistiken", "Hilfe", "Gemeinschaft", "Konto", "Impressum"],
    ]
    @Observable final class Chosen { var tab = 0 }
    struct Tabs: View {
        let titles: [String]
        var hasSearch = false, isAdaptable = false
        @Bindable var chosen: Chosen
        struct Page: View {
            let index: Int
            @State private var count = 0
            var body: some View { Button("page \(index) \(count)") { count += 1 } }
        }
        var body: some View {
            let tabs = TabView(selection: $chosen.tab) {
                ForEach(titles.indices, id: \.self) { index in Tab(titles[index], systemImage: "star", value: index) { Page(index: index) } }
                if hasSearch { Tab(value: 100, role: .search) { Page(index: 100) } }
            }
            if isAdaptable { tabs.tabViewStyle(.sidebarAdaptable) } else { tabs }
        }
    }
    private static func bar(_ screen: Screen) -> RecordingBackend.Node? { screen.all.first { $0.attributes["accessibilityCategory"] as? String == "tab-list" } }
    private static func read(_ screen: Screen) -> [String] { screen.all.filter(\.isRead).compactMap { $0.attributes["accessibilityLabel"] as? String ?? $0.attributes["value"] as? String } }
    /// A tab of the bar, whatever else is called so.
    private static func tap(_ screen: Screen, _ name: String) {
        screen.session.event(element: bar(screen)!.all.first { $0.attributes["accessibilityLabel"] as? String == name }!.id, name: "onTap", arguments: "[{}]")
        screen.session.update()
    }
    private static func page(_ screen: Screen) -> String? { screen.texts.first { $0.hasPrefix("page") } }

    struct Case: CustomTestStringConvertible {
        let language: String, count: Int, hasSearch: Bool, isAdaptable: Bool, textSize: DynamicTypeSize
        var testDescription: String { "\(count) in \(language)\(hasSearch ? ", search" : "")\(isAdaptable ? ", sidebar" : "") \(textSize)" }
    }
    static let cases: [Case] = [("zh", 3), ("zh", 5), ("zh", 6), ("zh", 12), ("en", 2), ("en", 4), ("en", 5), ("en", 8), ("en", 12), ("de", 1), ("de", 3), ("de", 5), ("de", 9), ("de", 12)].enumerated().map { index, one in
        Case(language: one.0, count: one.1, hasSearch: index % 3 == 1, isAdaptable: index % 2 == 0, textSize: [.large, .xSmall, .accessibility5][index % 3])
    }
    /// From the width of the smallest phone to that of the largest tablet: all of them, each with two of the cases.
    @Test(arguments: cases.indices) func noTitleIsCutAndEveryTabCanBeReached(_ number: Int) throws {
        let test = Self.cases[number], first = number % 7
        let titles = Array(Self.titles[test.language]!.prefix(test.count)), chosen = Chosen()
        let screen = Screen(CGSize(width: 320, height: 800)) { Tabs(titles: titles, hasSearch: test.hasSearch, isAdaptable: test.isAdaptable, chosen: chosen).environment(\.locale, Locale(identifier: test.language)).dynamicTypeSize(test.textSize) }
        for width in stride(from: 320 + first, through: 1366, by: 7) {
            // Another one is chosen now and then.
            if width % 3 == 0 { chosen.tab = (chosen.tab + 5) % test.count }
            screen.session.resize(CGSize(width: width, height: 800), safeArea: EdgeInsets())
            screen.session.update()
            let about = Comment(rawValue: "\(test), \(width) wide, \(chosen.tab) chosen")
            let bar = try #require(Self.bar(screen), about), scroll = bar.all.first { $0.name == "scroll" }, offset = scroll?.number("contentOffsetX") ?? 0
            let tabs = bar.all.filter { $0.attributes["accessibilityCategory"] as? String == "button" }
            #expect(bar.place.minX >= 0 && bar.place.maxX <= CGFloat(width), about)
            for pane in screen.panes where pane != bar.place { #expect(!pane.intersects(bar.place), about) }
            for (tab, next) in zip(tabs, tabs.dropFirst()) { #expect(tab.place.maxX <= next.place.minX + 0.01, about) }
            for tab in tabs {
                let label = try #require(tab.all.first { $0.attributes["value"] is String }, about), title = label.attributes["value"] as! String
                #expect(label.place.width >= CGFloat(title.count) * 5 - 0.01 && tab.place.width >= 44 && label.place.minX >= tab.place.minX && label.place.maxX <= tab.place.maxX, about)
                if scroll == nil { #expect(tab.place.minX >= bar.place.minX && tab.place.maxX <= bar.place.maxX, about) }
            }
            // The one that is chosen is seen, all of it.
            let marked = tabs.filter { $0.attributes["accessibilityStateSelected"] as? Bool == true }
            #expect(marked.count == 1, about)
            if let place = marked.first?.place.offsetBy(dx: -offset, dy: 0) { #expect(place.minX >= bar.place.minX && place.maxX <= bar.place.maxX, about) }
            if width >= 600, let marked = marked.first {
                // And what is marked reaches over the title of no other.
                let pane = marked.place.insetBy(dx: -6.6, dy: 0)
                for tab in tabs where tab !== marked { #expect(tab.all.allSatisfy { !($0.attributes["value"] is String) || !$0.place.intersects(pane) }, about) }
            }
            let named = tabs.compactMap { $0.attributes["accessibilityLabel"] as? String }, more = test.language == "zh" ? "更多" : "More"
            if width >= 600 {
                #expect(named == titles + (test.hasSearch ? [test.language == "zh" ? "搜索" : "Search"] : []), about)
                if let scroll { #expect(offset >= 0 && offset <= scroll.children[0].place.width - scroll.place.width + 0.01, about) }
            } else {
                #expect(scroll == nil && named.count <= (test.hasSearch ? 4 : 5), about)
                #expect(test.count + (test.hasSearch ? 1 : 0) <= 5 || named.last == more, about)
                let inBar = named.last == more ? Array(named.dropLast()) : named
                #expect(inBar == Array(titles.prefix(inBar.count)) && !inBar.isEmpty && (inBar.count == titles.count) == (named.last != more), about)
                guard width % 5 == 0, named.last == more else { continue }
                // The others are in the list, in their order.
                Self.tap(screen, more)
                if !screen.names.contains(titles.last!) { Self.tap(screen, more) }
                let listed = titles.dropFirst(inBar.count)
                #expect(listed.allSatisfy(screen.names.contains), about)
                screen.send("onTap", toNamed: listed.last!)
                #expect(chosen.tab == test.count - 1 && Self.page(screen)?.hasPrefix("page \(test.count - 1) ") == true, about)
            }
        }
    }

    /// The rule itself, for each width and any titles.
    @Test func theRoomIsSharedByTheTitles() {
        var random = SplitMix(state: 7)
        for room in 200...1366 {
            let needed = (0..<Int.random(in: 1...14, using: &random)).map { _ in CGFloat(Int.random(in: 44...160, using: &random)) }, all = needed.reduce(0, +), room = CGFloat(room)
            for scrolls in [true, false] {
                let widths = TabRow.widths(needed, room: room, scrolls: scrolls)
                if all <= room {
                    #expect(zip(widths, needed).allSatisfy { $0 >= $1 } && abs(widths.reduce(0, +) - room) < 0.01)
                    // One is wider than another only because it has to be.
                    let least = widths.min()!
                    #expect(zip(widths, needed).allSatisfy { $0 <= max($1, least) + 0.01 })
                } else if scrolls { #expect(widths == needed) } else { #expect(abs(widths.reduce(0, +) - room) < 0.01) }
            }
            let count = TabRow.count(needed, more: 44, places: 5, room: room), isAll = count == needed.count
            #expect(count >= 1 && isAll == (needed.count == 1 || needed.count <= 5 && all <= room))
            guard !isAll else { continue }
            let taken = needed[..<count].reduce(44, +)
            #expect(count <= 4 && (taken <= room || count == 1))
            // And as many as there is room for.
            #expect(count == 4 || count == needed.count - 1 || taken + needed[count] > room)
        }
    }

    // MARK: The tab that stands for the others

    @Test func sixTabsAreFourAndOneForTheOthers() {
        let chosen = Chosen(), screen = Screen(TabTests.phone) { Tabs(titles: (0..<7).map { "tab \($0)" }, chosen: chosen) }
        func named(_ category: String) -> [String] { screen.all.filter { $0.attributes["accessibilityCategory"] as? String == category }.compactMap { $0.attributes["accessibilityLabel"] as? String } }
        func selected() -> [String] { Self.bar(screen)!.all.filter { $0.attributes["accessibilityStateSelected"] as? Bool == true }.compactMap { $0.attributes["accessibilityLabel"] as? String } }
        #expect(["tab 0", "tab 1", "tab 2", "tab 3", "更多"].allSatisfy(screen.texts.contains) && !screen.texts.contains("tab 4") && selected() == ["tab 0"])
        // The list has no value of its own: what the app has chosen stays so.
        Self.tap(screen, "更多")
        #expect(chosen.tab == 0 && Self.page(screen) == nil && ["tab 4", "tab 5", "tab 6"].allSatisfy(screen.texts.contains) && selected() == ["更多"])
        screen.send("onTap", to: "tab 5")
        #expect(chosen.tab == 5 && Self.page(screen) == "page 5 0" && selected() == ["更多"] && screen.texts.contains("tab 5") && !Self.read(screen).contains("tab 4"))
        screen.send("onTap", to: "page 5 0")
        // Another tab, and back to where the user was among the others.
        screen.send("onTap", to: "tab 1")
        #expect(chosen.tab == 1 && Self.page(screen) == "page 1 0" && selected() == ["tab 1"])
        Self.tap(screen, "更多")
        #expect(chosen.tab == 5 && Self.page(screen) == "page 5 1")
        // The way back is that of a page, or the same tab once more.
        screen.send("onTap", toNamed: "返回")
        #expect(chosen.tab == 5 && Self.page(screen) == nil && screen.texts.contains("tab 4"))
        screen.send("onTap", to: "tab 5")
        #expect(Self.page(screen) == "page 5 1")
        Self.tap(screen, "更多")
        #expect(Self.page(screen) == nil && screen.texts.contains("tab 6"))
        // The tab that the app had chosen all along comes back with a tap as well.
        chosen.tab = 2
        screen.session.update()
        #expect(Self.page(screen) == "page 2 0" && selected() == ["tab 2"])
        Self.tap(screen, "更多")
        Self.tap(screen, "更多")
        screen.send("onTap", to: "tab 2")
        #expect(Self.page(screen) == "page 2 0")
        // And the app opens one of the others by choosing it.
        chosen.tab = 6
        screen.session.update()
        #expect(Self.page(screen) == "page 6 0" && selected() == ["更多"])
    }
    /// The page of a tab keeps what it is at, also when the window grows and its tab gets a place.
    @Test func aPageOutlivesTheListThatItIsIn() {
        let chosen = Chosen(), screen = Screen(TabTests.phone) { Tabs(titles: (0..<7).map { "tab \($0)" }, chosen: chosen) }
        chosen.tab = 5
        screen.session.update()
        screen.send("onTap", to: "page 5 0")
        for width in [820, 400, 1200, 320] {
            screen.session.resize(CGSize(width: width, height: 800), safeArea: EdgeInsets())
            screen.session.update()
            #expect(Self.page(screen) == "page 5 1" && screen.texts.contains("更多") == (width < 600))
        }
    }
    /// A page with a navigation stack of its own has one bar, and the way back to the list is in it.
    @Test func aStackInTheListHasOneBar() {
        struct Tabs: View {
            @State var tab = 0
            @State var path: [Int] = []
            var body: some View {
                TabView(selection: $tab) {
                    ForEach(0..<5) { index in Tab("tab \(index)", systemImage: "star", value: index) { Text(verbatim: "page \(index)") } }
                    Tab("last", systemImage: "star", value: 5) {
                        NavigationStack(path: $path) { Button("go") { path = [1] }.navigationTitle("root").navigationDestination(for: Int.self) { Text(verbatim: "deep \($0)").navigationTitle("deeper") } }
                    }.badge(4)
                    Tab("off", systemImage: "star", value: 6) { Text(verbatim: "page off") }.disabled(true)
                }
            }
        }
        let screen = Screen(TabTests.phone) { Tabs() }
        func backs() -> Int { screen.all.filter { $0.attributes["accessibilityLabel"] as? String == "返回" && $0.isRead }.count }
        Self.tap(screen, "更多")
        #expect(screen.texts.contains("4") && backs() == 0)
        #expect(screen.all.contains { $0.attributes["accessibilityLabel"] as? String == "off" && $0.attributes["accessibilityStateDisabled"] as? Bool == true && $0.attributes["onTap"] == nil })
        screen.send("onTap", to: "last")
        #expect(screen.texts.contains("root") && !Self.read(screen).contains("last") && backs() == 1)
        screen.send("onTap", to: "go")
        #expect(screen.texts.contains("deep 1") && backs() == 1)
        // Its stack is as it was when the user comes back.
        screen.send("onTap", to: "tab 0")
        Self.tap(screen, "更多")
        #expect(screen.texts.contains("deep 1"))
        screen.send("onTap", toNamed: "返回", "{}", backs() > 0 ? screen.all.filter { $0.attributes["accessibilityLabel"] as? String == "返回" }.count - 1 : 0)
        #expect(!screen.texts.contains("deep 1") && screen.texts.contains("root") && backs() == 1)
        screen.send("onTap", toNamed: "返回")
        #expect(screen.texts.contains("tab 4") && !screen.texts.contains("root") && backs() == 0)
    }

    // MARK: A bar that scrolls

    @Test func aLongBarAtTheTopScrolls() throws {
        let chosen = Chosen(), titles = (0..<14).map { "a longer tab \($0)" }, screen = Screen(CGSize(width: 640, height: 900)) { Tabs(titles: titles, isAdaptable: true, chosen: chosen) }
        func scroll() throws -> RecordingBackend.Node { try #require(Self.bar(screen)?.all.first { $0.name == "scroll" }) }
        #expect(try scroll().number("contentOffsetX") == 0 && !screen.texts.contains("更多"))
        // To the one that the app chooses.
        chosen.tab = 7
        screen.session.update()
        let middle = try scroll().number("contentOffsetX"), place = try #require(screen.all.first { $0.attributes["accessibilityLabel"] as? String == titles[7] }).place
        #expect(try abs(place.midX - middle - scroll().place.midX) < 0.01)
        chosen.tab = 13
        screen.session.update()
        let end = try scroll().number("contentOffsetX")
        #expect(try abs(end - (scroll().children[0].place.width - scroll().place.width)) < 0.01)
        // The user's finger has moved it, which is left alone, until another one is chosen: then it goes there, also where it was sent before.
        screen.session.event(element: try scroll().id, name: "onScroll", arguments: #"[{"x": 10, "y": 0}]"#)
        screen.session.update()
        #expect(try scroll().number("contentOffsetX") == end)
        chosen.tab = 12
        screen.session.update()
        let again = try scroll().number("contentOffsetX")
        #expect(again != end && abs(again - end) < 0.02)
    }
}
