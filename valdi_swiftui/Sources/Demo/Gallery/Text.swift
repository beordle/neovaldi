import SwiftUI

extension EnvironmentValues { @Entry fileprivate var greeting = "Hello" }
extension FocusedValues { @Entry fileprivate var note: String? }

/// Text in all its forms, what views say to each other, and things dragged between them.
struct TextGallery: View {
    @SceneStorage("gallery.text.size") private var size = 2.0
    @AppStorage("gallery.text.taps") private var taps = 0
    @State private var isUpper = false
    @State private var opened = "-"
    @State private var start = Date()
    @State private var undone = 3
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        NavigationStack {
            List {
                Section("Styles") { styles }
                Section("Fonts") { fonts }
                Section("Markdown") { markdown }
                Section("Dates and numbers") { dates }
                Section("Lines") { lines }
                Section("Labels") { labels }
                Section("Focus") { FocusRows() }
                Section("Drag and drop") { DragRows() }
                Section("State") { state }
            }
            .navigationTitle("Text")
        }
        .environment(\.openURL, OpenURLAction { url in opened = url.absoluteString; return .handled })
    }

    @ViewBuilder private var styles: some View {
        Text("**Bold**, *italic*, ~~gone~~ and `code`")
        Text("One ").foregroundStyle(.red) + Text("text ").bold().italic() + Text("of ").underline(pattern: .dot, color: .blue) + Text("parts").strikethrough(pattern: .dash, color: .orange)
        Text("Water is H\(Text("2").textScale(.secondary).baselineOffset(-3))O, a square m\(Text("2").textScale(.secondary).baselineOffset(6))")
        HStack { Text("Tracking").tracking(4); Text("Kerning").kerning(-1); Text(verbatim: "Verbatim **x**") }
        Text("An image \(Image(systemName: "star.fill")) in a line of text")
        Toggle("Upper case", isOn: $isUpper)
        Text("This follows the switch").textCase(isUpper ? .uppercase : nil)
        Text(attributed)
    }
    private var attributed: AttributedString {
        var text = AttributedString("An attributed string with colors")
        if let range = text.range(of: "attributed") { text[range].foregroundColor = .purple; text[range].font = .headline }
        if let range = text.range(of: "colors") { text[range].backgroundColor = .yellow; text[range].underlineStyle = .single }
        return text
    }

    @ViewBuilder private var fonts: some View {
        ForEach([("Large title", Font.largeTitle), ("Title", .title), ("Headline", .headline), ("Body", .body), ("Callout", .callout), ("Footnote", .footnote), ("Caption", .caption2)], id: \.0) { name, font in
            Text(verbatim: name).font(font)
        }
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: "Aa").font(.system(size: 34, weight: .semibold)); Text(verbatim: "Aa").font(.system(.title, design: .monospaced)); Text(verbatim: "Aa").font(.body.weight(.medium).italic())
        }
        LabeledContent("Monospaced", value: "0123").monospaced()
    }

    @ViewBuilder private var markdown: some View {
        Text("Open [a page](https://example.com/a) or [another **one**](https://example.com/b)")
        LabeledContent("Opened", value: opened).accessibilityIdentifier("opened")
    }

    @ViewBuilder private var dates: some View {
        LabeledContent("Timer") { Text(start, style: .timer) }
        LabeledContent("Relative") { Text(start, style: .relative) }
        LabeledContent("Counting down") { Text(timerInterval: start...start.addingTimeInterval(90)) }
        LabeledContent("Date") { Text(start, format: .dateTime.year().month().day()) }
        LabeledContent("Range") { Text(start...start.addingTimeInterval(5400)) }
        LabeledContent("Percent") { Text(0.42, format: .percent) }
        Button("Start again") { start = Date() }
    }

    @ViewBuilder private var lines: some View {
        let long: LocalizedStringKey = "A longer text that needs more than the one line that it would like to have, and then some more words."
        Slider(value: $size, in: 1...4, step: 1) { Text("Lines") }.accessibilityIdentifier("lines")
        Text(long).lineLimit(Int(size), reservesSpace: true).accessibilityIdentifier("limited")
        Text(long).lineSpacing(8).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        Text(long).lineLimit(1).truncationMode(.middle)
        Text(long).lineLimit(1).minimumScaleFactor(0.5)
    }

    @ViewBuilder private var labels: some View {
        Label("Title and icon", systemImage: "bolt.fill")
        Label("Icon only", systemImage: "bolt.fill").labelStyle(.iconOnly)
        Label("Title only", systemImage: "bolt.fill").labelStyle(.titleOnly)
        Label { VStack(alignment: .leading) { Text("Its own parts"); Text("with a second line").font(.caption).foregroundStyle(.secondary) } } icon: { Circle().fill(.green).frame(width: 20, height: 20) }
        HStack { Text(verbatim: "4,5"); Image(systemName: "star.fill") }
            .accessibilityElement(children: .ignore).accessibilityLabel("Rating").accessibilityValue("4.5 of 5").accessibilityAddTraits(.isImage)
    }

    @ViewBuilder private var state: some View {
        Greeting().environment(\.greeting, "From the environment")
        Button("Tapped \(taps) times") { taps += 1 }.accessibilityIdentifier("taps")
        HStack {
            Button("Count \(undone)") {
                let before = undone
                undone += 1
                undoManager?.registerUndo(withTarget: Holder.shared) { _ in undone = before }
            }
            Spacer()
            Button("Undo") { undoManager?.undo() }
        }
        .buttonStyle(.bordered)
        Text("Nobody reads this one").accessibilityHidden(true).foregroundStyle(.secondary)
    }
    private final class Holder { static let shared = Holder() }

    private struct Greeting: View {
        @Environment(\.greeting) private var greeting
        @Environment(\.accessibilityReduceMotion) private var reducesMotion
        var body: some View { LabeledContent(greeting, value: reducesMotion ? "less motion" : "motion") }
    }

    /// Two fields that take turns, and a view that hears which one it is.
    private struct FocusRows: View {
        private enum Field { case first, second }
        @FocusState private var field: Field?
        @State private var first = ""
        @State private var second = ""
        var body: some View {
            TextField("First", text: $first).focused($field, equals: .first).focusedValue(\.note, "the first").onSubmit { field = .second }
            TextField("Second", text: $second).focused($field, equals: .second).focusedValue(\.note, "the second")
            Listener()
            Button(field == nil ? "Focus the first" : "Done") { field = field == nil ? .first : nil }
        }
        private struct Listener: View {
            @FocusedValue(\.note) private var note
            var body: some View { LabeledContent("Writing in", value: note ?? "none") }
        }
    }

    private struct DragRows: View {
        @State private var here = ["Red", "Green", "Blue"]
        @State private var there: [String] = []
        @State private var isOver = false
        var body: some View {
            HStack(alignment: .top) {
                VStack(alignment: .leading) { ForEach(here, id: \.self) { name in chip(name) } }
                Spacer()
                VStack { if there.isEmpty { Text("Drop here").foregroundStyle(.secondary) }; ForEach(there, id: \.self) { name in chip(name) } }
                    .frame(minWidth: 140, minHeight: 120).background(isOver ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(Color.secondary.opacity(0.15)), in: .rect(cornerRadius: 16))
                    .dropDestination(for: String.self) { names, _ in withAnimation { move(names, to: &there, from: &here) } } isTargeted: { isOver = $0 }
            }
        }
        private func chip(_ name: String) -> some View {
            Text(verbatim: name).padding(.horizontal, 12).padding(.vertical, 6).background(Color.secondary.opacity(0.15), in: .capsule).draggable(name)
        }
        private func move(_ names: [String], to target: inout [String], from source: inout [String]) -> Bool {
            let new = names.filter { !target.contains($0) }
            target += new
            source.removeAll { new.contains($0) }
            return !new.isEmpty
        }
    }
}

#Preview { TextGallery() }
