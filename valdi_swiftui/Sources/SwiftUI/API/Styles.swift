import Foundation

/// What a style comes to in an environment.
enum Paint: Equatable {
    case color(Color.Resolved)
    case gradient([(Color.Resolved, CGFloat)], degrees: Double)

    static func == (a: Paint, b: Paint) -> Bool { a.css == b.css }
    var css: String {
        switch self {
        case .color(let color): color.css
        case .gradient(let stops, let degrees):
            "linear-gradient(\(degrees)deg, " + stops.map { "\($0.0.css) \(Double($0.1) * 100)%" }.joined(separator: ", ") + ")"
        }
    }
    var color: Color.Resolved {
        switch self {
        case .color(let color): color
        case .gradient(let stops, _): stops.first?.0 ?? .clear
        }
    }
}

public protocol ShapeStyle {
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle
}
public struct _ResolvedStyle { let paint: Paint }

public struct AnyShapeStyle: ShapeStyle {
    let style: any ShapeStyle
    public init<S: ShapeStyle>(_ style: S) { self.style = style }
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { style._resolve(in: environment) }
}

public struct Color: Hashable, Sendable, ShapeStyle, View {
    struct Resolved: Hashable, Sendable {
        var red, green, blue, opacity: Double
        static let clear = Resolved(red: 0, green: 0, blue: 0, opacity: 0)
        var css: String {
            func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
            return "rgba(\(byte(red)), \(byte(green)), \(byte(blue)), \((opacity * 1000).rounded() / 1000))"
        }
    }
    private let light, dark: Resolved

    nonisolated private init(_ light: Resolved, _ dark: Resolved) {
        self.light = light
        self.dark = dark
    }
    nonisolated private init(_ light: UInt32, _ dark: UInt32, _ opacity: (Double, Double) = (1, 1)) {
        func color(_ hex: UInt32, _ opacity: Double) -> Resolved {
            Resolved(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: opacity)
        }
        self.init(color(light, opacity.0), color(dark, opacity.1))
    }
    public enum RGBColorSpace: Hashable, Sendable { case sRGB, sRGBLinear, displayP3 }
    nonisolated public init(_ colorSpace: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) {
        let color = Resolved(red: red, green: green, blue: blue, opacity: opacity)
        self.init(color, color)
    }
    nonisolated public init(_ colorSpace: RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) {
        self.init(colorSpace, red: white, green: white, blue: white, opacity: opacity)
    }
    nonisolated public init(red: Double, green: Double, blue: Double) { self.init(.sRGB, red: red, green: green, blue: blue) }

    nonisolated func resolved(in environment: EnvironmentValues) -> Resolved { environment.colorScheme == .dark ? dark : light }
    nonisolated public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { _ResolvedStyle(paint: .color(resolved(in: environment))) }
    nonisolated public func opacity(_ opacity: Double) -> Color {
        var light = light, dark = dark
        light.opacity *= opacity
        dark.opacity *= opacity
        return Color(light, dark)
    }

    public static let clear = Color(white: 0, opacity: 0), black = Color(white: 0), white = Color(white: 1)
    // The system colors of iOS, light and dark.
    public static let red = Color(0xFF3B30, 0xFF453A), orange = Color(0xFF9500, 0xFF9F0A), yellow = Color(0xFFCC00, 0xFFD60A)
    public static let green = Color(0x34C759, 0x30D158), mint = Color(0x00C7BE, 0x63E6E2), teal = Color(0x30B0C7, 0x40C8E0)
    public static let cyan = Color(0x32ADE6, 0x64D2FF), blue = Color(0x007AFF, 0x0A84FF), indigo = Color(0x5856D6, 0x5E5CE6)
    public static let purple = Color(0xAF52DE, 0xBF5AF2), pink = Color(0xFF2D55, 0xFF375F), brown = Color(0xA2845E, 0xAC8E68)
    public static let gray = Color(0x8E8E93, 0x8E8E93)
    public static let primary = Color(0x000000, 0xFFFFFF)
    public static let secondary = Color(0x3C3C43, 0xEBEBF5, (0.6, 0.6))
    static let tertiary = Color(0x3C3C43, 0xEBEBF5, (0.3, 0.3))
    static let fill = Color(0x787880, 0x787880, (0.2, 0.36))
    static let separator = Color(0x3C3C43, 0x545458, (0.29, 0.6))
    static let groupedBackground = Color(0xF2F2F7, 0x000000), card = Color(0xFFFFFF, 0x1C1C1E), thumb = Color(0xFFFFFF, 0x636366)
    /// The tint of the environment, where nothing set one.
    public static let accentColor = blue

    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        LeafNode(view, context) { [graph = context.graph] node in
            FillItem(graph) { [unowned node] in node.view.resolved(in: node.environment) }
        }
    }
}

/// Takes all the room it is offered and fills it.
@MainActor private final class FillItem: LayoutItem {
    let color: () -> Color.Resolved
    init(_ graph: ViewGraph, _ color: @escaping () -> Color.Resolved) {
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
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { color._resolve(in: environment) }
}
extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .primary }
    public static var secondary: HierarchicalShapeStyle { .secondary }
    public static var tertiary: HierarchicalShapeStyle { .tertiary }
}
public struct TintShapeStyle: ShapeStyle, Sendable {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { (environment.tint ?? .accentColor)._resolve(in: environment) }
}
extension ShapeStyle where Self == TintShapeStyle { public static var tint: TintShapeStyle { TintShapeStyle() } }
public struct ForegroundStyle: ShapeStyle, Sendable {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        environment.foreground?._resolve(in: environment) ?? Color.primary._resolve(in: environment)
    }
}

public struct Gradient: Equatable, Sendable {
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
}
public struct LinearGradient: ShapeStyle, View, Sendable {
    let gradient: Gradient
    let startPoint, endPoint: UnitPoint
    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {
        self.gradient = gradient
        self.startPoint = startPoint
        self.endPoint = endPoint
    }
    public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
    }
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        // CSS counts its angle clockwise from "to the top".
        let degrees = atan2(Double(endPoint.x - startPoint.x), Double(startPoint.y - endPoint.y)) * 180 / .pi
        return _ResolvedStyle(paint: .gradient(gradient.stops.map { ($0.color.resolved(in: environment), $0.location) }, degrees: degrees))
    }
    public var body: some View { Rectangle().fill(self) }
}
