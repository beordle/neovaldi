import Foundation

/// With how many colors a symbol is drawn, and which.
public struct SymbolRenderingMode: Sendable, Equatable {
    private let number: Int
    public static let monochrome = SymbolRenderingMode(number: 0), multicolor = SymbolRenderingMode(number: 1)
    public static let hierarchical = SymbolRenderingMode(number: 2), palette = SymbolRenderingMode(number: 3)
}
/// How the layers of a symbol show a value from 0 to 1.
public struct SymbolVariableValueMode: Sendable, Equatable {
    private let number: Int
    /// A layer is on or off.
    public static let color = SymbolVariableValueMode(number: 0)
    /// A layer is drawn as far as the value has come.
    public static let draw = SymbolVariableValueMode(number: 1)
}
public struct SymbolColorRenderingMode: Sendable, Equatable {
    private let number: Int
    public static let flat = SymbolColorRenderingMode(number: 0), gradient = SymbolColorRenderingMode(number: 1)
}
private enum RenderingModeKey: EnvironmentKey { static let defaultValue: SymbolRenderingMode? = nil }
private enum VariableValueModeKey: EnvironmentKey { static let defaultValue: SymbolVariableValueMode? = nil }
private enum ColorRenderingModeKey: EnvironmentKey { static let defaultValue: SymbolColorRenderingMode? = nil }
extension EnvironmentValues {
    public var symbolRenderingMode: SymbolRenderingMode? { get { self[RenderingModeKey.self] } set { self[RenderingModeKey.self] = newValue } }
    public var symbolVariableValueMode: SymbolVariableValueMode? { get { self[VariableValueModeKey.self] } set { self[VariableValueModeKey.self] = newValue } }
    public var symbolColorRenderingMode: SymbolColorRenderingMode? { get { self[ColorRenderingModeKey.self] } set { self[ColorRenderingModeKey.self] = newValue } }
}
extension View {
    nonisolated public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> some View { environment(\.symbolRenderingMode, mode) }
    nonisolated public func symbolVariableValueMode(_ mode: SymbolVariableValueMode?) -> some View { environment(\.symbolVariableValueMode, mode) }
    nonisolated public func symbolColorRenderingMode(_ mode: SymbolColorRenderingMode?) -> some View { environment(\.symbolColorRenderingMode, mode) }
}
/// What an image says of its own symbol.
struct SymbolStyle: Equatable {
    var rendering: SymbolRenderingMode?
    var variableValue: SymbolVariableValueMode?
    var color: SymbolColorRenderingMode?
    var value: Double?
}
extension Image {
    nonisolated public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> Image { var image = self; image.symbolStyle.rendering = mode; return image }
    nonisolated public func symbolVariableValueMode(_ mode: SymbolVariableValueMode?) -> Image { var image = self; image.symbolStyle.variableValue = mode; return image }
    nonisolated public func symbolColorRenderingMode(_ mode: SymbolColorRenderingMode?) -> Image { var image = self; image.symbolStyle.color = mode; return image }
    /// Symbols that show waves show as many of them as the value says; others are drawn whole.
    nonisolated public init(systemName: String, variableValue: Double?) {
        self.init(systemName: systemName)
        symbolStyle.value = variableValue
    }
}

/// What the layers of a symbol are drawn with: the first is the sign itself, the second what it stands on.
struct SymbolLayers {
    let environment: EnvironmentValues
    let mode: SymbolRenderingMode
    private let isGradient: Bool
    private let own: [Color?]
    init(_ symbol: SymbolDrawing, _ style: SymbolStyle, _ environment: EnvironmentValues) { self.init(Self.colors(of: symbol), style, environment) }
    /// `colors` are those that the layers have of their own; one that has none is in the style around.
    init(_ colors: [Color?], _ style: SymbolStyle, _ environment: EnvironmentValues) {
        self.environment = environment
        mode = style.rendering ?? environment.symbolRenderingMode ?? .monochrome
        isGradient = (style.color ?? environment.symbolColorRenderingMode) == .gradient
        own = mode == .multicolor && colors.contains { $0 != nil } ? colors : []
    }
    /// Whether what stands on something is drawn over it, and is no hole in it.
    var areApart: Bool { mode == .palette || mode == .hierarchical || own.count > 1 }

    /// Of a layer that is not on.
    static let off = -1
    subscript(layer: Int) -> _ResolvedStyle {
        var style: _ResolvedStyle
        if layer == Self.off { return ForegroundStyle()._level(2, in: environment) }
        if own.indices.contains(layer) { style = own[layer]?._resolve(in: environment) ?? ForegroundStyle()._resolve(in: environment) }
        else { style = areApart ? ForegroundStyle()._level(layer, in: environment) : own.first??._resolve(in: environment) ?? ForegroundStyle()._resolve(in: environment) }
        if isGradient, case .color(let color) = style.paint {
            let light = color.mixed(with: Color.RGBA(red: 1, green: 1, blue: 1, opacity: color.opacity), by: 0.35)
            style.paint = .gradient(GradientPaint(stops: [.init(color: light, location: 0), .init(color: color, location: 1)], kind: .linear(.top, .bottom)))
        }
        return style
    }
    /// The colors of signs that have some of their own, as on the road: of the sign, and of what it stands on.
    private static func colors(of symbol: SymbolDrawing) -> [Color] {
        switch (symbol.icon, symbol.isFilled, symbol.plate) {
        case ("warning", true, nil): [.white, .yellow]
        case ("octagon", true, nil), ("octagonClose", true, nil): [.white, .red]
        case ("shieldCheck", true, nil), ("seal", true, nil): [.white, .green]
        case ("check", true, _?): [.white, .green]
        case ("close", true, _?), ("minus", true, _?): [.white, .red]
        case ("plus", true, _?): [.white, .green]
        case ("sun", _, nil), ("star", true, nil), ("bolt", true, nil), ("bulb", true, nil): [.yellow]
        case ("heart", true, nil), ("trash", _, nil), ("record", _, nil): [.red]
        case ("flame", _, nil): [.orange]
        case ("drop", true, nil), ("snowflake", _, nil), ("folder", true, nil): [.cyan]
        default: []
        }
    }
}
extension SymbolDrawing {
    /// The parts of a symbol that can show a value, from the first that is on to the last.
    var steps: [String]? {
        guard ["wifi", "waveform", "antenna"].contains(icon), !isFilled, plate == nil, !isSlashed, let outline = iconOutlines[icon] else { return nil }
        let grid = CGRect(x: 0, y: 0, width: 24, height: 24)
        var parts: [String] = []
        for token in outline.split(separator: " ") {
            if "MOR".contains(token.first!) || parts.isEmpty { parts.append(String(token)) } else { parts[parts.count - 1] += " " + token }
        }
        // Waves go outwards, and those of a sound to the right.
        func order(_ part: String) -> CGFloat { let box = Self.path(part, in: grid).boundingRect; return icon == "waveform" ? box.midX : max(abs(box.maxX - 12), abs(box.minX - 12)) }
        return parts.sorted { order($0) < order($1) }.reduce(into: []) { steps, part in
            // What is as far out on the other side is the same wave.
            if icon == "antenna", let last = steps.last, abs(order(last) - order(part)) < 0.2 { steps[steps.count - 1] += " " + part } else { steps.append(part) }
        }
    }
}
