/// `@Entry var name: Type = value` in an extension of environment, focused, container or transaction values: a key
/// of its own for the value, and a property that reads and writes by it.
func expandEntry(_ declaration: String, role: String, around: String) throws -> String {
    let property = try Property(declaration)
    guard role == "peer" else {
        return "get { self[__Key_\(property.name).self] }\nset { self[__Key_\(property.name).self] = newValue }"
    }
    let keys = ["EnvironmentValues": "EnvironmentKey", "FocusedValues": "FocusedValueKey", "ContainerValues": "ContainerValueKey", "Transaction": "TransactionKey"]
    guard let key = keys.first(where: { SourceText(around).words.contains($0.key) })?.value else {
        throw MacroError(description: "'@Entry' macro can only attach to var declarations inside extensions of EnvironmentValues, Transaction, ContainerValues, or FocusedValues")
    }
    let head = "private struct __Key_\(property.name): SwiftUI.\(key) {\n"
    if key == "FocusedValueKey" {
        guard let type = property.type, let wrapped = unwrapped(type), property.value == nil else {
            throw MacroError(description: "'@Entry' in FocusedValues needs an optional type and no value")
        }
        return head + "typealias Value = \(wrapped)\n}"
    }
    guard let type = property.type ?? property.value.flatMap(typeOfLiteral) else {
        // The value says what type it has.
        guard let value = property.value else { throw MacroError(description: "'@Entry' needs a type or a value") }
        return head + "nonisolated(unsafe) static let defaultValue = \(value)\n}"
    }
    guard let value = property.value ?? (unwrapped(type) != nil ? "nil" : nil) else {
        throw MacroError(description: "'@Entry' needs a default value for a type that is not optional")
    }
    return head + "typealias Value = \(type)\nstatic var defaultValue: Value {\n\(value)\n}\n}"
}

/// The type of a plain literal, which then needs no storage of its own.
private func typeOfLiteral(_ value: String) -> String? {
    if value == "true" || value == "false" { return "Bool" }
    if value.count > 1, value.first == "\"", value.last == "\"", !value.dropFirst().dropLast().contains(where: { $0 == "\"" || $0 == "\\" }) { return "String" }
    let digits = value.first == "-" ? value.dropFirst() : value[...], parts = digits.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count < 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
    return parts.count == 1 ? "Int" : "Double"
}

private func unwrapped(_ type: String) -> String? {
    if type.hasSuffix("?") { return String(type.dropLast()) }
    if type.hasPrefix("Optional<"), type.hasSuffix(">") { return String(type.dropFirst(9).dropLast()) }
    return nil
}

/// What a declaration of one variable says.
struct Property {
    let name: String
    let type, value: String?

    init(_ declaration: String) throws {
        let source = SourceText(declaration)
        guard let start = source.index(ofWord: "var") else { throw MacroError(description: "'@Entry' macro can only attach to var declarations") }
        var at = start + 3
        let characters = source.characters
        while at < characters.count, characters[at].isWhitespace { at += 1 }
        let nameStart = at
        while at < characters.count, characters[at] == "_" || characters[at] == "`" || characters[at].isLetter || characters[at].isNumber { at += 1 }
        name = String(characters[nameStart..<at]).replacing("`", with: "")
        let rest = at..<characters.count
        let equals = source.first("=", in: rest)
        // A brace before the value begins the accessors; one in it, a closure.
        guard source.first("{", in: at..<(equals ?? characters.count)) == nil, source.first(",", in: rest) == nil else {
            throw MacroError(description: "'@Entry' macro attaches to one stored property")
        }
        func text(_ range: Range<Int>) -> String {
            String(characters[range]).split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\n").trimmed
        }
        type = source.first(":", in: at..<(equals ?? characters.count)).map { text($0 + 1..<(equals ?? characters.count)) }
        value = equals.map { text($0 + 1..<characters.count) }
    }
}

/// Swift source, with what stands in strings, comments and brackets told from the rest.
struct SourceText {
    let characters: [Character]
    /// Whether a character stands outside of strings, comments and brackets.
    private let plain: [Bool]
    func isPlain(_ index: Int) -> Bool { plain[index] }
    let isComment: [Bool]

    init(_ text: String) {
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

    func first(_ character: Character, in range: Range<Int>) -> Int? {
        range.first { index in
            guard plain[index], characters[index] == character else { return false }
            guard character == "=" else { return true }
            return !(index + 1 < characters.count && characters[index + 1] == "=") && !(index > 0 && "=!<>".contains(characters[index - 1]))
        }
    }

    private func isWord(_ character: Character) -> Bool { character == "_" || character.isLetter || character.isNumber }
    var words: Set<String> {
        var words: Set<String> = [], word = ""
        for (index, character) in characters.enumerated() {
            if plain[index], isWord(character) { word.append(character) } else if !word.isEmpty { words.insert(word); word = "" }
        }
        return word.isEmpty ? words : words.union([word])
    }
    /// Those before a character that stands outside of brackets, in their order.
    func words(before end: Character) -> [String] {
        characters[..<(first(end, in: 0..<characters.count) ?? characters.count)].split { !isWord($0) }.map { String($0) }
    }
    func word(after word: String) -> String? { index(ofWord: word).map { String(characters[($0 + word.count)...].drop { $0.isWhitespace }.prefix(while: isWord)) } }
    func index(ofWord word: String) -> Int? {
        characters.indices.first { index in
            plain[index] && index + word.count < characters.count && characters[index..<index + word.count].elementsEqual(word)
                && (index == 0 || !isWord(characters[index - 1])) && !isWord(characters[index + word.count])
        }
    }
}
extension String {
    var trimmed: String { String(drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed()) }
}
