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
        var page = 0; var isFolded = false; var badge = 0; var order = [KeyPathComparator(\Row.name)]; var tab = 0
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
                    .navigationTitle("rows \(model.rows.count)").navigationSubtitle(model.look == 1 ? "below" : "")
                    .toolbarTitleDisplayMode(model.look == 2 ? .inline : .automatic)
                    .toolbarBackground(model.look == 1 ? .visible : .automatic, for: .navigationBar, .bottomBar).toolbarBackground(model.look == 1 ? AnyShapeStyle(Color.red) : AnyShapeStyle(.bar), for: .tabBar)
                    .containerBackground(model.look == 2 ? .red : .blue, for: .navigation)
                    .toolbarColorScheme(model.badge == 1 ? .dark : nil, for: .navigationBar, .tabBar)
                    .overlay(alignment: .bottom) { if !model.search.isEmpty { ContentUnavailableView.search.fixedSize() } }
                    .toolbar {
                        Count(model: model)
                        ToolbarItem(placement: .topBarLeading) { Named("b") }
                        ToolbarItem(placement: .primaryAction) { Button("dialog") {}.confirmationDialog("sure?", isPresented: shows(.dialog), titleVisibility: .visible) { Button("yes") {} } }
                        if model.look > 0 { ToolbarItem(placement: .bottomBar) { Button("pane") {}.popover(isPresented: shows(.pane)) { Text(verbatim: "pane").padding().presentationCompactAdaptation(.popover) } } }
                    }
                    .navigationDestination(for: Int.self) { page in
                        TabView(selection: $model.page) { ForEach(0..<3) { Text(verbatim: "page \(page) \($0)").tag($0) } }.tabViewStyle(.page(indexDisplayMode: model.look == 0 ? .always : .automatic)).navigationTitle("\(page)")
                    }
                    .searchable(text: $model.search, isPresented: $model.isSearching, prompt: "find").searchScopes($model.scope) { Text(verbatim: "all").tag(0); Text(verbatim: "some").tag(1) }
                    .searchSuggestions { if model.scope == 1 { Text(verbatim: "suggested").searchCompletion("s") } }
            }
            .sheet(isPresented: shows(.sheet)) {
                List { Text(verbatim: "sheet") }.presentationDetents(model.badge == 2 ? [] : [.height(120), .medium, .large], selection: $model.detent).presentationBackgroundInteraction(model.look == 0 ? .automatic : .enabled(upThrough: .medium))
                    .presentationCornerRadius(model.look == 1 ? 10 : nil).presentationBackground(model.look == 2 ? AnyShapeStyle(Color.red) : AnyShapeStyle(.regularMaterial))
            }
            .alert("alert", isPresented: shows(.alert)) { TextField("name", text: $model.search); Button("ok") {} } message: { Text(verbatim: "message") }
            .fullScreenCover(isPresented: shows(.cover)) { Table(model.rows, sortOrder: $model.order) { TableColumn("name", value: \.name); TableColumn("id", value: \.id) { Text(verbatim: "\($0.id)") } } }
            .inspector(isPresented: shows(.inspector)) { Form { Text(verbatim: "inspector") } }
        }
        @ViewBuilder private var list: some View {
            let list = List(selection: $model.chosen) {
                Section(isExpanded: $model.isFolded) {
                    ForEach($model.rows, editActions: .all) { row in NavigationLink(value: row.wrappedValue.id) { Label(row.wrappedValue.name, systemImage: "star").onAppear { [id = row.wrappedValue.id] in rows.count(id, 1) }.onDisappear { [id = row.wrappedValue.id] in rows.count(id, -1) } }.badge(model.badge).deleteDisabled(row.wrappedValue.id == 1).alignmentGuide(.listRowSeparatorLeading) { model.badge == 1 ? $0.width / 2 : 0 } }.deleteDisabled(model.badge == 2)
                } header: { Text(verbatim: "first") }
                Section("second") {
                    OutlineGroup(model.rows, children: \.children) { Text(verbatim: "leaf \($0.name)").listRowSeparator(model.look == 1 ? .hidden : .automatic).selectionDisabled(model.badge > 1) }
                    Text(verbatim: "swipe").swipeActions(edge: .leading) { Button("lead") {} }.swipeActions { if model.badge == 0 { Button("trail") {} } }
                        .popover(isPresented: shows(.popover)) { Text(verbatim: "popover") }
                }.headerProminence(model.badge == 1 ? .increased : .standard).listRowBackground(model.badge == 2 ? Color.red : nil).listRowInsets(model.look == 1 ? EdgeInsets() : nil)
            }.listRowSpacing(model.badge == 2 ? 6 : nil)
            switch model.look { case 0: list; case 1: list.listStyle(.plain); default: list.listStyle(.sidebar) }
        }
    }
    static func change(_ model: Model, _ random: inout some RandomNumberGenerator) {
        let index = model.rows.indices.randomElement(using: &random)
        switch Int.random(in: 0..<19, using: &random) {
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
            for step in 1...25 {
                var log = ""
                for _ in 0..<Int.random(in: 1...3, using: &random) {
                    if Bool.random(using: &random) { withAnimation { Self.change(model, &random) } } else { Self.change(model, &random) }
                }
                log = "\(model.shown.map { "\($0)" } ?? "-") path \(model.path) look \(model.look) \(model.mode) search \(model.isSearching)"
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
                let newRows = Rows(), there = describe(screen), new = describe(open(newRows))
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
}
