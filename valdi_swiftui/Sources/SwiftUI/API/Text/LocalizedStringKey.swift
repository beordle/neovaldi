import FoundationAdditions

/// A text that is looked up in the app's translations, and may have bold and slanted words, code and links in it as
/// Markdown writes them. What is put into it stands beside the key, which has only the places for it.
public struct LocalizedStringKey: ExpressibleByStringInterpolation, Equatable, Sendable {
    let content: LocalizedText
    var key: String { content.key }

    init(_ content: LocalizedText) { self.content = content }
    public init(_ value: String) { content = LocalizedText(value) }
    public init(stringLiteral value: String) { self.init(value) }
    public init(stringInterpolation: StringInterpolation) { content = LocalizedText(stringInterpolation.parts) }

    public struct StringInterpolation: StringInterpolationProtocol {
        fileprivate var parts = LocalizedText.Parts()
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { parts.add(literal) }

        private mutating func append(_ text: Text) { parts.add(.content(text)) }
        public mutating func appendInterpolation(_ string: String) { parts.add(.string(string)) }
        public mutating func appendInterpolation(_ text: Text) { append(text) }
        public mutating func appendInterpolation(_ image: Image) { append(Text(image)) }
        public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T) { parts.add(.number(value._arg, value._number), value._specifier) }
        public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) { parts.add(.number(value._arg, value._number), specifier) }
        public mutating func appendInterpolation<Subject: ReferenceConvertible>(_ subject: Subject, formatter: Formatter? = nil) {
            parts.add(.string(formatter?.string(for: subject) ?? "\(subject)"))
        }
        public mutating func appendInterpolation<Subject: NSObject>(_ subject: Subject, formatter: Formatter? = nil) {
            parts.add(.string(formatter?.string(for: subject) ?? "\(subject)"))
        }
        public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { append(Text(input, format: format)) }
        public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == AttributedString { append(Text(input, format: format)) }
        public mutating func appendInterpolation<V, F: DiscreteFormatStyle>(_ source: TimeDataSource<V>, format: F) where V == F.FormatInput, F.FormatOutput == AttributedString { append(Text(source, format: format)) }
        public mutating func appendInterpolation(_ date: Date, style: Text.DateStyle) { append(Text(date, style: style)) }
        public mutating func appendInterpolation(_ dates: ClosedRange<Date>) { append(Text(dates)) }
        public mutating func appendInterpolation(_ interval: DateInterval) { append(Text(interval)) }
        public mutating func appendInterpolation(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) {
            append(Text(timerInterval: timerInterval, pauseTime: pauseTime, countsDown: countsDown, showsHours: showsHours))
        }
        public mutating func appendInterpolation(_ attributedString: AttributedString) { append(Text(attributedString)) }
        public mutating func appendInterpolation(_ attributedSubstring: AttributedSubstring) { append(Text(AttributedString(attributedSubstring))) }
        public mutating func appendInterpolation(_ resource: LocalizedStringResource) { append(Text(resource)) }
        public mutating func appendInterpolation(accessibilityName color: Color) { append(Text(.colorName(color))) }
    }
}

extension Text: TextContent {
    package nonisolated func string(in locale: Locale) -> String {
        var environment = EnvironmentValues()
        environment.locale = locale
        return string(in: environment)
    }
}
extension LocalizedStringKey {
    /// The runs of the text in the environment's language, and what stands in them.
    func runs(table: String?, bundle: Bundle?, _ environment: EnvironmentValues) -> [(content: Content, intent: InlinePresentationIntent, link: URL?)] {
        var next = 0
        return InlineMarkdown.runs(of: content.text(table: table, bundle: bundle, environment.locale)).flatMap { run -> [(content: Content, intent: InlinePresentationIntent, link: URL?)] in
            guard let arguments = self.content.arguments else { return [(.string(run.text), run.intent, run.link.flatMap { URL(string: $0) })] }
            // An address may have an argument in it, as its text may.
            var parts: [(content: Content, intent: InlinePresentationIntent, link: URL?)] = [], plain = "", from = run.text.startIndex
            func argument(_ place: FormatPlace) -> TextArgument? {
                let index = place.position ?? next
                if place.position == nil { next += 1 }
                return arguments.indices.contains(index) ? arguments[index] : nil
            }
            var contents: [Content] = []
            while let place = FormatPlace.first(in: run.text, from: from) {
                plain += run.text[from..<place.range.lowerBound]
                from = place.range.upperBound
                if place.isSign { plain += "%" } else if let argument = argument(place) {
                    if case .content(let content) = argument, let text = content as? Text {
                        if !plain.isEmpty { contents.append(.string(plain)) }
                        plain = ""
                        contents.append(.text(text))
                    } else { plain += place.string(argument, environment.locale) }
                }
            }
            plain += run.text[from...]
            if !plain.isEmpty { contents.append(.string(plain)) }
            var address = run.link ?? "", at = address.startIndex, target = ""
            while let place = FormatPlace.first(in: address, from: at) {
                target += address[at..<place.range.lowerBound]
                at = place.range.upperBound
                if place.isSign { target += "%" } else if let argument = argument(place) { target += place.string(argument, environment.locale) }
            }
            target += address[at...]
            address = target
            let link = run.link == nil ? nil : URL(string: address)
            for content in contents { parts.append((content, run.intent, link)) }
            return parts
        }
    }
    enum Content { case string(String), text(Text) }
}
