import Foundation
import Testing
@testable import SwiftUI

/// Links and choices in a column, for the next one.
@MainActor struct SplitViewTests {
    static let phone = CGSize(width: 400, height: 800), wide = CGSize(width: 1000, height: 700)
    @MainActor @Observable final class Model { var id: Int?; init(_ id: Int? = nil) { self.id = id } }

    struct Deep: View {
        var body: some View {
            NavigationSplitView { List { NavigationLink("go", value: 5); NavigationLink("on", value: 6) } } detail: {
                NavigationStack { Text(verbatim: "root").navigationDestination(for: Int.self) { Text(verbatim: "page \($0)") } }
            }
        }
    }
    @Test func aValueGoesToTheStackOfTheNextColumn() {
        let screen = Screen(Self.wide) { Deep() }
        screen.send("onTap", to: "go")
        #expect(screen.texts.contains("page 5") && screen.texts.contains("go"))
        // It is over the root, not over the last one.
        screen.send("onTap", to: "on")
        #expect(screen.texts.contains("page 6") && !screen.texts.contains("page 5"))
        screen.send("onTap", toNamed: "返回")
        #expect(!screen.texts.contains("page 6") && screen.texts.contains("root"))

        let phone = Screen(Self.phone) { Deep() }
        phone.send("onTap", to: "go")
        #expect(phone.texts.contains("page 5"))
    }
    /// Beside its column a page takes the place of the one before at once: they are never seen through each other.
    @Test func aPageBesideItsColumnIsReplacedAtOnce() {
        struct Page: View {
            @State private var model = Model(1)
            let links: Bool
            var body: some View {
                NavigationSplitView {
                    if links { List { NavigationLink("one") { Text(verbatim: "page 1") }; NavigationLink("two") { Text(verbatim: "page 2") } } }
                    else { List(selection: $model.id) { Text(verbatim: "one").tag(1); Text(verbatim: "two").tag(2) } }
                } detail: { Detail(model: model) }
            }
        }
        /// As an app has it that makes its pages from a list of them.
        struct Detail: View {
            let model: Model
            var body: some View {
                NavigationStack { page.navigationTitle("Title") }
            }
            private var page: AnyView { model.id == 2 ? AnyView(ScrollView { Text(verbatim: "page 2") }) : AnyView(Text(verbatim: "page 1")) }
        }
        for links in [false, true] {
            let screen = Screen(Self.wide) { Page(links: links) }
            for (link, page) in [("two", "page 2"), ("one", "page 1"), ("two", "page 2")] {
                screen.send("onTap", to: link)
                screen.clock.isWatched = true
                defer { screen.clock.isWatched = false }
                let seen = screen.all.compactMap { $0.attributes["value"] as? String }.filter { $0.hasPrefix("page") }
                #expect(seen == [page], "links: \(links)")
            }
        }
    }
    @Test func theLinkThatIsOpenBesideItsPageLooksChosen() {
        struct Page: View {
            var body: some View { NavigationSplitView { List { NavigationLink("value", value: 5); NavigationLink("page") { Text(verbatim: "here") } } } detail: { Text(verbatim: "root") } }
        }
        func chosen(_ screen: Screen) -> [String] { screen.all.filter { $0.attributes["accessibilityStateSelected"] as? Bool == true }.compactMap { $0.attributes["accessibilityLabel"] as? String } }
        /// What stands at the end of a row.
        func arrows(_ screen: Screen) -> Int { screen.all.filter { $0.attributes["path"] != nil && $0.frame.width < 20 }.count }
        let screen = Screen(Self.wide) { Page() }
        #expect(chosen(screen) == [])
        // Beside what it opens, no arrow says that a link leads on.
        #expect(arrows(screen) == 0)
        screen.send("onTap", to: "page")
        #expect(chosen(screen) == ["page"], "\(chosen(screen))")
        screen.send("onTap", to: "value")
        #expect(chosen(screen) == ["value"])
        #expect(arrows(Screen(Self.phone) { Page() }) == 2)
    }
    @Test func theSidebarKeepsWhatIsInItOffItsEdge() throws {
        let screen = Screen(Self.wide) { Deep() }, pane = try #require(screen.all.first { $0.name == "LiquidGlassView" && $0.frame.width == 320 })
        let button = try #require(screen.all.first { $0.attributes["accessibilityLabel"] as? String == "边栏" })
        #expect(button.place.minY == pane.place.minY && button.place.maxX == pane.place.maxX - 10)
        // The buttons of the page beside it stand in one line with it.
        let beside = Screen(Self.wide) { NavigationSplitView { Text(verbatim: "side") } detail: { Text(verbatim: "page").toolbar { Button("Go") {} } } }
        let middles = try ["边栏", "Go"].map { name in try #require(beside.all.first { $0.attributes["accessibilityLabel"] as? String == name }).place.midY }
        #expect(middles[0] == middles[1])
    }
    @Test func whatIsBesideTheSidebarGoesOnBehindIt() throws {
        let screen = Screen(Self.wide) {
            NavigationSplitView { List { Text(verbatim: "row") } } detail: {
                ScrollView {
                    Color.red.frame(height: 100).backgroundExtensionEffect()
                    ScrollView(.horizontal) { Color.green.frame(width: 2000, height: 50) }
                    Color.blue.frame(height: 30)
                }
            }
        }
        // What stands there keeps off the sidebar.
        #expect(screen.boxes(.blue).map { [$0.minX, $0.maxX] } == [[330, 1000]])
        #expect(screen.boxes(.green).map(\.minX) == [330])
        // What scrolls, and what is to go on, does so to the edge of the window.
        #expect(screen.all.filter { $0.name == "scroll" }.map(\.place).filter { $0.maxX == 1000 }.map(\.minX) == [0, 0])
        let red = screen.boxes(.red).filter { $0.height == 100 }
        #expect(red.contains { $0.minX == 330 && $0.maxX == 1000 } && red.contains { $0.maxX == 330 })
    }
    @Test(arguments: 0..<5) func whatGoesOnBehindTheSidebarMayBeInOthers(_ kind: Int) {
        let picture = Color.red.frame(height: 100).clipped().backgroundExtensionEffect()
        let screen = Screen(Self.wide) {
            NavigationSplitView { List { Text(verbatim: "row") } } detail: {
                ScrollView {
                    switch kind {
                    case 0: LazyVStack { picture }
                    case 1: Button {} label: { picture }.buttonStyle(.plain)
                    case 2: picture.overlay(alignment: .bottom) { Text(verbatim: "over") }
                    case 3: NavigationLink(value: 1) { picture }.buttonStyle(.plain)
                    default: LazyVStack(alignment: .leading) { Button {} label: { picture.overlay(alignment: .bottom) { Text(verbatim: "over") } }.buttonStyle(.plain) }
                    }
                }.ignoresSafeArea(edges: .top)
            }
        }
        #expect(screen.boxes(.red).filter { $0.height == 100 }.contains { $0.maxX == 330 })
        // The engine is told of what goes beyond what it is in, all the way out to what clips.
        var inner = screen.all.first { $0.attributes["scaleX"] as? Double == -1 }?.parent
        while let there = inner, let around = there.parent, around.attributes["slowClipping"] as? Bool != true, around.name != "scroll" {
            #expect(around.place.contains(there.place) || around.attributes["extendViewportWithChildren"] as? Bool == true)
            inner = around
        }
    }
    @Test func aColumnCanDeclareThePagesOfItsOwnValues() {
        struct Page: View {
            var body: some View {
                NavigationSplitView { List { NavigationLink("go", value: 5) }.navigationDestination(for: Int.self) { Text(verbatim: "page \($0)") } } detail: { Text(verbatim: "nothing") }
            }
        }
        for size in [Self.wide, Self.phone] {
            let screen = Screen(size) { Page() }
            screen.send("onTap", to: "go")
            #expect(screen.texts.contains("page 5") && !screen.texts.contains("nothing"), "\(size)")
        }
    }

    struct Chosen: View {
        @Bindable var model: Model
        var body: some View {
            NavigationSplitView { List([1, 2], id: \.self, selection: $model.id) { NavigationLink("row \($0)", value: $0) } } detail: { Text(verbatim: "detail \(model.id ?? 0)") }
        }
    }
    @Test func inATallWindowTheSidebarComesOverThePage() throws {
        let tall = CGSize(width: 820, height: 1180)
        func buttons(_ screen: Screen) -> Int { screen.all.filter { $0.attributes["accessibilityLabel"] as? String == "边栏" && $0.attributes["accessibilityCategory"] as? String == "button" }.count }
        let screen = Screen(tall) { Deep() }, place = screen.text("root")
        #expect(!screen.texts.contains("go") && buttons(screen) == 1 && abs(place.midX - 410) < 1, "\(screen.texts) \(buttons(screen)) \(place)")
        screen.send("onTap", toNamed: "边栏")
        #expect(screen.texts.contains("go") && screen.text("root") == place)
        screen.send("onTap", to: "go")
        #expect(screen.texts.contains("page 5") && screen.texts.contains("go"))
        // A tap on the page puts it away.
        let pane = try #require(screen.all.first { $0.name == "LiquidGlassView" && $0.frame.width == 320 }).place
        #expect(screen.touched(at: CGPoint(x: pane.midX, y: 1000)).contains { $0.place == pane })
        let outside = try #require(screen.touched(at: CGPoint(x: 700, y: 1000)).last { $0.attributes["onTap"] != nil })
        screen.session.event(element: outside.id, name: "onTap", arguments: "[{}]")
        screen.session.update()
        #expect(!screen.texts.contains("go") && screen.texts.contains("page 5"))

        #expect(Screen(tall) { Deep().navigationSplitViewStyle(.balanced) }.texts.contains("go"))
        #expect(!Screen(Self.wide) { Deep().navigationSplitViewStyle(.prominentDetail) }.texts.contains("go"))

        struct Three: View { var body: some View { NavigationSplitView { Text(verbatim: "side") } content: { Text(verbatim: "content") } detail: { Text(verbatim: "detail") } } }
        let three = Screen(tall) { Three() }
        func seen() -> [Bool] { ["side", "content", "detail"].map(three.texts.contains) }
        #expect(seen() == [false, false, true] && buttons(three) == 1)
        three.send("onTap", toNamed: "边栏")
        #expect(seen() == [false, true, true] && three.text("content").midX == 160)
        three.send("onTap", toNamed: "边栏")
        #expect(seen() == [true, true, true] && three.text("content").midX > 320 && abs(three.text("detail").midX - 410) < 1)
        three.send("onTap", toNamed: "边栏", "{}", 1)
        #expect(seen() == [false, false, true], "\(seen())")
    }
    /// The sidebar of glass has rows without lines, unless the app says which style its list has.
    @Test func aListInASidebarKeepsItsStyle() {
        func lines(_ style: some ListStyle) -> Int {
            let screen = Screen(Self.wide) { NavigationSplitView { List { Text(verbatim: "a"); Text(verbatim: "b") }.listStyle(style) } detail: { Text(verbatim: "c") } }
            return screen.boxes(.rowSeparator).count
        }
        #expect(lines(.automatic) == 0 && lines(.sidebar) == 0 && lines(.plain) == 2)
    }
    /// As in a list of files: a folder opens where it is, a file beside it, from every depth.
    @Test func aLinkCanStayInItsColumn() {
        struct Folder: View {
            let depth: Int
            var body: some View {
                List {
                    NavigationLink(destination: Folder(depth: depth + 1)) { Text(verbatim: "folder \(depth)") }.isDetailLink(false)
                    NavigationLink(destination: Text(verbatim: "text \(depth)")) { Text(verbatim: "file \(depth)") }
                }
            }
        }
        struct Files: View { var body: some View { NavigationView { Folder(depth: 0); Text(verbatim: "nothing") } } }
        for size in [Self.wide, Self.phone] {
            let screen = Screen(size) { Files() }, isWide = size == Self.wide
            screen.send("onTap", to: "folder 0")
            screen.settle()
            #expect(screen.texts.contains("folder 1") && screen.texts.contains("nothing") == isWide, "\(screen.texts)")
            #expect(screen.text("folder 1").minX == screen.text("folder 0").minX)
            // In a pane of glass the page below is not covered by a ground, and so does not show.
            #expect(screen.all.contains { $0.attributes["opacity"] as? Double == 0 && $0.all.contains { $0.attributes["value"] as? String == "folder 0" } } == isWide)
            screen.send("onTap", to: "folder 1")
            screen.settle()
            screen.send("onTap", to: "file 2")
            screen.settle()
            #expect(screen.texts.contains("text 2") && !screen.texts.contains("nothing"), "\(screen.texts)")
            // Every page in the column has a way back; the text has one only where it stands over its folder.
            screen.send("onTap", toNamed: "返回", "{}", isWide ? 1 : 2)
            screen.settle()
            #expect(screen.texts.contains("file 1") && screen.texts.contains("file 2") != isWide && screen.texts.contains("text 2") == isWide, "\(screen.texts)")
        }
    }
    @Test func columnsKeepTheirStateWhileTheSidebarHides() {
        struct Counter: View { let name: String; @State var n = 0; var body: some View { Button("\(name) \(n)") { n += 1 } } }
        struct Two: View { var body: some View { NavigationSplitView { Counter(name: "side") } detail: { Counter(name: "detail") } } }
        struct Three: View {
            @State var visibility = NavigationSplitViewVisibility.all
            var body: some View { NavigationSplitView(columnVisibility: $visibility) { Counter(name: "side") } content: { Counter(name: "content") } detail: { VStack { Counter(name: "detail"); Button("only") { visibility = .detailOnly }; Button("all") { visibility = .all } } } }
        }
        let two = Screen(Self.wide) { Two() }
        for name in ["side", "detail"] { two.send("onTap", to: "\(name) 0") }
        two.send("onTap", toNamed: "边栏")
        #expect(!two.texts.contains { $0.hasPrefix("side") } && two.texts.contains("detail 1") && abs(two.text("detail 1").midX - 500) < 1)
        two.send("onTap", toNamed: "边栏")
        #expect(two.texts.contains("side 1") && two.texts.contains("detail 1") && two.text("detail 1").midX > 600)

        let three = Screen(CGSize(width: 1300, height: 700)) { Three() }
        for name in ["side", "content", "detail"] { three.send("onTap", to: "\(name) 0") }
        three.send("onTap", to: "only")
        #expect(three.texts.contains("detail 1") && !three.texts.contains { $0.hasPrefix("side") || $0.hasPrefix("content") })
        three.send("onTap", to: "all")
        #expect(three.texts.contains("side 1") && three.texts.contains("content 1") && three.texts.contains("detail 1"))
    }
    @Test func whatTheAppChoosesOpensOnAPhone() {
        let model = Model(), screen = Screen(Self.phone) { Chosen(model: model) }
        #expect(!screen.texts.contains { $0.hasPrefix("detail") })
        model.id = 1
        screen.session.update()
        #expect(screen.texts.contains("detail 1"))
        // The way back takes the choice back, and does not open it again.
        screen.send("onTap", toNamed: "返回")
        #expect(model.id == nil && !screen.texts.contains { $0.hasPrefix("detail") })
        screen.send("onTap", to: "row 2")
        #expect(model.id == 2 && screen.texts.contains("detail 2"))
    }
    @Test func aSheetLiesOverTheSidebar() {
        let screen = Screen(CGSize(width: 1180, height: 820)) {
            NavigationSplitView { Text(verbatim: "side") } detail: { Text(verbatim: "detail") }.sheet(isPresented: .constant(true)) { Text(verbatim: "sheet") }
        }
        #expect(screen.touched(at: CGPoint(x: 314, y: 410)).contains { $0.attributes["accessibilityCategory"] as? String == "dialog" })
    }
    @Test("What shades the window takes the light from its glass, and what comes out beside a button does not") func litGlass() {
        func bevel(_ change: (inout Shown) -> Void) -> Double {
            var shown = Shown()
            change(&shown)
            let screen = Screen(CGSize(width: 1180, height: 820)) { [shown] in
                NavigationSplitView { Text(verbatim: "side") } detail: {
                    Text(verbatim: "detail").confirmationDialog(Text(verbatim: "d"), isPresented: .constant(shown.dialog)) { Button("a") {} }.popover(isPresented: .constant(shown.popover)) { Text(verbatim: "p") }
                        .alert(Text(verbatim: "a"), isPresented: .constant(shown.alert)) {}.sheet(isPresented: .constant(shown.sheet)) { Text(verbatim: "s") }
                }
            }
            return screen.all.first { $0.name == "LiquidGlassView" && $0.place.width == 320 }?.attributes["bevelWidth"] as? Double ?? -1
        }
        #expect(bevel { _ in } > 0 && bevel { $0.dialog = true } > 0 && bevel { $0.popover = true } > 0)
        #expect(bevel { $0.alert = true } == 0 && bevel { $0.sheet = true } == 0)
    }
    struct Shown { var dialog = false, popover = false, alert = false, sheet = false }
    @Test func aChoiceThatWasKeptOpensAtOnce() {
        let screen = Screen(Self.phone) { Chosen(model: Model(1)) }
        #expect(screen.texts.contains("detail 1"))
        // Unless the app says which column comes first.
        struct Told: View {
            @State var id: Int? = 1
            @State var column = NavigationSplitViewColumn.sidebar
            var body: some View { NavigationSplitView(preferredCompactColumn: $column) { List([1], id: \.self, selection: $id) { Text(verbatim: "row \($0)") } } detail: { Text(verbatim: "detail") } }
        }
        #expect(!Screen(Self.phone) { Told() }.texts.contains("detail"))
    }
    /// Measured of iOS 26: the symbol of a row is in the middle of 24 points that begin 16 from its card, and its title 16 behind them.
    @Test func onAPhoneTheSidebarIsAPageOfCards() {
        struct Columns: View { @State var chosen: Int?; var isPlain = false
            var body: some View { NavigationSplitView {
                List(0..<3, id: \.self, selection: $chosen) { NavigationLink(value: $0) { Label("row", systemImage: "circle") } }.modifier(Plain(isOn: isPlain))
            } detail: { Color.red } } }
        struct Plain: ViewModifier { let isOn: Bool; func body(content: Content) -> some View { if isOn { content.listStyle(.insetGrouped) } else { content } } }
        func parts(_ isPlain: Bool) -> (title: CGFloat, icon: CGRect) {
            let screen = Screen(CGSize(width: 402, height: 874)) { Columns(isPlain: isPlain) }
            return (screen.all.first { $0.attributes["value"] as? String == "row" }!.place.minX, screen.all.first { $0.name == "shape" }!.place)
        }
        let own = parts(false), chosen = parts(true)
        #expect(abs(own.title - 72) < 0.5 && abs(own.icon.midX - 44) < 0.5 && abs(chosen.title - 76) < 0.5)
        #expect(own.icon.width > chosen.icon.width * 1.2)
    }
}
