import Foundation

/// What a style comes to in an environment.
enum Paint: Equatable {
    /// Which way the colors go.
    enum Direction: Equatable {
        /// Clockwise from "to the top".
        case along(degrees: Double)
        /// Around the middle, clockwise from the right.
        case around(degrees: Double)
    }
    struct Stop: Equatable {
        var color: Color.RGBA
        var location: CGFloat
    }
    case color(Color.RGBA)
    case gradient([Stop], Direction)
    case glass(GlassPaint)

    /// A color or a gradient, as the engine's attributes take it.
    var css: String {
        guard case .gradient(let stops, let direction) = self else { return color.css }
        let list = stops.map { "\($0.color.css) \(Double($0.location) * 100)%" }.joined(separator: ", ")
        func turn(_ degrees: Double) -> Double { (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) }
        switch direction {
        case .along(let degrees):
            // The engine counts from "to the bottom", and knows eight directions.
            return "linear-gradient(\(turn(((degrees - 180) / 45).rounded() * 45))deg, \(list))"
        case .around(let degrees): return "conic-gradient(from \(turn(degrees + 90))deg, \(list))"
        }
    }
    /// One color for what can take no more.
    var color: Color.RGBA {
        switch self {
        case .color(let color): color
        case .gradient(let stops, _): stops.first?.color ?? .clear
        case .glass(let glass): glass.tint
        }
    }
    func opacity(_ opacity: Double) -> Paint {
        switch self {
        case .color(let color): return .color(color.opacity(opacity))
        case .gradient(let stops, let direction): return .gradient(stops.map { Stop(color: $0.color.opacity(opacity), location: $0.location) }, direction)
        case .glass(var glass):
            glass.opacity *= opacity
            return .glass(glass)
        }
    }
}

public protocol ShapeStyle: Sendable {
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle
}
public struct _ResolvedStyle { let paint: Paint }
extension ShapeStyle {
    public func opacity(_ opacity: Double) -> some ShapeStyle { FadedStyle(style: self, opacity: opacity) }
}
private struct FadedStyle<Style: ShapeStyle>: ShapeStyle {
    let style: Style
    let opacity: Double
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { _ResolvedStyle(paint: style._resolve(in: environment).paint.opacity(opacity)) }
}

public struct AnyShapeStyle: ShapeStyle {
    let style: any ShapeStyle
    public init<S: ShapeStyle>(_ style: S) { self.style = style }
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { style._resolve(in: environment) }
}

public struct Color: Hashable, Sendable, ShapeStyle, View {
    /// A color as it is in an environment.
    public struct Resolved: Hashable, Sendable {
        public var red, green, blue, opacity: Float
        public init(red: Float, green: Float, blue: Float, opacity: Float = 1) {
            (self.red, self.green, self.blue, self.opacity) = (red, green, blue, opacity)
        }
    }
    public func resolve(in environment: EnvironmentValues) -> Resolved {
        let color = resolved(in: environment)
        return Resolved(red: Float(color.red), green: Float(color.green), blue: Float(color.blue), opacity: Float(color.opacity))
    }
    public init(_ resolved: Resolved) {
        self.init(.sRGB, red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue), opacity: Double(resolved.opacity))
    }
    struct RGBA: Hashable, Sendable {
        var red, green, blue, opacity: Double
        static let clear = RGBA(red: 0, green: 0, blue: 0, opacity: 0)
        func opacity(_ opacity: Double) -> RGBA { RGBA(red: red, green: green, blue: blue, opacity: self.opacity * opacity) }
        private var brightness: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
        var isLight: Bool { brightness > 0.75 }
        /// As bright, and gray.
        var withoutHue: RGBA { RGBA(red: brightness, green: brightness, blue: brightness, opacity: opacity) }
        /// Partly another color.
        func mixed(with other: RGBA, by part: Double) -> RGBA {
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * part }
            return RGBA(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue), opacity: mix(opacity, other.opacity))
        }
        var css: String {
            func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
            return "rgba(\(byte(red)), \(byte(green)), \(byte(blue)), \((opacity * 1000).rounded() / 1000))"
        }
    }
    private let light, dark: RGBA
    /// The tint loses its color behind a sheet.
    private var isTint = false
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
        self.light = light
        self.dark = dark
    }
    nonisolated private init(_ light: UInt32, _ dark: UInt32, _ opacity: (Double, Double) = (1, 1)) {
        func color(_ hex: UInt32, _ opacity: Double) -> RGBA {
            RGBA(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: opacity)
        }
        self.init(color(light, opacity.0), color(dark, opacity.1))
    }
    public enum RGBColorSpace: Hashable, Sendable { case sRGB, sRGBLinear, displayP3 }
    nonisolated public init(_ colorSpace: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) {
        // Kept as sRGB, which is what the engine is told. A P3 color outside of it goes to its edge.
        func encode(_ value: Double) -> Double { value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055 }
        func decode(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        let color: RGBA
        switch colorSpace {
        case .sRGB: color = RGBA(red: red, green: green, blue: blue, opacity: opacity)
        case .sRGBLinear: color = RGBA(red: encode(red), green: encode(green), blue: encode(blue), opacity: opacity)
        case .displayP3:
            let r = decode(red), g = decode(green), b = decode(blue)
            color = RGBA(red: encode(1.2249 * r - 0.2247 * g), green: encode(-0.0420 * r + 1.0419 * g),
                             blue: encode(-0.0197 * r - 0.0786 * g + 1.0979 * b), opacity: opacity)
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
        let color = environment.colorScheme == .dark ? dark : light
        return isTint && environment.isTintDimmed ? color.withoutHue : color
    }
    nonisolated private var asTint: Color { var color = self; color.isTint = true; return color }
    nonisolated public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { _ResolvedStyle(paint: .color(resolved(in: environment))) }
    nonisolated public func opacity(_ opacity: Double) -> Color {
        var color = Color(light.opacity(opacity), dark.opacity(opacity))
        color.isTint = isTint
        return color
    }
    /// The color, a little lighter at the top.
    nonisolated public var gradient: AnyGradient { AnyGradient(color: self) }
    nonisolated var lighter: Color {
        func lighten(_ color: RGBA) -> RGBA { color.mixed(with: RGBA(red: 1, green: 1, blue: 1, opacity: color.opacity), by: 0.22) }
        return Color(lighten(light), lighten(dark))
    }

    public static let clear = Color(white: 0, opacity: 0), black = Color(white: 0), white = Color(white: 1)
    // The system colors of iOS, light and dark.
    public static let red = Color(0xFF383C, 0xFF4245), orange = Color(0xFF8D28, 0xFF9230), yellow = Color(0xFFCC00, 0xFFD600)
    public static let green = Color(0x34C759, 0x30D158), mint = Color(0x00C8B3, 0x00DAC3), teal = Color(0x00C3D0, 0x00D2E0)
    public static let cyan = Color(0x00C0E8, 0x3CD3FE), blue = Color(0x0088FF, 0x0091FF), indigo = Color(0x6155F5, 0x6D7CFF)
    public static let purple = Color(0xCB30E0, 0xDB34F2), pink = Color(0xFF2D55, 0xFF375F), brown = Color(0xAC7F5E, 0xB78A66)
    public static let gray = Color(0x8E8E93, 0x8E8E93)
    public static let primary = Color(0x000000, 0xFFFFFF)
    public static let secondary = Color(0x3C3C43, 0xEBEBF5, (0.6, 0.6))
    static let tertiary = Color(0x3C3C43, 0xEBEBF5, (0.3, 0.3)), quaternary = Color(0x3C3C43, 0xEBEBF5, (0.18, 0.16))
    static let background = Color(0xFFFFFF, 0x000000)
    static let fill = Color(0x787880, 0x787880, (0.2, 0.36))
    /// Behind the chosen tab.
    static let tabThumb = Color(0x787880, 0x000000, (0.16, 0.55))
    /// The pane of a sheet, and what stands out on it.
    static let sheet = Color(0xF7F7FA, 0x2C2D31), raised = Color(0xFFFFFF, 0xFFFFFF, (0.7, 0.1))
    static let separator = Color(0x3C3C43, 0x545458, (0.29, 0.6))
    static let groupedBackground = Color(0xF2F2F7, 0x000000), card = Color(0xFFFFFF, 0x1C1C1E), thumb = Color(0xFFFFFF, 0x636366)
    /// The tint of the environment, where nothing set one.
    public static let accentColor = blue.asTint

    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        LeafNode(view, context) { [graph = context.graph] node in
            FillItem(graph) { [unowned node] in node.view.resolved(in: node.environment) }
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

/// The levels of the foreground: `.primary`, `.secondary`, …
public struct HierarchicalShapeStyle: ShapeStyle, Sendable {
    let color: Color
    public static let primary = HierarchicalShapeStyle(color: .primary)
    public static let secondary = HierarchicalShapeStyle(color: .secondary)
    public static let tertiary = HierarchicalShapeStyle(color: .tertiary)
    public static let quaternary = HierarchicalShapeStyle(color: .quaternary)
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { color._resolve(in: environment) }
}
extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .primary }
    public static var secondary: HierarchicalShapeStyle { .secondary }
    public static var tertiary: HierarchicalShapeStyle { .tertiary }
    public static var quaternary: HierarchicalShapeStyle { .quaternary }
}
/// What lies behind everything.
public struct BackgroundStyle: ShapeStyle {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { Color.background._resolve(in: environment) }
}
extension ShapeStyle where Self == BackgroundStyle { public static var background: BackgroundStyle { BackgroundStyle() } }
public struct TintShapeStyle: ShapeStyle, Sendable {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        var style = environment.tint?._resolve(in: environment) ?? Color.accentColor._resolve(in: environment)
        if environment.isTintDimmed, case .color(let color) = style.paint { style = _ResolvedStyle(paint: .color(color.withoutHue)) }
        return style
    }
}
extension ShapeStyle where Self == TintShapeStyle { public static var tint: TintShapeStyle { TintShapeStyle() } }
public struct ForegroundStyle: ShapeStyle, Sendable {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        environment.foreground?._resolve(in: environment) ?? Color.primary._resolve(in: environment)
    }
}

extension ShapeStyle where Self == ForegroundStyle { public static var foreground: ForegroundStyle { ForegroundStyle() } }

/// Its colors from the top to the bottom, where nothing says another way.
public struct Gradient: ShapeStyle, Equatable {
    public struct Stop: Equatable, Sendable {
        public var color: Color
        public var location: CGFloat
        public init(color: Color, location: CGFloat) {
            self.color = color
            self.location = location
        }
    }
    public var stops: [Stop]
    public init(stops: [Stop]) { self.stops = stops }
    public init(colors: [Color]) {
        stops = colors.enumerated().map { Stop(color: $1, location: colors.count > 1 ? CGFloat($0) / CGFloat(colors.count - 1) : 0) }
    }
    func resolved(in environment: EnvironmentValues) -> [Paint.Stop] { stops.map { Paint.Stop(color: $0.color.resolved(in: environment), location: $0.location) } }
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { _ResolvedStyle(paint: .gradient(resolved(in: environment), .along(degrees: 180))) }
}
public struct AnyGradient: ShapeStyle, Hashable {
    let color: Color
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { Gradient(colors: [color.lighter, color])._resolve(in: environment) }
}

/// Goes from one side or corner to another: whichever of the eight directions is the nearest to that from start to end.
public struct LinearGradient: ShapeStyle, View {
    let gradient: Gradient
    let startPoint, endPoint: UnitPoint
    nonisolated public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {
        self.gradient = gradient
        self.startPoint = startPoint
        self.endPoint = endPoint
    }
    nonisolated public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
    }
    nonisolated public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
    }
    nonisolated public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        let degrees = atan2(Double(endPoint.x - startPoint.x), Double(startPoint.y - endPoint.y)) * 180 / .pi
        return _ResolvedStyle(paint: .gradient(gradient.resolved(in: environment), .along(degrees: degrees)))
    }
    public var body: some View { Rectangle().fill(self) }
}

/// Goes around the middle of what it fills. Around another point the engine has none, so only the middle is offered.
public struct AngularGradient: ShapeStyle, View {
    let gradient: Gradient
    let start, end: Angle
    nonisolated public init(gradient: Gradient, center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .zero) {
        precondition(center == .center, "An angular gradient goes around the center")
        self.gradient = gradient
        start = startAngle
        end = endAngle
    }
    nonisolated public init(colors: [Color], center: UnitPoint, startAngle: Angle, endAngle: Angle) {
        self.init(gradient: Gradient(colors: colors), center: center, startAngle: startAngle, endAngle: endAngle)
    }
    nonisolated public init(gradient: Gradient, center: UnitPoint, angle: Angle = .zero) {
        self.init(gradient: gradient, center: center, startAngle: angle, endAngle: Angle(radians: angle.radians + 2 * .pi))
    }
    nonisolated public init(colors: [Color], center: UnitPoint, angle: Angle = .zero) {
        self.init(gradient: Gradient(colors: colors), center: center, angle: angle)
    }
    nonisolated public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        // What a part of a turn leaves free takes the nearer end's color.
        let part = min(max((end.radians - start.radians) / (2 * .pi), 0), 1)
        var stops = gradient.resolved(in: environment).map { Paint.Stop(color: $0.color, location: $0.location * CGFloat(part)) }
        if part < 1, let first = stops.first, let last = stops.last {
            let middle = CGFloat(part + 1) / 2
            stops += [Paint.Stop(color: last.color, location: middle), Paint.Stop(color: first.color, location: middle)]
        }
        return _ResolvedStyle(paint: .gradient(stops, .around(degrees: start.degrees)))
    }
    public var body: some View { Rectangle().fill(self) }
}
