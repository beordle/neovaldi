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
    /// The engine has no rounded font and none with serifs: they are the default one.
    var design = Design.default
    /// The style that it has its size from: it grows with the text that the user wants.
    var style: TextStyle?
    func sized(for size: DynamicTypeSize) -> Font {
        guard let style, size != .large else { return self }
        var font = self
        font.size = style.size(size)
        return font
    }

    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font {
        Font(size: size, weight: weight ?? .regular, design: design ?? .default)
    }
    public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font {
        var font = Font(size: style.size(.large), weight: style == .headline ? .semibold : .regular, style: style)
        if let weight { font.weight = weight }
        if let design { font.design = design }
        return font
    }
    public static let largeTitle = system(.largeTitle), title = system(.title), title2 = system(.title2), title3 = system(.title3)
    public static let headline = system(.headline), subheadline = system(.subheadline), body = system(.body), callout = system(.callout)
    public static let footnote = system(.footnote), caption = system(.caption), caption2 = system(.caption2)

    public func weight(_ weight: Weight) -> Font { var font = self; font.weight = weight; return font }
    public func bold() -> Font { weight(.bold) }
    public func italic() -> Font { var font = self; font.isItalic = true; return font }
    public func monospacedDigit() -> Font { self }
    public func monospaced() -> Font { var font = self; font.design = .monospaced; return font }

    /// The value of the engine's `font` attribute.
    var attribute: String {
        let family = design == .monospaced ? "monospace" : "system"
        let name = switch weight {
        case .ultraLight, .thin, .light, .regular: family
        case .medium: "\(family)-medium"
        case .semibold: "\(family)-semibold"
        case .bold, .heavy, .black: "\(family)-bold"
        }
        // Only the system's font has slanted names.
        guard design != .monospaced else { return "\(name) \(Double(size))" }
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
    var design: Font.Design?
    var foreground: AnyShapeStyle?
    var isItalic = false, isUnderlined = false, isStruckThrough = false
    nonisolated public static func == (a: Text, b: Text) -> Bool {
        (a.text, a.font, a.weight, a.design) == (b.text, b.font, b.weight, b.design) && (a.isItalic, a.isUnderlined, a.isStruckThrough) == (b.isItalic, b.isUnderlined, b.isStruckThrough)
            && (a.foreground == nil && b.foreground == nil || a.foreground.flatMap { a in b.foreground.map { isSameValue(a.style, $0.style) } } == true)
    }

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
    nonisolated public func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text { with { $0.foreground = AnyShapeStyle(style) } }
    nonisolated public func foregroundColor(_ color: Color?) -> Text { with { $0.foreground = color.map { AnyShapeStyle($0) } } }
    nonisolated public func monospacedDigit() -> Text { self }
    nonisolated public func monospaced(_ isActive: Bool = true) -> Text { fontDesign(isActive ? .monospaced : nil) }
    nonisolated public func fontDesign(_ design: Font.Design?) -> Text { with { $0.design = design } }

    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { TextItem($0) } }
}

extension Text {
    public enum TruncationMode: Sendable { case head, middle, tail }
    public enum Case: CaseIterable, Hashable, Sendable { case uppercase, lowercase }
    nonisolated public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { text = format.format(input) }
}
private enum ScaleFactorKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
private enum TruncationKey: EnvironmentKey { static let defaultValue = Text.TruncationMode.tail }
private enum TextCaseKey: EnvironmentKey { static let defaultValue: Text.Case? = nil }
private enum UnderlinedKey: EnvironmentKey { static let defaultValue = false }
private enum StruckKey: EnvironmentKey { static let defaultValue = false }
private enum SelectableKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    public var minimumScaleFactor: CGFloat { get { self[ScaleFactorKey.self] } set { self[ScaleFactorKey.self] = newValue } }
    public var truncationMode: Text.TruncationMode { get { self[TruncationKey.self] } set { self[TruncationKey.self] = newValue } }
    public var textCase: Text.Case? { get { self[TextCaseKey.self] } set { self[TextCaseKey.self] = newValue } }
    fileprivate var isUnderlined: Bool { get { self[UnderlinedKey.self] } set { self[UnderlinedKey.self] = newValue } }
    fileprivate var isStruckThrough: Bool { get { self[StruckKey.self] } set { self[StruckKey.self] = newValue } }
    fileprivate var isTextSelectable: Bool { get { self[SelectableKey.self] } set { self[SelectableKey.self] = newValue } }
}
public protocol TextSelectability { static var allowsSelection: Bool { get } }
public struct EnabledTextSelectability: TextSelectability { public static let allowsSelection = true }
public struct DisabledTextSelectability: TextSelectability { public static let allowsSelection = false }
extension TextSelectability where Self == EnabledTextSelectability { public static var enabled: EnabledTextSelectability { EnabledTextSelectability() } }
extension TextSelectability where Self == DisabledTextSelectability { public static var disabled: DisabledTextSelectability { DisabledTextSelectability() } }
extension View {
    /// How small a text may become before it is cut.
    nonisolated public func minimumScaleFactor(_ factor: CGFloat) -> some View { environment(\.minimumScaleFactor, factor) }
    nonisolated public func truncationMode(_ mode: Text.TruncationMode) -> some View { environment(\.truncationMode, mode) }
    nonisolated public func textCase(_ textCase: Text.Case?) -> some View { environment(\.textCase, textCase) }
    /// The line has the color of the text: the engine knows no other.
    nonisolated public func underline(_ isActive: Bool = true) -> some View { environment(\.isUnderlined, isActive) }
    nonisolated public func strikethrough(_ isActive: Bool = true, color: Color? = nil) -> some View { environment(\.isStruckThrough, isActive) }
    nonisolated public func textSelection<S: TextSelectability>(_ selectability: S) -> some View { environment(\.isTextSelectable, S.allowsSelection) }
    /// The digits of the engine's font are all of one width.
    nonisolated public func monospacedDigit() -> some View { self }
}

@MainActor private final class TextItem: LayoutItem {
    private unowned let node: LeafNode<Text>
    override var isText: Bool { true }
    private lazy var change = ContentChange(graph)
    init(_ node: LeafNode<Text>) {
        self.node = node
        super.init(node.graph)
    }
    private var font: Font {
        var font = node.view.font ?? node.environment.font ?? .body
        if let weight = node.view.weight ?? node.environment.fontWeight { font.weight = weight }
        if node.view.isItalic { font.isItalic = true }
        if let design = node.view.design ?? node.environment.fontDesign { font.design = design }
        return font.sized(for: node.environment.dynamicTypeSize)
    }
    private var text: String {
        switch node.environment.textCase {
        case .uppercase?: node.view.text.uppercased()
        case .lowercase?: node.view.text.lowercased()
        case nil: node.view.text
        }
    }
    private struct Arrangement {
        var text: String
        var font: String
        var measure: TextMeasure
        /// How many lines it may have.
        var lines: Int
    }
    private func measure(_ text: String, _ font: String, _ width: CGFloat?, _ lines: Int) -> TextMeasure {
        graph.backend.measureText(text, font: font, maxWidth: width, maxLines: lines, letterSpacing: 0)
    }
    /// The text as it is laid out in `proposal`.
    private func layout(_ proposal: ProposedViewSize) -> Arrangement {
        let environment = node.environment
        // An empty text is one line high and has no width.
        let text = text.isEmpty ? " " : text, width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        func attempt(_ font: String) -> (result: Arrangement, fits: Bool) {
            let whole = measure(text, font, width, 0)
            var lines = environment.lineLimit ?? 0
            if let height = proposal.height, height.isFinite, whole.size.height > height + 0.5 {
                // Too high for its place: as many lines as fit, and one at the least.
                let least = max(1, Int(height / max(measure(text, font, nil, 1).size.height, 1)))
                lines = lines > 0 ? min(lines, least) : least
            }
            let shown = lines > 0 ? measure(text, font, width, lines) : whole
            return (Arrangement(text: text, font: font, measure: shown, lines: lines), shown.size.height >= whole.size.height - 0.5)
        }
        var (result, fits) = attempt(font.attribute)
        if !fits, environment.minimumScaleFactor < 1 {
            // The largest font that all of it fits with, to a sixteenth of what may be taken away.
            var low: CGFloat = max(environment.minimumScaleFactor, 0.05), high: CGFloat = 1
            func scaled(_ scale: CGFloat) -> String { var font = font; font.size *= scale; return font.attribute }
            (result, fits) = attempt(scaled(low))
            for _ in 0..<4 where fits {
                let middle = (low + high) / 2, next = attempt(scaled(middle))
                if next.fits { low = middle; result = next.result } else { high = middle }
            }
        }
        // The engine cuts at the end; where else it is to be cut, that is done here.
        if !fits, result.lines == 1, environment.truncationMode != .tail, let width { cut(&result, width, environment.truncationMode) }
        if let width { result.measure.size.width = min(result.measure.size.width, max(width, 0)) }
        if self.text.isEmpty { result.measure.size.width = 0 }
        if environment.leastLines > 1 {
            result.measure.size.height = max(result.measure.size.height, measure(" ", result.font, nil, 1).size.height * CGFloat(environment.leastLines))
        }
        return result
    }
    private func cut(_ result: inout Arrangement, _ width: CGFloat, _ mode: Text.TruncationMode) {
        let characters = Array(result.text)
        func with(_ count: Int) -> String {
            let head = mode == .middle ? (count + 1) / 2 : 0
            return String(characters.prefix(head)) + "…" + String(characters.suffix(count - head))
        }
        var low = 0, high = characters.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if measure(with(middle), result.font, nil, 1).size.width <= width { low = middle } else { high = middle - 1 }
        }
        result.text = with(low)
        result.measure = measure(result.text, result.font, nil, 1)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { layout(proposal).measure.size }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        let measure = layout(dimensions.proposal).measure
        if key.id == ObjectIdentifier(FirstTextBaselineID.self) { return measure.baseline }
        if key.id == ObjectIdentifier(LastTextBaselineID.self) {
            let line = self.measure(" ", layout(dimensions.proposal).font, nil, 1).size.height
            return measure.size.height - line + measure.baseline
        }
        return nil
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let environment = node.environment
        let style = node.view.foreground?._resolve(in: environment) ?? ForegroundStyle()._resolve(in: environment), layout = layout(proposal)
        if environment.isRedacted { return drawPlaceholder(text.isEmpty ? 0 : max(1, Int((frame.height / max(measure(" ", layout.font, nil, 1).size.height, 1)).rounded())), style, frame, &pass) }
        var attributes: [String: AttributeValue] = [
            "value": .string(text.isEmpty ? "" : layout.text), "font": .string(layout.font), "numberOfLines": .number(Double(layout.lines)),
        ]
        // A screen reader reads what was cut away, too.
        if layout.text != text, !text.isEmpty { attributes["accessibilityLabel"] = .string(text) }
        if environment.isTextSelectable { attributes["selectable"] = .bool(true) }
        // The engine aligns by left and right, whichever way the layout goes.
        switch (environment.multilineTextAlignment, environment.layoutDirection) {
        case (.leading, .leftToRight), (.trailing, .rightToLeft): break
        case (.center, _): attributes["textAlign"] = .string("center")
        case (.trailing, .leftToRight), (.leading, .rightToLeft): attributes["textAlign"] = .string("right")
        }
        if node.view.isUnderlined || environment.isUnderlined { attributes["textDecoration"] = .string("underline") }
        if node.view.isStruckThrough || environment.isStruckThrough { attributes["textDecoration"] = .string("strikethrough") }
        let first = pass.elements.count
        drawText(attributes, style, frame, &pass)
        change.follow(environment.contentTransition, [layout.text, layout.font], &pass, from: first)
    }
}
