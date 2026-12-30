import Foundation

/// What is put into a text that is looked up.
package enum TextArgument: Equatable, @unchecked Sendable {
    /// Text as it is, which no Markdown is looked for in.
    case string(String), number(any CVarArg, Int64?), content(any TextContent)
    package static func == (a: TextArgument, b: TextArgument) -> Bool {
        switch (a, b) {
        case (.string(let a), .string(let b)): a == b
        case (.number(let a, _), .number(let b, _)): a._cVarArgEncoding == b._cVarArgEncoding
        case (.content(let a), .content(let b)): a.isSame(as: b)
        default: false
        }
    }
}
/// Something that says what it is only in a language.
package protocol TextContent: Sendable {
    func string(in locale: Locale) -> String
    func isSame(as other: any TextContent) -> Bool
}
extension TextContent where Self: Equatable { package func isSame(as other: any TextContent) -> Bool { other as? Self == self } }

/// A key to look up in the app's translations, with the places for what is put into it, and that beside it.
package struct LocalizedText: Equatable, Sendable {
    package let key: String
    /// What goes in where the key has a `%`; nil for a key that was written as one text, whose `%` is one.
    package let arguments: [TextArgument]?
    /// The text where there is no translation, for a key that is not itself the text.
    private var original: String?

    package init(_ value: String) { (key, arguments) = (value, nil) }
    package init(_ parts: Parts) { (key, arguments) = (parts.key, parts.arguments) }
    private init(key: String, arguments: [TextArgument]?, original: String?) { (self.key, self.arguments, self.original) = (key, arguments, original) }
    /// The same text under another key.
    package func known(as key: String) -> LocalizedText { key == self.key ? self : LocalizedText(key: key, arguments: arguments, original: original ?? self.key) }

    /// The text in a language, still with the places for the arguments.
    package func text(table: String?, bundle: Bundle?, _ locale: Locale) -> String {
        let numbers = arguments?.map { argument -> Int64? in if case .number(_, let number) = argument { number } else { nil } }
        return Localization.text(key, table: table, bundle: bundle, locale: locale, numbers: numbers) ?? original ?? key
    }
    /// The text in a language with everything in its place.
    package func string(table: String?, bundle: Bundle?, _ locale: Locale) -> String {
        let locale = locale.known, text = text(table: table, bundle: bundle, locale)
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

    /// What an interpolated text is collected in.
    package struct Parts {
        package private(set) var key = "", arguments: [TextArgument] = []
        package init() {}
        package mutating func add(_ literal: String) { key += literal.replacing("%", with: "%%") }
        package mutating func add(_ argument: TextArgument, _ specifier: String = "%@") {
            key += specifier
            arguments.append(argument)
        }
    }
}

extension Locale {
    /// The language and region that the reader has set. On a web page Foundation knows neither, whatever `current` says;
    /// the page tells them by the setting that Apple's systems have for them.
    package static var ofTheReader: Locale { UserDefaults.standard.string(forKey: "AppleLocale").map(Locale.init(identifier:)) ?? .current }
    /// This one, or the reader's if it was only meant to be that.
    package var known: Locale { self == .current || self == .autoupdatingCurrent ? .ofTheReader : self }
}
extension FormatStyle {
    /// As a language writes it, unless the format says one of its own.
    package func read(in locale: Locale) -> Self {
        let isOfTheReader = self == self.locale(.autoupdatingCurrent) || self == self.locale(.current)
        return isOfTheReader ? self.locale(locale) : self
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
package struct FormatPlace {
    package let range: Range<String.Index>
    /// Which argument it takes, if it says so; `.none` for the next.
    package let position: Int?
    /// The name of the word that stands here in a form that goes with the argument: `%#@files@`.
    package var variable: String?
    /// Without its position: as `String(format:)` takes it.
    package let specifier: String
    package var isSign: Bool { specifier == "%%" }

    package static func first(in text: String, from start: String.Index) -> FormatPlace? {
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

    package func string(_ argument: TextArgument, _ locale: Locale) -> String {
        switch argument {
        case .string(let string): return string
        case .content(let content): return content.string(in: locale)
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
