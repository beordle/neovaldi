/// The words of a language with the endings and beginnings that they can have, out of the two files of a Hunspell dictionary.
struct WordList {
    private struct Affix {
        let flag: Character, stripped: String, added: String
        /// Which letters the word has at that end; an empty set is for any.
        let condition: [(letters: Set<Character>, isOther: Bool)]
        func suits(_ word: some BidirectionalCollection<Character>, atEnd: Bool) -> Bool {
            guard word.count >= condition.count else { return false }
            return zip(atEnd ? word.suffix(condition.count).map(\.self) : word.prefix(condition.count).map(\.self), condition).allSatisfy { $1.letters.isEmpty || $1.letters.contains($0) != $1.isOther }
        }
    }
    private var words: [String: Set<Character>] = [:]
    /// By what they put at the word.
    private var endings: [String: [Affix]] = [:], beginnings: [String: [Affix]] = [:]
    private var longest = (ending: 0, beginning: 0), silent: Character?, partial: Character?
    /// What is often written for something else.
    private var mistakes: [(String, String)] = []
    private var letters: [Character] = []

    init(rules: String, words list: String) {
        for line in rules.split(separator: "\n") {
            let parts = line.split(separator: " ").map(String.init)
            switch parts.first {
            case "SFX" where parts.count >= 5, "PFX" where parts.count >= 5:
                let affix = Affix(flag: Character(parts[1]), stripped: parts[2] == "0" ? "" : parts[2], added: parts[3] == "0" ? "" : parts[3], condition: Self.condition(parts[4]))
                if parts[0] == "SFX" {
                    endings[affix.added, default: []].append(affix)
                    longest.ending = max(longest.ending, affix.added.count)
                } else {
                    beginnings[affix.added, default: []].append(affix)
                    longest.beginning = max(longest.beginning, affix.added.count)
                }
            case "REP" where parts.count == 3: mistakes.append((parts[1], parts[2].replacingOccurrences(of: "_", with: " ")))
            case "TRY": letters = Array(parts[1])
            case "NOSUGGEST": silent = parts[1].first
            case "ONLYINCOMPOUND": partial = parts[1].first
            default: break
            }
        }
        words.reserveCapacity(50_000)
        for line in list.utf8.split(separator: UInt8(ascii: "\n")).dropFirst() {
            let parts = line.split(separator: UInt8(ascii: "/"), maxSplits: 1), word = String(decoding: parts[0], as: UTF8.self)
            words[word, default: []].formUnion(parts.count > 1 ? String(decoding: parts[1], as: UTF8.self) : "")
        }
    }
    private static func condition(_ text: String) -> [(letters: Set<Character>, isOther: Bool)] {
        var all: [(letters: Set<Character>, isOther: Bool)] = [], open: (Set<Character>, Bool)?
        for letter in text {
            switch (letter, open) {
            case ("[", _): open = ([], false)
            case ("]", let set?): all.append(set); open = nil
            case ("^", (let set, _)?) where set.isEmpty: open = (set, true)
            case (_, (let set, let isOther)?): open = (set.union([letter]), isOther)
            case (".", nil): all.append(([], false))
            case (_, nil): all.append(([letter], false))
            }
        }
        return all
    }

    /// Whether it is one of the words, or one of them with what belongs to it.
    private func isForm(_ word: String) -> Bool {
        if let flags = words[word], partial.map({ !flags.contains($0) }) ?? true { return true }
        if hasStem(word, nil) { return true }
        for length in 1...max(1, min(longest.beginning, word.count - 1)) where word.count > 1 {
            for affix in beginnings[String(word.prefix(length))] ?? [] {
                let stem = affix.stripped + word.dropFirst(length)
                guard affix.suits(stem, atEnd: false) else { continue }
                if words[stem]?.contains(affix.flag) == true || hasStem(stem, affix.flag) { return true }
            }
        }
        return false
    }
    private func hasStem(_ word: String, _ other: Character?) -> Bool {
        for length in 1...max(1, min(longest.ending, word.count - 1)) where word.count > 1 {
            for affix in endings[String(word.suffix(length))] ?? [] {
                let stem = word.dropLast(length) + affix.stripped
                if affix.suits(stem, atEnd: true), let flags = words[String(stem)], flags.contains(affix.flag), other.map(flags.contains) ?? true { return true }
            }
        }
        return false
    }
    /// As it stands, or as at the beginning of a sentence, or as a name or a word in capitals.
    func isWord(_ word: String) -> Bool {
        let word = word.replacingOccurrences(of: "\u{2019}", with: "'")
        if isForm(word) { return true }
        guard let first = word.first, first.isUppercase else { return false }
        let rest = word.dropFirst()
        if rest == rest.lowercased() { return isForm(word.lowercased()) }
        return word == word.uppercased() && (isForm(word.lowercased()) || isForm(first.uppercased() + rest.lowercased()))
    }

    /// Words that it may have been meant to be, the likeliest first.
    func guesses(_ word: String) -> [String] {
        let text = word.lowercased(), all = Array(text)
        var found: [String] = []
        func take(_ guess: String) {
            guard guess != text, !found.contains(guess) else { return }
            let parts = guess.split(separator: " ").map(String.init)
            guard !parts.isEmpty, parts.allSatisfy({ part in words[part].map { flags in silent.map { !flags.contains($0) } ?? true } ?? true && (isForm(part) || isForm(part.prefix(1).uppercased() + part.dropFirst())) }) else { return }
            found.append(guess)
        }
        let name = text.prefix(1).uppercased() + text.dropFirst()
        if word == text, isForm(name) { found.append(name) }
        for (wrong, right) in mistakes {
            var from = text.startIndex
            while let place = text.range(of: wrong, range: from..<text.endIndex) {
                take(text.replacingCharacters(in: place, with: right))
                from = text.index(after: place.lowerBound)
            }
        }
        for at in all.indices.dropLast() { var next = all; next.swapAt(at, at + 1); take(String(next)) }
        for at in all.indices { var next = all; next.remove(at: at); take(String(next)) }
        for letter in letters where letter.isLowercase || letter == "'" {
            for at in all.indices { var next = all; next[at] = letter; take(String(next)) }
            for at in 0...all.count { take(String(all[..<at] + [letter] + all[at...])) }
        }
        for at in all.indices.dropFirst() { take(String(all[..<at]) + " " + String(all[at...])) }
        guard let first = word.first, first.isUppercase else { return found.map { isForm($0) || $0.contains(" ") ? $0 : $0.prefix(1).uppercased() + $0.dropFirst() } }
        return found.map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }
    /// Words that begin so, the shortest first.
    func completions(_ beginning: String) -> [String] {
        guard !beginning.isEmpty else { return [] }
        let isName = beginning.first!.isUppercase, lower = beginning.lowercased()
        return words.filter { word, flags in (word.hasPrefix(beginning) || word.hasPrefix(lower)) && word != beginning && (silent.map { !flags.contains($0) } ?? true) && (partial.map { !flags.contains($0) } ?? true) }
            .map { isName ? $0.key.prefix(1).uppercased() + $0.key.dropFirst() : $0.key }.sorted { ($0.count, $0) < ($1.count, $1) }
    }
}
