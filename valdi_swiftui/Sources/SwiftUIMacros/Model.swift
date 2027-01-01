import MacroSupport

/// A declaration of a variable among the members of a type, as far as a macro has to know it.
struct StoredVariable {
    /// Its attributes and modifiers as they are written.
    var attributes: [String] = [], modifiers: [String] = []
    var name = "", type: String?, value: String?
    /// Whether it has accessors, and is no place to keep something in.
    var isComputed = false
    /// How an attribute is written, such as `@Relationship(deleteRule: .cascade)`, without the `@` and the module before it.
    func attribute(_ name: String) -> String? {
        attributes.map { String($0.dropFirst()).trimmed }.map { $0.hasPrefix("SwiftData.") ? String($0.dropFirst(10)) : $0 }
            .first { $0.hasPrefix(name) && !($0.dropFirst(name.count).first.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false) }
    }
    var isPersistent: Bool {
        !isComputed && !name.hasPrefix("_$") && attribute("Transient") == nil && !modifiers.contains { ["static", "class", "lazy"].contains($0) }
    }
}

/// What is in the braces of a type.
struct Members {
    private let characters: [Character], source: SourceText
    private(set) var variables: [StoredVariable] = []
    /// What is in the brackets of each `#Unique`, and of each `#Index`.
    private(set) var uniques: [String] = [], indices: [String] = []
    /// The names of constants that the type keeps.
    private(set) var constants: [String] = []

    /// Of the whole declaration of a type.
    init(ofType declaration: String) {
        let whole = SourceText(declaration)
        guard let start = whole.first("{", in: 0..<whole.characters.count), let end = whole.characters.lastIndex(of: "}"), start < end else {
            self.init("")
            return
        }
        self.init(String(whole.characters[start + 1..<end]))
    }
    init(_ body: String) {
        source = SourceText(body)
        characters = source.characters
        read()
    }

    private func isWord(_ character: Character) -> Bool { character == "_" || character == "`" || character.isLetter || character.isNumber }
    /// The end of a bracket that opens there, behind it.
    private func end(ofBracket start: Int) -> Int {
        var at = start + 1
        while at < characters.count, !source.isPlain(at) { at += 1 }
        return at
    }
    private func text(_ range: Range<Int>) -> String { String(range.lazy.filter { !source.isComment[$0] }.map { characters[$0] }).trimmed }

    private mutating func read() {
        var at = 0, attributes: [String] = [], modifiers: [String] = []
        func word(from start: Int) -> Int { var end = start; while end < characters.count, isWord(characters[end]) { end += 1 }; return end }
        while at < characters.count {
            guard source.isPlain(at) else { at += 1; continue }
            let character = characters[at]
            if character == "@" {
                var end = word(from: at + 1)
                while end < characters.count, characters[end] == "." { end = word(from: end + 1) }
                if end < characters.count, characters[end] == "(", source.isPlain(end) { end = self.end(ofBracket: end) }
                attributes.append(text(at..<end))
                at = end
            } else if character == "#" {
                let end = word(from: at + 1), name = text(at + 1..<end)
                at = end
                guard name == "Unique" || name == "Index", let open = source.first("(", in: end..<characters.count) else { continue }
                at = self.end(ofBracket: open)
                let list = text(open + 1..<at - 1)
                if name == "Unique" { uniques.append(list) } else { indices.append(list) }
            } else if isWord(character) {
                let end = word(from: at), name = String(characters[at..<end])
                at = end
                if name == "var" || name == "let" {
                    let before = variables.count
                    at = variable(from: end, attributes, modifiers)
                    if name == "let" {
                        constants += variables[before...].filter { $0.isPersistent && $0.value == nil }.map(\.name)
                        variables.removeSubrange(before...)
                    }
                    (attributes, modifiers) = ([], [])
                } else if Self.modifiers.contains(name) {
                    modifiers.append(name)
                    if at < characters.count, characters[at] == "(", source.isPlain(at) { at = self.end(ofBracket: at) }
                } else { (attributes, modifiers) = ([], []) }
            } else { at += 1 }
        }
    }
    private static let modifiers: Set<String> = ["private", "fileprivate", "internal", "package", "public", "open", "static", "class", "final", "lazy", "weak", "unowned", "nonisolated", "override", "dynamic", "optional", "required"]

    /// Reads the variables of one declaration, from behind `var` on, and says where it ends.
    private mutating func variable(from start: Int, _ attributes: [String], _ modifiers: [String]) -> Int {
        var at = start, all: [StoredVariable] = []
        repeat {
            var one = StoredVariable(attributes: attributes, modifiers: modifiers)
            while at < characters.count, !isWord(characters[at]) { at += 1 }
            let nameStart = at
            while at < characters.count, isWord(characters[at]) { at += 1 }
            one.name = String(characters[nameStart..<at]).replacing("`", with: "")
            // The type, up to a value, the accessors, another variable or the end of the line.
            var end = at
            while end < characters.count, characters[end].isWhitespace, characters[end] != "\n" { end += 1 }
            if end < characters.count, characters[end] == ":", source.isPlain(end) {
                let typeStart = end + 1
                at = expression(from: typeStart, isType: true)
                one.type = text(typeStart..<at)
            }
            end = at
            while end < characters.count, characters[end].isWhitespace { end += 1 }
            if end < characters.count, source.isPlain(end), characters[end] == "=" {
                at = expression(from: end + 1, isType: false)
                one.value = text(end + 1..<at)
                end = at
                while end < characters.count, characters[end].isWhitespace { end += 1 }
            }
            if end < characters.count, source.isPlain(end), characters[end] == "{" {
                at = self.end(ofBracket: end)
                let accessors = SourceText(String(characters[end + 1..<max(end + 1, at - 1)])).words
                one.isComputed = accessors.isDisjoint(with: ["willSet", "didSet"]) || !accessors.isDisjoint(with: ["get", "_read"])
            }
            all.append(one)
            end = at
            while end < characters.count, characters[end].isWhitespace, characters[end] != "\n" { end += 1 }
            if end < characters.count, source.isPlain(end), characters[end] == "," { at = end + 1 } else { break }
        } while at < characters.count
        // `var a, b: Int`
        for index in all.indices.dropLast().reversed() where all[index].type == nil && all[index].value == nil { all[index].type = all[index + 1].type }
        variables += all
        return at
    }
    /// Where a type or a value ends that starts there: at the end of a line that it does not go on behind.
    private func expression(from start: Int, isType: Bool) -> Int {
        var at = start, last: Character?
        while at < characters.count {
            defer { at += 1 }
            guard source.isPlain(at) else { if !characters[at].isWhitespace { last = characters[at] }; continue }
            let character = characters[at]
            if character == ";" || character == "," { return at }
            if isType, character == "=" || character == "{" { return at }
            if character == "{", Members.isObserver(after: at, characters) { return at }
            if character == "\n" {
                guard let last, !"=+-*/%&|<^~:?".contains(last) || (isType || last == "?") else { continue }
                var next = at
                while next < characters.count, characters[next].isWhitespace { next += 1 }
                guard next < characters.count else { return at }
                if isType ? characters[next] != "&" : !".?+*/%&|<=^~:{".contains(characters[next]) || Members.isComment(next, characters) { return at }
                if characters[next] == "{" { return at }
            } else if !character.isWhitespace { last = character }
        }
        return characters.count
    }
    private static func isComment(_ at: Int, _ characters: [Character]) -> Bool { characters[at] == "/" && at + 1 < characters.count && "/*".contains(characters[at + 1]) }
    private static func isObserver(after brace: Int, _ characters: [Character]) -> Bool {
        let rest = characters[(brace + 1)...].drop { $0.isWhitespace }
        return ["willSet", "didSet"].contains { rest.starts(with: $0) }
    }
}

/// What the macro of a model adds to its class: the place where its values are, and a description of them.
func expandModel(_ declaration: String, member: String, role: String) throws -> String {
    let whole = SourceText(declaration)
    guard let name = whole.word(after: "class") else { throw MacroError(description: "'@Model' cannot be applied to what is no class") }
    switch role {
    case "memberAttribute":
        guard let variable = Members(member).variables.first, variable.isPersistent else { return "" }
        if variable.modifiers.contains("weak") || variable.modifiers.contains("unowned") || SourceText(member).index(ofWord: "let") != nil { return "" }
        return "@SwiftData._PersistedProperty"
    case "extension": return ""
    default: break
    }
    let members = Members(ofType: declaration), head = Set(whole.words(before: "{"))
    let access = head.contains("public") || head.contains("open") ? "public " : head.contains("package") ? "package " : ""
    let kept = members.variables.filter(\.isPersistent)
    if let constant = members.constants.first { throw MacroError(description: "'@Model' cannot keep the constant '\(constant)': make it a variable, or '@Transient'") }
    let list = kept.map { variable in
        let value = variable.value.map { value in variable.type.map { "(\(value)) as \($0)" } ?? value } ?? "nil"
        let settings = variable.attribute("Attribute") ?? variable.attribute("Relationship")
        let said = settings.map { "SwiftData.Schema.\($0.hasSuffix(")") ? $0 : $0 + "()")" } ?? "nil"
        return "SwiftData.Schema.PropertyMetadata(name: \"\(variable.name)\", keypath: \\\(name).\(variable.name), defaultValue: \(value), metadata: \(said))"
    } + members.uniques.map { "SwiftData.Schema.PropertyMetadata._unique([\($0)] as [[PartialKeyPath<\(name)>]])" }
    return """
    @Transient private var _$backingData: any SwiftData.BackingData<\(name)> = \(name).createBackingData()

    \(access)var persistentBackingData: any SwiftData.BackingData<\(name)> {
        get { _$backingData }
        set { _$backingData = newValue }
    }

    \(access)static var schemaMetadata: [SwiftData.Schema.PropertyMetadata] {
        [
            \(list.joined(separator: ",\n        "))
        ]
    }

    \(access)required init(backingData: any SwiftData.BackingData<\(name)>) {
    \(kept.map { "    _\($0.name) = _SwiftDataNoType()\n" }.joined())    _$backingData = backingData
    }

    @Transient private let _$observationRegistrar = Observation.ObservationRegistrar()

    \(access)var _$observers: Observation.ObservationRegistrar {
        _$observationRegistrar
    }

    struct _SwiftDataNoType {
    }
    """
}

/// `@Model` makes its class a `PersistentModel` and `Observable`, where it is not yet.
func expandModelConformance(_ type: String) -> String {
    "extension \(type): SwiftData.PersistentModel {\n}\nextension \(type): Observation.Observable {\n}"
}

/// A property whose value is where the model keeps all of them.
func expandPersistedProperty(_ declaration: String, role: String) throws -> String {
    guard let name = Members(declaration).variables.first?.name else { throw MacroError(description: "A model keeps variables") }
    guard role == "accessor" else { return "@Transient private var _\(name): _SwiftDataNoType = _SwiftDataNoType()" }
    return """
    @storageRestrictions(accesses: _$backingData, initializes: _\(name))
    init(initialValue) {
        _$backingData.setValue(forKey: \\.\(name), to: initialValue)
        _\(name) = _SwiftDataNoType()
    }
    get {
        _$observationRegistrar.access(self, keyPath: \\.\(name))
        return self.getValue(forKey: \\.\(name))
    }
    set {
        _$observationRegistrar.withMutation(of: self, keyPath: \\.\(name)) {
            self.setValue(forKey: \\.\(name), to: newValue)
        }
    }
    """
}

/// `@Query(…) var books: [Book]`: a property that holds the query, and one that reads what it finds.
func expandQuery(_ declaration: String, attribute: String, role: String) throws -> String {
    guard let variable = Members(declaration).variables.first, let type = variable.type else { throw MacroError(description: "'@Query' needs a variable with a type, such as [Book]") }
    guard role == "peer" else { return "get {\n    _\(variable.name).wrappedValue\n}" }
    var element = type
    if element.hasPrefix("["), element.hasSuffix("]") { element = String(element.dropFirst().dropLast()) } else if element.hasPrefix("Array<"), element.hasSuffix(">") { element = String(element.dropFirst(6).dropLast()) } else {
        throw MacroError(description: "'@Query' finds an array of models")
    }
    let arguments = attribute.firstIndex(of: "(").map { String(attribute[$0...]) } ?? "()"
    return "private var _\(variable.name): SwiftData.Query<\(element.trimmed), \(type)> = SwiftData.Query\(arguments)"
}

/// `@ModelActor`: an actor with a context of its own.
func expandModelActor(_ declaration: String, role: String, type: String) throws -> String {
    if role == "extension" { return "extension \(type): SwiftData.ModelActor {\n}" }
    let whole = SourceText(declaration), head = Set(whole.words(before: "{"))
    guard head.contains("actor") else { throw MacroError(description: "'@ModelActor' can only be applied to an actor") }
    let access = head.contains("public") ? "public " : head.contains("package") ? "package " : ""
    return """
    \(access)nonisolated let modelExecutor: any SwiftData.ModelExecutor

    \(access)nonisolated let modelContainer: SwiftData.ModelContainer

    \(access)init(modelContainer: SwiftData.ModelContainer) {
        let modelContext = ModelContext(modelContainer)
        self.modelExecutor = DefaultSerialModelExecutor(modelContext: modelContext)
        self.modelContainer = modelContainer
    }
    """
}
