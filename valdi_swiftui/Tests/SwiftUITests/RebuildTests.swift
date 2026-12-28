import Foundation
import Testing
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
    }
    struct RowView: View {
        @Binding var row: Model.Row
        var body: some View {
            HStack {
                if row.isOn { Image(systemName: "star.fill").foregroundStyle(.orange) }
                Text(verbatim: row.name).strikethrough(row.isOn)
                Spacer()
                Toggle("", isOn: $row.isOn).frame(width: 60)
                if row.level > 0.5 { ProgressView(value: row.level).frame(width: 40) }
            }.padding(row.isOn ? 4 : 2)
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
                    VStack(alignment: .leading, spacing: model.spacing) { Text(verbatim: model.title).font(model.isWide ? .title : .body); rows }
                        .frame(maxWidth: model.isWide ? .infinity : nil).background(model.isWide ? Color.red : .blue, in: .rect(cornerRadius: 9))
                }
            }
            .disabled(!model.isEnabled)
            .sheet(isPresented: $model.showsSheet) { Form { ForEach(model.rows) { LabeledContent($0.name, value: "\($0.id)") } }.presentationDetents([.medium, .large]) }
            .alert(model.title, isPresented: $model.showsAlert) { Button("go", role: .destructive) {} }
        }
    }

    static func change(_ model: Model, _ random: inout some RandomNumberGenerator) {
        let index = model.rows.indices.randomElement(using: &random)
        switch Int.random(in: 0..<16, using: &random) {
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
        case 12: model.showsSheet.toggle(); model.showsAlert = false
        case 13: model.showsAlert.toggle(); model.showsSheet = false
        case 14: model.isOpen.toggle()
        default: model.rows.reverse(); model.isOpen.toggle()
        }
    }

    /// Everything about an element but its number.
    static func describe(_ node: RecordingBackend.Node, _ depth: Int = 0) -> [String] {
        let attributes = node.attributes.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        return ["\(String(repeating: " ", count: depth))\(node.name) \(attributes)"] + node.children.flatMap { describe($0, depth + 1) }
    }

    /// `REBUILD_SEEDS=1000` for a long run.
    static let seeds = 1...(ProcessInfo.processInfo.environment["REBUILD_SEEDS"].flatMap(UInt64.init) ?? 8)
    @Test(arguments: seeds) func anyChangesGiveWhatANewSessionGives(_ seed: UInt64) {
        var random = SplitMix(state: seed)
        let model = Model()
        let screen = Screen(CGSize(width: 390, height: 844)) { Root(model: model) }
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
            let there = Self.describe(screen.backend.root!), wanted = Self.describe(Screen(CGSize(width: 390, height: 844)) { Root(model: model) }.backend.root!)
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
