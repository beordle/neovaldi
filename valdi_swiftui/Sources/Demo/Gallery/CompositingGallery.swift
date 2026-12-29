import SwiftUI

/// What is done to a picture of a view: tools/compositing.mjs reckons each color itself and compares.
struct CompositingGallery: View {
    static let colors: [Color] = [0xFF3B30, 0xFFCC00, 0x34C759, 0x007AFF, 0x808080, 0xE0E0E0].map { hex in
        Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let orange = Color(red: 1, green: 149 / 255, blue: 0), violet = Color(red: 88 / 255, green: 86 / 255, blue: 214 / 255)
    static let modes: [BlendMode] = [.normal, .multiply, .screen, .overlay, .darken, .lighten, .colorDodge, .colorBurn, .softLight, .hardLight, .difference,
                                     .exclusion, .hue, .saturation, .color, .luminosity, .sourceAtop, .destinationOver, .destinationOut, .plusDarker, .plusLighter]

    private var swatches: some View { HStack(spacing: 0) { ForEach(Self.colors.indices, id: \.self) { Self.colors[$0] } } }
    private func named(_ name: String, _ view: some View) -> some View { view.frame(width: 84, height: 24).accessibilityElement().accessibilityIdentifier(name) }

    var body: some View {
        let columns = [GridItem](repeating: GridItem(.fixed(84), spacing: 6), count: 4)
        ZStack(alignment: .top) {
            Color(white: 0.1).ignoresSafeArea()
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Self.modes, id: \.self) { mode in
                    named("\(mode)", ZStack { swatches; VStack(spacing: 0) { Self.orange; Self.violet.opacity(0.5) }.padding(.vertical, 6).blendMode(mode) }.compositingGroup())
                }
                named("brightness", swatches.brightness(0.2))
                named("contrast", swatches.contrast(0.5))
                named("more saturation", swatches.saturation(1.5))
                named("grayscale", swatches.grayscale(0.99))
                named("hueRotation", swatches.hueRotation(.degrees(90)))
                named("colorInvert", swatches.colorInvert())
                named("colorMultiply", swatches.colorMultiply(Self.orange))
                named("luminanceToAlpha", swatches.luminanceToAlpha())
                named("mask", swatches.mask { HStack(spacing: 0) { Color.black; Color.black.opacity(0.5); Color.clear } })
                named("no mask", swatches.mask { Color.black.opacity(0) })
                named("nested", swatches.mask { Circle().mask(alignment: .leading) { Color.black.frame(width: 12) } }.opacity(0.5))
                named("blur", swatches.blur(radius: 4))
                named("blur opaque", swatches.blur(radius: 4, opaque: true))
                named("text", Text("Mask").font(.system(size: 22, weight: .bold)).foregroundStyle(.clear).overlay { swatches.mask { Text("Mask").font(.system(size: 22, weight: .bold)) } })
                named("glass", Text("玻璃").frame(width: 84, height: 24).glassEffect().saturation(0))
            }
            .frame(width: 354).padding(.top, 16)
            HStack(spacing: 50) {
                ForEach([2, 8, 20], id: \.self) { radius in
                    Color.white.frame(width: 60, height: 60).blur(radius: CGFloat(radius)).accessibilityElement().accessibilityIdentifier("blur \(radius)")
                }
            }
            .padding(.top, 360)
        }
        .preferredColorScheme(.dark)
    }
}
