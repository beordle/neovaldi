import Foundation

// What Apple's Foundation has for texts, where the system's own has it not.
#if !canImport(Darwin)

/// What a part of a text is meant as.
public struct InlinePresentationIntent: OptionSet, Hashable, Sendable, Codable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let emphasized = InlinePresentationIntent(rawValue: 1), stronglyEmphasized = InlinePresentationIntent(rawValue: 2), code = InlinePresentationIntent(rawValue: 4)
    public static let strikethrough = InlinePresentationIntent(rawValue: 32), softBreak = InlinePresentationIntent(rawValue: 64), lineBreak = InlinePresentationIntent(rawValue: 128)
}

extension AttributeScopes.FoundationAttributes {
    public enum InlinePresentationIntentAttribute: CodableAttributedStringKey { public typealias Value = InlinePresentationIntent; public static let name = "NSInlinePresentationIntent" }
}
extension AttributeScopes {
    /// The attributes of Foundation that the open one lacks.
    public struct _FoundationTextAttributes: AttributeScope { public let inlinePresentationIntent: FoundationAttributes.InlinePresentationIntentAttribute }
}
extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes._FoundationTextAttributes, T>) -> T { self[T.self] }
}

extension AttributedString {
    public struct MarkdownParsingOptions: Sendable {
        public enum InterpretedSyntax: Hashable, Sendable { case full, inlineOnly, inlineOnlyPreservingWhitespace }
        public enum FailurePolicy: Hashable, Sendable { case throwError, returnPartiallyParsedIfPossible }
        public var allowsExtendedAttributes: Bool
        public var interpretedSyntax: InterpretedSyntax
        public var failurePolicy: FailurePolicy
        public var languageCode: String?
        public init(allowsExtendedAttributes: Bool = false, interpretedSyntax: InterpretedSyntax = .full, failurePolicy: FailurePolicy = .throwError, languageCode: String? = nil) {
            (self.allowsExtendedAttributes, self.interpretedSyntax, self.failurePolicy, self.languageCode) = (allowsExtendedAttributes, interpretedSyntax, failurePolicy, languageCode)
        }
    }

    /// The marks of paragraphs, such as those of headings and lists, are taken away: a text view shows none of them on Apple's systems either.
    public init(markdown: String, options: MarkdownParsingOptions = MarkdownParsingOptions(), baseURL: URL? = nil) throws {
        var source = markdown
        switch options.interpretedSyntax {
        case .inlineOnlyPreservingWhitespace: break
        case .inlineOnly: source = source.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        case .full:
            let marks = #/^\s*(#{1,6}\s+|[-*+]\s+|\d+[.)]\s+|>\s?)/#
            source = source.split(separator: "\n\n").map { paragraph in
                let lines = paragraph.split(separator: "\n")
                return lines.map { line in (line.firstMatch(of: marks) != nil, line.replacing(marks, with: "", maxReplacements: 1)) }
                    .reduce(into: "") { text, line in text += (text.isEmpty || line.0 ? "" : " ") + line.1 }
            }.joined()
        }
        self = InlineMarkdown.runs(of: source).reduce(into: AttributedString()) { whole, run in
            var part = AttributedString(run.text)
            if !run.intent.isEmpty { part.inlinePresentationIntent = run.intent }
            if let link = run.link { part.link = URL(string: link, relativeTo: baseURL) }
            if let language = options.languageCode { part.languageIdentifier = language }
            whole += part
        }
    }
    public init(markdown: Data, options: MarkdownParsingOptions = MarkdownParsingOptions(), baseURL: URL? = nil) throws {
        try self.init(markdown: String(decoding: markdown, as: UTF8.self), options: options, baseURL: baseURL)
    }

    /// The distance from one line's baseline to the next one's.
    public struct LineHeight: Hashable, Sendable {
        package enum Rule: Hashable, Sendable { case variable, exact(CGFloat), multiple(CGFloat), leading(CGFloat) }
        package let rule: Rule
        /// What the fonts of the line take.
        public static var variable: LineHeight { LineHeight(rule: .variable) }
        public static var normal: LineHeight { multiple(factor: 1.2) }
        public static var tight: LineHeight { multiple(factor: 1.05) }
        public static var loose: LineHeight { multiple(factor: 1.45) }
        public static func exact(points: CGFloat) -> LineHeight { LineHeight(rule: .exact(points)) }
        public static func multiple(factor: CGFloat) -> LineHeight { LineHeight(rule: .multiple(factor)) }
        public static func leading(increase: CGFloat) -> LineHeight { LineHeight(rule: .leading(increase)) }
    }
}

extension String {
    /// A key with what is put into it, as `LocalizedStringKey` is for a view.
    public struct LocalizationValue: ExpressibleByStringInterpolation, Equatable, Sendable {
        package let content: LocalizedText
        public init(_ value: String) { content = LocalizedText(value) }
        public init(stringLiteral value: String) { self.init(value) }
        public init(stringInterpolation: StringInterpolation) { content = LocalizedText(stringInterpolation.parts) }

        public struct StringInterpolation: StringInterpolationProtocol {
            fileprivate var parts = LocalizedText.Parts()
            public init(literalCapacity: Int, interpolationCount: Int) {}
            public mutating func appendLiteral(_ literal: String) { parts.add(literal) }
            public mutating func appendInterpolation(_ string: String) { parts.add(.string(string)) }
            public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T) { parts.add(.number(value._arg, value._number), value._specifier) }
            public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) { parts.add(.number(value._arg, value._number), specifier) }
            public mutating func appendInterpolation<Subject: ReferenceConvertible>(_ subject: Subject, formatter: Formatter? = nil) {
                parts.add(.string(formatter?.string(for: subject) ?? "\(subject)"))
            }
            public mutating func appendInterpolation<Subject: NSObject>(_ subject: Subject, formatter: Formatter? = nil) {
                parts.add(.string(formatter?.string(for: subject) ?? "\(subject)"))
            }
            public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { parts.add(.content(Formatted(input: input, format: format))) }
            public mutating func appendInterpolation(_ attributedString: AttributedString) { parts.add(.string(String(attributedString.characters))) }
            public mutating func appendInterpolation(_ resource: LocalizedStringResource) { parts.add(.content(resource)) }
        }
    }
    public init(localized keyAndValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = keyAndValue.content.string(table: table, bundle: bundle, locale)
    }
    public init(localized key: StaticString, defaultValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = defaultValue.content.known(as: "\(key)").string(table: table, bundle: bundle, locale)
    }
    public init(localized resource: LocalizedStringResource) { self = resource.string(in: resource.locale) }
}
/// A value and how it is written, which follows the language of the text that it is in.
private struct Formatted<F: FormatStyle>: TextContent, Equatable, @unchecked Sendable where F.FormatInput: Equatable, F.FormatOutput == String {
    let input: F.FormatInput, format: F
    func string(in locale: Locale) -> String { format.read(in: locale).format(input) }
}

/// A key and where to look it up, for whoever shows it to do so.
public struct LocalizedStringResource: ExpressibleByStringInterpolation, Equatable, Sendable, TextContent {
    public enum BundleDescription: Equatable, @unchecked Sendable {
        case main, forClass(AnyClass), atURL(URL)
        public static func == (a: BundleDescription, b: BundleDescription) -> Bool { a.bundle == b.bundle }
        package var bundle: Bundle? {
            switch self {
            case .main: .main
            case .forClass(let type): Bundle(for: type)
            case .atURL(let url): Bundle(url: url)
            }
        }
    }
    public let key: String
    public let defaultValue: String.LocalizationValue
    public let table: String?
    public var bundle: BundleDescription
    public var locale: Locale

    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        (key, defaultValue, self.table, self.locale, self.bundle) = (keyAndValue.content.key, keyAndValue, table, locale, bundle)
    }
    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        (self.key, self.defaultValue, self.table, self.locale, self.bundle) = ("\(key)", defaultValue, table, locale, bundle)
    }
    /// With a bundle itself in place of what describes one.
    @_disfavoredOverload
    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: Bundle, comment: StaticString? = nil) {
        self.init(keyAndValue, table: table, locale: locale, bundle: .atURL(bundle.bundleURL), comment: comment)
    }
    @_disfavoredOverload
    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: Bundle, comment: StaticString? = nil) {
        self.init(key, defaultValue: defaultValue, table: table, locale: locale, bundle: .atURL(bundle.bundleURL), comment: comment)
    }
    public init(stringLiteral value: String) { self.init(String.LocalizationValue(value)) }
    public init(stringInterpolation: String.LocalizationValue.StringInterpolation) { self.init(String.LocalizationValue(stringInterpolation: stringInterpolation)) }

    /// The text to look up, by this key.
    package var content: LocalizedText { defaultValue.content.known(as: key) }
    package func string(in locale: Locale) -> String { content.string(table: table, bundle: bundle.bundle, locale) }
}
/// What can say its name in the app's languages.
public protocol CustomLocalizedStringResourceConvertible { var localizedStringResource: LocalizedStringResource { get } }
#endif
