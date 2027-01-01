import MacroSupport

/// Reads the expressions that a predicate may be made of, and writes what builds them: `a && b` is `build_Conjunction(lhs: …, rhs: …)`.
struct Parser {
    enum Token: Equatable {
        case word(String), literal(String), sign(String), end
    }
    private struct Piece { let token: Token; let start, end: Int; let isAfterSpace, isAfterLine: Bool }
    private let characters: [Character], pieces: [Piece], within: String
    private var at = 0
    /// How many closures there are around, each of which needs names of its own.
    private var names = 0

    private static let build = "PredicateExpressions."

    init(_ text: String, within: String) {
        self.within = within
        let source = SourceText(text), characters = source.characters
        self.characters = characters
        var pieces: [Piece] = [], at = 0, space = false, line = false
        func isWord(_ character: Character) -> Bool { character == "_" || character == "$" || character.isLetter || character.isNumber }
        func add(_ token: Token, _ start: Int) { pieces.append(Piece(token: token, start: start, end: at, isAfterSpace: space, isAfterLine: line)); (space, line) = (false, false) }
        while at < characters.count {
            let character = characters[at], start = at
            if character.isWhitespace || source.isComment[at] {
                if character.isNewline { line = true }
                space = true
                at += 1
            } else if character == "\"" || character == "#", let end = Parser.endOfString(characters, at) {
                at = end
                add(.literal(String(characters[start..<at])), start)
            } else if character == "#" {
                at += 1
                while at < characters.count, isWord(characters[at]) { at += 1 }
                add(.literal(String(characters[start..<at])), start)
            } else if character.isNumber {
                while at < characters.count, isWord(characters[at]) || characters[at] == "." && at + 1 < characters.count && characters[at + 1].isNumber || "+-".contains(characters[at]) && "eE".contains(characters[at - 1]) && !(characters[start...].starts(with: "0x")) { at += 1 }
                add(.literal(String(characters[start..<at])), start)
            } else if isWord(character) || character == "`" {
                at += 1
                while at < characters.count, isWord(characters[at]) || characters[at] == "`" { at += 1 }
                add(.word(String(characters[start..<at])), start)
            } else if "+-*/%=!<>&|^~?".contains(character) || character == "." && at + 1 < characters.count && characters[at + 1] == "." {
                at += 1
                while at < characters.count, "+-*/%=!<>&|^~?".contains(characters[at]) || characters[start] == "." && characters[at] == "." {
                    // `a!.b`, `a?.b` and `a!==b` are more than one.
                    if "!?".contains(characters[start]), !(characters[start] == "!" && characters[at] == "=") && !(characters[start] == "?" && characters[at] == "?" && at == start + 1) { break }
                    if "&|".contains(characters[start]), at - start == 2 { break }
                    if "!-".contains(characters[at]), at > start, !"!<-".contains(characters[start]) || characters[start] == "<" { break }
                    at += 1
                }
                add(.sign(String(characters[start..<at])), start)
            } else {
                at += 1
                add(.sign(String(character)), start)
            }
        }
        (space, line) = (true, true)
        pieces.append(Piece(token: .end, start: at, end: at, isAfterSpace: true, isAfterLine: true))
        self.pieces = pieces
    }
    /// The end of a text that starts there, with its `#` and what is put into it. Nil where none does.
    private static func endOfString(_ characters: [Character], _ start: Int) -> Int? {
        var at = start, marks = 0
        while at < characters.count, characters[at] == "#" { (at, marks) = (at + 1, marks + 1) }
        guard at < characters.count, characters[at] == "\"" else { return nil }
        let quotes = at + 2 < characters.count && characters[at + 1] == "\"" && characters[at + 2] == "\"" ? 3 : 1
        at += quotes
        let end = Array(repeating: Character("\""), count: quotes) + Array(repeating: "#", count: marks), escape = ["\\"] + Array(repeating: Character("#"), count: marks)
        while at < characters.count {
            if characters[at...].starts(with: end) { return at + end.count }
            guard characters[at...].starts(with: escape) else { at += 1; continue }
            at += escape.count
            guard at < characters.count, characters[at] == "(" else { at += 1; continue }
            var depth = 0
            repeat {
                if let inner = endOfString(characters, at) { at = inner; continue }
                if characters[at] == "(" { depth += 1 } else if characters[at] == ")" { depth -= 1 }
                at += 1
            } while depth > 0 && at < characters.count
        }
        return characters.count
    }

    // MARK: Tokens

    private var token: Token { pieces[at].token }
    private var next: Token { pieces[min(at + 1, pieces.count - 1)].token }
    private mutating func takes(_ sign: String) -> Bool {
        guard token == .sign(sign) else { return false }
        at += 1
        return true
    }
    private mutating func expect(_ sign: String) throws { guard takes(sign) else { throw unsupported("This") } }
    private func unsupported(_ what: String) -> MacroError { MacroError(description: "\(what) is not supported in this \(within)") }
    private func text(from start: Int) -> String { String(characters[pieces[start].start..<pieces[at - 1].end]) }

    private func call(_ name: String, _ arguments: [(label: String?, value: String)]) -> String {
        "\(Self.build)\(name)(\n\(arguments.map { ($0.label.map { "\($0): " } ?? "") + $0.value }.joined(separator: ",\n"))\n)"
    }
    private func given(_ value: String) -> String { call("build_Arg", [(nil, value)]) }

    // MARK: Statements

    /// The closure, which is all there is.
    mutating func wholeClosure() throws -> String {
        let closure = try closure()
        guard token == .end else { throw unsupported("More than a closure") }
        return closure
    }
    private mutating func closure() throws -> String {
        try expect("{")
        // `a in`, `(a, b) in`
        var head = ""
        let start = at
        var look = at
        while case .word(let name) = pieces[look].token, name != "in" { look += 1; if pieces[look].token == .sign(",") { look += 1 } }
        if pieces[look].token == .sign("(") || pieces[look].token == .sign("[") {
            while look < pieces.count - 1, pieces[look].token != .word("in"), pieces[look].token != .sign("{"), pieces[look].token != .sign("}"), !pieces[look].isAfterLine || look == start { look += 1 }
        }
        if look > start, pieces[look].token == .word("in") {
            at = look + 1
            head = " " + text(from: start)
        }
        let body = try statement()
        try expect("}")
        return "{\(head)\n\(body)\n}"
    }
    private mutating func statement() throws -> String {
        switch token {
        case .word("return"):
            at += 1
            return try statement()
        case .word("if"): return try condition()
        case .word(let word) where ["let", "var"].contains(word): throw MacroError(description: "Declarations are not supported in this \(within)")
        case .word(let word) where ["for", "while", "repeat", "do", "switch", "guard", "throw"].contains(word): throw unsupported("'\(word)'")
        case .sign("}"): throw MacroError(description: "\(within.capitalized) body may not be empty")
        default: break
        }
        let value = try expression(0)
        if token != .sign("}"), token != .end, !takes(";") || token != .sign("}") { throw MacroError(description: "A \(within) may only contain one expression") }
        return value
    }
    private mutating func block() throws -> String {
        try expect("{")
        let value = try statement()
        try expect("}")
        return value
    }
    /// `if a { b } else { c }`, and `if let a = b { c } else { d }`.
    private mutating func condition() throws -> String {
        at += 1
        var bindings: [(name: String, value: String)] = [], conditions: [String] = []
        repeat {
            if token == .word("let") || token == .word("var") {
                at += 1
                guard case .word(let name) = token else { throw unsupported("This optional binding condition") }
                at += 1
                bindings.append((name, takes("=") ? try expression(0, isCondition: true) : given(name)))
            } else { conditions.append(try expression(0, isCondition: true)) }
        } while takes(",")
        if !bindings.isEmpty, !conditions.isEmpty { throw unsupported("Mixing optional bindings with other conditions") }
        let then = try block()
        guard token == .word("else") else { throw MacroError(description: "If expressions without an else expression are not supported in this \(within)") }
        at += 1
        let otherwise = token == .word("if") ? try condition() : try block()
        guard !bindings.isEmpty else {
            return call("build_Conditional", [(nil, conditions.dropFirst().reduce(conditions[0]) { call("build_Conjunction", [("lhs", $0), ("rhs", $1)]) }), (nil, then), (nil, otherwise)])
        }
        let inner = bindings.reversed().reduce(then) { call("build_flatMap", [(nil, $1.value)]) + " { \($1.name) in\n\($0)\n}" }
        return call("build_NilCoalesce", [("lhs", inner), ("rhs", otherwise)])
    }

    // MARK: Expressions

    /// How tightly a sign holds what is beside it, and whether what follows belongs together first.
    private static let signs: [String: (strength: Int, isFromRight: Bool)] = [
        "?": (1, true), "||": (2, false), "&&": (3, false), "==": (4, false), "!=": (4, false), "<": (4, false), "<=": (4, false), ">": (4, false), ">=": (4, false),
        "??": (5, true), "is": (6, false), "as": (6, false), "...": (7, false), "..<": (7, false), "+": (8, false), "-": (8, false), "*": (9, false), "/": (9, false), "%": (9, false),
    ]
    private mutating func expression(_ least: Int, isCondition: Bool = false) throws -> String {
        var left = try prefix(isCondition)
        while true {
            let sign: String
            switch token {
            case .sign(let text): sign = text
            case .word("is"): sign = "is"
            case .word("as"): sign = "as"
            default: return left
            }
            guard let rule = Self.signs[sign] else {
                if [")", "]", "}", ",", ":", "{", ";", "="].contains(sign) { return left }
                throw MacroError(description: "The '\(sign)' operator is not supported in this \(within)")
            }
            guard rule.strength >= least else { return left }
            at += 1
            if sign == "?" {
                let then = try expression(1, isCondition: isCondition)
                try expect(":")
                left = call("build_Conditional", [(nil, left), (nil, then), (nil, try expression(1, isCondition: isCondition))])
                continue
            }
            if sign == "is" || sign == "as" {
                let name = sign == "is" ? "TypeCheck" : takes("?") ? "ConditionalCast" : takes("!") ? "ForceCast" : ""
                guard !name.isEmpty else { throw unsupported("This cast") }
                left = "\(Self.build)\(name)<_, \(try type())>(\n\(left)\n)"
                continue
            }
            let right = try expression(rule.isFromRight ? rule.strength : rule.strength + 1, isCondition: isCondition)
            func two(_ name: String, _ op: String? = nil) -> String { call(name, [("lhs", left), ("rhs", right)] + (op.map { [("op", ".\($0)")] } ?? [])) }
            left = switch sign {
            case "||": two("build_Disjunction")
            case "&&": two("build_Conjunction")
            case "==": two("build_Equal")
            case "!=": two("build_NotEqual")
            case "<": two("build_Comparison", "lessThan")
            case "<=": two("build_Comparison", "lessThanOrEqual")
            case ">": two("build_Comparison", "greaterThan")
            case ">=": two("build_Comparison", "greaterThanOrEqual")
            case "??": two("build_NilCoalesce")
            case "+": two("build_Arithmetic", "add")
            case "-": two("build_Arithmetic", "subtract")
            case "*": two("build_Arithmetic", "multiply")
            case "/": two("build_Division")
            case "%": two("build_Remainder")
            case "...": call("build_ClosedRange", [("lower", left), ("upper", right)])
            default: call("build_Range", [("lower", left), ("upper", right)])
            }
        }
    }
    private mutating func type() throws -> String {
        let start = at
        if takes("[") || takes("(") {
            var depth = 1
            while depth > 0, token != .end {
                if token == .sign("[") || token == .sign("(") { depth += 1 } else if token == .sign("]") || token == .sign(")") { depth -= 1 }
                at += 1
            }
        } else {
            guard case .word = token else { throw unsupported("This type") }
            at += 1
            while true {
                if token == .sign("."), case .word = next { at += 2 } else if token == .sign("<"), !pieces[at].isAfterSpace {
                    repeat { at += 1 } while token != .sign(">") && token != .end
                    at += 1
                } else { break }
            }
        }
        while !pieces[at].isAfterSpace, takes("?") {}
        return text(from: start)
    }
    private mutating func prefix(_ isCondition: Bool) throws -> String {
        if takes("!") { return call("build_Negation", [(nil, try prefix(isCondition))]) }
        if takes("-") { return call("build_UnaryMinus", [(nil, try prefix(isCondition))]) }
        return try postfix(isCondition)
    }
    /// A value, and what is asked of it: `a.b?.c(d)[e]!`.
    private mutating func postfix(_ isCondition: Bool) throws -> String {
        var value = try primary()
        /// Where a `?` begins, all that follows is asked of what is in the value, if anything is.
        var around: [(value: String, name: String)] = []
        while true {
            if pieces[at].isAfterSpace, token != .sign(".") { break }
            if takes("!") { value = call("build_ForcedUnwrap", [(nil, value)]) } else if token == .sign("?"), next == .sign(".") || next == .sign("["), !pieces[at + 1].isAfterSpace {
                at += 1
                names += 1
                around.append((value, "_value\(names)"))
                value = given("_value\(names)")
            } else if takes("[") {
                value = call("build_subscript", [(nil, value)] + (try arguments(until: "]")))
            } else if takes(".") {
                guard case .word(let name) = token else { throw unsupported("This member") }
                at += 1
                let isCall = token == .sign("(") && !pieces[at].isAfterSpace, isTrailing = token == .sign("{") && !isCondition && Self.functions.contains(name)
                guard isCall || isTrailing else {
                    value = call("build_KeyPath", [("root", value), ("keyPath", "\\.\(name)")])
                    continue
                }
                var given: [(label: String?, value: String)] = [], last: String?
                if takes("(") { given = try arguments(until: ")") }
                if token == .sign("{"), !isCondition { last = try closure() }
                // `contains(where: { … })` is `contains { … }`.
                if last == nil, given.count == 1, given[0].label == "where", given[0].value.hasPrefix("{") { (last, given) = (given[0].value, []) }
                guard Self.functions.contains(name) else {
                    throw MacroError(description: "The \(name)(\((given.map { ($0.label ?? "_") + ":" }).joined())) function is not supported in this \(within)")
                }
                value = call("build_\(name)", [(nil, value)] + given) + (last.map { " \($0)" } ?? "")
            } else { break }
        }
        return around.reversed().reduce(value) { call("build_flatMap", [(nil, $1.value)]) + " { \($1.name) in\n\($0)\n}" }
    }
    private static let functions: Set<String> = ["contains", "allSatisfy", "filter", "starts", "min", "max", "localizedStandardContains", "localizedCompare", "caseInsensitiveCompare", "evaluate"]

    private mutating func arguments(until end: String) throws -> [(label: String?, value: String)] {
        var all: [(label: String?, value: String)] = []
        while !takes(end) {
            var label: String?
            if case .word(let name) = token, next == .sign(":") { (label, at) = (name, at + 2) }
            all.append((label, token == .sign("{") ? try closure() : try expression(0)))
            guard takes(",") || token == .sign(end) else { throw unsupported("This argument") }
        }
        return all
    }
    private mutating func primary() throws -> String {
        let start = at
        switch token {
        case .literal: at += 1
        case .word("nil"):
            at += 1
            return "\(Self.build)build_NilLiteral()"
        case .word(let name):
            at += 1
            if token == .sign("("), !pieces[at].isAfterSpace { throw unsupported("The \(name) function") }
        case .sign("("):
            at += 1
            let inside = try expression(0)
            guard takes(")") else { throw MacroError(description: "Tuples are not supported in this \(within)") }
            return inside
        case .sign("["):
            // A list of values that are known when the predicate is made.
            var depth = 0
            repeat {
                if token == .sign("[") || token == .sign("(") { depth += 1 } else if token == .sign("]") || token == .sign(")") { depth -= 1 } else if token == .end { throw unsupported("This") }
                at += 1
            } while depth > 0
        case .sign("."): throw MacroError(description: "Member access without an explicit base is not supported in this \(within)")
        case .sign("\\"): throw unsupported("This key path")
        default: throw unsupported("This expression")
        }
        return given(text(from: start))
    }
}
