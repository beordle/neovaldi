import CoreGraphics
import Foundation

/// What the parts of a color become: each row makes one of them of red, green, blue and opacity, and adds its last number. The parts
/// are as a display is sent them, from 0 to 1, and without the opacity in the colors.
@frozen public struct ColorMatrix: Equatable, Sendable {
    public var r1: Float = 1, r2: Float = 0, r3: Float = 0, r4: Float = 0, r5: Float = 0
    public var g1: Float = 0, g2: Float = 1, g3: Float = 0, g4: Float = 0, g5: Float = 0
    public var b1: Float = 0, b2: Float = 0, b3: Float = 1, b4: Float = 0, b5: Float = 0
    public var a1: Float = 0, a2: Float = 0, a3: Float = 0, a4: Float = 1, a5: Float = 0
    public init() {}

    var rows: [Double] { [r1, r2, r3, r4, r5, g1, g2, g3, g4, g5, b1, b2, b3, b4, b5, a1, a2, a3, a4, a5].map(Double.init) }
    var attributes: [String: AttributeValue] { self == ColorMatrix() ? [:] : ["colorMatrix": .list(rows)] }
    init(rows: [Double]) {
        let v = rows.map(Float.init)
        (r1, r2, r3, r4, r5) = (v[0], v[1], v[2], v[3], v[4])
        (g1, g2, g3, g4, g5) = (v[5], v[6], v[7], v[8], v[9])
        (b1, b2, b3, b4, b5) = (v[10], v[11], v[12], v[13], v[14])
        (a1, a2, a3, a4, a5) = (v[15], v[16], v[17], v[18], v[19])
    }
    private init(_ red: [Double], _ green: [Double], _ blue: [Double], _ alpha: [Double] = [0, 0, 0, 1, 0]) { self.init(rows: red + green + blue + alpha) }

    /// How bright red, green and blue look.
    private static let light = [0.2126, 0.7152, 0.0722]

    static func brightness(_ amount: Double) -> ColorMatrix { ColorMatrix([1, 0, 0, 0, amount], [0, 1, 0, 0, amount], [0, 0, 1, 0, amount]) }
    /// Away from the middle, or towards it.
    static func contrast(_ amount: Double) -> ColorMatrix {
        let shift = (1 - amount) / 2
        return ColorMatrix([amount, 0, 0, 0, shift], [0, amount, 0, 0, shift], [0, 0, amount, 0, shift])
    }
    /// Away from the gray that is as bright, or towards it.
    static func saturation(_ amount: Double) -> ColorMatrix {
        let gray = light.map { $0 * (1 - amount) }
        return ColorMatrix([gray[0] + amount, gray[1], gray[2], 0, 0], [gray[0], gray[1] + amount, gray[2], 0, 0], [gray[0], gray[1], gray[2] + amount, 0, 0])
    }
    static func invert(_ amount: Double) -> ColorMatrix {
        let part = 1 - 2 * amount
        return ColorMatrix([part, 0, 0, 0, amount], [0, part, 0, 0, amount], [0, 0, part, 0, amount])
    }
    /// The engine's displays are P3's, and a color is known in sRGB.
    private static func shown(_ color: Color.RGBA) -> SIMD3<Double> { _DisplayP3.fromSRGB(SIMD3(color.red, color.green, color.blue)) }
    static func multiply(_ color: Color.RGBA) -> ColorMatrix {
        let shown = shown(color)
        return ColorMatrix([shown.x, 0, 0, 0, 0], [0, shown.y, 0, 0, 0], [0, 0, shown.z, 0, 0], [0, 0, 0, color.opacity, 0])
    }
    /// Around the grays, each color staying as bright.
    static func hueRotation(_ angle: Angle) -> ColorMatrix {
        let c = cos(angle.radians), s = sin(angle.radians), l = light
        func row(_ index: Int, _ turn: [Double]) -> [Double] { (0..<3).map { l[$0] + c * (($0 == index ? 1 : 0) - l[$0]) + s * turn[$0] } + [0, 0] }
        return ColorMatrix(row(0, [-l[0], -l[1], 1 - l[2]]), row(1, [0.143, 0.140, -0.283]), row(2, [l[0] - 1, l[1], l[2]]))
    }
    /// Black, and the more of it the brighter it was.
    static let luminanceToAlpha = ColorMatrix([0, 0, 0, 0, 0], [0, 0, 0, 0, 0], [0, 0, 0, 0, 0], light + [0, 0])
    /// One color, where there was any.
    static func silhouette(_ color: Color.RGBA, isInverted: Bool = false) -> ColorMatrix {
        let shown = shown(color)
        return ColorMatrix([0, 0, 0, 0, shown.x], [0, 0, 0, 0, shown.y], [0, 0, 0, 0, shown.z], [0, 0, 0, isInverted ? -color.opacity : color.opacity, isInverted ? color.opacity : 0])
    }
    static let opaque = ColorMatrix([1, 0, 0, 0, 0], [0, 1, 0, 0, 0], [0, 0, 1, 0, 0], [0, 0, 0, 0, 1])
}
