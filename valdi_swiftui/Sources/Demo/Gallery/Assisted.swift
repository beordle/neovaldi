import SwiftUI

/// What is used without a finger: by a screen reader, by a voice and by the keys. `tools/assisted_check.mjs` uses it.
struct AssistedGallery: View {
    @State private var log = "nothing"
    @State private var stars = 3
    @State private var level = 0.5
    @State private var isOn = false
    @State private var name = ""
    @State private var position = 0
    @State private var pointer = "away"
    @FocusState private var hasBoard: Bool
    @FocusState private var hasTwo: Bool
    @AccessibilityFocusState private var isAtResult: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var isRead
    @Environment(\.accessibilityDifferentiateWithoutColor) private var needsSigns

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Assisted").font(.title).accessibilityAddTraits(.isHeader).accessibilityHeading(.h1)
            Text(verbatim: "did \(log)").accessibilityFocused($isAtResult)
            Text(verbatim: "read \(isRead) signs \(needsSigns) result \(isAtResult) board \(hasBoard) two \(hasTwo) at \(position) pointer \(pointer)")
            Text("A mail").accessibilityAction { log = "opened" }.accessibilityAction(named: "Archive") { log = "archived" }.accessibilityAction(named: "Flag") { log = "flagged" }
                .accessibilityCustomContent("Size", "2 KB").accessibilityCustomContent("From", "Ann", importance: .high).accessibilityInputLabels(["Letter", "Message"])
            HStack { ForEach(1..<6) { Image(systemName: $0 <= stars ? "star.fill" : "star") } }
                .accessibilityElement().accessibilityLabel("Rating").accessibilityValue(Text(verbatim: "\(stars) of 5"))
                .accessibilityAdjustableAction { stars = min(max(stars + ($0 == .increment ? 1 : -1), 0), 5) }
            Slider(value: $level) { Text("Level") }
            HStack(alignment: .bottom, spacing: 4) { ForEach(Walks.kilometers, id: \.self) { Color.green.frame(width: 12, height: $0 * 4) } }.accessibilityChartDescriptor(Walks())
            Text(verbatim: "knob \(isOn)").accessibilityRepresentation { Toggle("Knob", isOn: $isOn) }
            Color.blue.frame(width: 80, height: 40).overlay { Text(verbatim: "\(position)").foregroundStyle(.white) }
                .focusable().focused($hasBoard).accessibilityLabel("Board").help("Moves by the arrows")
                .onContinuousHover { if case .active(let at) = $0 { pointer = "\(Int(at.x)),\(Int(at.y))" } else { pointer = "away" } }
                .onKeyPress(keys: [.leftArrow, .rightArrow]) { position += $0.key == .rightArrow ? 1 : -1; return .handled }
                .onKeyPress("q") { hasBoard = false; return .handled }
            HStack {
                Button("Save") { log = "saved" }.keyboardShortcut("s")
                Button("To board") { hasBoard = true }
                Button("To result") { isAtResult = true }
            }
            HStack { Button("One") { log = "one" }; Button("Two") { log = "two" }.focused($hasTwo) }
                .focusable().accessibilityLabel("Pair").onKeyPress("p") { log = "paired"; return .handled }
            Button("Aim") { log = "aimed" }.buttonStyle(.plain).padding(.leading, 60).accessibilityActivationPoint(UnitPoint(x: 0.9, y: 0.5)).keyboardShortcut("A")
            TextField("Name", text: $name).onKeyPress(.escape) { log = "left \(name)"; return .ignored }
        }.padding()
    }
}

/// What a drawing of one's own says to those who do not see it.
private struct Walks: AXChartDescriptorRepresentable {
    static let kilometers = [3.0, 7, 5]
    func makeChartDescriptor() -> AXChartDescriptor {
        let days = ["Mon", "Tue", "Wed"], x = AXCategoricalDataAxisDescriptor(title: "Day", categoryOrder: days)
        let y = AXNumericDataAxisDescriptor(title: "Way", range: 0...10, gridlinePositions: []) { "\($0.formatted()) km" }
        let series = AXDataSeriesDescriptor(name: "Ann", isContinuous: false, dataPoints: zip(days, Self.kilometers).map { AXDataPoint(x: $0, y: $1) })
        return AXChartDescriptor(title: "Walks", summary: "Most on Tuesday", xAxis: x, yAxis: y, additionalAxes: [], series: [series])
    }
}

struct AssistedCommands: Commands {
    var body: some Commands { CommandMenu("Demo") { Button("Say") { print("commanded") }.keyboardShortcut("k") } }
}
