/// Swift source, with what stands in strings, comments and brackets told from the rest.
public struct SourceText {
    public let characters: [Character]
    /// Whether a character stands outside of strings, comments and brackets.
    private let plain: [Bool]
    public func isPlain(_ index: Int) -> Bool { plain[index] }
    public let isComment: [Bool]

    public init(_ text: String) {
        let characters = Array(text)
        self.characters = characters
        var plain = Array(repeating: false, count: characters.count), isComment = plain
        var open: [Character] = [], at = 0
        func starts(_ word: String) -> Bool { at + word.count <= characters.count && characters[at..<at + word.count].elementsEqual(word) }
        func skip(to end: String) { while at < characters.count, !starts(end) { at += characters[at] == "\\" ? 2 : 1 }; at += end.count }
        /// To the end of a string, past what is put into it, which may have strings of its own.
        func skipString(_ end: String) {
            at += end.count
            while at < characters.count, !starts(end) {
                guard characters[at] == "\\" else { at += 1; continue }
                at += 2
                guard at <= characters.count, characters[at - 1] == "(" else { continue }
                var depth = 1
                while at < characters.count, depth > 0 {
                    if starts("\"\"\"") { skipString("\"\"\"") } else if characters[at] == "\"" { skipString("\"") } else {
                        if characters[at] == "(" { depth += 1 } else if characters[at] == ")" { depth -= 1 }
                        at += 1
                    }
                }
            }
            at += end.count
        }
        while at < characters.count {
            let character = characters[at]
            if starts("//") || starts("/*") {
                let start = at
                if starts("/*") { skip(to: "*/") } else { while at < characters.count, characters[at] != "\n" { at += 1 } }
                for index in start..<min(at, characters.count) { isComment[index] = true }
            } else if starts("\"\"\"") { skipString("\"\"\"") } else if character == "\"" { skipString("\"") } else {
                if open.isEmpty { plain[at] = true }
                if "([{".contains(character) { open.append(character) } else if ")]}".contains(character) {
                    while open.last == "<" { open.removeLast() }
                    _ = open.popLast()
                }
                // The commas and colons of `Dictionary<String, [Int]>` are the type's own.
                if character == "<", at > 0, !characters[at - 1].isWhitespace { open.append(character) }
                if character == ">", open.last == "<", characters[at - 1] != "-" { open.removeLast() }
                at += 1
            }
        }
        (self.plain, self.isComment) = (plain, isComment)
    }

    public func first(_ character: Character, in range: Range<Int>) -> Int? {
        range.first { index in
            guard plain[index], characters[index] == character else { return false }
            guard character == "=" else { return true }
            return !(index + 1 < characters.count && characters[index + 1] == "=") && !(index > 0 && "=!<>".contains(characters[index - 1]))
        }
    }

    private func isWord(_ character: Character) -> Bool { character == "_" || character.isLetter || character.isNumber }
    public var words: Set<String> {
        var words: Set<String> = [], word = ""
        for (index, character) in characters.enumerated() {
            if plain[index], isWord(character) { word.append(character) } else if !word.isEmpty { words.insert(word); word = "" }
        }
        return word.isEmpty ? words : words.union([word])
    }
    /// Those before a character that stands outside of brackets, in their order.
    public func words(before end: Character) -> [String] {
        characters[..<(first(end, in: 0..<characters.count) ?? characters.count)].split { !isWord($0) }.map { String($0) }
    }
    public func word(after word: String) -> String? { index(ofWord: word).map { String(characters[($0 + word.count)...].drop { $0.isWhitespace }.prefix(while: isWord)) } }
    public func index(ofWord word: String) -> Int? {
        characters.indices.first { index in
            plain[index] && index + word.count < characters.count && characters[index..<index + word.count].elementsEqual(word)
                && (index == 0 || !isWord(characters[index - 1])) && !isWord(characters[index + word.count])
        }
    }
}
extension String {
    public var trimmed: String { String(drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed()) }
}
