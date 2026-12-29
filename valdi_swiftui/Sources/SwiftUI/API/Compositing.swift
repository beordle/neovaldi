import CoreGraphics
import Foundation

public enum BlendMode: Hashable, Sendable {
    case normal, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight, difference, exclusion
    case hue, saturation, color, luminosity, sourceAtop, destinationOver, destinationOut, plusDarker, plusLighter
}

/// What becomes of the colors of a picture: rows for red, green, blue and alpha, each of how much of r, g, b and a goes into it,
/// and one more to add. Colors are what a display is sent, 0 to 1.
struct ColorMatrix: Equatable {
    var rows: [[Double]]
    init(_ rows: [[Double]]) { self.rows = rows }
    /// Rows for red, green and blue of what each of them takes from those three; alpha stays.
    init(colors: [[Double]], adding: Double = 0) { rows = colors.map { $0 + [0, adding] } + [[0, 0, 0, 1, 0]] }

    static let same = brightness(0)
    private static let luminance = [0.2126, 0.7152, 0.0722]
    private static func scale(_ red: Double, _ green: Double, _ blue: Double, adding: Double = 0) -> ColorMatrix {
        ColorMatrix(colors: [[red, 0, 0], [0, green, 0], [0, 0, blue]], adding: adding)
    }
    static func brightness(_ amount: Double) -> ColorMatrix { scale(1, 1, 1, adding: amount) }
    /// Away from the middle gray, or toward it, and past it for a negative amount.
    static func contrast(_ amount: Double) -> ColorMatrix { scale(amount, amount, amount, adding: 0.5 * (1 - amount)) }
    static func saturation(_ amount: Double) -> ColorMatrix {
        ColorMatrix(colors: (0..<3).map { row in (0..<3).map { luminance[$0] * (1 - amount) + (row == $0 ? amount : 0) } })
    }
    /// Turns the colors around the axis from black to white and keeps their luminance.
    static func hueRotation(_ angle: Angle) -> ColorMatrix {
        let sine = sin(angle.radians), cosine = cos(angle.radians), l = [0.213, 0.715, 0.072]
        let across = [[-l[0], -l[1], 1 - l[2]], [0.143, 0.140, -0.283], [-(1 - l[0]), l[1], l[2]]]
        return ColorMatrix(colors: (0..<3).map { row in (0..<3).map { l[$0] + cosine * ((row == $0 ? 1 : 0) - l[$0]) + sine * across[row][$0] } })
    }
    static let inverted = scale(-1, -1, -1, adding: 1)
    static func multiply(_ color: Color.RGBA) -> ColorMatrix {
        // The engine's displays are P3's, and a color is told it in sRGB.
        let shown = _DisplayP3.fromSRGB(SIMD3(color.red, color.green, color.blue))
        var matrix = scale(shown.x, shown.y, shown.z)
        matrix.rows[3][3] = color.opacity
        return matrix
    }
    static let solid = ColorMatrix([[1, 0, 0, 0, 0], [0, 1, 0, 0, 0], [0, 0, 1, 0, 0], [0, 0, 0, 0, 1]])
    static let luminanceToAlpha = ColorMatrix([[0, 0, 0, 0, 0], [0, 0, 0, 0, 0], [0, 0, 0, 0, 0], luminance + [0, 0]])
}

/// Makes one picture of the content and does something to it, or to how it comes on what is behind it.
struct CompositingModifier: PrimitiveModifier, Equatable {
    enum Effect: Equatable {
        case group, blur(CGFloat), blend(BlendMode), matrix(ColorMatrix), multiply(Color)
    }
    var effect: Effect
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { CompositingItem(self, inner, node) }
}
@MainActor private final class CompositingItem: ModifierItem<CompositingModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        func recolor(_ matrix: ColorMatrix) -> [String: AttributeValue] { matrix == .same ? [:] : ["colorMatrix": .numbers(matrix.rows.flatMap { $0 })] }
        // An effect that changes nothing needs no picture. Its element stays, as what is in it would come anew.
        let attributes: [String: AttributeValue] = switch modifier.effect {
        case .group: ["isolated": .bool(true)]
        // The engine asks how far a point spreads, which is two deviations.
        case .blur(let radius): radius > 0 ? ["contentBlur": .number(Double(radius) * 2)] : [:]
        case .blend(let mode): mode == .normal ? [:] : ["blendMode": .string("\(mode)")]
        case .matrix(let matrix): recolor(matrix)
        case .multiply(let color): recolor(.multiply(color.resolved(in: node.environment)))
        }
        wrap(frame, proposal, &pass, attributes)
    }
}

/// Leaves of the content what a view covers, as far as that is opaque.
struct MaskModifier: PrimitiveModifier {
    var mask: any View
    var alignment: Alignment
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { MaskItem(self, inner, node) }
}
@MainActor private final class MaskItem: ModifierItem<MaskModifier> {
    private let side = SideView()
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let whole = CGRect(origin: .zero, size: frame.size)
        pass.add(elementID("view"), "view", frame, ["isolated": .bool(true)]) { inside in
            inner.render(whole, proposal, &inside)
            // It is seen only by what it leaves: it is neither touched nor read.
            inside.add(elementID("mask"), "view", whole, ["blendMode": .string("destinationIn"), "touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored")]) { mask in
                side.render(modifier.mask, modifier.alignment, node, version: node.evaluations, in: whole, &mask)
            }
        }
    }
    override func unmount() { side.unmount() }
}

extension View {
    nonisolated public func mask<Mask: View>(alignment: Alignment = .center, @ViewBuilder _ mask: () -> Mask) -> some View { modifier(MaskModifier(mask: mask(), alignment: alignment)) }
    nonisolated public func mask<Mask: View>(_ mask: Mask) -> some View { modifier(MaskModifier(mask: mask, alignment: .center)) }
    nonisolated public func blendMode(_ blendMode: BlendMode) -> some View { compositing(.blend(blendMode)) }
    nonisolated public func compositingGroup() -> some View { compositing(.group) }
    /// Where `opaque`, the edge does not fade: the picture ends at the frame, as solid there as in the middle.
    @ViewBuilder nonisolated public func blur(radius: CGFloat, opaque: Bool = false) -> some View {
        if opaque { compositing(.blur(radius)).compositing(.matrix(.solid)).mask { Rectangle() } } else { compositing(.blur(radius)) }
    }
    nonisolated public func brightness(_ amount: Double) -> some View { compositing(.matrix(.brightness(amount))) }
    nonisolated public func contrast(_ amount: Double) -> some View { compositing(.matrix(.contrast(amount))) }
    nonisolated public func saturation(_ amount: Double) -> some View { compositing(.matrix(.saturation(amount))) }
    nonisolated public func grayscale(_ amount: Double) -> some View { compositing(.matrix(.saturation(1 - amount))) }
    nonisolated public func hueRotation(_ angle: Angle) -> some View { compositing(.matrix(.hueRotation(angle))) }
    nonisolated public func colorInvert() -> some View { compositing(.matrix(.inverted)) }
    nonisolated public func colorMultiply(_ color: Color) -> some View { compositing(.multiply(color)) }
    nonisolated public func luminanceToAlpha() -> some View { compositing(.matrix(.luminanceToAlpha)) }
    nonisolated private func compositing(_ effect: CompositingModifier.Effect) -> some View { modifier(CompositingModifier(effect: effect)) }
}
