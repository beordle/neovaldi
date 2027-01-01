import Foundation
import Testing
@testable import SwiftUI

/// Tabs that stand in a bar or in a sidebar, as the user likes.
@MainActor struct TabSidebarTests {
    static let wide = CGSize(width: 1180, height: 820), tall = CGSize(width: 820, height: 1180), phone = CGSize(width: 390, height: 844)
    final class Kept { var customization = TabViewCustomization() }
    struct Tabs: View {
        var kept: Kept?
        var placement = AdaptableTabBarPlacement.automatic
        var isEmpty = false
        @State private var chosen: String? = "home"
        @State private var customization = TabViewCustomization()
        @State private var opened = 0
        private struct Page: View {
            let name: String
            @State private var count = 0
            @Environment(\.tabBarPlacement) private var placement
            @Environment(\.isTabBarShowingSections) private var showsSections
            @Environment(\.isTabViewSidebarAvailable) private var hasSidebar
            var body: some View { Button("page \(name) \(count) \(placement == .sidebar) \(placement == .topBar) \(showsSections) \(hasSidebar)") { count += 1 } }
        }
        var body: some View {
            TabView(selection: $chosen) {
                Tab("home", systemImage: "house", value: "home") { Page(name: "home") }.customizationBehavior(.disabled, for: .sidebar, .tabBar)
                Tab("news", systemImage: "bell", value: "news") { Page(name: "news") }.customizationID("news").badge(3).accessibilityHint("tells")
                Tab("search", systemImage: "magnifyingglass", value: "search", role: .search) { Page(name: "search") }.customizationID("search")
                TabSection("places") {
                    if !isEmpty {
                        Tab("north", systemImage: "star", value: "north") { Page(name: "north") }.customizationID("north")
                        Tab("south", systemImage: "star", value: "south") { Page(name: "south") }.customizationID("south").contextMenu { Button("turn") {} }
                    }
                }.customizationID("places").defaultVisibility(.hidden, for: .tabBar).sectionActions { Button("add \(opened)") { opened += 1 } }
                TabSection("things") { Tab("tool", systemImage: "gear", value: "tool") { Page(name: "tool") }.customizationID("tool").tabPlacement(.sidebarOnly) }.customizationID("things").defaultSectionExpansion(.collapsed)
            }
            .tabViewStyle(.sidebarAdaptable).tabViewCustomization(kept.map { kept in Binding(get: { customization }, set: { customization = $0; kept.customization = $0 }) })
            .tabViewSidebarHeader { Text(verbatim: "header") }.tabViewSidebarFooter { Text(verbatim: "footer") }.tabViewSidebarBottomBar { Text(verbatim: "bottom") }
            .contentToolbar(for: .tabViewSidebar) { Button("tool of it") {} }
            .defaultAdaptableTabBarPlacement(placement)
        }
    }
    private func page(_ screen: Screen) -> String { screen.texts.first { $0.hasPrefix("page") } ?? "" }

    @Test func theUserChangesBetweenBarAndSidebar() {
        let screen = Screen(Self.wide) { Tabs() }
        #expect(page(screen) == "page home 0 false true false true" && !screen.texts.contains("places") && !screen.texts.contains("north") && !screen.texts.contains("tool") && !screen.texts.contains("header"))
        // What is pinned is last, whatever comes after it.
        #expect(screen.text("home").minX < screen.text("news").minX && screen.text("news").minX < screen.text("search").minX)
        let middle = screen.text(page(screen)).midX
        screen.send("onTap", toNamed: "边栏")
        screen.settle()
        #expect(page(screen) == "page home 0 true false true true")
        #expect(["places", "north", "south", "things", "header", "footer", "bottom", "add 0", "3"].allSatisfy(screen.texts.contains) && !screen.texts.contains("tool"))
        #expect(screen.text(page(screen)).midX == middle + 165 && screen.text("bottom").minY > screen.text("footer").maxY)
        screen.send("onTap", to: "north")
        screen.send("onTap", to: "add 0")
        #expect(page(screen).hasPrefix("page north") && screen.texts.contains("add 1"))
        screen.send("onTap", toNamed: "边栏")
        screen.settle()
        #expect(page(screen) == "page north 0 false true false true" && !screen.texts.contains("places"))
    }
    @Test func theSidebarLiesOverAPageInAHighWindow() {
        let screen = Screen(Self.tall) { Tabs(placement: .sidebar) }
        #expect(screen.texts.contains("places") && screen.text(page(screen)).midX == 410)
    }
    @Test func aPhoneHasOneBarWithAllOfThem() {
        let screen = Screen(Self.phone) { Tabs(placement: .sidebar) }
        #expect(screen.texts.contains("north") && !screen.texts.contains("places") && page(screen) == "page home 0 false false false false")
    }
    /// The button that brings the sidebar stands beside the tabs, however narrow a window is that can have a sidebar; one that cannot has no such button.
    @Test(arguments: [320, 390, 500, 599, 600, 640, 700, 744, 820, 1024, 1180, 1400], [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility5]) func theButtonForTheSidebarLiesOverNoTab(_ width: Int, _ textSize: DynamicTypeSize) throws {
        struct Tabs: View {
            let count: Int
            @State private var chosen = -1
            var body: some View {
                TabView(selection: $chosen) {
                    TabSection("first") { ForEach(0..<count / 2) { index in Tab("tab \(index)", systemImage: "star", value: index) { Text(verbatim: "page \(index)") } } }
                    TabSection("second") { ForEach(count / 2..<count) { index in Tab("tab \(index)", systemImage: "star", value: index) { Text(verbatim: "page \(index)") } } }
                }.tabViewStyle(.sidebarAdaptable)
            }
        }
        for (count, height) in [(2, 700), (4, 700), (7, 700), (4, 1500)] {
            let screen = Screen(CGSize(width: width, height: height)) { Tabs(count: count).dynamicTypeSize(textSize) }, about = Comment(rawValue: "\(count) tabs in \(width) x \(height)")
            let bar = try #require(screen.all.first { $0.attributes["accessibilityCategory"] as? String == "tab-list" }), tabs = bar.all.filter { $0.attributes["accessibilityCategory"] as? String == "button" }.map(\.place)
            #expect(tabs.count == (width < 600 ? min(count, 5) : count) && zip(tabs, tabs.dropFirst()).allSatisfy { $0.maxX <= $1.minX + 0.01 }, about)
            #expect(bar.place.minX >= 0 && bar.place.maxX <= CGFloat(width), about)
            let buttons = screen.panes.filter { $0 != bar.place }
            #expect(screen.names.contains("边栏") == (width >= 600) && buttons.count == (width < 600 ? 0 : 1), about)
            for button in buttons {
                #expect(button.minX >= 0 && button.maxX < bar.place.minX && button.midY == bar.place.midY, about)
                // As in the middle as it can be.
                #expect(bar.place.midX == CGFloat(width) / 2 || bar.place.minX - button.maxX == 8, about)
            }
            for index in 0..<count {
                if !screen.names.contains("tab \(index)") { screen.send("onTap", toNamed: "更多") }
                screen.send("onTap", toNamed: "tab \(index)")
                #expect(screen.texts.contains("page \(index)"), about)
            }
            guard width >= 600 else { continue }
            screen.send("onTap", toNamed: "边栏")
            screen.settle()
            #expect(screen.texts.contains("second"), about)
        }
    }
    /// It is the room of the tabs that counts, not that of the window around them.
    @Test func theButtonHasItsPlaceInAPartOfAWideWindow() throws {
        let screen = Screen(Self.wide) { HStack(spacing: 0) { Color.red; Tabs().frame(width: 330) } }
        let bar = try #require(screen.all.first { $0.attributes["accessibilityCategory"] as? String == "tab-list" }).place, button = try #require(screen.panes.first { $0 != bar })
        #expect(button.minX >= 850 && button.maxX + 8 == bar.minX && bar.maxX <= 1180, "\(button) \(bar)")
        screen.send("onTap", to: "news")
        #expect(page(screen).hasPrefix("page news"))
    }
    /// While the tabs are edited, both are there, and tabs are carried from one into the other.
    @Test(arguments: [600, 744, 820, 1024, 1400]) func theSidebarLiesOverNoTabOfTheBar(_ width: Int) throws {
        let screen = Screen(CGSize(width: width, height: 1100)) { Tabs(kept: Kept(), placement: .sidebar) }
        screen.send("onTap", to: "编辑")
        screen.settle()
        let bar = try #require(screen.all.first { $0.attributes["accessibilityCategory"] as? String == "tab-list" }).place, sidebar = try #require(screen.panes.first { $0.height > 900 })
        #expect(bar.minX >= sidebar.maxX && bar.maxX <= CGFloat(width), "\(bar) \(sidebar)")
    }
    @Test func aSectionWithoutTabsHasItsActions() {
        let screen = Screen(Self.wide) { Tabs(placement: .sidebar, isEmpty: true) }
        #expect(screen.texts.contains("places") && screen.texts.contains("add 0") && !screen.texts.contains("north"))
    }
    @Test func theUserHidesAndMovesTabs() {
        let kept = Kept(), screen = Screen(Self.wide) { Tabs(kept: kept, placement: .sidebar) }
        #expect(!screen.names.contains("在边栏中显示“north”"))
        screen.send("onTap", to: "编辑")
        screen.settle()
        // Those that are folded show too, and what has no name for it cannot be changed.
        #expect(screen.texts.contains("tool") && screen.names.contains("在边栏中显示“north”"))
        screen.send("onTap", toNamed: "在边栏中显示“north”")
        #expect(kept.customization[tab: "north"].sidebarVisibility == .hidden && kept.customization[tab: "south"].sidebarVisibility == .automatic)
        screen.send("onTap", toNamed: "在标签栏中显示“south”")
        #expect(kept.customization[tab: "south"].tabBarVisibility == .visible && kept.customization.barOrder == ["news", "search", "south"])
        screen.send("onTap", toNamed: "下移“places”")
        #expect(kept.customization.sectionOrder == ["things", "places"])
        screen.send("onTap", to: "完成")
        screen.settle()
        #expect(!screen.texts.contains("north") && screen.text("things").minY < screen.text("places").minY)
        screen.send("onTap", toNamed: "边栏")
        screen.settle()
        #expect(screen.texts.contains("south") && screen.text("south").minX < screen.text("search").minX)
    }
    @Test func aCustomizationIsKeptAndReset() throws {
        var customization = TabViewCustomization()
        #expect(customization[tab: "a"].sidebarVisibility == .automatic && customization[section: "s"].tabOrder == nil)
        customization[tab: "a"].sidebarVisibility = .hidden
        customization.tabOrders["s"] = ["b", "a"]
        customization.sectionOrder = ["t", "s"]
        let again = try JSONDecoder().decode(TabViewCustomization.self, from: JSONEncoder().encode(customization))
        #expect(again == customization && again[section: "s"].tabOrder == ["b", "a"])
        customization[section: "s"].resetTabOrder()
        customization.resetSectionOrder()
        #expect(customization[tab: "a"].sidebarVisibility == .hidden && customization != again)
        customization.resetVisibility()
        #expect(customization == TabViewCustomization())
    }
    @Test func aCustomizationIsStored() {
        let store = UserDefaults(suiteName: "tabs \(UUID())")!
        struct Page: View {
            @AppStorage("tabs") var tabs: TabViewCustomization
            var body: some View { Button("\(tabs[tab: "a"].sidebarVisibility == .hidden)") { tabs[tab: "a"].sidebarVisibility = .hidden } }
        }
        let screen = Screen(Self.phone) { Page().defaultAppStorage(store) }
        screen.send("onTap", to: "false")
        #expect(Screen(Self.phone) { Page().defaultAppStorage(store) }.texts.contains("true"))
    }
    @Test func anOrderPutsTheKnownOnesIntoTheirPlaces() {
        #expect(arranged(["a", "b", "c", "d"], by: ["d", "x", "b"]) { $0 } == ["a", "d", "c", "b"])
        #expect(arranged([1, 2], by: []) { "\($0)" } == [1, 2])
    }
    /// A tab that is hidden keeps what its page was at.
    @Test func aHiddenTabKeepsItsPage() {
        struct Tabs: View {
            @State var hides = false; @State var chosen = 1
            struct Page: View { @State var count = 0; var body: some View { Button("count \(count)") { count += 1 } } }
            var body: some View { TabView(selection: $chosen) { Tab("one", systemImage: "house", value: 1) { Button("hide") { hides.toggle() } }; Tab("two", systemImage: "gear", value: 2) { Page() }.hidden(hides) } }
        }
        let screen = Screen(Self.phone) { Tabs() }
        screen.send("onTap", to: "two"); screen.send("onTap", to: "count 0"); screen.send("onTap", to: "one")
        screen.send("onTap", to: "hide")
        #expect(!screen.texts.contains("two"))
        screen.send("onTap", to: "hide"); screen.send("onTap", to: "two")
        #expect(screen.texts.contains("count 1"))
    }
    /// A section is told by any of its tabs whether it is open at first, unless it says so itself.
    @Test func aTabSaysHowItsSectionIsAtFirst() {
        struct Page: View {
            let inside: TabSectionExpansion, outside: TabSectionExpansion?
            var section: some TabContent<Never> { TabSection("section") { Tab("first", systemImage: "star") { Text("1") }; Tab("inside", systemImage: "star") { Text("2") }.defaultSectionExpansion(inside) } }
            var body: some View {
                TabView {
                    Tab("alone", systemImage: "star") { Text("0") }.defaultSectionExpansion(.collapsed)
                    if let outside { section.defaultSectionExpansion(outside) } else { section }
                }.tabViewStyle(.sidebarAdaptable).defaultAdaptableTabBarPlacement(.sidebar)
            }
        }
        for (inside, outside, isOpen) in [(TabSectionExpansion.collapsed, nil, false), (.expanded, nil, true), (.collapsed, .expanded, true), (.expanded, .collapsed, false)] as [(TabSectionExpansion, TabSectionExpansion?, Bool)] {
            let screen = Screen(Self.wide) { Page(inside: inside, outside: outside) }
            #expect(screen.texts.contains("section") && screen.texts.contains("alone") && screen.texts.contains("inside") == isOpen && screen.texts.contains("first") == isOpen)
        }
    }
    @Observable final class Folders { var ids = [1, 2, 3]; var hasFirst = false }
    /// A section is known by the identity of what it is made for, whatever comes and goes before it.
    @Test func whatIsFoldedStaysSo() {
        struct Page: View {
            let folders: Folders
            var body: some View {
                TabView {
                    if folders.hasFirst { Tab("very first", systemImage: "star") { Text("0") } }
                    ForEach(folders.ids, id: \.self) { id in TabSection("section \(id)") { Tab("in \(id)", systemImage: "star") { Text("page \(id)") } } }
                }.tabViewStyle(.sidebarAdaptable).defaultAdaptableTabBarPlacement(.sidebar)
            }
        }
        let folders = Folders(), screen = Screen(Self.wide) { Page(folders: folders) }
        func open() -> Set<String> { Set(screen.texts.filter { $0.hasPrefix("in ") }) }
        screen.send("onTap", to: "section 2"); screen.settle()
        #expect(open() == ["in 1", "in 3"])
        for (ids, hasFirst) in [([9, 1, 2, 3], false), ([9, 1, 2, 3], true), ([3, 2, 1], true), ([2, 3], false), ([4, 2], false)] {
            (folders.ids, folders.hasFirst) = (ids, hasFirst)
            screen.session.update(); screen.settle()
            #expect(open() == Set(ids.filter { $0 != 2 }.map { "in \($0)" }), "\(ids)")
        }
    }
    /// Who hears the buttons of the sidebar one after another hears which section or tab each is for.
    @Test func noTwoControlsOfTheSidebarAreCalledTheSame() {
        struct Page: View {
            @State private var customization = TabViewCustomization()
            var body: some View {
                TabView {
                    ForEach(["films", "music"], id: \.self) { name in
                        TabSection("section \(name)") { ForEach(0..<2, id: \.self) { Tab("\(name) \($0)", systemImage: "star") { Text("x") }.customizationID("\(name) \($0)") } }.customizationID(name)
                    }
                    Tab("off", systemImage: "star") { Text("x") }.disabled(true)
                }.tabViewStyle(.sidebarAdaptable).tabViewCustomization($customization).defaultAdaptableTabBarPlacement(.sidebar)
            }
        }
        for language in ["zh", "en"] {
            let screen = Screen(Self.wide) { Page().environment(\.locale, Locale(identifier: language)) }
            func controls() -> [RecordingBackend.Node] { screen.all.filter { ($0.attributes["accessibilityCategory"] as? String) == "button" && $0.place.maxX < 340 } }
            // One that is off is a button that is off, as it is in the bar.
            let off = controls().first { $0.attributes["accessibilityLabel"] as? String == "off" }
            #expect(off?.attributes["accessibilityStateDisabled"] as? Bool == true)
            screen.send("onTap", to: language == "zh" ? "编辑" : "Edit"); screen.settle()
            let names = controls().map { $0.attributes["accessibilityLabel"] as? String ?? "" }
            #expect(names.count > 12 && Set(names).count == names.count && !names.contains(""), "\(names)")
            #expect(names.contains(language == "zh" ? "下移“section films”" : "Move section films Down") && names.contains(language == "zh" ? "重新排序“music 1”" : "Reorder music 1"), "\(names)")
        }
    }
}
