import Foundation
import HostServices

/// Finds words that are spelled wrong. No browser tells a page what its own checker knows, so the words are the page's: those of American English.
@preconcurrency @MainActor open class UITextChecker: NSObject {
    public override init() { super.init() }

    private static let list: WordList? = {
        struct Rules: Decodable { let rules: String }
        guard let answer = HostServices.now("words.read", ["language": "en_US"]), let rules = try? answer.read(Rules.self) else { return nil }
        return WordList(rules: rules.rules, words: String(decoding: answer.content, as: UTF8.self))
    }()
    static var _list: () -> WordList? = { list }
    private func words(_ language: String) -> WordList? { ["en_US", "en-US", "en"].contains(language) ? Self._list() : nil }
    open class var availableLanguages: [String] { (HostServices.now("words.known").flatMap { try? $0.read([String].self) }) ?? [] }

    /// Where the first wrong word is at or after `startingOffset`, and with `wrapFlag` before it, in UTF-16 units. `NSNotFound` if there is none, or if the language is
    /// not one that is there.
    open func rangeOfMisspelledWord(in stringToCheck: String, range: NSRange, startingAt startingOffset: Int, wrap wrapFlag: Bool, language: String) -> NSRange {
        let none = NSRange(location: NSNotFound, length: 0)
        guard let list = words(language) else { return none }
        let text = Array(stringToCheck.utf16), end = min(range.location + range.length, text.count)
        func first(_ from: Int, _ to: Int) -> NSRange? {
            guard from < to else { return nil }
            let part = String(decoding: text[from..<to], as: UTF16.self)
            for word in part.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "\u{2019}" }) {
                let own = word.drop { !$0.isLetter && !$0.isNumber }, trimmed = own.prefix(own.lastIndex { $0.isLetter || $0.isNumber }.map { own.distance(from: own.startIndex, to: $0) + 1 } ?? 0)
                // What is no word at all, or has digits in it, is not looked up.
                guard !trimmed.isEmpty, !trimmed.contains(where: \.isNumber) else { continue }
                let spoken = String(trimmed)
                if !list.isWord(spoken), !ignored.contains(spoken), !Self.hasLearnedWord(spoken) { return NSRange(location: from + trimmed.startIndex.utf16Offset(in: part), length: trimmed.utf16.count) }
            }
            return nil
        }
        let start = max(range.location, min(startingOffset, end))
        return first(start, end) ?? (wrapFlag ? first(max(0, range.location), start) : nil) ?? none
    }
    private func part(_ range: NSRange, _ string: String) -> String? {
        let text = Array(string.utf16)
        return range.location >= 0 && range.location + range.length <= text.count ? String(decoding: text[range.location..<range.location + range.length], as: UTF16.self) : nil
    }
    /// What the word there may have been meant to be, the likeliest first. Nil if the language is not there.
    open func guesses(forWordRange range: NSRange, in string: String, language: String) -> [String]? { words(language).flatMap { list in part(range, string).map(list.guesses) } }
    /// Words that begin as what stands there.
    open func completions(forPartialWordRange range: NSRange, in string: String, language: String) -> [String]? { words(language).flatMap { list in part(range, string).map(list.completions) } }

    private var ignored: Set<String> = []
    /// Words that count as right for this checker.
    open var ignoredWords: [String]? { get { Array(ignored) } set { ignored = Set(newValue ?? []) } }
    open func ignoreWord(_ wordToIgnore: String) { ignored.insert(wordToIgnore) }

    private static let learnedKey = "UITextCheckerLearnedWords"
    private class var learned: [String] { UserDefaults.standard.stringArray(forKey: learnedKey) ?? [] }
    /// Words that count as right for the app from now on.
    open class func learnWord(_ word: String) { if !hasLearnedWord(word) { UserDefaults.standard.set(learned + [word], forKey: learnedKey) } }
    open class func hasLearnedWord(_ word: String) -> Bool { learned.contains(word) }
    open class func unlearnWord(_ word: String) { UserDefaults.standard.set(learned.filter { $0 != word }, forKey: learnedKey) }
}
