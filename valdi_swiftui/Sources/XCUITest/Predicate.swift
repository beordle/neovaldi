import Foundation

/// Stands for `NSPredicate(format:)`, which Foundation declares unavailable outside Apple's systems: comparisons of an element's
/// `label`, `identifier`, `value`, `isEnabled`, `isSelected`, `isHittable` and `exists`, joined by AND or by OR.
public struct FormatPredicate {
    enum Operator: String, CaseIterable { case contains = "CONTAINS", begins = "BEGINSWITH", ends = "ENDSWITH", equals = "==", differs = "!=" }
    struct Comparison { let key: String; let by: Operator; let ignoresCase: Bool; let wanted: String }

    /// One of the groups has to hold, and in it all comparisons.
    let groups: [[Comparison]]
    let format: String

    public init(format: String, _ arguments: Any...) {
        self.format = format
        var arguments = arguments[...]
        groups = format.components(separatedBy: " OR ").map { group in
            group.components(separatedBy: " AND ").map { text in
                let words = text.split(separator: " ", maxSplits: 2).map(String.init)
                guard words.count == 3, let by = Operator(rawValue: words[1].replacingOccurrences(of: "[c]", with: "").uppercased()) else {
                    fatalError("FormatPredicate does not know \"\(text)\"")
                }
                let wanted = words[2] == "%@" ? "\(arguments.popFirst() ?? "")" : words[2].trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                return Comparison(key: words[0], by: by, ignoresCase: words[1].hasSuffix("[c]"), wanted: wanted)
            }
        }
    }

    func holds(_ value: (String) -> String) -> Bool {
        groups.contains { $0.allSatisfy { comparison in
            var (there, wanted) = (value(comparison.key), comparison.wanted)
            if comparison.ignoresCase { (there, wanted) = (there.lowercased(), wanted.lowercased()) }
            return switch comparison.by {
            case .contains: there.contains(wanted)
            case .begins: there.hasPrefix(wanted)
            case .ends: there.hasSuffix(wanted)
            case .equals: there == wanted || ["true", "YES", "1"].contains(there) && ["true", "YES", "1"].contains(wanted)
            case .differs: there != wanted
            }
        } }
    }
}
