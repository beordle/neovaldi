import Foundation
import Testing
@testable import SwiftUI

/// Pages on pages: links, paths, and the ways back.
@MainActor struct StackTests {
    static let phone = CGSize(width: 400, height: 800)
    private func shownTitles(_ screen: Screen) -> [String] {
        screen.all.filter { $0.attributes["accessibilityCategory"] as? String == "navigation-bar" }.compactMap { $0.attributes["accessibilityLabel"] as? String }
    }

    struct Numbers: View {
        @State var path: [Int]
        var body: some View {
            NavigationStack(path: $path) {
                List {
                    NavigationLink("three", value: 3)
                    NavigationLink("nothing", value: Int?.none)
                    NavigationLink("wrong", value: "text")
                    Button("count \(path.count)") { path = [1, 2] }
                }
                .navigationTitle("root")
                .navigationDestination(for: Int.self) { number in
                    VStack { Text(verbatim: "page \(number)"); NavigationLink("next \(number)", value: number + 1); Back() }.navigationTitle("title \(number)")
                }
            }
        }
    }
    struct Back: View {
        @Environment(\.dismiss) var dismiss
        @Environment(\.isPresented) var isPresented
        var body: some View { Button("away \(isPresented)") { dismiss() } }
    }
    @Test func linksOfValuesPutPagesOnThePath() {
        let screen = Screen(Self.phone) { Numbers(path: []) }
        screen.send("onTap", to: "three")
        #expect(screen.texts.contains("page 3") && screen.texts.contains("count 1"))
        // A value that the path cannot hold, and none, lead nowhere.
        screen.send("onTap", toNamed: "返回")
        #expect(!screen.texts.contains("page 3") && screen.texts.contains("count 0"))
        screen.send("onTap", to: "wrong")
        #expect(screen.texts.contains("count 0"))
        screen.send("onTap", to: "count 0")
        #expect(shownTitles(screen) == ["root", "title 1", "title 2"])
        screen.send("onTap", to: "next 2")
        #expect(screen.texts.contains("page 3") && screen.texts.contains("count 3"))
    }
    @Test func aStackOpensWithItsPath() {
        let screen = Screen(Self.phone) { Numbers(path: [7, 8]) }
        #expect(screen.texts.contains("page 8"))
        screen.send("onTap", toNamed: "返回", "{}", 1)
        #expect(shownTitles(screen) == ["root", "title 7"])
    }
    @Test func dismissLeavesThePage() {
        let screen = Screen(Self.phone) { Numbers(path: [7]) }
        screen.send("onTap", to: "away true")
        #expect(shownTitles(screen) == ["root"])
    }
    @Test func aSecondDismissLeavesThePageUnderIt() {
        struct Twice: View { let n: Int; @Environment(\.dismiss) var dismiss; var body: some View { Button("twice \(n)") { dismiss(); dismiss() } } }
        struct Page: View { @State var path = [1, 2]; var body: some View { NavigationStack(path: $path) { Text(verbatim: "count \(path.count)").navigationDestination(for: Int.self) { Twice(n: $0) } } } }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "twice 2")
        #expect(screen.texts.contains("count 1"))
    }
    final class Ways { var all: [Int: DismissAction] = [:], other: () -> Void = {} }
    struct Leaving: View {
        let n: Int, ways: Ways
        @Environment(\.dismiss) var dismiss
        var body: some View { let _ = ways.all[n] = dismiss; Text(verbatim: "page \(n)") }
    }
    @Test func aPageThatIsGoneLeavesNoOther() {
        struct Page: View {
            let ways: Ways
            @State var path = [1]
            var body: some View { let _ = ways.other = { path = [2] }; NavigationStack(path: $path) { Text(verbatim: "root").navigationDestination(for: Int.self) { Leaving(n: $0, ways: ways) } } }
        }
        let ways = Ways(), screen = Screen(Self.phone) { Page(ways: ways) }
        ways.other()
        screen.session.update()
        ways.all[1]?()
        screen.session.update()
        #expect(screen.texts.contains("page 2"))
        ways.all[2]?()
        screen.session.update()
        #expect(!screen.texts.contains("page 2"))
    }
    struct Removable<Content: View>: View {
        @State var shows = true
        @ViewBuilder let content: () -> Content
        var body: some View { VStack { Button("leave") { shows = false }; if shows { content() } } }
    }
    @Test func aLateDismissDoesNothing() {
        let ways = Ways(), screen = Screen(Self.phone) { Removable { NavigationStack(path: .constant([1])) { Text(verbatim: "root").navigationDestination(for: Int.self) { Leaving(n: $0, ways: ways) } } } }
        screen.send("onTap", to: "leave")
        ways.all[1]?()
        screen.session.update()
        #expect(screen.texts == ["leave"])
    }
    @Test func aStackThatLeftIsFreed() {
        final class Big {}
        final class Box { weak var big: Big? }
        struct Root: View { let box: Box; @State var big = Big(); var body: some View { let _ = box.big = big; NavigationLink("open") { Text(verbatim: "page") } } }
        let box = Box(), screen = Screen(Self.phone) { Removable { NavigationStack { Root(box: box).navigationDestination(for: Int.self) { Text(verbatim: "\($0)") } } } }
        screen.send("onTap", to: "open")
        #expect(box.big != nil && screen.texts.contains("page"))
        screen.send("onTap", to: "leave")
        screen.session.update()
        #expect(box.big == nil)
    }
    /// Which place a new link is given depends on where there is room for it, so there are many.
    @Test func anOpenPageStaysThatOfItsLink() {
        struct Page: View {
            @State var first = 0
            var body: some View {
                NavigationStack { VStack { ForEach(first..<first + 20, id: \.self) { n in NavigationLink("row \(n)") { VStack { Text(verbatim: "detail \(n)"); Button("refresh") { first += 20 } } } } } }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "row 3")
        for _ in 0..<20 {
            screen.send("onTap", to: "refresh")
            #expect(screen.texts.contains("detail 3"))
        }
    }
    @Test func aSwipeToTheRightGoesBack() {
        let screen = Screen(Self.phone) { Numbers(path: [7]) }
        func page() -> RecordingBackend.Node { screen.all.last { $0.attributes["onDrag"] != nil }! }
        func drag(_ x: Double, _ state: Int, _ y: Double = 2, speed: Double = 0, at time: Double? = nil) {
            screen.session.event(element: page().id, name: "onDrag", arguments: #"[{"deltaX":\#(x),"deltaY":\#(y),"velocityX":\#(speed),\#(time.map { "\"eventTime\":\($0)," } ?? "")"state":\#(state)}]"#)
            screen.session.update()
        }
        // The engine counts from where it knew of the drag: its first event is of no way.
        drag(0, 0, 0); drag(20, 1); drag(100, 1)
        #expect(page().attributes["translationX"] as? Double == 100)
        // The page under it comes along, three tenths as fast.
        #expect(screen.all.contains { $0.attributes["translationX"] as? Double == -0.3 * 300 })
        drag(100, 2)
        #expect(page().attributes["translationX"] == nil && shownTitles(screen).count == 2)
        // A finger that goes down does not move it.
        drag(0, 0, 0); drag(5, 1, 20); drag(300, 1)
        #expect(page().attributes["translationX"] == nil)
        drag(0, 2)
        // Held still, it is no longer thrown; lifted at once it is, though where it lifts it has no speed of its own.
        drag(0, 0, 0, at: 2); drag(120, 1, speed: 900, at: 2.1); drag(120, 2, at: 3)
        #expect(shownTitles(screen).count == 2)
        // The way it went counts, and not what the engine makes of a frame between two moves.
        drag(0, 0, 0, at: 3); drag(120, 1, speed: 9000, at: 3.1); drag(140, 1, speed: 30000, at: 3.4); drag(145, 2, speed: 40000, at: 3.5)
        #expect(shownTitles(screen).count == 2)
        drag(0, 0, 0, at: 4); drag(120, 1, speed: -2800, at: 4.1); drag(120, 2, at: 4.11)
        #expect(shownTitles(screen) == ["root"])
    }
    @Test func aLinkBringsAPageThatFollowsIt() {
        struct Page: View {
            @State var count = 0
            var body: some View {
                NavigationStack { NavigationLink("open \(count)") { Button("inside \(count)") { count += 1 } } }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "open 0")
        screen.send("onTap", to: "inside 0")
        #expect(screen.texts.contains("inside 1") && screen.texts.contains("open 1"))
        screen.send("onTap", toNamed: "返回")
        #expect(!screen.texts.contains("inside 1"))
    }
    @Test func olderLinksFollowTheirBinding() {
        struct Page: View {
            @State var chosen: String?
            var body: some View {
                NavigationView {
                    VStack {
                        Button("b \(chosen ?? "-")") { chosen = "b" }
                        NavigationLink("a", tag: "a", selection: $chosen) { Text(verbatim: "page a") }
                        NavigationLink(destination: Text(verbatim: "page b"), tag: "b", selection: $chosen) { Text(verbatim: "to b") }
                    }
                }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "a")
        #expect(screen.texts.contains("page a") && screen.texts.contains("b a"))
        screen.send("onTap", toNamed: "返回")
        #expect(screen.texts.contains("b -"))
        screen.send("onTap", to: "b -")
        #expect(screen.texts.contains("page b") && !screen.texts.contains("page a"))
    }
    @Test func aPathIsStoredWithTheTypesOfItsValues() throws {
        var path = NavigationPath()
        path.append("text")
        path.append(5)
        let data = try JSONEncoder().encode(path.codable!), read = NavigationPath(try JSONDecoder().decode(NavigationPath.CodableRepresentation.self, from: data))
        #expect(read == path && read.count == 2)
        struct Plain: Hashable {}
        path.append(Plain())
        #expect(path.codable == nil && path.count == 3)
        path.removeLast(2)
        #expect(path == NavigationPath(["text"]))
    }
    @Test func aPathTakesValuesOfAnyType() {
        struct Page: View {
            @State var path = NavigationPath()
            var body: some View {
                NavigationStack(path: $path) {
                    VStack { NavigationLink("number", value: 1); NavigationLink("word", value: "w") }
                        .navigationDestination(for: Int.self) { Text(verbatim: "number \($0)") }.navigationDestination(for: String.self) { Text(verbatim: "word \($0)") }
                }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "word")
        #expect(screen.texts.contains("word w"))
    }

    // MARK: Bars

    @Test func aLargeTitleScrollsUnderTheBarAndComesBackInIt() {
        let screen = Screen(Self.phone) { NavigationStack { ScrollView { Color.red.frame(height: 2000) }.navigationTitle("Title").navigationSubtitle("below") } }
        let scroll = screen.all.first { $0.name == "scroll" }!
        #expect(scroll.place.minY == 0 && screen.boxes(.red)[0].minY == 134)
        #expect(screen.text("Title").height == 34 && screen.texts.filter { $0 == "Title" }.count == 1)
        screen.session.event(element: scroll.id, name: "onScroll", arguments: #"[{"x":0,"y":200}]"#)
        screen.session.update()
        #expect(screen.texts.filter { $0 == "Title" }.count == 2 && screen.all.contains { $0.attributes["value"] as? String == "Title" && $0.place.midY < 30 })
        screen.session.event(element: scroll.id, name: "onScroll", arguments: #"[{"x":0,"y":10}]"#)
        screen.session.update()
        #expect(screen.texts.filter { $0 == "Title" }.count == 1)
    }
    @Test func aPageOnAnInlineOneIsInline() {
        func top(_ mode: ToolbarTitleDisplayMode, _ next: ToolbarTitleDisplayMode) -> CGFloat {
            Screen(Self.phone) {
                NavigationStack { Text(verbatim: "root").navigationTitle("root").toolbarTitleDisplayMode(mode).navigationDestination(isPresented: .constant(true)) { Color.red.navigationTitle("page").toolbarTitleDisplayMode(next) } }
            }.boxes(.red)[0].minY
        }
        #expect(top(.inline, .automatic) == 54 && top(.automatic, .automatic) == 106 && top(.automatic, .inline) == 54 && top(.inline, .large) == 106 && top(.inlineLarge, .automatic) == 54)
    }
    @Test func buttonsBesideEachOtherShareTheirGlass() {
        func panes(@ToolbarContentBuilder _ content: @escaping () -> some ToolbarContent) -> [CGRect] { Screen(Self.phone) { NavigationStack { Color.red.toolbar(content: content) } }.panes }
        let two = panes { ToolbarItem { Button("", systemImage: "plus") {} }; ToolbarItem { Button("", systemImage: "trash") {} } }
        #expect(two.count == 1 && two[0].height == 44 && two[0].maxX == 384)
        #expect(panes { ToolbarItem { Button("a") {} }; ToolbarSpacer(.fixed); ToolbarItem { Button("b") {} } }.count == 2)
        #expect(panes { ToolbarItem { Button("a") {} }; ToolbarItem(placement: .confirmationAction) { Button("b") {} } }.count == 2)
        #expect(panes { ToolbarItem { Text(verbatim: "a") }.sharedBackgroundVisibility(.hidden) }.isEmpty)
        let low = panes { ToolbarItemGroup(placement: .bottomBar) { Button("a") {}; Spacer(); Button("b") {} } }
        #expect(low.count == 2 && low[0].minX == 28 && low[1].maxX == 372 && low[0].midY == 772 && low[0].height == 48)
    }
    /// A symbol alone stands in a circle, and at the end of the window that is larger; several on one pane have more room.
    @Test func symbolsOnOnePaneStandApart() {
        let screen = Screen(Self.phone) { NavigationStack { Color.red.toolbar {
            ToolbarItem(placement: .bottomBar) { Button("one", systemImage: "plus") {} }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItemGroup(placement: .bottomBar) { Button("a", systemImage: "tray") {}.badge(11); Button("b", systemImage: "trash") {}.badge(0); Button("c", systemImage: "star") {} }
        } } }
        #expect(screen.panes.map { [$0.minY, $0.height] } == [[748, 48], [748, 48]] && screen.panes[0].minX == 28 && screen.panes[0].width == 48 && screen.panes[1].maxX == 372)
        // Each as far from the next as from the ends of the pane, and eight between their rooms: how wide it is says the symbol.
        let symbols = ["plus", "tray", "trash", "star"].map { name in Screen(Self.phone) { Image(systemName: name).font(.body.weight(.medium)).imageScale(.large).background(Color.green) }.boxes(.green)[0].width }
        let buttons = screen.all.filter { $0.attributes["accessibilityCategory"] as? String == "button" }.map(\.place.midX)
        let expected = [52, 372 - 12 - symbols[3] - 32 - symbols[2] - 32 - symbols[1] / 2, 372 - 12 - symbols[3] - 32 - symbols[2] / 2, 372 - 12 - symbols[3] / 2]
        #expect(zip(buttons, expected).allSatisfy { abs($0 - $1) < 0.01 }, "\(buttons) \(expected)")
        // How many there are stands over the upper end of its symbol, and none for 0.
        #expect(screen.boxes(.red).filter { $0.height == 18 }.map { CGPoint(x: $0.midX - buttons[1], y: $0.midY) } == [CGPoint(x: 16, y: 755)], "\(screen.boxes(.red))")
    }
    @Test func aChoiceInPlaceOfTheTitleIsGlass() {
        let screen = Screen(Self.phone) { NavigationStack { Color.red.toolbar { ToolbarItem(placement: .principal) {
            Picker("kind", selection: .constant(0)) { Text(verbatim: "one").tag(0); Text(verbatim: "two").tag(1) }.pickerStyle(.segmented) } } } }
        let pane = screen.panes[0]
        #expect(pane.midX == 200 && pane.height == 48 && pane.width < 140 && screen.boxes(.tabThumb) == [CGRect(x: pane.minX + 4, y: pane.minY + 4, width: pane.width / 2 - 8, height: 40)])
    }
    @Test func toolbarsAreMadeOfToolbars() {
        struct Tools: ToolbarContent {
            let shows: Bool
            var body: some ToolbarContent {
                ToolbarItem(placement: .topBarLeading) { Button("first") {} }
                if shows { ToolbarItem(placement: .secondaryAction) { Button("hidden") {} } }
            }
        }
        let screen = Screen(Self.phone) { NavigationStack { Color.red.toolbar { Tools(shows: true) } } }
        #expect(screen.texts.contains("first") && !screen.texts.contains("hidden") && screen.panes.count == 2)
    }
    @Test func aBackButtonCanBeHidden() {
        let screen = Screen(Self.phone) { NavigationStack { Color.red.navigationDestination(isPresented: .constant(true)) { Color.blue.navigationBarBackButtonHidden() } } }
        #expect(screen.boxes(.blue)[0].minY == 0 && !screen.all.contains { $0.attributes["onDrag"] != nil })
    }
    @Test func aTitleWithAMenuOpensIt() {
        struct Page: View {
            @State var title = "name"
            var body: some View { NavigationStack { Color.red.navigationTitle($title).navigationBarTitleDisplayMode(.inline).toolbarTitleMenu { Button("choice") { title = "other" } } } }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "name")
        #expect(screen.texts.contains("重新命名"))
        screen.send("onTap", to: "choice")
        #expect(screen.texts.contains("other") && !screen.texts.contains("choice"))
        screen.send("onTap", to: "other")
        screen.send("onTap", to: "重新命名")
        #expect(screen.all.contains { $0.name == "textfield" && $0.attributes["value"] as? String == "other" })
    }

    // MARK: Columns

    struct Split: View {
        @State var chosen: String?
        var body: some View {
            NavigationSplitView {
                List(["a", "b"], id: \.self, selection: $chosen) { Text(verbatim: "row \($0)") }.navigationTitle("side")
            } detail: { Text(verbatim: "detail \(chosen ?? "-")").navigationTitle("main") }
        }
    }
    @Test func columnsAreBesideEachOtherInAWideWindow() {
        let screen = Screen(CGSize(width: 1000, height: 800)) { Split() }
        #expect(screen.texts.contains("row a") && screen.texts.contains("detail -") && screen.text("detail -").minX > 320)
        screen.send("onTap", to: "row b")
        #expect(screen.texts.contains("detail b"))
        screen.send("onTap", toNamed: "边栏")
        #expect(!screen.texts.contains("row a") && screen.texts.contains("detail b"))
    }
    @Test func columnsAreAStackOnAPhone() {
        let screen = Screen(Self.phone) { Split() }
        #expect(!screen.texts.contains("detail -"))
        screen.send("onTap", to: "row b")
        #expect(screen.texts.contains("detail b"))
        screen.send("onTap", toNamed: "返回")
        #expect(!screen.texts.contains("detail b") && screen.texts.contains("row b"))
    }
    @Test func anItemOfABarCanBeHidden() {
        struct Page: View { @State var isThere = false
            var body: some View { NavigationStack { Button("more") { isThere = true }.toolbar { ToolbarItem(placement: .topBarTrailing) { Button("extra") {} }.hidden(!isThere) } } } }
        let screen = Screen(CGSize(width: 400, height: 600)) { Page() }
        #expect(!screen.texts.contains("extra"))
        screen.send("onTap", to: "more")
        #expect(screen.texts.contains("extra"))
    }
    @Test func aStackThatIsAPartOfAPageLeavesItsBar() {
        func titles(@ViewBuilder _ page: @escaping () -> some View) -> [String] {
            let screen = Screen(CGSize(width: 400, height: 800)) { NavigationStack { page().navigationTitle("outer") } }
            return ["outer", "inner"].filter { screen.texts.contains($0) }
        }
        let inner = NavigationStack { Color.red.navigationTitle("inner") }
        #expect(titles { ScrollView { inner.frame(height: 300) } } == ["outer", "inner"])
        #expect(titles { VStack { inner; Text(verbatim: "below") } } == ["outer", "inner"])
        #expect(titles { VStack { inner } } == ["inner"])
    }
}
