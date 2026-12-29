import Foundation

/// The texts of an app in the languages it has: the `.strings` and `.stringsdict` files in the `.lproj` folders of a bundle.
///
/// They are found by the environment's locale, and read here: the bundle of a web page only knows the first language
/// of its app, and cannot say which files it has.
enum Localization {
    /// What stands for a key in one language: a text, or one for each kind of number.
    private struct Table {
        var strings: [String: String] = [:]
        var plurals: [String: [String: Any]] = [:]
    }
    private struct Place: Hashable { let folder: String; let table: String }
    nonisolated(unsafe) private static var tables: [Place: Table?] = [:]
    private static let lock = NSLock()

    /// The text for `key`, with the numbers that decide between singular and plural already in; nil where there is none.
    static func text(_ key: String, table: String?, bundle: Bundle?, locale: Locale, numbers: [Int: Int64]) -> String? {
        let bundle = bundle ?? .main, name = table ?? "Localizable"
        for folder in folders(of: locale) {
            guard let table = load(Place(folder: bundle.resourceURL?.appendingPathComponent("\(folder).lproj").path ?? "", table: name)) else { continue }
            if let forms = table.plurals[key], let text = plural(forms, locale, numbers) { return text }
            // The first language that the app has: it does not mix them.
            return table.strings[key]
        }
        return nil
    }

    /// The names that a language's folder may have, the closest first.
    static func folders(of locale: Locale) -> [String] {
        let language = locale.language, code = language.languageCode?.identifier ?? "en"
        let script = Locale.Language(identifier: language.maximalIdentifier).script?.identifier, region = language.region?.identifier
        var names: [String] = []
        if let script, let region { names.append("\(code)-\(script)-\(region)") }
        if let region { names += ["\(code)-\(region)", "\(code)_\(region)"] }
        if let script { names.append("\(code)-\(script)") }
        return names + [code, "Base"]
    }

    private static func load(_ place: Place) -> Table? {
        lock.withLock {
            if let known = tables[place] { return known }
            func file(_ kind: String) -> [String: Any]? {
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: "\(place.folder)/\(place.table).\(kind)")) else { return nil }
                return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
            }
            let strings = file("strings"), plurals = file("stringsdict")
            let table = strings == nil && plurals == nil ? nil : Table(strings: strings as? [String: String] ?? [:], plurals: plurals as? [String: [String: Any]] ?? [:])
            tables[place] = .some(table)
            return table
        }
    }

    /// Puts the form that goes with a number in place of each `%#@name@`.
    private static func plural(_ entry: [String: Any], _ locale: Locale, _ numbers: [Int: Int64]) -> String? {
        guard var text = entry["NSStringLocalizedFormatKey"] as? String else { return nil }
        var position = 0
        while let start = text.range(of: "%#@") ?? text.range(of: "#@"), let end = text.range(of: "@", range: start.upperBound..<text.endIndex) {
            let name = String(text[start.upperBound..<end.lowerBound])
            guard let forms = entry[name] as? [String: String] else { return nil }
            position += 1
            let number = numbers[position - 1] ?? 0
            let kind = number == 0 && forms["zero"] != nil ? "zero" : category(of: number, in: locale)
            guard let form = forms[kind] ?? forms["other"] else { return nil }
            text.replaceSubrange(start.lowerBound..<end.upperBound, with: form)
        }
        return text
    }

    /// Which form of a word goes with a number.
    static func category(of number: Int64, in locale: Locale) -> String {
        let last = abs(number % 10), lastTwo = abs(number % 100)
        switch locale.language.languageCode?.identifier ?? "en" {
        case "zh", "ja", "ko", "th", "vi", "id", "ms": return "other"
        case "fr", "pt", "hi": return number == 0 || number == 1 ? "one" : "other"
        case "ru", "uk", "be", "sr", "hr", "bs":
            if last == 1, lastTwo != 11 { return "one" }
            return (2...4).contains(last) && !(12...14).contains(lastTwo) ? "few" : "many"
        case "pl":
            if number == 1 { return "one" }
            return (2...4).contains(last) && !(12...14).contains(lastTwo) ? "few" : "many"
        case "cs", "sk": return number == 1 ? "one" : (2...4).contains(number) ? "few" : "other"
        case "ar": return number == 0 ? "zero" : number == 1 ? "one" : number == 2 ? "two" : (3...10).contains(lastTwo) ? "few" : lastTwo >= 11 ? "many" : "other"
        case "he": return number == 1 ? "one" : number == 2 ? "two" : "other"
        default: return number == 1 ? "one" : "other"
        }
    }
}
