import Foundation

/// Names that are a view's own, for views that belong together.
@propertyWrapper public struct Namespace: DynamicProperty, Sendable {
    public struct ID: Hashable, Sendable { let number: Int }
    private var id = ID(number: 0)
    public init() {}
    public var wrappedValue: ID { id }
}
extension Namespace: BuiltinDynamicProperty {
    private final class Slot { let id: ID; init(_ id: ID) { self.id = id } }
    @MainActor private static var last = 0
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        if slot == nil {
            Self.last += 1
            slot = Slot(ID(number: Self.last))
        }
        id = (slot as! Slot).id
    }
}
