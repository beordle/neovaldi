import SwiftUI

/// How who does not see the page gets from one thing to another, hears it and moves it, and what is shown large. `tools/places_check.mjs`
/// uses it.
struct PlacesGallery: View {
    private struct Stop: Identifiable { let id: Int, name: String, hasMap: Bool }
    private static let stops = (1...30).map { Stop(id: $0, name: "Stop \($0)", hasMap: $0 % 12 == 2) }
    private static let line = "Change at the harbor for the island."
    @State private var log = "nothing"
    @State private var zoom = 1.0
    @State private var page = 1
    @State private var isPacked = false
    @State private var query = ""
    @State private var isBeside = false
    @Namespace private var space

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "did \(log)").accessibilityAddTraits(.isSummaryElement)
            TextField("Find", text: $query).textFieldStyle(.roundedBorder).accessibilityAddTraits(.isSearchField)
            ScrollView {
                LazyVStack(alignment: .leading) { ForEach(Self.stops) { stop in Label(stop.name, systemImage: stop.hasMap ? "map" : "circle").frame(height: 32) } }.padding(.horizontal)
            }.frame(height: 96).background(.fill.secondary, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .contain).accessibilityLabel("Stops")
                .accessibilityRotor("With a map") { ForEach(Self.stops) { stop in if stop.hasMap { AccessibilityRotorEntry(stop.name, id: stop.id) } } }
            Text(verbatim: Self.line).accessibilityRotor("Places", textRanges: [Self.line.range(of: "harbor")!, Self.line.range(of: "island")!])
            HStack {
                Text("Platform").accessibilityLabeledPair(role: .label, id: "platform", in: space)
                Text("4").bold().accessibilityLabeledPair(role: .content, id: "platform", in: space)
                Spacer()
                Text("Ticket").accessibilityLinkedGroup(id: "price", in: space)
                Text("2.40 €").accessibilityLinkedGroup(id: "price", in: space)
            }
            Text("Code \(Text("X7-B").speechSpellsOutCharacters().bold()), please.")
            Text(verbatim: "let fare = 2.4").monospaced().accessibilityTextContentType(.sourceCode)
            HStack(spacing: 16) {
                Image(systemName: "map").font(.system(size: 28 * zoom)).frame(width: 90, height: 60).background(Color.green.opacity(0.3), in: RoundedRectangle(cornerRadius: 12)).clipped()
                    .accessibilityElement().accessibilityLabel("Map")
                    .accessibilityZoomAction { action in zoom = action.direction == .zoomIn ? min(zoom * 1.25, 2) : max(zoom / 1.25, 0.5); log = "zoomed \(Int(zoom * 100))" }
                    .accessibilityScrollAction { edge in page = min(max(page + (edge == .bottom || edge == .trailing ? 1 : -1), 1), 5); log = "page \(page)" }
                    .accessibilityScrollStatus("Page \(page) of 5")
                Color.orange.frame(width: 60, height: 60).clipShape(Circle()).contentShape(.accessibility, Circle().inset(by: 10)).accessibilityLabel("Pad").accessibilityDirectTouch(options: .requiresActivation)
            }
            HStack(spacing: 16) {
                if !isPacked { Label("Coat", systemImage: "tag").padding(8).background(.fill.secondary, in: Capsule()).draggable("coat") }
                Text(verbatim: isPacked ? "Packed" : "Suitcase").padding(8).frame(width: 130).background(Color.blue.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                    .dropDestination(for: String.self) { words, _ in isPacked = words == ["coat"]; return isPacked }
                    .accessibilityDropPoint(.leading, description: "Left half").accessibilityDropPoint(.trailing, description: "Right half")
                if isPacked { Button("Unpack") { isPacked = false } }
            }
            Text("Trip").accessibilityActions(category: .edit) { Button("Rename") { log = "renamed" }; Button("Copy") { log = "copied" } }.accessibilityAction(named: "Open") { log = "opened" }
            HStack(spacing: 24) {
                Button("Tickets", systemImage: "tag") { log = "tickets" }.labelStyle(.iconOnly).accessibilityShowsLargeContentViewer()
                Button { log = "saved" } label: { Image(systemName: "star") }.accessibilityShowsLargeContentViewer { Image(systemName: "star.fill").foregroundStyle(.orange); Text("Save the trip") }
            }.font(.title2).environment(\.dynamicTypeSize, .accessibility1)
        }.padding()
    }
}
