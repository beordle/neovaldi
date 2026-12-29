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
        enum Rule: Hashable, Sendable { case variable, exact(CGFloat), multiple(CGFloat), leading(CGFloat) }
        let rule: Rule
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
        let key: LocalizedStringKey
        public init(_ value: String) { key = LocalizedStringKey(value) }
        public init(stringLiteral value: String) { self.init(value) }
        public init(stringInterpolation: LocalizedStringKey.StringInterpolation) { key = LocalizedStringKey(stringInterpolation: stringInterpolation) }

        func string(_ key: String? = nil, table: String?, bundle: Bundle?, locale: Locale) -> String {
            let name = key ?? self.key.key, arguments = self.key.arguments
            let text = Localization.text(name, table: table, bundle: bundle, locale: locale, numbers: [:]) ?? self.key.key
            guard let arguments else { return text }
            var result = "", from = text.startIndex, next = 0
            while let place = FormatPlace.first(in: text, from: from) {
                result += text[from..<place.range.lowerBound]
                from = place.range.upperBound
                if place.isSign { result += "%"; continue }
                let index = place.position ?? next
                if place.position == nil { next += 1 }
                if arguments.indices.contains(index) { result += place.string(arguments[index], locale) }
            }
            return result + text[from...]
        }
    }
    public init(localized keyAndValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = keyAndValue.string(table: table, bundle: bundle, locale: locale)
    }
    public init(localized key: StaticString, defaultValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = defaultValue.string("\(key)", table: table, bundle: bundle, locale: locale)
    }
    public init(localized resource: LocalizedStringResource) {
        self = resource.defaultValue.string(resource.key, table: resource.table, bundle: resource.bundle.bundle, locale: resource.locale)
    }
}

/// A key and where to look it up, for whoever shows it to do so.
public struct LocalizedStringResource: ExpressibleByStringInterpolation, Equatable, Sendable {
    public enum BundleDescription: Equatable, @unchecked Sendable {
        case main, forClass(AnyClass), atURL(URL)
        public static func == (a: BundleDescription, b: BundleDescription) -> Bool { a.bundle == b.bundle }
        var bundle: Bundle? {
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
        (key, defaultValue, self.table, self.locale, self.bundle) = (keyAndValue.key.key, keyAndValue, table, locale, bundle)
    }
    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        (self.key, self.defaultValue, self.table, self.locale, self.bundle) = ("\(key)", defaultValue, table, locale, bundle)
    }
    public init(stringLiteral value: String) { self.init(String.LocalizationValue(value)) }
    public init(stringInterpolation: LocalizedStringKey.StringInterpolation) { self.init(String.LocalizationValue(stringInterpolation: stringInterpolation)) }
}
#endif

extension AttributeScopes {
    /// What a text view shows of an attributed string.
    public struct SwiftUIAttributes: AttributeScope {
        public let font: FontAttribute
        public let foregroundColor: ForegroundColorAttribute
        public let backgroundColor: BackgroundColorAttribute
        public let strikethroughStyle: StrikethroughStyleAttribute
        public let underlineStyle: UnderlineStyleAttribute
        public let kern: KerningAttribute
        public let tracking: TrackingAttribute
        public let baselineOffset: BaselineOffsetAttribute
        #if !canImport(Darwin)
        public let inlinePresentationIntent: InlinePresentationIntentAttribute
        #endif
        public let foundation: FoundationAttributes

        public enum FontAttribute: AttributedStringKey { public typealias Value = Font; public static let name = "SwiftUI.Font" }
        public enum ForegroundColorAttribute: AttributedStringKey { public typealias Value = Color; public static let name = "SwiftUI.ForegroundColor" }
        public enum BackgroundColorAttribute: AttributedStringKey { public typealias Value = Color; public static let name = "SwiftUI.BackgroundColor" }
        public enum StrikethroughStyleAttribute: AttributedStringKey { public typealias Value = Text.LineStyle; public static let name = "SwiftUI.StrikethroughStyle" }
        public enum UnderlineStyleAttribute: AttributedStringKey { public typealias Value = Text.LineStyle; public static let name = "SwiftUI.UnderlineStyle" }
        public enum KerningAttribute: AttributedStringKey { public typealias Value = CGFloat; public static let name = "SwiftUI.Kern" }
        public enum TrackingAttribute: AttributedStringKey { public typealias Value = CGFloat; public static let name = "SwiftUI.Tracking" }
        public enum BaselineOffsetAttribute: AttributedStringKey { public typealias Value = CGFloat; public static let name = "SwiftUI.BaselineOffset" }
        #if !canImport(Darwin)
        public enum InlinePresentationIntentAttribute: AttributedStringKey { public typealias Value = InlinePresentationIntent; public static let name = "NSInlinePresentationIntent" }
        #endif
    }
    public var swiftUI: SwiftUIAttributes.Type { SwiftUIAttributes.self }
}
extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.SwiftUIAttributes, T>) -> T { self[T.self] }
}
