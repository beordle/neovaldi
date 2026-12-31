import Foundation
import UIKit

nonisolated public struct Color: Hashable, Sendable, ShapeStyle, View, CustomStringConvertible {
    /// A color as it is in an environment.
    @frozen public struct Resolved: Hashable, Sendable, ShapeStyle, Codable, CustomStringConvertible {
        /// Light is what is kept: a color brighter than white is above 1.
        public var linearRed, linearGreen, linearBlue, opacity: Float
        public init(colorSpace: RGBColorSpace = .sRGB, red: Float, green: Float, blue: Float, opacity: Float = 1) {
            let color = Color(colorSpace, red: Double(red), green: Double(green), blue: Double(blue)).light
            (linearRed, linearGreen, linearBlue, self.opacity) = (Float(_DisplayP3.light(color.red)), Float(_DisplayP3.light(color.green)), Float(_DisplayP3.light(color.blue)), opacity)
        }
        public var red: Float { get { Float(_DisplayP3.encoded(Double(linearRed))) } set { linearRed = Float(_DisplayP3.light(Double(newValue))) } }
        public var green: Float { get { Float(_DisplayP3.encoded(Double(linearGreen))) } set { linearGreen = Float(_DisplayP3.light(Double(newValue))) } }
        public var blue: Float { get { Float(_DisplayP3.encoded(Double(linearBlue))) } set { linearBlue = Float(_DisplayP3.light(Double(newValue))) } }
        public var description: String { RGBA(red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(opacity)).hex }
        public var cgColor: CGColor { CGColor(srgbRed: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(opacity)) }
        public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
            _ResolvedStyle(paint: .color(RGBA(red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(opacity))))
        }
    }
    public func resolve(in environment: EnvironmentValues) -> Resolved {
        let color = resolved(in: environment)
        return Resolved(red: Float(color.red), green: Float(color.green), blue: Float(color.blue), opacity: Float(color.opacity))
    }
    public init(_ resolved: Resolved) {
        self.init(.sRGBLinear, red: Double(resolved.linearRed), green: Double(resolved.linearGreen), blue: Double(resolved.linearBlue), opacity: Double(resolved.opacity))
    }
    public init(cgColor: CGColor) {
        let parts = cgColor.components!
        self.init(.sRGB, red: Double(parts[0]), green: Double(parts[1]), blue: Double(parts[2]), opacity: Double(parts[3]))
    }
    @available(*, deprecated) public init(_ cgColor: CGColor) { self.init(cgColor: cgColor) }
    /// Nil for a color that is not the same in the light and in the dark.
    public var cgColor: CGColor? {
        light == dark && contrasted == nil ? CGColor(srgbRed: CGFloat(light.red), green: CGFloat(light.green), blue: CGFloat(light.blue), alpha: CGFloat(light.opacity)) : nil
    }
    struct RGBA: Hashable, Sendable {
        var red, green, blue, opacity: Double
        static let clear = RGBA(red: 0, green: 0, blue: 0, opacity: 0)
        func opacity(_ opacity: Double) -> RGBA { RGBA(red: red, green: green, blue: blue, opacity: self.opacity * opacity) }
        private var brightness: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
        var isLight: Bool { brightness > 0.75 }
        /// What stands on it is light or dark for it; nil where what is behind it shows, and halfway between the two.
        var isDarkGround: Bool? { opacity < 0.9 || (0.4...0.6).contains(brightness) ? nil : brightness < 0.4 }
        /// As bright, and gray.
        var withoutHue: RGBA { RGBA(red: brightness, green: brightness, blue: brightness, opacity: opacity) }
        /// Partly another color, as the eye sees what is between the two.
        func blended(with other: RGBA, by part: Double) -> RGBA {
            let a = Oklab(self), b = Oklab(other)
            return Oklab(values: a.values + (b.values - a.values) * part).color(opacity: opacity + (other.opacity - opacity) * part)
        }
        /// Partly another color, as their light mixes.
        func lit(with other: RGBA, by part: Double) -> RGBA {
            func mix(_ a: Double, _ b: Double) -> Double { let a = _DisplayP3.light(a); return _DisplayP3.encoded(a + (_DisplayP3.light(b) - a) * part) }
            return RGBA(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue), opacity: opacity + (other.opacity - opacity) * part)
        }
        /// Partly another color.
        func mixed(with other: RGBA, by part: Double) -> RGBA {
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * part }
            return RGBA(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue), opacity: mix(opacity, other.opacity))
        }
        /// Two digits for each of red, green, blue and opacity.
        var hex: String {
            func digits(_ value: Double) -> String { let byte = Int((min(max(value, 0), 1) * 255).rounded()); return (byte < 16 ? "0" : "") + String(byte, radix: 16, uppercase: true) }
            return "#" + [red, green, blue, opacity].map(digits).joined()
        }
        /// As the engine takes it: in Display P3.
        var css: String {
            let color = _DisplayP3.fromSRGB(SIMD3(red, green, blue))
            func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
            return "rgba(\(byte(color.x)), \(byte(color.y)), \(byte(color.z)), \((opacity * 1000).rounded() / 1000))"
        }
    }
    private struct Shades: Hashable, Sendable {
        var light, dark: RGBA
        /// Where the user asked for more contrast, if it is others then.
        var contrasted: Contrasted?
        /// The tint loses its color behind a sheet.
        var isTint = false
    }
    private struct Contrasted: Hashable, Sendable { var light, dark: RGBA }
    private final class Kept: Sendable {
        let shades: Shades
        init(_ shades: Shades) { self.shades = shades }
    }
    /// Views have many colors in them, and are on the stack once for each modifier around them. So a color takes no more room than a reference.
    private var kept: Kept
    private var light: RGBA { kept.shades.light }
    private var dark: RGBA { kept.shades.dark }
    private var contrasted: Contrasted? {
        get { kept.shades.contrasted }
        set { change { $0.contrasted = newValue } }
    }
    private var isTint: Bool {
        get { kept.shades.isTint }
        set { change { $0.isTint = newValue } }
    }
    private mutating func change(_ change: (inout Shades) -> Void) {
        var shades = kept.shades
        change(&shades)
        kept = Kept(shades)
    }
    public static func == (a: Color, b: Color) -> Bool { a.kept === b.kept || a.kept.shades == b.kept.shades }
    public func hash(into hasher: inout Hasher) { hasher.combine(kept.shades) }
    /// Hue, saturation and brightness, each from 0 to 1.
    nonisolated func components(in environment: EnvironmentValues) -> (hue: Double, saturation: Double, brightness: Double, opacity: Double) {
        let color = resolved(in: environment), high = max(color.red, color.green, color.blue), range = high - min(color.red, color.green, color.blue)
        var hue = 0.0
        if range > 0 {
            switch high {
            case color.red: hue = (color.green - color.blue) / range
            case color.green: hue = (color.blue - color.red) / range + 2
            default: hue = (color.red - color.green) / range + 4
            }
        }
        return ((hue < 0 ? hue + 6 : hue) / 6, high > 0 ? range / high : 0, high, color.opacity)
    }

    nonisolated private init(_ light: RGBA, _ dark: RGBA) {
        kept = Kept(Shades(light: light, dark: dark))
    }
    nonisolated private init(_ light: UInt32, _ dark: UInt32, _ opacity: (Double, Double) = (1, 1)) {
        func color(_ hex: UInt32, _ opacity: Double) -> RGBA {
            RGBA(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: opacity)
        }
        self.init(color(light, opacity.0), color(dark, opacity.1))
    }
    /// A layer's own in a symbol of an app: of the system, or `#rrggbb`.
    nonisolated init?(ofSymbol name: String) {
        if let system = _SystemColors.all[name] { self.init(system) } else if name.hasPrefix("#"), let hex = UInt32(name.dropFirst(), radix: 16) {
            self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
        } else { return nil }
    }
    nonisolated init(_ shades: _ColorShades) {
        func color(_ shade: SIMD4<Double>) -> RGBA { RGBA(red: shade.x, green: shade.y, blue: shade.z, opacity: shade.w) }
        self.init(color(shades.light), color(shades.dark))
        let others = Contrasted(light: color(shades.contrastedLight), dark: color(shades.contrastedDark))
        if others != Contrasted(light: light, dark: dark) { contrasted = others }
    }
    nonisolated var shades: _ColorShades {
        func shade(_ color: RGBA) -> SIMD4<Double> { SIMD4(color.red, color.green, color.blue, color.opacity) }
        return _ColorShades(shade(light), shade(dark), contrastedLight: shade(contrasted?.light ?? light), contrastedDark: shade(contrasted?.dark ?? dark))
    }
    /// One of the app's catalogs. Clear if there is none of that name, which the log says.
    nonisolated public init(_ name: String, bundle: Bundle? = nil) { self.init(_AssetCatalog.of(bundle).expectedColor(name)) }
    nonisolated public init(_ resource: ColorResource) { self.init(resource._name, bundle: resource._bundle) }
    public enum RGBColorSpace: Hashable, Sendable { case sRGB, sRGBLinear, displayP3 }
    nonisolated public init(_ colorSpace: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) {
        // Kept as sRGB; a P3 color outside of it is below 0 or above 1.
        let color: RGBA
        switch colorSpace {
        case .sRGB: color = RGBA(red: red, green: green, blue: blue, opacity: opacity)
        case .sRGBLinear: color = RGBA(red: _DisplayP3.encoded(red), green: _DisplayP3.encoded(green), blue: _DisplayP3.encoded(blue), opacity: opacity)
        case .displayP3:
            let inSRGB = _DisplayP3.toSRGB(SIMD3(red, green, blue))
            color = RGBA(red: inSRGB.x, green: inSRGB.y, blue: inSRGB.z, opacity: opacity)
        }
        self.init(color, color)
    }
    nonisolated public init(_ colorSpace: RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) {
        self.init(colorSpace, red: white, green: white, blue: white, opacity: opacity)
    }
    nonisolated public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {
        func part(_ offset: Double) -> Double {
            let sector = (offset + hue * 6).truncatingRemainder(dividingBy: 6)
            return brightness * (1 - saturation * max(0, min(sector, 4 - sector, 1)))
        }
        self.init(.sRGB, red: part(5), green: part(3), blue: part(1), opacity: opacity)
    }
    nonisolated public init(red: Double, green: Double, blue: Double) { self.init(.sRGB, red: red, green: green, blue: blue) }

    nonisolated func resolved(in environment: EnvironmentValues) -> RGBA {
        let shades = environment.colorSchemeContrast == .increased ? contrasted ?? Contrasted(light: light, dark: dark) : Contrasted(light: light, dark: dark)
        var color = environment.colorScheme == .dark ? shades.dark : shades.light
        if isTint, let accent = environment.accent, !accent.isTint { color = accent.resolved(in: environment).opacity(color.opacity) }
        return isTint && environment.isTintDimmed ? color.withoutHue : color
    }
    nonisolated private var asTint: Color { var color = self; color.isTint = true; return color }
    nonisolated public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { _ResolvedStyle(paint: .color(resolved(in: environment))) }
    nonisolated public func opacity(_ opacity: Double) -> Color {
        var color = with(self) { color, _ in color.opacity(opacity) }
        color.isTint = isTint
        return color
    }
    nonisolated public func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle {
        // The levels of text are colors of their own.
        guard self == .primary, level > 0 else { return _resolve(in: environment).opacity([1, 0.5, 0.25, 0.18, 0.1][min(max(level, 0), 4)]) }
        return [Color.secondary, .tertiary, .quaternary, .quinary][min(level, 4) - 1]._resolve(in: environment)
    }
    /// Another color for that of each scheme.
    nonisolated private func with(_ other: Color, _ change: (RGBA, RGBA) -> RGBA) -> Color {
        var color = Color(change(light, other.light), change(dark, other.dark))
        if contrasted != nil || other.contrasted != nil {
            let own = contrasted ?? Contrasted(light: light, dark: dark), others = other.contrasted ?? Contrasted(light: other.light, dark: other.dark)
            color.contrasted = Contrasted(light: change(own.light, others.light), dark: change(own.dark, others.dark))
        }
        return color
    }
    nonisolated public func mix(with rhs: Color, by fraction: Double, in colorSpace: Gradient.ColorSpace = .perceptual) -> Color {
        let part = min(max(fraction, 0), 1)
        return with(rhs) { colorSpace == .perceptual ? $0.blended(with: $1, by: part) : $0.mixed(with: $1, by: part) }
    }
    /// Twice the light for each stop.
    nonisolated public func exposureAdjust(_ stops: Double) -> Color {
        let gain = pow(2, stops)
        func lit(_ value: Double) -> Double { _DisplayP3.encoded(_DisplayP3.light(value) * gain) }
        return with(self) { color, _ in RGBA(red: lit(color.red), green: lit(color.green), blue: lit(color.blue), opacity: color.opacity) }
    }
    /// The color, a little lighter at the top; from two thirds of the way on it is as it was.
    nonisolated public var gradient: AnyGradient { AnyGradient(Gradient(stops: [.init(color: lighter, location: 0), .init(color: self, location: 2.0 / 3)])) }
    nonisolated var lighter: Color {
        with(self) { color, _ in
            let shown = _DisplayP3.fromSRGB(SIMD3(color.red, color.green, color.blue)) + 0.12, lit = _DisplayP3.toSRGB(SIMD3(min(shown.x, 1), min(shown.y, 1), min(shown.z, 1)))
            return RGBA(red: lit.x, green: lit.y, blue: lit.z, opacity: color.opacity)
        }
    }

    public static let clear = Color(white: 0, opacity: 0), black = Color(white: 0), white = Color(white: 1)
    // The system colors of iOS, light and dark.
    private static func system(_ name: String) -> Color { Color(_SystemColors.all[name]!) }
    public static let red = system("systemRed"), orange = system("systemOrange"), yellow = system("systemYellow"), green = system("systemGreen"), mint = system("systemMint")
    public static let teal = system("systemTeal"), cyan = system("systemCyan"), blue = system("systemBlue"), indigo = system("systemIndigo"), purple = system("systemPurple")
    public static let pink = system("systemPink"), brown = system("systemBrown"), gray = system("systemGray")
    public static let primary = Color(0x000000, 0xFFFFFF)
    public static let secondary = Color(0x3C3C43, 0xEBEBF5, (0.6, 0.6))
    static let tertiary = Color(0x3C3C43, 0xEBEBF5, (0.3, 0.3)), quaternary = Color(0x3C3C43, 0xEBEBF5, (0.18, 0.16))
    static let quinary = Color(0x3C3C43, 0xEBEBF5, (0.1, 0.08))
    static let background = Color(0xFFFFFF, 0x000000), secondaryBackground = Color(0xF2F2F7, 0x1C1C1E), tertiaryBackground = Color(0xFFFFFF, 0x2C2C2E)
    static let fill = Color(0x787880, 0x787880, (0.2, 0.36)), secondaryFill = Color(0x787880, 0x787880, (0.16, 0.32)), quaternaryFill = Color(0x747480, 0x747480, (0.08, 0.18))
    /// Behind what is large: a search field, the segments of a picker.
    static let faintFill = Color(0x787880, 0x787880, (0.12, 0.24))
    /// Behind the chosen tab.
    static let tabThumb = Color(0x787880, 0x02070F, (0.16, 0.6))
    /// The pane of a sheet, and what stands out on it.
    static let raised = Color(0xFFFFFF, 0xFFFFFF, (0.7, 0.1))
    /// Between the rows of a list: twice or three times as thick as one that an app draws, and fainter.
    static let rowSeparator = Color(0x3C3C43, 0x545458, (0.13, 0.5))
    static let separator = Color(0x3C3C43, 0x545458, (0.29, 0.6))
    static let groupedBackground = Color(0xF2F2F7, 0x000000), card = Color(0xFFFFFF, 0x1C1C1E), boxGround = Color(0xF2F2F7, 0x1C1C1E), innerBoxGround = Color(0xFFFFFF, 0x2C2C2E), thumb = Color(0xFFFFFF, 0xFFFFFF, (1, 0.27))
    /// What `accentColor(_:)` says around the view. It is the tint as well, where nothing set one: that of the app's
    /// catalog, if it has one.
    public static let accentColor = (_AssetCatalog.main.accent.map { Color($0) } ?? blue).asTint

    public var description: String {
        for (name, color) in Self.names where self == color { return name }
        return light.hex
    }
    private static let names: [(String, Color)] = [
        ("clear", .clear), ("black", .black), ("white", .white), ("red", .red), ("orange", .orange), ("yellow", .yellow), ("green", .green), ("mint", .mint), ("teal", .teal), ("cyan", .cyan),
        ("blue", .blue), ("indigo", .indigo), ("purple", .purple), ("pink", .pink), ("brown", .brown), ("gray", .gray), ("primary", .primary), ("secondary", .secondary), ("accentColor", .accentColor),
    ]

    public var body: Never { fatalError() }
    @MainActor public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        LeafNode(view, context) { node in
            FillItem(node.graph) { [unowned node] in node.view.resolved(in: node.environment) }
        }
    }
}

/// Takes all the room it is offered and fills it.
@MainActor private final class FillItem: LayoutItem {
    let color: () -> Color.RGBA
    init(_ graph: ViewGraph, _ color: @escaping () -> Color.RGBA) {
        self.color = color
        super.init(graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        pass.add(elementID("view"), "view", frame, ["background": .string(color().css)])
    }
}

extension ShapeStyle where Self == Color {
    public static var red: Color { .red }
    public static var orange: Color { .orange }
    public static var yellow: Color { .yellow }
    public static var green: Color { .green }
    public static var mint: Color { .mint }
    public static var teal: Color { .teal }
    public static var cyan: Color { .cyan }
    public static var blue: Color { .blue }
    public static var indigo: Color { .indigo }
    public static var purple: Color { .purple }
    public static var pink: Color { .pink }
    public static var brown: Color { .brown }
    public static var gray: Color { .gray }
    public static var white: Color { .white }
    public static var black: Color { .black }
    public static var clear: Color { .clear }
}

/// A color by how bright it looks, and how far it is towards red from green and towards yellow from blue: halfway between two of
/// them lies what one takes for the middle.
struct Oklab {
    var values: SIMD3<Double>
    init(values: SIMD3<Double>) { self.values = values }
    init(_ color: Color.RGBA) {
        let r = _DisplayP3.light(color.red), g = _DisplayP3.light(color.green), b = _DisplayP3.light(color.blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        values = SIMD3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }
    func color(opacity: Double) -> Color.RGBA {
        func cube(_ x: Double) -> Double { x * x * x }
        let l = cube(values.x + 0.3963377774 * values.y + 0.2158037573 * values.z), m = cube(values.x - 0.1055613458 * values.y - 0.0638541728 * values.z)
        let s = cube(values.x - 0.0894841775 * values.y - 1.2914855480 * values.z)
        return Color.RGBA(red: _DisplayP3.encoded(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s), green: _DisplayP3.encoded(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                          blue: _DisplayP3.encoded(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s), opacity: opacity)
    }
}
