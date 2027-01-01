import Foundation
import Testing
@testable import UIKit

@MainActor @Suite(.serialized) struct TextCheckerTests {
    private static let list: WordList = {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../valdi_glass/web/words")
        func text(_ name: String) -> String { try! String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) }
        return WordList(rules: text("en_US.aff"), words: text("en_US.dic"))
    }()
    init() { UITextChecker._list = { Self.list } }

    @Test(arguments: ["swift", "Swift", "SWIFT", "words", "silkworm", "running", "happily", "unhappiness", "don't", "don\u{2019}t", "I", "Paris", "PARIS", "children's", "reopened", "NASA", "cafe"]) func itKnowsWords(_ word: String) { #expect(Self.list.isWord(word)) }
    @Test(arguments: ["swfit", "paris", "runing", "sWift", "unhappy's's", "x1", "qwerty'", "reswiftly", "ing", ""]) func itKnowsNoOthers(_ word: String) { #expect(!Self.list.isWord(word)) }

    @Test func theFirstWrongWordIsFound() {
        let checker = UITextChecker(), text = "A 😀 smal word, a larg one and 3rd x86.", whole = NSRange(location: 0, length: text.utf16.count)
        func find(_ start: Int, _ wrap: Bool, _ language: String = "en") -> String? {
            let range = checker.rangeOfMisspelledWord(in: text, range: whole, startingAt: start, wrap: wrap, language: language)
            return range.location == NSNotFound ? nil : (text as NSString).substring(with: range)
        }
        #expect(find(0, false) == "smal" && find(10, false) == "larg" && find(25, false) == nil && find(25, true) == "smal" && find(0, false, "xx") == nil)
        checker.ignoreWord("smal")
        #expect(find(0, false) == "larg")
        UITextChecker.learnWord("larg")
        #expect(find(0, true) == nil && UITextChecker.hasLearnedWord("larg"))
        UITextChecker.unlearnWord("larg")
        #expect(find(0, true) == "larg")
        #expect(checker.rangeOfMisspelledWord(in: "silkworn", range: NSRange(location: 0, length: 8), startingAt: 0, wrap: false, language: "en") == NSRange(location: 0, length: 8))
    }
    @Test func itGuessesAndCompletes() throws {
        let checker = UITextChecker()
        func guesses(_ word: String) -> [String] { checker.guesses(forWordRange: NSRange(location: 0, length: word.utf16.count), in: word, language: "en_US") ?? [] }
        #expect(guesses("teh").contains("the") && guesses("recieve").first == "receive" && guesses("Wrold").first == "World" && guesses("alot").contains("a lot") && guesses("paris").contains("Paris"))
        let words = try #require(checker.completions(forPartialWordRange: NSRange(location: 2, length: 6), in: "a silkwo", language: "en_US"))
        #expect(words == ["silkworm"])
        #expect(checker.completions(forPartialWordRange: NSRange(location: 0, length: 1), in: "a", language: "de") == nil)
    }
}
