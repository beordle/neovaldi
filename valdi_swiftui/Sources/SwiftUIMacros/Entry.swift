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
    private var isPlain: [Bool]

    init(_ text: String) {
        characters = Array(text)
        isPlain = Array(repeating: false, count: characters.count)
        var depth = 0, at = 0
        func starts(_ word: String) -> Bool { at + word.count <= characters.count && characters[at..<at + word.count].elementsEqual(word) }
        func skip(to end: String) { while at < characters.count, !starts(end) { at += characters[at] == "\\" ? 2 : 1 }; at += end.count }
        while at < characters.count {
            let character = characters[at]
            if starts("//") { while at < characters.count, characters[at] != "\n" { at += 1 } } else if starts("/*") { skip(to: "*/") } else if starts("\"\"\"") {
                at += 3
                skip(to: "\"\"\"")
            } else if character == "\"" {
                at += 1
                skip(to: "\"")
            } else {
                if depth == 0 { isPlain[at] = true }
                if "([{".contains(character) { depth += 1 } else if ")]}".contains(character) { depth -= 1 }
                // The commas and colons of `Dictionary<String, [Int]>` are the type's own.
                if character == "<", at > 0, !characters[at - 1].isWhitespace { depth += 1 }
                if character == ">", depth > 0, at > 0, characters[at - 1] != "-" { depth -= 1 }
                at += 1
            }
        }
    }

    func first(_ character: Character, in range: Range<Int>) -> Int? {
        range.first { index in
            guard isPlain[index], characters[index] == character else { return false }
            guard character == "=" else { return true }
            return !(index + 1 < characters.count && characters[index + 1] == "=") && !(index > 0 && "=!<>".contains(characters[index - 1]))
        }
    }

    private func isWord(_ character: Character) -> Bool { character == "_" || character.isLetter || character.isNumber }
    var words: Set<String> {
        var words: Set<String> = [], word = ""
        for (index, character) in characters.enumerated() {
            if isPlain[index], isWord(character) { word.append(character) } else if !word.isEmpty { words.insert(word); word = "" }
        }
        return word.isEmpty ? words : words.union([word])
    }
    func index(ofWord word: String) -> Int? {
        characters.indices.first { index in
            isPlain[index] && index + word.count < characters.count && characters[index..<index + word.count].elementsEqual(word)
                && (index == 0 || !isWord(characters[index - 1])) && !isWord(characters[index + word.count])
        }
    }
}
extension String {
    var trimmed: String { String(drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed()) }
}
