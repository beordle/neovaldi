import Foundation
import Testing
@testable import CoreGraphics
@testable import SwiftUI

/// Whatever the state went through, the screen is the one that a new session makes of the same state.
/// Any change, whichever it is, that the runtime fails to bring to the engine shows here.
@MainActor struct RebuildTests {
    @Observable final class Model {
        struct Row: Identifiable, Equatable { let id: Int; var name: String; var isOn = false; var level = 0.5 }
        var rows: [Row] = [Row(id: 1, name: "one"), Row(id: 2, name: "two")]
        var title = "title"; var choice = 0; var spacing: CGFloat = 8
        var isWide = false; var isForm = false; var isEnabled = true; var showsSheet = false; var showsAlert = false; var isOpen = false
        var last = 2
        var tab = 0; var search = ""; var page: Int?; var isPlain = false; var showsCover = false; var hidesBar = false
        let named = Named()
    }
    final class Named: ObservableObject { @Published var name = "" }
    /// What the rest of the window says, and an object that both are given.
    struct Said: View {
        @FocusedValue(\.title) var title
        @EnvironmentObject var named: Named
        var body: some View { Text(verbatim: "\(title ?? "none") \(named.name)").labelStyle(.titleAndIcon) }
    }
    struct RowView: View {
        @Binding var row: Model.Row
        /// One as wide as the name is long, which takes its size or the room.
        private static func picture(as name: String) -> Image {
            let picture = Image(decorative: CGImage(width: name.count, height: 5, []), scale: 1)
            return name.count % 2 == 0 ? picture : picture.resizable()
        }
        var body: some View {
            HStack {
                if row.isOn { (row.level < 0.3 ? Self.picture(as: row.name) : Image(systemName: "star")).symbolVariant(row.level > 0.5 ? .fill : .none).foregroundStyle(.tint) }
                Text(verbatim: row.name).strikethrough(row.isOn).fontDesign(row.level > 0.5 ? .monospaced : nil)
                    .draggable(row.name).dropDestination(for: String.self) { _, _ in }.focusedSceneValue(\.title, row.name)
                (Text("**\(row.name)** [link](a:\(row.id))") + Text(verbatim: "!").foregroundColor(row.isOn ? .red : nil).accessibilityLabel(row.isOn ? "on" : "off")).lineLimit(row.level > 0.5 ? 1 : nil)
                    .accessibilityHint(Text(verbatim: row.name), isEnabled: row.isOn).accessibilityAddTraits(row.level > 0.5 ? .isHeader : []).accessibilityHidden(row.level < 0.2)
                Spacer()
                Toggle("", isOn: $row.isOn).frame(width: 60).accessibilityIdentifier("on \(row.id)").accessibilityValue(row.name)
                if row.level > 0.5 { ProgressView(value: row.level).frame(width: 40) }
            }.padding(row.isOn ? 4 : 2).accessibilityElement(children: .contain).accessibilityIdentifier("row \(row.id)")
        }
    }
    /// What a window has around its content.
    struct Window: View {
        @Bindable var model: Model
        var body: some View {
            TabView(selection: $model.tab) {
                // Both are made at once: a new session has not been on the other tab before.
                Root(model: model).tabItem { Label("one", systemImage: "house") }.tag(0)
                NavigationStack {
                    List {
                        ForEach(model.rows.filter { model.search.isEmpty || $0.name.contains(model.search) }) { row in
                            Text(verbatim: row.name).lineLimit(1).minimumScaleFactor(row.isOn ? 0.5 : 1).truncationMode(.middle)
                                .swipeActions { if row.isOn { Button("delete", role: .destructive) {} } }.listRowInsets(row.level > 0.5 ? EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4) : nil)
                        }
                        ProgressView("busy", value: 0.5).progressViewStyle(.circular)
                        Toggle("on", isOn: $model.isOpen).toggleStyle(.button)
                        TextField("name", text: $model.title).textFieldStyle(.roundedBorder)
                    }
                    .listStyle(.plain).searchable(text: $model.search, prompt: "find")
                    .navigationTitle(model.title).toolbar(model.hidesBar ? .hidden : .visible, for: .navigationBar)
                    .toolbar { ToolbarItem(placement: .bottomBar) { if model.isOpen { Button("low") {} } } }
                    .navigationDestination(item: $model.page) { page in
                        ScrollView { Text(verbatim: "page \(page)").padding().background(.ultraThinMaterial, in: Capsule()) }
                            .background(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)).toolbar(page == 1 ? .hidden : .visible, for: .tabBar)
                    }
                }
                .tabItem { Label("two", systemImage: "gear") }.tag(1)
            }
            .fullScreenCover(isPresented: $model.showsCover) { Circle().stroke(.red, style: StrokeStyle(lineWidth: 2, dash: [CGFloat(4 + model.rows.count), 3])) }
        }
    }
    struct Root: View {
        @Bindable var model: Model
        @ViewBuilder private var rows: some View {
            ForEach($model.rows) { RowView(row: $0) }
            DisclosureGroup("more", isExpanded: $model.isOpen) { Text(verbatim: "inside \(model.title)"); Slider(value: .constant(0.3)) }
            Picker("choice", selection: $model.choice) { ForEach(0..<3) { Text(verbatim: "choice \($0)") } }
            Picker("choice", selection: $model.choice) { ForEach(0..<3) { Text(verbatim: "choice \($0)") } }.pickerStyle(.segmented)
        }
        var body: some View {
            Group {
                if model.isForm { Form { Section(model.title) { rows }; Text(verbatim: "loose") } } else {
                    VStack(alignment: .leading, spacing: model.spacing) { Text(verbatim: model.title).font(model.isWide ? .title : .body).lineLimit(model.isOpen ? 1 : 2).truncationMode(.middle); rows }
                        .frame(maxWidth: model.isWide ? .infinity : nil).background(model.isWide ? Color.red : .blue, in: .rect(cornerRadius: 9))
                }
            }
            .overlay(alignment: .bottomTrailing) { Said().textCase(model.isWide ? .uppercase : nil).accessibilityChildren { if model.isOpen { Text(verbatim: model.title) } } }
            .environmentObject(model.named).multilineTextAlignment(model.isWide ? .trailing : .leading)
            .disabled(!model.isEnabled)
            .sheet(isPresented: $model.showsSheet) { Form { ForEach(model.rows) { LabeledContent($0.name, value: "\($0.id)") } }.presentationDetents([.medium, .large]) }
            .alert(model.title, isPresented: $model.showsAlert) { Button("go", role: .destructive) {} }
        }
    }

    static func change(_ model: Model, _ random: inout some RandomNumberGenerator) {
        let index = model.rows.indices.randomElement(using: &random)
        switch Int.random(in: 0..<24, using: &random) {
        case 0: model.last += 1; model.rows.insert(Model.Row(id: model.last, name: "new \(model.last)"), at: Int.random(in: 0...model.rows.count, using: &random))
        case 1: if let index { model.rows.remove(at: index) }
        case 2: model.rows.shuffle(using: &random)
        case 3: if let index { model.rows[index].isOn.toggle() }
        case 4: if let index { model.rows[index].name += "x" }
        case 5: if let index { model.rows[index].level = Double.random(in: 0...1, using: &random) }
        case 6: model.title = ["", "a", "a longer title that takes two lines in a window of this width"].randomElement(using: &random)!
        case 7: model.choice = Int.random(in: 0..<4, using: &random)
        case 8: model.spacing = CGFloat(Int.random(in: 0...20, using: &random))
        case 9: model.isWide.toggle()
        case 10: model.isForm.toggle()
        case 11: model.isEnabled.toggle()
        // One at a time: of two, the later is on top, and a new session cannot know which that was.
        case 12: model.showsSheet.toggle(); (model.showsAlert, model.showsCover) = (false, false)
        case 13: model.showsAlert.toggle(); (model.showsSheet, model.showsCover) = (false, false)
        case 15: model.tab = 1 - model.tab
        case 16: model.search = ["", "one", "x"].randomElement(using: &random)!
        case 17: model.page = [nil, 1, 2].randomElement(using: &random)!
        case 18: model.hidesBar.toggle()
        case 19: model.showsCover.toggle(); (model.showsSheet, model.showsAlert) = (false, false)
        case 20, 21: model.tab = 1
        case 22: model.named.name += "n"
        case 14: model.isOpen.toggle()
        default: model.rows.reverse(); model.isOpen.toggle()
        }
    }

    /// Everything about an element but its number, and that of its picture.
    static func describe(_ node: RecordingBackend.Node, _ depth: Int = 0) -> [String] {
        let attributes = node.attributes.sorted { $0.key < $1.key }.map { $0.key == "externalTextureId" ? $0.key : "\($0.key)=\($0.value)" }.joined(separator: " ")
        return ["\(String(repeating: " ", count: depth))\(node.name) \(attributes)"] + node.children.flatMap { describe($0, depth + 1) }
    }

    /// Tests of an App find each thing by its identifier, once, with the value and the state that it has now.
    static func whatATestMisses(_ screen: Screen, _ model: Model) -> String? {
        func named(_ id: String) -> [RecordingBackend.Node] { screen.all.filter { $0.attributes["accessibilityId"] as? String == id } }
        for row in model.rows {
            let toggles = named("on \(row.id)")
            // A tab that is away has nothing on the screen, and a form only what is near it.
            if toggles.isEmpty, model.tab == 1 || model.isForm { continue }
            guard toggles.count == 1, named("row \(row.id)").count == 1 else { return "\(toggles.count) toggles and \(named("row \(row.id)").count) rows of \(row.id)" }
            let toggle = toggles[0].attributes
            guard toggle["accessibilityCategory"] as? String == "checkbox", toggle["accessibilityValue"] as? String == row.name,
                  toggle["accessibilityStateSelected"] as? Bool == row.isOn, (toggle["accessibilityStateDisabled"] as? Bool ?? false) != model.isEnabled else { return "row \(row.id) says \(toggle)" }
        }
        return nil
    }

    /// `REBUILD_SEEDS=1000` for a long run.
    static let seeds = 1...(ProcessInfo.processInfo.environment["REBUILD_SEEDS"].flatMap(UInt64.init) ?? 8)
    @Test(arguments: seeds) func anyChangesGiveWhatANewSessionGives(_ seed: UInt64) {
        var random = SplitMix(state: seed)
        let model = Model()
        func open() -> Screen {
            let screen = Screen(CGSize(width: 390, height: 844)) { Window(model: model) }
            screen.session.resize(CGSize(width: 390, height: 844), safeArea: EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0))
            screen.session.update()
            return screen
        }
        let screen = open()
        for step in 1...40 {
            for _ in 0..<Int.random(in: 1...3, using: &random) {
                if Bool.random(using: &random) { withAnimation { Self.change(model, &random) } } else { Self.change(model, &random) }
            }
            if Int.random(in: 0..<10, using: &random) == 0 {
                let dark = Bool.random(using: &random)
                screen.session.setColorScheme(dark ? .dark : .light)
                screen.session.update()
                screen.session.setColorScheme(.light)
            }
            screen.session.update()
            if let problem = Self.whatATestMisses(screen, model) { Issue.record("Step \(step): \(problem)"); return }
            let there = Self.describe(screen.backend.root!), wanted = Self.describe(open().backend.root!)
            if there != wanted {
                let line = zip(there, wanted).first { $0 != $1 }
                Issue.record("Step \(step): \(there.count) and \(wanted.count) elements, first other: \(line.map { "\($0.0)\n\($0.1)" } ?? "at the end")")
                return
            }
        }
    }
}
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
