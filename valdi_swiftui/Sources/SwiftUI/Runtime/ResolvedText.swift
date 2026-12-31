import Foundation

/// A stretch of text that is drawn one way, or a picture in it.
struct TextPiece {
    enum Content: Equatable { case text(String), image(Int) }
    struct Line: Equatable { var pattern: Text.LineStyle.Pattern; var color: Color.RGBA? }
    var content: Content
    /// Settled: of a size in points.
    var font: Font
    var style: _ResolvedStyle
    var spacing: CGFloat = 0
    var baselineOffset: CGFloat = 0
    var underline, strikethrough: Line?
    var background: Color.RGBA?
    var link: URL?
    /// How the lines are laid out that it is in, if that is said of them and not of the text as a whole.
    var paragraph: TextParagraph?

    /// Whether it looks as another does, whatever it says.
    func isDrawn(as other: TextPiece) -> Bool {
        (font, spacing, baselineOffset, background, link) == (other.font, other.spacing, other.baselineOffset, other.background, other.link)
            && style == other.style && underline == other.underline && strikethrough == other.strikethrough && paragraph == other.paragraph
    }
    var string: String { if case .text(let text) = content { text } else { "" } }
}
/// How the lines of a paragraph stand: what the first piece of it says, all of it does.
struct TextParagraph: Equatable {
    enum Alignment { case left, center, right, justified }
    var alignment = Alignment.left
    /// Whether a line may end in the middle of a word.
    var breaksWords = false
    var lineSpacing: CGFloat = 0, spacingBefore: CGFloat = 0, spacingAfter: CGFloat = 0
    /// How far the first line and the others are from the edge where lines begin, and how far from there, or before the other edge if that is not more than 0, they end.
    var firstIndent: CGFloat = 0, indent: CGFloat = 0, end: CGFloat = 0, isRightToLeft = false
    /// 0 where nothing is said.
    var leastHeight: CGFloat = 0, mostHeight: CGFloat = 0, heightFactor: CGFloat = 0

    /// From the left and from the right of a room of that width.
    func insets(isFirst: Bool, _ width: CGFloat) -> (left: CGFloat, right: CGFloat) {
        let start = isFirst ? firstIndent : indent, rest = end > 0 ? (width.isFinite ? max(width - end, 0) : 0) : -end
        return isRightToLeft ? (rest, start) : (start, rest)
    }
}

/// What a text comes to in an environment, at a moment.
struct ResolvedText {
    private(set) var pieces: [TextPiece] = []
    private(set) var images: [(image: Image, font: Font, foreground: AnyShapeStyle?)] = []
    /// When it will say something else, for a text that shows the time.
    private(set) var next: Date?
    var string: String { pieces.map(\.string).joined() }
    /// What a screen reader says for it.
    private(set) var spoken = ""
    /// The parts of that which are read in a way of their own.
    private(set) var speech: [SpeechRun] = []
    /// Whether it waits, when it is announced, for what is being read. What a part of it is, is said of all of it.
    private(set) var waits = true, contentType: AccessibilityTextContentType?, heading: AccessibilityHeadingLevel?
    /// The one way that all of it is drawn, if there is one: then the engine lays it out.
    var isUniform: Bool {
        guard let first = pieces.first else { return true }
        guard pieces.count == 1, images.isEmpty, first.link == nil, first.paragraph == nil, first.background == nil, first.baselineOffset == 0, first.font.width == .standard, first.underline == nil || first.strikethrough == nil else { return false }
        guard let line = first.underline ?? first.strikethrough else { return true }
        return line.color == nil && line.pattern == .solid
    }

    private let environment: EnvironmentValues
    private let now: Date

    init(_ text: Text, _ environment: EnvironmentValues, at now: Date = WallClock.now()) {
        (self.environment, self.now) = (environment, now)
        var outer = environment.textStyle
        outer.font = environment.font
        outer.weight = environment.fontWeight ?? outer.weight
        outer.design = environment.fontDesign ?? outer.design
        add(text, outer)
    }

    private mutating func add(_ text: Text, _ outer: TextRunStyle) {
        let style = text.style.inside(outer), before = spoken, spokenBefore = speech
        if let waits = style.waits { self.waits = waits }
        (contentType, heading) = (contentType ?? style.contentType, heading ?? style.heading)
        switch text.content {
        case .verbatim(let string): add(string, style)
        case .joined(let parts): parts.forEach { add($0, style) }
        case .image(let image): add(image, style)
        case .colorName(let color): add(color.name(in: environment), style)
        case .formatted(let input): add(Text(input.content(in: environment.locale)), style)
        case .attributed(let string): add(string, style)
        case .live(let live):
            let reading = live.reading(at: now, in: environment)
            if let time = reading.next { next = min(next ?? time, time) }
            add(reading.text, style)
        case .localized(let key, let table, let bundle):
            for run in key.runs(table: table, bundle: bundle, environment) {
                let style = self.style(for: run.intent, run.link, style)
                switch run.content {
                case .string(let string): add(string, style)
                case .text(let text): add(text, style)
                }
            }
        }
        if let label = text.label.first {
            // It is read as the text would be, where it does not say how itself.
            var environment = environment
            environment.textStyle.speech = style.speech
            let label = ResolvedText(label, environment, at: now), start = before.utf16.count
            if let time = label.next { next = min(next ?? time, time) }
            (spoken, speech) = (before + label.spoken, spokenBefore)
            for run in label.speech { speech.add(run.range.lowerBound + start..<run.range.upperBound + start, run.style) }
        }
    }

    private func style(for intent: InlinePresentationIntent, _ link: URL?, _ outer: TextRunStyle) -> TextRunStyle {
        guard !intent.isEmpty || link != nil else { return outer }
        var style = outer
        if intent.contains(.stronglyEmphasized) { style.weight = .bold }
        if intent.contains(.emphasized) { style.isItalic = true }
        if intent.contains(.code) { style.design = .monospaced }
        if intent.contains(.strikethrough) { style.strikethrough = .some(.single) }
        if let link { style.link = link }
        return style
    }

    private mutating func add(_ string: AttributedString, _ outer: TextRunStyle) {
        for run in string.runs {
            // What the string says of a part is said of the innermost thing there is.
            var style = TextRunStyle()
            style.font = run.font
            style.foreground = run.foregroundColor.map { AnyShapeStyle($0) }
            style.background = run.backgroundColor
            style.underline = run.underlineStyle.map { .some($0) }
            style.strikethrough = run.strikethroughStyle.map { .some($0) }
            (style.kerning, style.tracking, style.baselineOffset) = (run.kern, run.tracking, run.baselineOffset)
            add(String(string[run.range].characters), self.style(for: run.inlinePresentationIntent ?? [], run.link, style.inside(outer)))
        }
    }

    private func font(_ style: TextRunStyle) -> Font {
        var font = (style.font ?? .body).settled(in: environment)
        if let weight = style.weight { font.weight = weight }
        if environment.legibilityWeight == .bold { font.weight = Font.Weight(rawValue: min(font.weight.rawValue + 2, Font.Weight.black.rawValue)) }
        if let isItalic = style.isItalic { font.isItalic = isItalic }
        if let design = style.design { font.design = design }
        if let width = style.width { font.width = width }
        if let scale = style.scale { font.size *= scale.factor }
        return font
    }

    private mutating func say(_ words: String, _ style: TextRunStyle) {
        if !style.speech.isPlain {
            let start = spoken.utf16.count
            speech.add(start..<start + words.utf16.count, style.speech)
        }
        spoken += words
    }
    private mutating func add(_ image: Image, _ style: TextRunStyle) {
        say(image.spokenName(in: environment) ?? "", style)
        images.append((image, font(style), style.foreground))
        pieces.append(TextPiece(content: .image(images.count - 1), font: font(style), style: _ResolvedStyle(paint: .color(.clear)), baselineOffset: style.baselineOffset ?? 0, link: style.link))
    }

    private mutating func add(_ string: String, _ style: TextRunStyle) {
        guard !string.isEmpty else { return }
        let string = switch environment.textCase {
        case .uppercase?: string.uppercased(with: environment.locale)
        case .lowercase?: string.lowercased(with: environment.locale)
        case nil: string
        }
        say(string, style)
        func line(_ style: Text.LineStyle??) -> TextPiece.Line? { style.flatMap { $0 }.map { TextPiece.Line(pattern: $0.pattern, color: $0.color?.resolved(in: environment)) } }
        let look = style.foreground?._resolve(in: environment) ?? (style.link == nil ? ForegroundStyle()._resolve(in: environment) : TintShapeStyle()._resolve(in: environment))
        var piece = TextPiece(content: .text(string), font: font(style), style: look)
        // Tracking counts where both are said.
        piece.spacing = style.tracking ?? style.kerning ?? 0
        (piece.baselineOffset, piece.paragraph) = (style.baselineOffset ?? 0, style.paragraph)
        (piece.underline, piece.strikethrough) = (line(style.underline), line(style.strikethrough))
        (piece.background, piece.link) = (style.background?.resolved(in: environment), style.link)
        for (text, isSmall) in Self.split(string, piece.font) {
            var part = piece
            part.content = .text(text)
            // Small capitals are as high as the letter x.
            if isSmall { part.font.size *= 0.78 }
            if let last = pieces.last, case .text(let before) = last.content, last.isDrawn(as: part) { pieces[pieces.count - 1].content = .text(before + text) } else { pieces.append(part) }
        }
    }
    /// The parts of a text that a font with small capitals draws as those.
    private static func split(_ string: String, _ font: Font) -> [(String, isSmall: Bool)] {
        guard font.hasSmallLowercase || font.hasSmallUppercase else { return [(string, false)] }
        var parts: [(String, isSmall: Bool)] = []
        for character in string {
            let isSmall = font.hasSmallLowercase && character.isLowercase || font.hasSmallUppercase && character.isUppercase
            if let last = parts.last, last.isSmall == isSmall { parts[parts.count - 1].0 += isSmall ? character.uppercased() : String(character) } else {
                parts.append((isSmall ? character.uppercased() : String(character), isSmall))
            }
        }
        return parts
    }
}
