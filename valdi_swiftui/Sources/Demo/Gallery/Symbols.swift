import SwiftUI

/// Symbols in their colors, and how they move and turn into one another.
struct SymbolsGallery: View {
    @State private var isOn = false
    @State private var bounces = 0

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                tile("palette") { Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .green) }
                tile("hierarchical") { Image(systemName: "xmark.circle.fill").symbolRenderingMode(.hierarchical).foregroundStyle(.blue) }
                tile("multicolor") { Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor) }
                tile("variable") { Image(systemName: "wifi", variableValue: 0.5) }
            }
            .font(.largeTitle)
            HStack {
                tile("bounce") { Image(systemName: "star.fill").foregroundStyle(.yellow).symbolEffect(.bounce, value: bounces) }
                tile("wiggle") { Image(systemName: "bolt.fill").foregroundStyle(.orange).symbolEffect(.wiggle, value: bounces) }
                tile("pulse") { Image(systemName: "waveform").symbolEffect(.pulse, isActive: isOn) }
                tile("variable color") { Image(systemName: "wifi").symbolEffect(.variableColor, isActive: isOn) }
            }
            .font(.largeTitle)
            HStack {
                tile("by layer") { Image(systemName: "plus.circle").foregroundStyle(.teal).symbolEffect(.bounce.byLayer, value: bounces) }
                tile("draw") { Image(systemName: "checkmark.rectangle").foregroundStyle(.green).symbolEffect(.drawOff.individually, isActive: bounces % 2 == 1) }
                tile("replace") { Image(systemName: bounces % 2 == 0 ? "bell" : "bell.slash").contentTransition(.symbolEffect(.replace)) }
                tile("iterative") { Image(systemName: "wifi").symbolEffect(.variableColor.iterative.reversing, isActive: isOn) }
            }
            .font(.largeTitle)
            HStack {
                tile("appears") { if bounces % 2 == 0 { Image(systemName: "folder.badge.plus").foregroundStyle(.blue).transition(.symbolEffect(.appear.up.byLayer)) } }
                tile("draws itself") { if bounces % 2 == 0 { Image(systemName: "signature").transition(.symbolEffect(.drawOn)) } }
                tile("blur") { if bounces % 2 == 0 { Text("One").transition(.blurReplace) } else { Text("Two").transition(.blurReplace) } }
            }
            .font(.title)
            Toggle("Go on", isOn: $isOn).accessibilityIdentifier("go on")
            Button("Move the symbols") { withAnimation { bounces += 1 } }.accessibilityIdentifier("bounce")
        }.padding()
    }
}
