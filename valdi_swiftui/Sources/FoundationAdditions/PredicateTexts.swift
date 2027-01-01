import Foundation

#if !canImport(Darwin)
/// What Apple's Foundation can ask of texts in a predicate, and the open one cannot.
extension PredicateExpressions {
    public struct StringLocalizedStandardContains<Root: PredicateExpression, Other: PredicateExpression>: PredicateExpression where Root.Output: StringProtocol, Other.Output: StringProtocol {
        public typealias Output = Bool
        public let root: Root, other: Other
        public init(root: Root, other: Other) { (self.root, self.other) = (root, other) }
        public func evaluate(_ bindings: PredicateBindings) throws -> Bool { try String(root.evaluate(bindings)).localizedStandardContains(String(other.evaluate(bindings))) }
    }
    public struct StringCaseInsensitiveCompare<Root: PredicateExpression, Other: PredicateExpression>: PredicateExpression where Root.Output: StringProtocol, Other.Output: StringProtocol {
        public typealias Output = ComparisonResult
        public let root: Root, other: Other
        public init(root: Root, other: Other) { (self.root, self.other) = (root, other) }
        public func evaluate(_ bindings: PredicateBindings) throws -> ComparisonResult { try String(root.evaluate(bindings)).caseInsensitiveCompare(String(other.evaluate(bindings))) }
    }
    public struct StringLocalizedCompare<Root: PredicateExpression, Other: PredicateExpression>: PredicateExpression where Root.Output: StringProtocol, Other.Output: StringProtocol {
        public typealias Output = ComparisonResult
        public let root: Root, other: Other
        public init(root: Root, other: Other) { (self.root, self.other) = (root, other) }
        public func evaluate(_ bindings: PredicateBindings) throws -> ComparisonResult { try String(root.evaluate(bindings)).localizedCompare(String(other.evaluate(bindings))) }
    }
    /// Another predicate in this one.
    public struct PredicateEvaluate<Condition: PredicateExpression, Input: PredicateExpression>: PredicateExpression where Condition.Output == Predicate<Input.Output> {
        public typealias Output = Bool
        public let predicate: Condition, input: Input
        public init(predicate: Condition, input: Input) { (self.predicate, self.input) = (predicate, input) }
        public func evaluate(_ bindings: PredicateBindings) throws -> Bool { try predicate.evaluate(bindings).evaluate(input.evaluate(bindings)) }
    }
    /// A predicate that is there already. The open Foundation does not write a predicate to a file, whatever is in it, and so neither does this.
    public struct _GivenPredicate<Input>: StandardPredicateExpression {
        public typealias Output = Predicate<Input>
        let predicate: Predicate<Input>
        public func evaluate(_ bindings: PredicateBindings) throws -> Predicate<Input> { predicate }
        init(_ predicate: Predicate<Input>) { self.predicate = predicate }
        public init(from decoder: any Decoder) throws { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "A predicate")) }
        public func encode(to encoder: any Encoder) throws { throw EncodingError.invalidValue(predicate, .init(codingPath: encoder.codingPath, debugDescription: "A predicate")) }
    }
    public static func build_Arg<Input>(_ predicate: Predicate<Input>) -> _GivenPredicate<Input> { _GivenPredicate(predicate) }

    public static func build_localizedStandardContains<Root, Other>(_ root: Root, _ other: Other) -> StringLocalizedStandardContains<Root, Other> { .init(root: root, other: other) }
    public static func build_caseInsensitiveCompare<Root, Other>(_ root: Root, _ other: Other) -> StringCaseInsensitiveCompare<Root, Other> { .init(root: root, other: other) }
    public static func build_localizedCompare<Root, Other>(_ root: Root, _ other: Other) -> StringLocalizedCompare<Root, Other> { .init(root: root, other: other) }
    public static func build_evaluate<Condition, Input>(_ predicate: Condition, _ input: Input) -> PredicateEvaluate<Condition, Input> { .init(predicate: predicate, input: input) }
}
extension PredicateExpressions.StringLocalizedStandardContains: StandardPredicateExpression where Root: StandardPredicateExpression, Other: StandardPredicateExpression {}
extension PredicateExpressions.StringCaseInsensitiveCompare: StandardPredicateExpression where Root: StandardPredicateExpression, Other: StandardPredicateExpression {}
extension PredicateExpressions.StringLocalizedCompare: StandardPredicateExpression where Root: StandardPredicateExpression, Other: StandardPredicateExpression {}
extension PredicateExpressions.PredicateEvaluate: StandardPredicateExpression where Condition: StandardPredicateExpression, Input: StandardPredicateExpression {}
extension PredicateExpressions.StringLocalizedStandardContains: Codable where Root: Codable, Other: Codable {}
extension PredicateExpressions.StringCaseInsensitiveCompare: Codable where Root: Codable, Other: Codable {}
extension PredicateExpressions.StringLocalizedCompare: Codable where Root: Codable, Other: Codable {}
extension PredicateExpressions.PredicateEvaluate: Codable where Condition: Codable, Input: Codable {}
extension PredicateExpressions.StringLocalizedStandardContains: Sendable where Root: Sendable, Other: Sendable {}
extension PredicateExpressions.StringCaseInsensitiveCompare: Sendable where Root: Sendable, Other: Sendable {}
extension PredicateExpressions.StringLocalizedCompare: Sendable where Root: Sendable, Other: Sendable {}
extension PredicateExpressions.PredicateEvaluate: Sendable where Condition: Sendable, Input: Sendable {}
#endif
