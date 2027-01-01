import Combine
import Foundation

@propertyWrapper public struct FocusState<Value: Hashable>: DynamicProperty {
    @propertyWrapper public struct Binding {
        let value: SwiftUI.Binding<Value>
        /// What it holds while no field has the focus.
        let none: Value
        public var wrappedValue: Value { get { value.wrappedValue } nonmutating set { value.wrappedValue = newValue } }
        public var projectedValue: FocusState<Value>.Binding { self }
    }
    private var state: State<Value>
    private let none: Value
    public init() where Value == Bool { (state, none) = (State(initialValue: false), false) }
    public init<T: Hashable>() where Value == T? { (state, none) = (State(initialValue: nil), nil) }
    public var wrappedValue: Value { get { state.wrappedValue } nonmutating set { state.wrappedValue = newValue } }
    public var projectedValue: FocusState<Value>.Binding { Binding(value: state.projectedValue, none: none) }
}
extension FocusState: @unchecked Sendable where Value: Sendable {}

/// Whether a view that takes the focus is to have it, and how it says that it got or lost it.
struct FocusLink {
    let isFocused: Bool
    /// Whether that is the app's to say, or only for what the view itself shows.
    var isAskedFor = true
    let report: (Bool) -> Void
}
private enum FocusKey: EnvironmentKey { static var defaultValue: FocusLink? { nil } }
extension EnvironmentValues { var focus: FocusLink? { get { self[FocusKey.self] } set { self[FocusKey.self] = newValue } } }

extension FocusState.Binding {
    func link(equals own: Value) -> FocusLink {
        FocusLink(isFocused: wrappedValue == own) { focused in
            // The one that lost it tells after the one that got it.
            if focused { wrappedValue = own } else if wrappedValue == own { wrappedValue = none }
        }
    }
}

/// When a default focus is used.
public struct DefaultFocusEvaluationPriority: Hashable, Sendable {
    private let isAlways: Bool
    public static let automatic = DefaultFocusEvaluationPriority(isAlways: false), userInitiated = DefaultFocusEvaluationPriority(isAlways: true)
}

extension View {
    nonisolated public func focused(_ condition: FocusState<Bool>.Binding) -> some View { focused(condition, equals: true) }
    nonisolated public func focused<Value: Hashable>(_ binding: FocusState<Value>.Binding, equals value: Value) -> some View {
        environment(\.focus, binding.link(equals: value))
    }
    /// Gives one of the fields in the view the focus when the view comes, unless one has it then.
    nonisolated public func defaultFocus<V: Hashable>(_ binding: FocusState<V>.Binding, _ value: V, priority: DefaultFocusEvaluationPriority = .automatic) -> some View {
        onAppear { if priority == .userInitiated || binding.wrappedValue == binding.none { binding.wrappedValue = value } }
    }
}

// MARK: What the focused view says to the rest of the app

public protocol FocusedValueKey { associatedtype Value }

/// What the views around the one that has the focus say.
public struct FocusedValues: Equatable {
    private var values: [ObjectIdentifier: Any] = [:]
    public subscript<Key: FocusedValueKey>(key: Key.Type) -> Key.Value? {
        get { values[ObjectIdentifier(key)] as? Key.Value }
        set { values[ObjectIdentifier(key)] = newValue }
    }
    /// A value that cannot be compared is another each time.
    public static func == (a: FocusedValues, b: FocusedValues) -> Bool { a.values.count == b.values.count && a.values.allSatisfy { key, value in b.values[key].map { isSameValue(value as Any, $0) } ?? false } }
    subscript(object type: ObjectIdentifier) -> AnyObject? { get { values[type] as AnyObject? } set { values[type] = newValue } }
}

/// The views of a window that say something while they have the focus, or while the window has it.
@MainActor final class FocusedContents {
    struct Entry {
        weak var node: _ViewNode?
        let isForWindow: Bool
        let write: (inout FocusedValues) -> Void
    }
    private var entries: [ObjectIdentifier: Entry] = [:]
    /// Read by whoever reads the values, so that a change comes to them.
    private let version = Location(0)
    weak var focused: _ViewNode? { didSet { if focused !== oldValue, !entries.isEmpty { changed() } } }

    private func changed() { version.write(version.read() &+ 1) }
    func set(_ entry: Entry, _ node: _ViewNode, isChange: Bool) {
        entries[ObjectIdentifier(node)] = entry
        if isChange { changed() }
    }
    func remove(_ node: _ViewNode) { if entries.removeValue(forKey: ObjectIdentifier(node)) != nil { changed() } }

    var values: FocusedValues {
        _ = version.read()
        let order = order
        lastOrder = order.map { ObjectIdentifier($0.node) }
        var values = FocusedValues()
        for (_, entry) in order { entry.write(&values) }
        return values
    }
    /// Which ones were heard, by those who read the values last.
    private var lastOrder: [ObjectIdentifier]?
    /// Views may change places, come and go without what they say changing.
    func settle() { if let lastOrder, lastOrder != order.map({ ObjectIdentifier($0.node) }) { changed() } }

    /// Those that are heard. Of several that say the same, the last counts: what the focused view says goes before what the
    /// window says, and otherwise what comes later in the tree, thus also farther in.
    private var order: [(node: _ViewNode, entry: Entry)] {
        guard !entries.isEmpty else { return [] }
        var around: Set<ObjectIdentifier> = [], node = focused
        while let there = node { around.insert(ObjectIdentifier(there)); node = there.parent }
        var heard: [(node: _ViewNode, entry: Entry, place: [Int])] = []
        for entry in entries.values {
            guard let node = entry.node, node.isShown, entry.isForWindow || around.contains(ObjectIdentifier(node)) else { continue }
            var place: [Int] = [], child = node
            while let parent = child.parent { place.append(parent.children.firstIndex { $0 === child } ?? .max); child = parent }
            place.append(entry.isForWindow ? 0 : 1)
            heard.append((node, entry, place.reversed()))
        }
        return heard.sorted { $0.place.lexicographicallyPrecedes($1.place) }.map { ($0.node, $0.entry) }
    }
}

/// Has a view say something as long as it is there.
private struct FocusedContent<Value>: BuiltinDynamicProperty {
    let value: Value
    let isForWindow: Bool
    let write: (inout FocusedValues, Value) -> Void
    private final class Slot: UnmountableSlot {
        var last: Value?
        unowned let node: _ViewNode
        init(_ node: _ViewNode) { self.node = node }
        func unmount() { node.graph.focusedContents.remove(node) }
    }
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        let known = slot as? Slot ?? Slot(node), value = value, write = write
        // A value that cannot be compared is taken as it is when it is read next: telling of it each time would never end.
        let isNew = known.last == nil || (value is any Equatable) && !isSameValue(known.last!, value)
        slot = known
        known.last = value
        node.graph.focusedContents.set(FocusedContents.Entry(node: node, isForWindow: isForWindow) { write(&$0, value) }, node, isChange: isNew)
    }
}
private struct FocusedContentModifier<Value>: ViewModifier {
    let content: FocusedContent<Value>
    nonisolated init(_ value: Value, isForWindow: Bool, write: @escaping (inout FocusedValues, Value) -> Void) {
        content = FocusedContent(value: value, isForWindow: isForWindow, write: write)
    }
    func body(content: Content) -> some View { content }
}
extension View {
    /// Said to the rest of the app while a view in this one has the focus.
    nonisolated public func focusedValue<Value>(_ keyPath: WritableKeyPath<FocusedValues, Value?>, _ value: Value) -> some View {
        modifier(FocusedContentModifier(value, isForWindow: false) { $0[keyPath: keyPath] = $1 })
    }
    /// The same, as long as there is something to say: nothing leaves what the views around it say.
    nonisolated public func focusedValue<Value>(_ keyPath: WritableKeyPath<FocusedValues, Value?>, _ value: Value?) -> some View {
        modifier(FocusedContentModifier(value, isForWindow: false) { if let value = $1 { $0[keyPath: keyPath] = value } })
    }
    nonisolated public func focusedValue<T: AnyObject & Observable>(_ object: T?) -> some View {
        modifier(FocusedContentModifier(object.map(ObjectOfFocus.init), isForWindow: false) { if let object = $1 { $0[object: ObjectIdentifier(T.self)] = object.object } })
    }
    nonisolated public func focusedObject<T: ObservableObject>(_ object: T) -> some View {
        modifier(FocusedContentModifier(ObjectOfFocus(object: object), isForWindow: false) { $0[object: ObjectIdentifier(T.self)] = $1.object })
    }
    /// Said to the rest of the app wherever in the window the focus is.
    nonisolated public func focusedSceneValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T) -> some View {
        modifier(FocusedContentModifier(value, isForWindow: true) { $0[keyPath: keyPath] = $1 })
    }
    nonisolated public func focusedSceneValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T?) -> some View {
        modifier(FocusedContentModifier(value, isForWindow: true) { if let value = $1 { $0[keyPath: keyPath] = value } })
    }
    nonisolated public func focusedSceneValue<T: AnyObject & Observable>(_ object: T?) -> some View {
        modifier(FocusedContentModifier(object.map(ObjectOfFocus.init), isForWindow: true) { if let object = $1 { $0[object: ObjectIdentifier(T.self)] = object.object } })
    }
    nonisolated public func focusedSceneObject<T: ObservableObject>(_ object: T) -> some View {
        modifier(FocusedContentModifier(ObjectOfFocus(object: object), isForWindow: true) { $0[object: ObjectIdentifier(T.self)] = $1.object })
    }
}
/// The same as long as it is the same object.
private struct ObjectOfFocus: Equatable {
    let object: AnyObject
    static func == (a: Self, b: Self) -> Bool { a.object === b.object }
}

@propertyWrapper public struct FocusedValue<Value>: DynamicProperty {
    private let read: (FocusedValues) -> Value?
    private weak var contents: FocusedContents?
    public init(_ keyPath: KeyPath<FocusedValues, Value?>) { read = { $0[keyPath: keyPath] } }
    public init(_ objectType: Value.Type) where Value: AnyObject, Value: Observable { read = { $0[object: ObjectIdentifier(objectType)] as? Value } }
    public var wrappedValue: Value? { MainActor.assumeIsolated { UncheckedBox(contents.flatMap { read($0.values) }) }.value }
}
extension FocusedValue: BuiltinDynamicProperty { mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) { contents = node.graph.focusedContents } }

@propertyWrapper public struct FocusedBinding<Value>: DynamicProperty {
    private var binding: FocusedValue<Binding<Value>>
    public init(_ keyPath: KeyPath<FocusedValues, Binding<Value>?>) { binding = FocusedValue(keyPath) }
    public var wrappedValue: Value? {
        get { binding.wrappedValue?.wrappedValue }
        nonmutating set { if let newValue { binding.wrappedValue?.wrappedValue = newValue } }
    }
    public var projectedValue: Binding<Value?> { Binding(get: { wrappedValue }, set: { wrappedValue = $0 }) }
}

@MainActor @preconcurrency @propertyWrapper public struct FocusedObject<ObjectType: ObservableObject>: DynamicProperty {
    @MainActor @preconcurrency @dynamicMemberLookup public struct Wrapper {
        let object: ObjectType
        public subscript<T>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, T>) -> Binding<T> {
            Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
        }
    }
    public private(set) var wrappedValue: ObjectType?
    public init() {}
    public var projectedValue: Wrapper? { wrappedValue.map { Wrapper(object: $0) } }
}
extension FocusedObject: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        wrappedValue = node.graph.focusedContents.values[object: ObjectIdentifier(ObjectType.self)] as? ObjectType
        slot = ObjectWatch.following(wrappedValue, slot, node)
    }
}
