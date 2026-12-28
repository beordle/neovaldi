import Foundation

public struct Font: Hashable, Sendable {
    public enum Weight: Int, Hashable, Sendable { case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black }
    public enum Design: Hashable, Sendable { case `default`, monospaced, rounded, serif }
    public enum TextStyle: CaseIterable, Hashable, Sendable {
        case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2
    }
    var size: CGFloat
    var weight = Weight.regular
    var isItalic = false

    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { Font(size: size, weight: weight ?? .regular) }
    /// The sizes of iOS at the default text size.
    public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font {
        var font: Font
        switch style {
        case .largeTitle: font = Font(size: 34)
        case .title: font = Font(size: 28)
        case .title2: font = Font(size: 22)
        case .title3: font = Font(size: 20)
        case .headline: font = Font(size: 17, weight: .semibold)
        case .subheadline: font = Font(size: 15)
        case .body: font = Font(size: 17)
        case .callout: font = Font(size: 16)
        case .footnote: font = Font(size: 13)
        case .caption: font = Font(size: 12)
        case .caption2: font = Font(size: 11)
        }
        if let weight { font.weight = weight }
        return font
    }
    public static let largeTitle = system(.largeTitle), title = system(.title), title2 = system(.title2), title3 = system(.title3)
    public static let headline = system(.headline), subheadline = system(.subheadline), body = system(.body), callout = system(.callout)
    public static let footnote = system(.footnote), caption = system(.caption), caption2 = system(.caption2)

    public func weight(_ weight: Weight) -> Font { var font = self; font.weight = weight; return font }
    public func bold() -> Font { weight(.bold) }
    public func italic() -> Font { var font = self; font.isItalic = true; return font }
    public func monospacedDigit() -> Font { self }
    public func monospaced() -> Font { self }

    /// The value of the engine's `font` attribute.
    var attribute: String {
        let name = switch weight {
        case .ultraLight, .thin, .light, .regular: "system"
        case .medium: "system-medium"
        case .semibold: "system-semibold"
        case .bold, .heavy, .black: "system-bold"
        }
        return "\(name)\(isItalic ? "-italic" : "") \(Double(size))"
    }
}

public enum TextAlignment: CaseIterable, Hashable, Sendable { case leading, center, trailing }

public struct LocalizedStringKey: ExpressibleByStringInterpolation, Equatable, Sendable {
    let text: String
    public init(_ value: String) { text = value }
    public init(stringLiteral value: String) { text = value }
}

public struct Text: View, Equatable {
    var text: String
    var font: Font?
    var weight: Font.Weight?
    var color: Color?
    var isItalic = false, isUnderlined = false, isStruckThrough = false

    nonisolated public init(verbatim content: String) { text = content }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ content: S) { text = String(content) }
    nonisolated public init(_ key: LocalizedStringKey) { text = key.text }

    nonisolated private func with(_ change: (inout Text) -> Void) -> Text { var copy = self; change(&copy); return copy }
    nonisolated public func font(_ font: Font?) -> Text { with { $0.font = font } }
    nonisolated public func fontWeight(_ weight: Font.Weight?) -> Text { with { $0.weight = weight } }
    nonisolated public func bold() -> Text { fontWeight(.bold) }
    nonisolated public func italic() -> Text { with { $0.isItalic = true } }
    nonisolated public func underline(_ isActive: Bool = true) -> Text { with { $0.isUnderlined = isActive } }
    nonisolated public func strikethrough(_ isActive: Bool = true) -> Text { with { $0.isStruckThrough = isActive } }
    nonisolated public func foregroundColor(_ color: Color?) -> Text { with { $0.color = color } }
    nonisolated public func monospacedDigit() -> Text { self }

    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { TextItem($0) } }
}

@MainActor private final class TextItem: LayoutItem {
    private unowned let node: LeafNode<Text>
    init(_ node: LeafNode<Text>) {
        self.node = node
        super.init(node.graph)
    }
    private var font: String {
        var font = node.view.font ?? node.environment.font ?? .body
        if let weight = node.view.weight ?? node.environment.fontWeight { font.weight = weight }
        if node.view.isItalic { font.isItalic = true }
        return font.attribute
    }
    /// The text as it is laid out in `proposal`, and how many lines it may have there.
    private func layout(_ proposal: ProposedViewSize) -> (measure: TextMeasure, lines: Int) {
        // An empty text is one line high and has no width.
        let text = node.view.text.isEmpty ? " " : node.view.text
        let limit = node.environment.lineLimit ?? 0
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let backend = graph.backend
        var measure = backend.measureText(text, font: font, maxWidth: width, maxLines: limit, letterSpacing: 0)
        var lines = limit
        if let height = proposal.height, height.isFinite, measure.size.height > height + 0.5 {
            // Too high for its place: as many lines as fit, and one at the least.
            let line = backend.measureText(text, font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size.height
            lines = max(1, Int(height / max(line, 1)))
            if limit > 0 { lines = min(lines, limit) }
            measure = backend.measureText(text, font: font, maxWidth: width, maxLines: lines, letterSpacing: 0)
        }
        if let width { measure.size.width = min(measure.size.width, max(width, 0)) }
        if node.view.text.isEmpty { measure.size.width = 0 }
        return (measure, lines)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { layout(proposal).measure.size }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        let measure = layout(dimensions.proposal).measure
        if key.id == ObjectIdentifier(FirstTextBaselineID.self) { return measure.baseline }
        if key.id == ObjectIdentifier(LastTextBaselineID.self) {
            let line = graph.backend.measureText(" ", font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size.height
            return measure.size.height - line + measure.baseline
        }
        return nil
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let environment = node.environment
        let color = node.view.color?.resolved(in: environment) ?? ForegroundStyle()._resolve(in: environment).paint.color
        var attributes: [String: AttributeValue] = [
            "value": .string(node.view.text), "font": .string(font), "color": .string(color.css),
            "numberOfLines": .number(Double(layout(proposal).lines)),
        ]
        switch environment.multilineTextAlignment {
        case .leading: break
        case .center: attributes["textAlign"] = .string("center")
        case .trailing: attributes["textAlign"] = .string("right")
        }
        if node.view.isUnderlined { attributes["textDecoration"] = .string("underline") }
        if node.view.isStruckThrough { attributes["textDecoration"] = .string("strikethrough") }
        pass.add(elementID("label"), "label", frame, attributes)
    }
}
