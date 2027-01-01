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
    /// Symbols of waves, bars, dots or rays show as many of them as the value says; others are drawn whole.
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
/// The parts of a symbol that show a value one after another, and what is always drawn of it.
///
/// The name of a symbol says that it has them, and the drawing which they are: its waves, bars, dots or rays are the pieces of it that are made alike.
/// So each symbol of such a name has them, whatever else there is of it.
struct SymbolSeries {
    /// Pieces that are lit together, from the first that is on to the last. `isInside` is one that is seen in a body, which is left out there.
    struct Step: Equatable { var outline: String, isFilled = false, isInside = false }
    var steps: [Step]
    /// What is always drawn.
    var rest: SymbolDrawing.Parts

    private enum Kind { case waves, bars, dots, rays }
    private static let words: [String: Kind] = ["wave": .waves, "waves": .waves, "radiowaves": .waves, "wifi": .waves, "rainbow": .waves,
                                                "bar": .bars, "bars": .bars, "cellularbars": .bars, "waveform": .bars, "ellipsis": .dots, "rays": .rays]
    private static let kinds: [String: Kind] = SymbolDrawing.icons.reduce(into: [:]) { kinds, entry in
        for word in entry.key.split(separator: ".") { if let kind = words[String(word)] { kinds[entry.value] = kind } }
    }
    private static let grid = CGRect(x: 0, y: 0, width: 24, height: 24)

    init?(_ symbol: SymbolDrawing) {
        // What is struck out shows nothing.
        guard !symbol.isSlashed, let kind = Self.kinds[symbol.icon], let outline = SymbolDrawing.outline(of: symbol.icon) else { return nil }
        guard symbol.isFilled, symbol.plate == nil else {
            guard let (steps, rest) = Self.split(outline, kind) else { return nil }
            (self.steps, self.rest) = (steps.map { Step(outline: $0) }, .init(lines: rest))
            if kind == .waves { takeSource() }
            return
        }
        rest = SymbolDrawing.parts(of: symbol.icon, outline)
        for (place, isFilled, isInside) in Self.places {
            guard let (steps, other) = Self.split(rest[keyPath: place], kind) else { continue }
            rest[keyPath: place] = other
            self.steps = steps.map { Step(outline: $0, isFilled: isFilled, isInside: isInside) }
            if kind == .waves { takeSource() }
            return
        }
        return nil
    }
    /// A dot that is all there is besides the waves is where they come from: the first of them.
    private mutating func takeSource() {
        for (place, isFilled, isInside) in Self.places where rest[keyPath: place].hasPrefix("O") {
            let dot = rest[keyPath: place].trimmingCharacters(in: .whitespaces)
            guard SymbolDrawing.pieces(dot).count == 1, SymbolDrawing.path(dot, in: Self.grid).boundingRect.width < 4 else { continue }
            var others = rest
            others[keyPath: place] = ""
            guard Self.places.allSatisfy({ others[keyPath: $0.0].allSatisfy(\.isWhitespace) }) else { return }
            steps.insert(Step(outline: dot, isFilled: isFilled, isInside: isInside), at: 0)
            rest = others
        }
    }
    /// Where a drawing has its pieces, and how those are drawn.
    private static var places: [(WritableKeyPath<SymbolDrawing.Parts, String>, isFilled: Bool, isInside: Bool)] { [(\.lines, false, false), (\.filled, true, false), (\.onTop, false, true), (\.cut, true, true)] }
    /// The pieces of an outline that are made alike as this kind is, in their order, and the others.
    private static func split(_ outline: String, _ kind: Kind) -> (steps: [String], rest: String)? {
        struct Piece { let outline: String, made: String, box: CGRect }
        let all = SymbolDrawing.pieces(outline).map { Piece(outline: $0, made: $0.filter(\.isLetter), box: SymbolDrawing.path($0, in: grid).boundingRect) }
        let bodies = all.filter { $0.made.hasSuffix("Z") }.map { SymbolDrawing.path($0.outline, in: grid) }
        func isOne(_ piece: Piece) -> Bool {
            switch kind {
            case .waves: piece.made.hasPrefix("M") && !piece.made.hasSuffix("Z") && piece.made.contains { "QC".contains($0) }
            case .bars: piece.made == "R" || piece.made == "ML"
            case .dots: piece.made == "O"
            // They go out from what they are around: a line in that is none.
            case .rays: piece.made == "ML" && !bodies.contains { $0.contains(CGPoint(x: piece.box.midX, y: piece.box.midY)) }
            }
        }
        let alike = Dictionary(grouping: all.filter(isOne), by: \.made).values.max { ($0.count, $0[0].made) < ($1.count, $1[0].made) } ?? []
        // One wave is a wave. A single bar, dot or line may be anything.
        guard alike.count >= (kind == .waves ? 1 : 3) else { return nil }
        var steps: [[Piece]]
        switch kind {
        case .waves:
            // They are the larger the farther they have come; those as large at the same height are one, to either side.
            steps = []
            for piece in alike.sorted(by: { ($0.box.width + $0.box.height, $0.box.minY) < ($1.box.width + $1.box.height, $1.box.minY) }) {
                if let last = steps.last?.last, abs(last.box.width - piece.box.width) + abs(last.box.height - piece.box.height) + abs(last.box.midY - piece.box.midY) < 0.4 { steps[steps.count - 1].append(piece) } else { steps.append([piece]) }
            }
        case .bars, .dots:
            // In a row as one reads it, or from the top.
            let middles = alike.map(\.box.midX), isRow = middles.max()! - middles.min()! > alike.map(\.box.midY).max()! - alike.map(\.box.midY).min()!
            steps = alike.sorted { isRow ? $0.box.midX < $1.box.midX : $0.box.midY < $1.box.midY }.map { [$0] }
        case .rays:
            // Around their middle, from the top as a clock runs.
            let whole = alike.reduce(CGRect.null) { $0.union($1.box) }
            func turn(_ piece: Piece) -> CGFloat { let turn = atan2(piece.box.midX - whole.midX, whole.midY - piece.box.midY); return turn < -0.05 ? turn + 2 * .pi : turn }
            steps = alike.sorted { turn($0) < turn($1) }.map { [$0] }
        }
        // What is drawn in the middle of one belongs to it, such as a dot within a dot.
        var rest = all.filter { piece in !alike.contains { $0.outline == piece.outline } }
        if kind == .dots {
            for index in steps.indices {
                let box = steps[index][0].box, inside = rest.filter { abs($0.box.midX - box.midX) + abs($0.box.midY - box.midY) < 0.2 }
                steps[index] += inside
                rest.removeAll { piece in inside.contains { $0.outline == piece.outline } }
            }
        }
        return (steps.map { $0.map(\.outline).joined(separator: " ") }, rest.map(\.outline).joined(separator: " "))
    }
}
extension SymbolDrawing { var series: SymbolSeries? { SymbolSeries(self) } }
