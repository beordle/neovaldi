import MacroSupport

/// `#Predicate<Book> { $0.title.localizedStandardContains(search) }` and `#Expression`: what the closure says, as values that tell of it.
@main enum Plugin: MacroPlugin {
    static func expand(_ request: MacroRequest) throws -> String {
        let text = request.source("syntax"), source = SourceText(text)
        let kind = request.name == "ExpressionMacro" ? "Expression" : "Predicate"
        guard let brace = source.first("{", in: 0..<source.characters.count) else { throw MacroError(description: "#\(kind) macro expansion requires a trailing closure") }
        let head = String(source.characters[..<brace])
        let types = head.firstIndex(of: "<").flatMap { start in head.lastIndex(of: ">").map { String(head[start...$0]) } } ?? ""
        var parser = Parser(String(source.characters[brace...]), within: kind == "Predicate" ? "predicate" : "expression")
        return "Foundation.\(kind)\(types)(\(try parser.wholeClosure()))"
    }
}
