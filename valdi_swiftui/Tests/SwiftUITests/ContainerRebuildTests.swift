import Foundation
import Testing
@testable import SwiftUI

/// The same as `RebuildTests`, for lists that are edited, paths, columns, and all that is presented.
@MainActor struct ContainerRebuildTests {
    struct Row: Identifiable, Hashable { let id: Int; var name: String; var children: [Row]? = nil }
    @Observable final class Model {
        var rows = [Row(id: 1, name: "one"), Row(id: 2, name: "two", children: [Row(id: 10, name: "ten")]), Row(id: 3, name: "three")]
        var last = 20; var chosen: Set<Int> = [2]; var mode = EditMode.inactive; var look = 0; var path: [Int] = []; var shown: Shown?
        var detent = PresentationDetent.medium; var search = ""; var scope = 0; var isSearching = false
        var page = 0; var isFolded = false; var badge = 0; var order = [KeyPathComparator(\Row.name)]; var tab = 0; var isBare = false; var coming = 0
    }
    enum Shown: CaseIterable { case sheet, popover, pane, dialog, alert, cover, inspector }
    /// Keeps the name that it came with: a view that took the place of another shows two.
    struct Named: View {
        let name: String
        @State private var first: String
        init(_ name: String) { (self.name, _first) = (name, State(initialValue: name)) }
        var body: some View { Text(verbatim: "\(name) \(first)") }
    }
    struct Count: ToolbarContent {
        let model: Model
        @Environment(\.horizontalSizeClass) private var width
        var body: some ToolbarContent { if model.badge > 0 { ToolbarItem(placement: .topBarLeading) { Named("a") }; ToolbarItem(placement: .topBarLeading) { Text(verbatim: "\(model.badge) \(width == .compact)") } } }
    }
    /// How often each row was told that it appeared, less how often that it is gone.
    @MainActor final class Rows {
        private var counts: [Int: Int] = [:]
        func count(_ row: Int, _ by: Int) { counts[row, default: 0] += by }
        var there: [Int: Int] { counts.filter { $0.value != 0 } }
    }
    struct Window: View {
        @Bindable var model: Model
        let rows: Rows
        @Namespace private var space
        /// As the user sees one page or sheet come out of what: the first row, or none where that is not there.
        private var coming: AnyNavigationTransition { model.coming == 0 ? AnyNavigationTransition(.automatic) : model.coming == 1 ? AnyNavigationTransition(.zoom(sourceID: 1, in: space)) : AnyNavigationTransition(.crossFade) }
        private func shows(_ shown: Shown) -> Binding<Bool> { Binding(get: { model.shown == shown }, set: { if !$0 { model.shown = nil } }) }
        var body: some View {
            TabView(selection: $model.tab) {
                stack.tabItem { Label("rows", systemImage: "star") }.tag(0)
                Text(verbatim: "other").overlay { ContentUnavailableView.search }.tabItem { Label("other", systemImage: "house") }.tag(1)
            }
        }
        @ViewBuilder private var stack: some View {
            NavigationStack(path: $model.path) {
                list
                    .environment(\.editMode, $model.mode)
                    .navigationTitle(model.isBare ? "" : "rows \(model.rows.count)").navigationSubtitle(model.look == 1 && !model.isBare ? "below" : "")
                    .toolbarTitleDisplayMode(model.look == 2 ? .inline : .automatic)
                    .toolbarBackground(model.look == 1 ? .visible : .automatic, for: .navigationBar, .bottomBar).toolbarBackground(model.look == 1 ? AnyShapeStyle(Color.red) : AnyShapeStyle(.bar), for: .tabBar)
                    .containerBackground(model.look == 2 ? .red : .blue, for: .navigation)
                    .toolbarColorScheme(model.badge == 1 ? .dark : nil, for: .navigationBar, .tabBar)
                    .overlay(alignment: .bottom) { if !model.search.isEmpty { ContentUnavailableView.search.fixedSize() } }
                    .toolbar {
                        if !model.isBare {
                            Count(model: model)
                            ToolbarItem(placement: .topBarLeading) { Named("b") }
                        }
                        if !model.isBare { ToolbarItem(placement: .primaryAction) { Button("dialog") {}.confirmationDialog("sure?", isPresented: shows(.dialog), titleVisibility: .visible) { Button("yes") {} } } }
                        if model.look > 0 { ToolbarItem(placement: .bottomBar) { Button("pane") {}.popover(isPresented: shows(.pane)) { Text(verbatim: "pane").padding().presentationCompactAdaptation(.popover) } } }
                    }
                    .navigationDestination(for: Int.self) { page in
                        TabView(selection: $model.page) { ForEach(0..<3) { Text(verbatim: "page \(page) \($0)").tag($0) } }.tabViewStyle(.page(indexDisplayMode: model.look == 0 ? .always : .automatic)).navigationTitle("\(page)").navigationTransition(coming)
                    }
                    .searchable(text: $model.search, isPresented: $model.isSearching, prompt: "find").searchScopes($model.scope) { Text(verbatim: "all").tag(0); Text(verbatim: "some").tag(1) }
                    .searchSuggestions { if model.scope == 1 { Text(verbatim: "suggested").searchCompletion("s") } }
            }
            .sheet(isPresented: shows(.sheet)) {
                List { Text(verbatim: "sheet") }.navigationTransition(coming).presentationDetents(model.badge == 2 ? [] : [.height(120), .medium, .large], selection: $model.detent).presentationBackgroundInteraction(model.look == 0 ? .automatic : .enabled(upThrough: .medium))
                    .presentationCornerRadius(model.look == 1 ? 10 : nil).presentationBackground(model.look == 2 ? AnyShapeStyle(Color.red) : AnyShapeStyle(.regularMaterial))
            }
            .alert("alert", isPresented: shows(.alert)) { TextField("name", text: $model.search); Button("ok") {} } message: { Text(verbatim: "message") }
            .fullScreenCover(isPresented: shows(.cover)) { Table(model.rows, sortOrder: $model.order) { TableColumn("name", value: \.name); TableColumn("id", value: \.id) { Text(verbatim: "\($0.id)") } }.navigationTransition(coming) }
            .inspector(isPresented: shows(.inspector)) { Form { Text(verbatim: "inspector") } }
        }
        @ViewBuilder private var list: some View {
            let list = List(selection: $model.chosen) {
                Section(isExpanded: $model.isFolded) {
                    ForEach($model.rows, editActions: .all) { row in NavigationLink(value: row.wrappedValue.id) { Label(row.wrappedValue.name, systemImage: "star").matchedTransitionSource(id: row.wrappedValue.id, in: space).onAppear { [id = row.wrappedValue.id] in rows.count(id, 1) }.onDisappear { [id = row.wrappedValue.id] in rows.count(id, -1) } }.badge(model.badge).deleteDisabled(row.wrappedValue.id == 1).alignmentGuide(.listRowSeparatorLeading) { model.badge == 1 ? $0.width / 2 : 0 } }.deleteDisabled(model.badge == 2)
                } header: { Text(verbatim: "first") }
                Section("second") {
                    OutlineGroup(model.rows, children: \.children) { Text(verbatim: "leaf \($0.name)").listRowSeparator(model.look == 1 ? .hidden : .automatic).selectionDisabled(model.badge > 1) }
                    Text(verbatim: "swipe").swipeActions(edge: .leading) { Button("lead") {} }.swipeActions { if model.badge == 0 { Button("trail") {} } }
                        .popover(isPresented: shows(.popover)) { Text(verbatim: "popover") }
                }.headerProminence(model.badge == 1 ? .increased : .standard).listRowBackground(model.badge == 2 ? Color.red : nil).listRowInsets(model.look == 1 ? EdgeInsets() : nil)
            }.listRowSpacing(model.badge == 2 ? 6 : nil).scrollIndicatorsFlash(trigger: model.badge)
            switch model.look { case 0: list; case 1: list.listStyle(.plain); default: list.listStyle(.sidebar) }
        }
    }
    static func change(_ model: Model, _ random: inout some RandomNumberGenerator) {
        let index = model.rows.indices.randomElement(using: &random)
        switch Int.random(in: 0..<21, using: &random) {
        case 0: model.last += 1; model.rows.insert(Row(id: model.last, name: "new \(model.last)"), at: Int.random(in: 0...model.rows.count, using: &random))
        case 1: if let index { model.rows.remove(at: index) }
        case 2: model.rows.shuffle(using: &random)
        case 3: if let index { if model.chosen.remove(model.rows[index].id) == nil { model.chosen.insert(model.rows[index].id) } }
        case 4: model.mode = model.mode == .active ? .inactive : .active
        case 5: model.look = Int.random(in: 0..<3, using: &random)
        case 6: if model.path.isEmpty { model.path = [1] } else { model.path.removeLast() }
        case 7: model.path.append(Int.random(in: 0..<5, using: &random))
        case 8, 9: model.shown = Shown.allCases.randomElement(using: &random)
        case 10, 11: model.shown = nil
        case 12: model.detent = [.height(120), .medium, .large].randomElement(using: &random)!
        case 13: model.search = ["", "o", "two"].randomElement(using: &random)!
        case 14: model.isSearching.toggle()
        case 15: model.scope = 1 - model.scope
        case 16: model.page = Int.random(in: 0..<3, using: &random)
        case 17: model.tab = 1 - model.tab
        case 18: model.isBare.toggle()
        case 19: model.coming = Int.random(in: 0..<3, using: &random)
        default: model.badge = Int.random(in: 0..<3, using: &random); model.isFolded.toggle()
        }
        // What a view presents comes when that is first seen: over another tab, it depends on whether it was.
        if model.tab == 1 { model.shown = nil }
    }
    @Test(arguments: RebuildTests.seeds) func anyChangesGiveWhatANewSessionGives(_ seed: UInt64) {
        for size in [CGSize(width: 390, height: 844), CGSize(width: 1000, height: 700)] {
            var random = SplitMix(state: seed)
            let model = Model()
            func open(_ rows: Rows) -> Screen {
                let screen = Screen(size) { Window(model: model, rows: rows) }
                screen.session.resize(size, safeArea: EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0))
                screen.session.update()
                return screen
            }
            let rows = Rows(), screen = open(rows)
            var held = HeldViews()
            for step in 1...25 {
                var log = ""
                for _ in 0..<Int.random(in: 1...3, using: &random) {
                    if Bool.random(using: &random) { withAnimation { Self.change(model, &random) } } else { Self.change(model, &random) }
                }
                log = "coming \(model.coming) \(model.shown.map { "\($0)" } ?? "-") path \(model.path) look \(model.look) \(model.mode) search \(model.isSearching)"
                screen.session.update()
                // Often the next change comes while things are still on their way.
                screen.clock.isWatched = true
                if step < 25, Bool.random(using: &random) {
                    screen.pass(Double.random(in: 0...0.4, using: &random))
                    continue
                }
                screen.clock.isWatched = false
                screen.settle()
                // How a page came there is not a part of what is there.
                func describe(_ screen: Screen) -> [String] { RebuildTests.describe(screen.backend.root!).map { $0.replacingOccurrences(of: " contentOffsetAnimated=true", with: "") } }
                let newRows = Rows()
                var window: Screen? = open(newRows)
                let there = describe(screen), new = describe(window!)
                if let problem = held.problem(screen) ?? HeldViews.problem(closing: &window) { Issue.record("seed \(seed), \(size.width) wide, step \(step), \(log): \(problem)"); return }
                if there != new {
                    let at = zip(there, new).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(there.count, new.count)
                    Issue.record("seed \(seed), \(size.width) wide, step \(step), \(log): line \(at)\n  has \(at < there.count ? there[at] : "nothing")\n  not \(at < new.count ? new[at] : "nothing")")
                    return
                }
                if rows.there != newRows.there { Issue.record("seed \(seed), \(size.width) wide, step \(step), \(log): the rows \(rows.there) are there, not \(newRows.there)"); return }
                if !model.path.isEmpty, !rows.there.isEmpty { Issue.record("seed \(seed), \(size.width) wide, step \(step), \(log): the rows \(rows.there) are there under a page"); return }
                // Nothing lies over what it has nothing to say about. A table of no rows is empty by right.
                if !(model.shown == .cover && model.rows.isEmpty), screen.all.contains(where: { $0.attributes["accessibilityCategory"] as? String == "list" && !$0.all.contains { $0.attributes["value"] is String } }) {
                    Issue.record("seed \(seed), \(size.width) wide, step \(step), \(log): a list without anything in it")
                    return
                }
            }
        }
    }

    // MARK: Columns

    @Observable final class Columns {
        var visibility = NavigationSplitViewVisibility.automatic; var compact = NavigationSplitViewColumn.sidebar; var hasInspector = false; var hasToggle = true
        var chosen: Int? = 1; var width: CGFloat = 260; var isLarge = false; var tools = 1; var isTinted = false; var size = CGSize(width: 1376, height: 1032)
    }
    struct Split: View {
        @Bindable var model: Columns
        var body: some View {
            NavigationSplitView(columnVisibility: $model.visibility, preferredCompactColumn: $model.compact) {
                List { Section("side") { ForEach(0..<3) { Label("\($0)", systemImage: "star") } } }.navigationTitle("side")
                    .navigationSplitViewColumnWidth(model.width).toolbar(removing: model.hasToggle ? nil : .sidebarToggle)
            } content: {
                List(selection: $model.chosen) { Section("rows") { ForEach(0..<4) { Text(verbatim: "row \($0)").tag($0) } } }.navigationTitle("rows")
                    .toolbar { ToolbarItem(placement: .primaryAction) { Button("new", systemImage: "plus") {} } }
            } detail: {
                ScrollView { Text(verbatim: "page \(model.chosen ?? -1)") }.navigationTitle("page").toolbarTitleDisplayMode(model.isLarge ? .large : .inline)
                    .toolbar { ForEach(0..<model.tools, id: \.self) { index in ToolbarItem(placement: .primaryAction) { Button("tool \(index)", systemImage: "star") {} } } }
                    .inspector(isPresented: $model.hasInspector) { Form { Text(verbatim: "about") }.navigationTitle("about").inspectorColumnWidth(300).toolbar { Button("close", systemImage: "xmark") {} } }
                    .tint(model.isTinted ? .red : nil)
            }
        }
    }
    /// The window of a tablet, turned, halved and made large again, is what it would be had it been opened so.
    @Test(arguments: RebuildTests.seeds) func columnsAreWhatANewWindowHas(_ seed: UInt64) {
        var random = SplitMix(state: seed)
        let model = Columns(), edges = EdgeInsets(top: 32, leading: 0, bottom: 20, trailing: 0)
        func change() {
            switch Int.random(in: 0..<11, using: &random) {
            case 0, 1: model.visibility = [.automatic, .all, .doubleColumn, .detailOnly].randomElement(using: &random)!
            case 2: model.compact = [.sidebar, .content, .detail].randomElement(using: &random)!
            case 3: model.hasInspector.toggle()
            case 4: model.hasToggle.toggle()
            case 5: model.chosen = [nil, 0, 1, 2].randomElement(using: &random)!
            case 6: model.width = [220, 260, 320].randomElement(using: &random)!
            case 7: model.isLarge.toggle()
            case 8: model.tools = Int.random(in: 0..<4, using: &random)
            case 9: model.isTinted.toggle()
            default: model.size = [CGSize(width: 1376, height: 1032), CGSize(width: 1032, height: 1376), CGSize(width: 688, height: 1032), CGSize(width: 440, height: 1032)].randomElement(using: &random)!
            }
        }
        let screen = Screen(model.size, safeArea: edges) { Split(model: model) }
        var held = HeldViews()
        for step in 1...25 {
            for _ in 0..<Int.random(in: 1...3, using: &random) { if Bool.random(using: &random) { withAnimation { change() } } else { change() } }
            screen.session.resize(model.size, safeArea: edges)
            screen.session.update()
            screen.clock.isWatched = true
            if step < 25, Bool.random(using: &random) { screen.pass(Double.random(in: 0...0.4, using: &random)); continue }
            screen.clock.isWatched = false
            screen.settle()
            let there = RebuildTests.describe(screen.backend.root!), window = Screen(model.size, safeArea: edges) { Split(model: model) }
            let new = RebuildTests.describe(window.backend.root!)
            if let problem = held.problem(screen) { Issue.record("seed \(seed), \(model.size), step \(step): \(problem)"); return }
            if there != new {
                let at = zip(there, new).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(there.count, new.count)
                Issue.record("seed \(seed), \(model.size), step \(step), \(model.visibility.columns) \(model.compact.order) inspector \(model.hasInspector) toggle \(model.hasToggle) large \(model.isLarge): line \(at)\n  has \(at < there.count ? there[at] : "nothing")\n  not \(at < new.count ? new[at] : "nothing")")
                return
            }
        }
    }

    // MARK: Tabs in a bar and in a sidebar

    @Observable final class Tabbed {
        var customization = TabViewCustomization(); var placement = AdaptableTabBarPlacement.sidebar; var chosen = 0; var names = ["a", "b", "c"]; var hidden: Set<Int> = []; var badge = 0
        var hasHeader = true; var hasBottom = false; var hasBelow = false; var hasActions = true; var isPopped = false; var isOnlyBar = false; var asksToPin = false; var isEditor = true; var tools = 3; let store = UserDefaults(suiteName: "tabs \(UUID())")!; var size = CGSize(width: 1180, height: 820)
    }
    struct Tabs: View {
        @Bindable var model: Tabbed
        private var home: some View {
            Text(verbatim: "home page").navigationTitle("home").toolbar(id: "home") {
                ForEach(0..<model.tools, id: \.self) { number in
                    ToolbarItem(id: "tool \(number)", placement: number % 3 == 2 ? .primaryAction : .secondaryAction) { Button("tool \(number)") {} }
                        .defaultCustomization(number == 1 ? .hidden : .automatic, options: number == 3 ? .alwaysAvailable : []).visibilityPriority(number == 4 ? .high : .automatic)
                }
            }
            .toolbarRole(model.isEditor ? .editor : .automatic).toolbarTitleAlignment(model.isEditor ? .automatic : .leading).toolbarOverflowMenu { if model.hasActions { Button("always") {} } }
        }
        private func value(_ name: String) -> Int { 10 + Int(name.unicodeScalars.first!.value) }
        var body: some View {
            TabView(selection: $model.chosen) {
                Tab("home", systemImage: "house", value: 0) { NavigationStack { home } }
                Tab("more", systemImage: "star", value: 1) { Text(verbatim: "more page") }.customizationID("more").badge(model.badge).hidden(model.hidden.contains(1)).popover(isPresented: $model.isPopped) { Text(verbatim: "popped") }
                TabSection("named") {
                    ForEach(model.names, id: \.self) { name in Tab(name, systemImage: "gear", value: value(name)) { Text(verbatim: "page \(name)") }.customizationID(name).contextMenu { Button("menu") {} } }
                }.customizationID("names").sectionActions { if model.hasActions { Button("act") {} } }.defaultVisibility(model.asksToPin ? .visible : .hidden, for: .tabBar)
                TabSection { Tab("last", systemImage: "bell", value: 2) { Text(verbatim: "last page") }.customizationID("last") } header: { Label("others", systemImage: "folder") }.customizationID("others").hidden(model.hidden.contains(2))
                Tab(value: 3, role: .search) { Text(verbatim: "search page") }
            }
            .tabViewStyle(Style(isOnlyBar: model.isOnlyBar)).tabViewCustomization($model.customization).defaultAdaptableTabBarPlacement(model.placement)
            .defaultAppStorage(model.store).tabViewSidebarHeader { if model.hasHeader { Text(verbatim: "header") } }.tabViewSidebarBottomBar { if model.hasBottom { Text(verbatim: "bottom") } }
            .safeAreaBar(edge: .bottom) { if model.hasBelow { Color.blue.frame(height: 40) } }
        }
    }
    struct Style: TabViewStyle { let isOnlyBar: Bool; nonisolated var _isAdaptable: Bool { !isOnlyBar } }
    @Test(arguments: RebuildTests.seeds) func anyChangesOfTabsGiveWhatANewSessionGives(_ seed: UInt64) {
        var random = SplitMix(state: seed)
        let model = Tabbed(), edges = EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)
        func change() {
            switch Int.random(in: 0..<19, using: &random) {
            case 17: model.hasBelow.toggle()
            case 0, 1: model.placement = [.sidebar, .tabBar].randomElement(using: &random)!
            case 2: model.chosen = [-1, 0, 1, 2, 3, 107, 108].randomElement(using: &random)!
            case 3: model.names.shuffle(using: &random)
            case 4: if model.names.isEmpty { model.names = [["a", "b", "c"], ["a", "b", "c", "d with a longer name", "e as well"]].randomElement(using: &random)! } else { model.names.removeLast() }
            case 5: model.hidden.formSymmetricDifference([Int.random(in: 1...2, using: &random)])
            case 6: model.badge = Int.random(in: 0..<3, using: &random)
            case 7: model.hasHeader.toggle(); model.hasBottom.toggle()
            case 8: model.hasActions.toggle()
            case 9: model.customization[tab: ["a", "b", "more"].randomElement(using: &random)!].sidebarVisibility = [.automatic, .visible, .hidden].randomElement(using: &random)!
            case 10: model.customization.tabOrders["names"] = [nil, ["c", "a", "b"], ["b", "c"]].randomElement(using: &random)!
            case 11: model.customization.sectionOrder = [[], ["others", "names"]].randomElement(using: &random)!
            case 12: model.asksToPin.toggle(); model.customization.barOrder = [[], ["b", "more", "a"]].randomElement(using: &random)!
            case 13: model.isOnlyBar.toggle()
            case 14: model.isEditor.toggle()
            case 15: model.tools = Int.random(in: 0..<9, using: &random)
            case 16: model.store.set([#"{"order":[],"isShown":{}}"#, #"{"order":["tool 3","tool 0"],"isShown":{"tool 1":true,"tool 3":false}}"#].randomElement(using: &random)!, forKey: "toolbar home")
            default: model.size = [CGSize(width: 1180, height: 820), CGSize(width: 820, height: 1180), CGSize(width: 390, height: 844), CGSize(width: 320, height: 568), CGSize(width: 610, height: 900)].randomElement(using: &random)!
            }
        }
        let screen = Screen(model.size, safeArea: edges) { Tabs(model: model) }
        var held = HeldViews()
        for step in 1...25 {
            for _ in 0..<Int.random(in: 1...3, using: &random) { if Bool.random(using: &random) { withAnimation { change() } } else { change() } }
            screen.session.resize(model.size, safeArea: edges)
            screen.session.update()
            screen.clock.isWatched = true
            if step < 25, Bool.random(using: &random) { screen.pass(Double.random(in: 0...0.4, using: &random)); continue }
            screen.clock.isWatched = false
            screen.settle()
            var window: Screen? = Screen(model.size, safeArea: edges) { Tabs(model: model) }
            let there = RebuildTests.describe(screen.backend.root!), new = RebuildTests.describe(window!.backend.root!)
            if let problem = held.problem(screen) ?? HeldViews.problem(closing: &window) { Issue.record("seed \(seed), \(model.size), step \(step): \(problem)"); return }
            if there != new {
                let at = zip(there, new).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(there.count, new.count)
                Issue.record("seed \(seed), \(model.size), step \(step), chosen \(model.chosen) \(model.names) \(model.hidden): line \(at)\n  has \(at < there.count ? there[at] : "nothing")\n  not \(at < new.count ? new[at] : "nothing")")
                return
            }
        }
    }
}
