import Foundation

public enum TextAlignment: CaseIterable, Hashable, Sendable { case leading, center, trailing }

/// One or more lines of text to read.
public struct Text: View, Equatable, @unchecked Sendable {
    indirect enum Content: Equatable {
        case verbatim(String), localized(LocalizedStringKey, table: String?, bundle: Bundle?), attributed(AttributedString), joined([Text])
        case image(Image), live(LiveText), formatted(any FormattedInput), colorName(Color)

        static func == (a: Content, b: Content) -> Bool {
            switch (a, b) {
            case (.verbatim(let a), .verbatim(let b)): a == b
            case (.localized(let a, let tableA, let bundleA), .localized(let b, let tableB, let bundleB)): a == b && tableA == tableB && bundleA == bundleB
            case (.attributed(let a), .attributed(let b)): a == b
            case (.joined(let a), .joined(let b)): a == b
            case (.image(let a), .image(let b)): isSameValue(a, b) || a.isSameSymbol(as: b)
            case (.live(let a), .live(let b)): a == b
            case (.colorName(let a), .colorName(let b)): a == b
            case (.formatted(let a), .formatted(let b)): a.isSame(as: b)
            default: false
            }
        }
    }
    nonisolated(unsafe) let content: Content
    /// What was said of this text, over what is said around it. Views have many texts in them, and are on the stack once for each modifier around
    /// them, so that it stands elsewhere; of most texts nothing was said.
    nonisolated var style: TextRunStyle {
        get { said?.style ?? TextRunStyle() }
        set { said = Said(newValue) }
    }
    nonisolated(unsafe) private var said: Said?
    private final class Said {
        let style: TextRunStyle
        init(_ style: TextRunStyle) { self.style = style }
    }
    /// What a screen reader says in its place: one text or none.
    nonisolated(unsafe) var label: [Text] = []

    nonisolated init(_ content: Content) { self.content = content }
    nonisolated public static func == (a: Text, b: Text) -> Bool {
        a.content == b.content && a.label == b.label && (a.said === b.said || a.style == b.style)
    }
    nonisolated public init(verbatim content: String) { self.init(.verbatim(content)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ content: S) { self.init(.verbatim(String(content))) }
    /// Looked up in the app's translations, for the environment's language.
    nonisolated public init(_ key: LocalizedStringKey, tableName: String? = nil, bundle: Bundle? = nil, comment: StaticString? = nil) {
        self.init(.localized(key, table: tableName, bundle: bundle))
    }
    /// A literal is a key, though it could be an attributed string too.
    @_disfavoredOverload
    nonisolated public init(_ attributedContent: AttributedString) { self.init(.attributed(attributedContent)) }
    nonisolated public init(_ image: Image) { self.init(.image(image)) }
    nonisolated public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {
        self.init(.formatted(StringInput(input: input, format: format)))
    }
    nonisolated public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == AttributedString {
        self.init(.formatted(AttributedInput(input: input, format: format)))
    }
    nonisolated public init<Subject: ReferenceConvertible>(_ subject: Subject, formatter: Formatter) { self.init(.verbatim(formatter.string(for: subject) ?? "")) }
    nonisolated public init<Subject: NSObject>(_ subject: Subject, formatter: Formatter) { self.init(.verbatim(formatter.string(for: subject) ?? "")) }

    nonisolated private func with(_ change: (inout TextRunStyle) -> Void) -> Text { var copy = self; change(&copy.style); return copy }
    nonisolated public func font(_ font: Font?) -> Text { with { $0.font = font } }
    nonisolated public func fontWeight(_ weight: Font.Weight?) -> Text { with { $0.weight = weight } }
    nonisolated public func fontDesign(_ design: Font.Design?) -> Text { with { $0.design = design } }
    nonisolated public func fontWidth(_ width: Font.Width?) -> Text { with { $0.width = width } }
    nonisolated public func bold() -> Text { fontWeight(.bold) }
    nonisolated public func bold(_ isActive: Bool) -> Text { with { $0.weight = isActive ? .bold : nil } }
    nonisolated public func italic() -> Text { italic(true) }
    nonisolated public func italic(_ isActive: Bool) -> Text { with { $0.isItalic = isActive } }
    nonisolated public func monospaced(_ isActive: Bool = true) -> Text { with { $0.design = isActive ? .monospaced : nil } }
    /// The digits of the engine's font are all of one width.
    nonisolated public func monospacedDigit() -> Text { self }
    nonisolated public func underline(_ isActive: Bool = true, color: Color? = nil) -> Text { underline(isActive, pattern: .solid, color: color) }
    nonisolated public func underline(_ isActive: Bool = true, pattern: LineStyle.Pattern, color: Color? = nil) -> Text {
        with { $0.underline = isActive ? .some(LineStyle(pattern: pattern, color: color)) : .some(nil) }
    }
    nonisolated public func strikethrough(_ isActive: Bool = true, color: Color? = nil) -> Text { strikethrough(isActive, pattern: .solid, color: color) }
    nonisolated public func strikethrough(_ isActive: Bool = true, pattern: LineStyle.Pattern, color: Color? = nil) -> Text {
        with { $0.strikethrough = isActive ? .some(LineStyle(pattern: pattern, color: color)) : .some(nil) }
    }
    nonisolated public func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text { with { $0.foreground = AnyShapeStyle(style) } }
    nonisolated public func foregroundColor(_ color: Color?) -> Text { with { $0.foreground = color.map { AnyShapeStyle($0) } } }
    nonisolated public func kerning(_ kerning: CGFloat) -> Text { with { $0.kerning = kerning } }
    nonisolated public func tracking(_ tracking: CGFloat) -> Text { with { $0.tracking = tracking } }
    nonisolated public func baselineOffset(_ baselineOffset: CGFloat) -> Text { with { $0.baselineOffset = baselineOffset } }
    nonisolated public func textScale(_ scale: Scale, isEnabled: Bool = true) -> Text { with { if isEnabled { $0.scale = scale } } }

    nonisolated public static func + (lhs: Text, rhs: Text) -> Text {
        // A long sum stays flat.
        if case .joined(let parts) = lhs.content, lhs.style == TextRunStyle(), lhs.label.isEmpty { return Text(.joined(parts + [rhs])) }
        return Text(.joined([lhs, rhs]))
    }

    /// What it says somewhere.
    nonisolated func string(in environment: EnvironmentValues) -> String { ResolvedText(self, environment).string }
    /// What it says where nothing around it is known.
    nonisolated var text: String { string(in: EnvironmentValues()) }
    /// What a screen reader says for it: symbols in it have names, and it may have been given another.
    nonisolated func spoken(in environment: EnvironmentValues) -> String { ResolvedText(self, environment).spoken }

    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { TextNode(view, context) }
}
#if !canImport(Darwin)
extension Text {
    @_disfavoredOverload
    nonisolated public init(_ resource: LocalizedStringResource) {
        self.init(.localized(LocalizedStringKey(resource.content), table: resource.table, bundle: resource.bundle.bundle))
    }
}
#endif

extension Text {
    public enum TruncationMode: Hashable, Sendable { case head, tail, middle }
    public enum Case: CaseIterable, Hashable, Sendable { case uppercase, lowercase }
    /// A size beside the font's own.
    public struct Scale: Hashable, Sendable {
        let factor: CGFloat
        public static let `default` = Scale(factor: 1), secondary = Scale(factor: 0.8)
    }
    /// A line under a text or through it.
    public struct LineStyle: Hashable, Sendable {
        public struct Pattern: Hashable, Sendable {
            /// What is drawn and what is left free in turn, in widths of the line; nothing for a line without gaps.
            let dash: [CGFloat]
            public static let solid = Pattern(dash: []), dot = Pattern(dash: [1.5, 1.5]), dash = Pattern(dash: [5, 3])
            public static let dashDot = Pattern(dash: [5, 3, 1.5, 3]), dashDotDot = Pattern(dash: [5, 3, 1.5, 3, 1.5, 3])
        }
        var pattern: Pattern
        /// That of the text where there is none.
        var color: Color?
        public init(pattern: Pattern = .solid, color: Color? = nil) { (self.pattern, self.color) = (pattern, color) }
        public static let single = LineStyle()
    }
}

/// What is said of a stretch of text; nil where what is around it decides.
struct TextRunStyle: Equatable {
    var font: Font?
    var weight: Font.Weight?
    var design: Font.Design?
    var width: Font.Width?
    var isItalic: Bool?
    var foreground: AnyShapeStyle?
    var background: Color?
    var underline: Text.LineStyle??
    var strikethrough: Text.LineStyle??
    var kerning, tracking, baselineOffset: CGFloat?
    var paragraph: TextParagraph?
    var scale: Text.Scale?
    var link: URL?
    /// For those who hear it: how, and whether it waits its turn; and what it is.
    var speech = SpeechStyle(), waits: Bool?
    var contentType: AccessibilityTextContentType?, heading: AccessibilityHeadingLevel?

    static func == (a: TextRunStyle, b: TextRunStyle) -> Bool {
        (a.font, a.weight, a.design, a.isItalic, a.background, a.link) == (b.font, b.weight, b.design, b.isItalic, b.background, b.link)
            && (a.kerning, a.tracking, a.baselineOffset, a.scale) == (b.kerning, b.tracking, b.baselineOffset, b.scale)
            && (a.speech, a.waits, a.contentType, a.heading) == (b.speech, b.waits, b.contentType, b.heading) && a.width == b.width && a.underline == b.underline && a.strikethrough == b.strikethrough && a.paragraph == b.paragraph
            && (a.foreground == nil && b.foreground == nil || a.foreground.flatMap { a in b.foreground.map { isSameValue(a.style, $0.style) } } == true)
    }
    /// With what is said around it, where it says nothing itself.
    func inside(_ outer: TextRunStyle) -> TextRunStyle {
        TextRunStyle(font: font ?? outer.font, weight: weight ?? outer.weight, design: design ?? outer.design, width: width ?? outer.width, isItalic: isItalic ?? outer.isItalic,
                     foreground: foreground ?? outer.foreground, background: background ?? outer.background, underline: underline ?? outer.underline,
                     strikethrough: strikethrough ?? outer.strikethrough, kerning: kerning ?? outer.kerning, tracking: tracking ?? outer.tracking,
                     baselineOffset: baselineOffset ?? outer.baselineOffset, paragraph: paragraph ?? outer.paragraph, scale: scale ?? outer.scale, link: link ?? outer.link,
                     speech: speech.inside(outer.speech), waits: waits ?? outer.waits, contentType: contentType ?? outer.contentType, heading: heading ?? outer.heading)
    }
}

/// A value and how it is written, which follows the environment's language.
protocol FormattedInput {
    func content(in locale: Locale) -> Text.Content
    func isSame(as other: any FormattedInput) -> Bool
}
private struct StringInput<F: FormatStyle>: FormattedInput where F.FormatInput: Equatable, F.FormatOutput == String {
    let input: F.FormatInput, format: F
    func content(in locale: Locale) -> Text.Content { .verbatim(format.read(in: locale).format(input)) }
    func isSame(as other: any FormattedInput) -> Bool { (other as? Self).map { $0.input == input && $0.format == format } ?? false }
}
private struct AttributedInput<F: FormatStyle>: FormattedInput where F.FormatInput: Equatable, F.FormatOutput == AttributedString {
    let input: F.FormatInput, format: F
    func content(in locale: Locale) -> Text.Content { .attributed(format.read(in: locale).format(input)) }
    func isSame(as other: any FormattedInput) -> Bool { (other as? Self).map { $0.input == input && $0.format == format } ?? false }
}
