import Foundation

/// A text that is looked up in the app's translations, and may have bold and slanted words, code and links in it as
/// Markdown writes them. What is put into it stands beside the key, which has only the places for it.
public struct LocalizedStringKey: ExpressibleByStringInterpolation, Equatable, Sendable {
    let key: String
    /// What goes in where the key has a `%`; nil for a key that was written as one text, whose `%` is one.
    let arguments: [Argument]?
    /// The text where there is no translation, for a key that is not itself the text.
    private var original: String?

    public init(_ value: String) { (key, arguments) = (value, nil) }
    public init(stringLiteral value: String) { self.init(value) }
    public init(stringInterpolation: StringInterpolation) { (key, arguments) = (stringInterpolation.key, stringInterpolation.arguments) }

    private init(key: String, arguments: [Argument]?, original: String?) { (self.key, self.arguments, self.original) = (key, arguments, original) }
    /// The same text under another key.
    func known(as key: String) -> LocalizedStringKey { key == self.key ? self : LocalizedStringKey(key: key, arguments: arguments, original: original ?? self.key) }

    enum Argument: Equatable, @unchecked Sendable {
        /// Text as it is, which no Markdown is looked for in.
        case string(String), number(any CVarArg, Int64?), text(Text)
        static func == (a: Argument, b: Argument) -> Bool {
            switch (a, b) {
            case (.string(let a), .string(let b)): a == b
            case (.number(let a, _), .number(let b, _)): a._cVarArgEncoding == b._cVarArgEncoding
            case (.text(let a), .text(let b)): a == b
            default: false
            }
        }
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        fileprivate var key = "", arguments: [Argument] = []
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { key += literal.replacing("%", with: "%%") }

        private mutating func append(_ argument: Argument, _ specifier: String = "%@") {
            key += specifier
            arguments.append(argument)
        }
        public mutating func appendInterpolation(_ string: String) { append(.string(string)) }
        public mutating func appendInterpolation(_ text: Text) { append(.text(text)) }
        public mutating func appendInterpolation(_ image: Image) { append(.text(Text(image))) }
        public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T) { append(.number(value._arg, value._number), value._specifier) }
        public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) { append(.number(value._arg, value._number), specifier) }
        public mutating func appendInterpolation<Subject: ReferenceConvertible>(_ subject: Subject, formatter: Formatter? = nil) {
            append(.string(formatter?.string(for: subject) ?? "\(subject)"))
        }
        public mutating func appendInterpolation<Subject: NSObject>(_ subject: Subject, formatter: Formatter? = nil) {
            append(.string(formatter?.string(for: subject) ?? "\(subject)"))
        }
        public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { append(.text(Text(input, format: format))) }
        public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == AttributedString { append(.text(Text(input, format: format))) }
        public mutating func appendInterpolation<V, F: DiscreteFormatStyle>(_ source: TimeDataSource<V>, format: F) where V == F.FormatInput, F.FormatOutput == AttributedString { append(.text(Text(source, format: format))) }
        public mutating func appendInterpolation(_ date: Date, style: Text.DateStyle) { append(.text(Text(date, style: style))) }
        public mutating func appendInterpolation(_ dates: ClosedRange<Date>) { append(.text(Text(dates))) }
        public mutating func appendInterpolation(_ interval: DateInterval) { append(.text(Text(interval))) }
        public mutating func appendInterpolation(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) {
            append(.text(Text(timerInterval: timerInterval, pauseTime: pauseTime, countsDown: countsDown, showsHours: showsHours)))
        }
        public mutating func appendInterpolation(_ attributedString: AttributedString) { append(.text(Text(attributedString))) }
        public mutating func appendInterpolation(_ attributedSubstring: AttributedSubstring) { append(.text(Text(AttributedString(attributedSubstring)))) }
        public mutating func appendInterpolation(_ resource: LocalizedStringResource) { append(.text(Text(resource))) }
        public mutating func appendInterpolation(accessibilityName color: Color) { append(.text(Text(.colorName(color)))) }
    }
}

/// A number that a text can hold by a sign such as `%lld`.
public protocol _FormatSpecifiable: Equatable {
    associatedtype _Arg: CVarArg
    var _arg: _Arg { get }
    var _specifier: String { get }
    /// As a whole number, if it is one: it decides between singular and plural.
    var _number: Int64? { get }
}
extension _FormatSpecifiable { public var _number: Int64? { nil } }
extension _FormatSpecifiable where Self: BinaryInteger { public var _number: Int64? { Int64(truncatingIfNeeded: self) } }
extension Int: _FormatSpecifiable { public var _arg: Int64 { Int64(self) }; public var _specifier: String { "%lld" } }
extension Int8: _FormatSpecifiable { public var _arg: Int32 { Int32(self) }; public var _specifier: String { "%d" } }
extension Int16: _FormatSpecifiable { public var _arg: Int32 { Int32(self) }; public var _specifier: String { "%d" } }
extension Int32: _FormatSpecifiable { public var _arg: Int32 { self }; public var _specifier: String { "%d" } }
extension Int64: _FormatSpecifiable { public var _arg: Int64 { self }; public var _specifier: String { "%lld" } }
extension UInt: _FormatSpecifiable { public var _arg: UInt64 { UInt64(self) }; public var _specifier: String { "%llu" } }
extension UInt8: _FormatSpecifiable { public var _arg: UInt32 { UInt32(self) }; public var _specifier: String { "%u" } }
extension UInt16: _FormatSpecifiable { public var _arg: UInt32 { UInt32(self) }; public var _specifier: String { "%u" } }
extension UInt32: _FormatSpecifiable { public var _arg: UInt32 { self }; public var _specifier: String { "%u" } }
extension UInt64: _FormatSpecifiable { public var _arg: UInt64 { self }; public var _specifier: String { "%llu" } }
extension Float: _FormatSpecifiable { public var _arg: Float { self }; public var _specifier: String { "%f" } }
extension Double: _FormatSpecifiable { public var _arg: Double { self }; public var _specifier: String { "%lf" } }
extension CGFloat: _FormatSpecifiable { public var _arg: Double { Double(self) }; public var _specifier: String { "%lf" } }

/// A place in a format: `%lld`, `%2$@`, `%.1f`, and `%%` for a sign itself.
struct FormatPlace {
    let range: Range<String.Index>
    /// Which argument it takes, if it says so; `.none` for the next.
    let position: Int?
    /// The name of the word that stands here in a form that goes with the argument: `%#@files@`.
    var variable: String?
    /// Without its position: as `String(format:)` takes it.
    let specifier: String
    var isSign: Bool { specifier == "%%" }

    static func first(in text: String, from start: String.Index) -> FormatPlace? {
        var from = start
        while let sign = text[from...].firstIndex(of: "%") {
            var at = text.index(after: sign), position: Int?
            guard at < text.endIndex else { return nil }
            if text[at] == "%" { return FormatPlace(range: sign..<text.index(after: at), position: nil, specifier: "%%") }
            let digits = text[at...].prefix { $0.isASCII && $0.isNumber }
            if !digits.isEmpty, digits.endIndex < text.endIndex, text[digits.endIndex] == "$" {
                position = Int(digits).map { $0 - 1 }
                at = text.index(after: digits.endIndex)
            }
            if text[at...].hasPrefix("#@") {
                let name = text[at...].dropFirst(2).prefix { $0 != "@" && !$0.isWhitespace }
                if !name.isEmpty, name.endIndex < text.endIndex, text[name.endIndex] == "@" {
                    return FormatPlace(range: sign..<text.index(after: name.endIndex), position: position, variable: String(name), specifier: "%@")
                }
            }
            let rest = text[at...], flags = rest.prefix { "-+ #0123456789.'".contains($0) }, length = text[flags.endIndex...].prefix { "hlqLzjt".contains($0) }
            if length.endIndex < text.endIndex, "@dDiuUxXoOfFeEgGcCsSaA".contains(text[length.endIndex]) {
                let end = text.index(after: length.endIndex)
                return FormatPlace(range: sign..<end, position: position, specifier: "%" + text[at..<end])
            }
            from = text.index(after: sign)
        }
        return nil
    }

    func string(_ argument: LocalizedStringKey.Argument, _ locale: Locale) -> String {
        switch argument {
        case .string(let string): return string
        case .text(let text):
            var environment = EnvironmentValues()
            environment.locale = locale
            return text.string(in: environment)
        case .number(let value, let whole):
            if specifier.hasSuffix("@") { return "\(value)" }
            // A plain whole number is written as the locale groups its digits.
            if let whole, ["%d", "%ld", "%lld", "%lli", "%i"].contains(specifier) { return whole.formatted(.number.locale(locale)) }
            if let value = value as? UInt64, specifier == "%llu" || specifier == "%lu" { return value.formatted(.number.locale(locale)) }
            // As wide as the argument is, whatever width the text names: `%d` may stand where an `Int` goes.
            var specifier = specifier
            if whole != nil || value is UInt64 || value is UInt32, let kind = specifier.last {
                specifier = String(specifier.dropLast().filter { !"hlqLzjt".contains($0) }) + (value is Int64 || value is UInt64 ? "ll" : "") + String(kind)
            }
            return String(format: specifier, locale: locale, value)
        }
    }
}

extension LocalizedStringKey {
    /// The text in a language, still with the places for the arguments.
    func text(table: String?, bundle: Bundle?, _ locale: Locale) -> String {
        let numbers = arguments?.map { argument -> Int64? in if case .number(_, let number) = argument { number } else { nil } }
        return Localization.text(key, table: table, bundle: bundle, locale: locale, numbers: numbers) ?? original ?? key
    }
    /// The runs of the text in the environment's language, and what stands in them.
    func runs(table: String?, bundle: Bundle?, _ environment: EnvironmentValues) -> [(content: Content, intent: InlinePresentationIntent, link: URL?)] {
        var next = 0
        return InlineMarkdown.runs(of: text(table: table, bundle: bundle, environment.locale)).flatMap { run -> [(content: Content, intent: InlinePresentationIntent, link: URL?)] in
            guard let arguments else { return [(.string(run.text), run.intent, run.link.flatMap { URL(string: $0) })] }
            // An address may have an argument in it, as its text may.
            var parts: [(content: Content, intent: InlinePresentationIntent, link: URL?)] = [], plain = "", from = run.text.startIndex
            func argument(_ place: FormatPlace) -> Argument? {
                let index = place.position ?? next
                if place.position == nil { next += 1 }
                return arguments.indices.contains(index) ? arguments[index] : nil
            }
            var contents: [Content] = []
            while let place = FormatPlace.first(in: run.text, from: from) {
                plain += run.text[from..<place.range.lowerBound]
                from = place.range.upperBound
                if place.isSign { plain += "%" } else if let argument = argument(place) {
                    if case .text(let text) = argument {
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
