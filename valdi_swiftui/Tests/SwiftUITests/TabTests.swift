import Foundation
import Testing
@testable import SwiftUI

@MainActor struct TabTests {
    static let phone = CGSize(width: 400, height: 800)
    private func shown(_ screen: Screen) -> [String] { screen.texts.filter { $0.hasPrefix("page") } }

    @Test func tabsWithoutValuesAreChosenToo() {
        struct Tabs: View { @State var more = true; 
            var body: some View {
                TabView {
                    Tab("one", systemImage: "house") { Text(verbatim: "page 1") }
                    if more {
                        Tab("two", systemImage: "gear") { Button("page 2") { more = false } }
                    }
                }
            }
        }
        let screen = Screen(Self.phone) { Tabs() }
        #expect(shown(screen) == ["page 1"])
        screen.send("onTap", to: "two")
        #expect(shown(screen) == ["page 2"])
        // Its tab goes, and with it its page.
        screen.send("onTap", to: "page 2")
        #expect(shown(screen) == ["page 1"] && !screen.texts.contains("two"))
    }
    @Test func olderPagesHaveTabItems() {
        struct Tabs: View {
            @State var chosen = 2
            var body: some View { TabView(selection: $chosen) { Text(verbatim: "page 1").tabItem { Image(systemName: "house"); Text(verbatim: "one") }.tag(1); Text(verbatim: "page 2").badge("7").tabItem { Label("two", systemImage: "gear") }.tag(2) } }
        }
        let screen = Screen(Self.phone) { Tabs() }
        #expect(shown(screen) == ["page 2"] && screen.texts.contains("7") && abs(screen.text("one").midY - screen.text("two").midY) < 0.1)
        screen.send("onTap", to: "one")
        #expect(shown(screen) == ["page 1"])
    }
    @Test func sectionsHiddenAndDisabledTabs() {
        let screen = Screen(Self.phone) {
            TabView { Tab("one", systemImage: "house") { Text(verbatim: "page 1") }; TabSection("more") { Tab("two", systemImage: "gear") { Text(verbatim: "page 2") }.disabled(true); Tab("three", systemImage: "gear") {}.hidden() } }
        }
        #expect(screen.texts.contains("two") && !screen.texts.contains("three") && !screen.texts.contains("more"))
        #expect(screen.all.first { $0.attributes["accessibilityLabel"] as? String == "two" }?.attributes["onTap"] == nil)
    }
    @Test func theBarStandsAboveWhatCoversTheWindow() {
        /// Where the bar ends, and the page above it.
        func ends(_ bottom: CGFloat, covered: CGFloat) -> (bar: CGFloat, page: CGFloat)? {
            let screen = Screen(Self.phone) { TabView { Tab("one", systemImage: "house") { Color.red }; Tab("two", systemImage: "gear") {} } }
            screen.session.resize(Self.phone, safeArea: EdgeInsets(top: 50, leading: 0, bottom: bottom, trailing: 0), coveredBottom: covered)
            screen.session.update()
            guard let bar = screen.panes.first, let two = screen.texts.contains("two") ? screen.text("two") : nil, let page = screen.boxes(.red).first else { return nil }
            #expect(bar.contains(two))
            return (bar.maxY, page.maxY)
        }
        // Partly beside the safe area, over the line at the bottom of a phone.
        #expect(ends(34, covered: 0)! == (779, 717))
        #expect(ends(0, covered: 0)! == (779, 717))
        // A browser's bars cover much more, and nothing of the tabs may lie under those.
        #expect(ends(174, covered: 160)! == (619, 557))
        #expect(ends(160, covered: 160)! == (619, 557))
    }
    /// What the app puts at an edge of the tabs takes room from all of them, the bar with them.
    @Test(arguments: [320, 400, 599, 600, 820, 1366], [0, 34]) func theBarIsBesideWhatTheAppPutsAtAnEdge(_ width: Int, _ safe: Int) throws {
        for edge in [VerticalEdge.top, .bottom] {
            for (index, isBar) in [true, false].enumerated() {
                struct Tabs: View { var body: some View { TabView { Tab("one", systemImage: "house") { Color.red }; Tab("two", systemImage: "gear") {} } } }
                struct Window: View {
                    let edge: VerticalEdge, isBar: Bool, index: Int
                    var body: some View {
                        let mine = Color.blue.frame(height: 50)
                        if index == 0 { Tabs().safeAreaBar(edge: edge) { mine } } else { Tabs().safeAreaInset(edge: edge, spacing: 0) { mine } }
                    }
                }
                let size = CGSize(width: width, height: 800), screen = Screen(size, safeArea: EdgeInsets(top: 24, leading: 0, bottom: CGFloat(safe), trailing: 0)) { Window(edge: edge, isBar: isBar, index: index) }
                let bar = try #require(screen.panes.first), mine = try #require(screen.boxes(.blue).first), page = try #require(screen.boxes(.red).first)
                // They may touch.
                func meet(_ one: CGRect, _ other: CGRect) -> Bool { one.insetBy(dx: 0.1, dy: 0.1).intersects(other) }
                #expect(!meet(bar, mine) && !meet(page, mine) && !meet(page, bar) && CGRect(origin: .zero, size: size).contains(bar), "\(edge) \(isBar): \(bar) \(mine) \(page)")
            }
        }
    }
    @Test func aTabThatSearchesStandsApart() {
        struct Tabs: View {
            @State var chosen = 1; @State var text = ""
            var body: some View {
                TabView(selection: $chosen) {
                    Tab("one", systemImage: "house", value: 1) { Text(verbatim: "page 1") }
                    Tab(value: 2, role: .search) { NavigationStack { Text(verbatim: "page 2") }.searchable(text: $text) }
                }
            }
        }
        let screen = Screen(Self.phone) { Tabs() }
        #expect(screen.panes == [CGRect(x: 21, y: 717, width: 92, height: 62), CGRect(x: 317, y: 717, width: 62, height: 62)] || screen.panes.count == 2)
        screen.send("onTap", toNamed: "搜索")
        // Its field is where the bar was, and beside it the way back.
        #expect(shown(screen) == ["page 2"] && !screen.texts.contains("one"))
        let field = screen.all.first { $0.name == "textfield" }!.place
        #expect(field.minY > 700 && field.minX > 68)
        screen.send("onTap", toNamed: "one")
        #expect(shown(screen) == ["page 1"])
    }
    @Test func aBarBecomesSmallWhileItsPageScrolls() {
        struct Tabs: View {
            var body: some View {
                TabView { Tab("one", systemImage: "house") { ScrollView { Color.red.frame(height: 3000) } }; Tab("two", systemImage: "gear") {} }.tabBarMinimizeBehavior(.onScrollDown)
                    .tabViewBottomAccessory { Accessory() }
            }
        }
        struct Accessory: View { @Environment(\.tabViewBottomAccessoryPlacement) var placement; var body: some View { Text(verbatim: "\(placement!)") } }
        let screen = Screen(Self.phone) { Tabs() }
        #expect(screen.texts.contains("two") && screen.texts.contains("expanded"))
        let expanded = screen.text("expanded").midY, bar = screen.text("two").midY
        #expect(expanded < bar - 40)
        func scroll(_ y: Double) { screen.session.event(element: screen.all.first { $0.name == "scroll" }!.id, name: "onScroll", arguments: #"[{"x":0,"y":\#(y)}]"#); screen.session.update() }
        scroll(20)
        #expect(screen.texts.contains("two"))
        scroll(60)
        #expect(!screen.texts.contains("two") && screen.texts.contains("inline") && screen.panes.count == 2)
        scroll(20)
        #expect(screen.texts.contains("two"))
        scroll(80)
        screen.send("onTap", toNamed: "one")
        #expect(screen.texts.contains("two"))
    }
    @Test func pagesAreTurned() {
        struct Pages: View {
            @State var chosen = "b"
            var body: some View { TabView(selection: $chosen) { ForEach(["a", "b", "c"], id: \.self) { Text(verbatim: "page \($0)") } }.tabViewStyle(.page) }
        }
        let screen = Screen { Pages() }
        func scroll() -> RecordingBackend.Node { screen.all.first { $0.name == "scroll" }! }
        func dots() -> String? { screen.all.first { $0.attributes["accessibilityLabel"] as? String == "页面" }?.attributes["accessibilityValue"] as? String }
        #expect(shown(screen) == ["page a", "page b", "page c"] && scroll().attributes["contentOffsetX"] as? Double == 200 && dots() == "第 2 页，共 3 页")
        screen.session.event(element: scroll().id, name: "onScrollEnd", arguments: #"[{"x":400,"y":0}]"#)
        screen.session.update()
        #expect(dots() == "第 3 页，共 3 页" && scroll().attributes["contentOffsetX"] as? Double == 400)
        screen.send("onTap", toNamed: "页面", #"{"x":3,"y":10}"#)
        #expect(dots() == "第 2 页，共 3 页" && scroll().attributes["contentOffsetX"] as? Double == 200)
        #expect(Screen { TabView { Text(verbatim: "page") }.tabViewStyle(.page) }.all.allSatisfy { $0.attributes["accessibilityLabel"] as? String != "页面" })
    }
    @Test func choosingATabThatSearchesSearches() {
        struct Tabs: View { @State var tab = 0; @State var text = ""
            var body: some View {
                TabView(selection: $tab) {
                    Tab("One", systemImage: "star", value: 0) { Text(verbatim: "one") }
                    Tab(value: 1, role: .search) { NavigationStack { Text(verbatim: "find") }.searchable(text: $text) }
                }.tabViewSearchActivation(.searchTabSelection)
            }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Tabs() }
        screen.send("onTap", toNamed: "搜索")
        #expect(screen.texts.contains("find") && screen.all.contains { $0.name == "textfield" && $0.attributes["focused"] as? Bool == true })
        // The end of the search is the way back.
        screen.send("onTap", toNamed: "取消")
        #expect(screen.texts.contains("one"))
    }
    /// Only a text may be none, so that `nil` can mean nothing else.
    @Test func aBadgeIsWhatItIsGivenAs() {
        let key: LocalizedStringKey = "key", resource: LocalizedStringResource = "resource", words = "words".prefix(3)
        let screen = Screen(CGSize(width: 390, height: 844)) {
            TabView {
                Tab("a", systemImage: "star") { Text("1") }.badge(nil)
                Tab("b", systemImage: "star") { Text("2") }.badge(key)
                Tab("c", systemImage: "star") { Text("3") }.badge(resource)
                Tab("d", systemImage: "star") { Text("4") }.badge(words)
                Tab("e", systemImage: "star") { Text("5") }.badge(Text(verbatim: "text"))
            }
        }
        #expect(["key", "resource", "wor", "text"].allSatisfy(screen.texts.contains))
    }
}
