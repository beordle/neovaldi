import SwiftUI

/// What tools/looks.mjs measures: materials and controls over plain colors, which is where their
/// numbers were read off a phone.
struct LooksView: View {
    static let isAskedFor = ProcessInfo.processInfo.arguments.contains("--looks")
    @State private var choice = 0

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                Color.clear.frame(width: 300, height: 44).glassEffect(.regular, in: Capsule()).accessibilityIdentifier("glass on black")
                Color.clear.frame(width: 300, height: 44).glassEffect(.regular, in: Capsule()).accessibilityIdentifier("glass on gray")
                    .padding(16).background(Color(red: 17 / 255, green: 18 / 255, blue: 23 / 255))
                Picker("", selection: $choice) { Text(verbatim: " ").tag(0); Text(verbatim: " ").tag(1) }
                    .pickerStyle(.segmented).frame(width: 300).accessibilityIdentifier("segments")
                Color.blue.frame(width: 300, height: 20).accessibilityIdentifier("blue")
                Divider().frame(width: 300).padding(.vertical, 8).background(Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)).accessibilityIdentifier("divider")
                Image(systemName: "plus").font(.system(size: 40, weight: .semibold)).accessibilityIdentifier("plus")
            }
            .padding(.top, 16)
        }
        .preferredColorScheme(.dark)
    }
}
