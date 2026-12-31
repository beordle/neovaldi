import Combine
import Foundation

public protocol DynamicProperty {
    @MainActor mutating func update()
}
extension DynamicProperty { public func update() {} }

@propertyWrapper public struct State<Value>: DynamicProperty {
    private let initial: Value
    var location: Location<Value>?
    public init(wrappedValue value: Value) { initial = value }
    public init(initialValue value: Value) { initial = value }
    public var wrappedValue: Value {
        get { MainActor.assumeIsolated { UncheckedBox(location?.read() ?? initial) }.value }
        nonmutating set {
            let value = UncheckedBox(newValue)
            MainActor.assumeIsolated { location?.write(value.value) }
        }
    }
    public var projectedValue: Binding<Value> {
        guard let location else { return .constant(initial) }
        return Binding(location: UncheckedBox(location))
    }
}
extension State where Value: ExpressibleByNilLiteral {
    public init() { self.init(wrappedValue: nil) }
}
extension State: @unchecked Sendable where Value: Sendable {}
extension State: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        let location = slot as? Location<Value> ?? Location(initial)
        slot = location
        self.location = location
    }
}

/// Takes a value across a boundary that only ever has the main actor on both sides.
struct UncheckedBox<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

@propertyWrapper @dynamicMemberLookup public struct Binding<Value> {
    private let read: () -> Value
    private let write: (Value, Transaction) -> Void
    public var transaction = Transaction()

    public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        read = get
        write = { value, _ in set(value) }
    }
    public init(get: @escaping () -> Value, set: @escaping (Value, Transaction) -> Void) {
        read = get
        write = set
    }
    init(location: UncheckedBox<Location<Value>>) {
        read = { MainActor.assumeIsolated { UncheckedBox(location.value.read()) }.value }
        write = { value, _ in
            let value = UncheckedBox(value)
            MainActor.assumeIsolated { location.value.write(value.value) }
        }
    }
    public init(projectedValue: Binding<Value>) { self = projectedValue }
    public init<V>(_ base: Binding<V>) where Value == V? {
        self.init(get: { base.wrappedValue }, set: { if let value = $0 { base.wrappedValue = value } })
    }
    public init<V: Hashable>(_ base: Binding<V>) where Value == AnyHashable {
        self.init(get: { base.wrappedValue }, set: { if let value = $0.base as? V { base.wrappedValue = value } })
        transaction = base.transaction
    }
    public init?(_ base: Binding<Value?>) {
        guard let value = base.wrappedValue else { return nil }
        self.init(get: { base.wrappedValue ?? value }, set: { base.wrappedValue = $0 })
    }
    public var wrappedValue: Value {
        get { read() }
        nonmutating set {
            if transaction.isSet { withTransaction(transaction) { write(newValue, transaction) } } else { write(newValue, transaction) }
        }
    }
    public var projectedValue: Binding<Value> { self }
    public subscript<Subject>(dynamicMember keyPath: WritableKeyPath<Value, Subject>) -> Binding<Subject> {
        var binding = Binding<Subject>(get: { read()[keyPath: keyPath] }, set: { new, transaction in
            var value = read()
            value[keyPath: keyPath] = new
            write(value, transaction)
        })
        binding.transaction = transaction
        return binding
    }
    public static func constant(_ value: Value) -> Binding<Value> { Binding(get: { value }, set: { _ in }) }
    public func animation(_ animation: Animation? = .default) -> Binding<Value> { transaction(Transaction(animation: animation)) }
    public func transaction(_ transaction: Transaction) -> Binding<Value> {
        var copy = self
        copy.transaction = transaction
        return copy
    }
}
extension Binding: @unchecked Sendable where Value: Sendable {}
extension Binding: DynamicProperty {}
extension Binding: Identifiable where Value: Identifiable {
    public var id: Value.ID { wrappedValue.id }
}
extension Binding: Sequence where Value: MutableCollection {
    public typealias Element = Binding<Value.Element>
    public typealias Iterator = IndexingIterator<Binding<Value>>
}
extension Binding: Collection where Value: MutableCollection {
    public typealias Index = Value.Index
    public var startIndex: Value.Index { wrappedValue.startIndex }
    public var endIndex: Value.Index { wrappedValue.endIndex }
    public func index(after i: Value.Index) -> Value.Index { wrappedValue.index(after: i) }
    public subscript(position: Value.Index) -> Binding<Value.Element> {
        Binding<Value.Element>(get: { wrappedValue[position] }, set: { wrappedValue[position] = $0 })
    }
}
extension Binding: BidirectionalCollection where Value: BidirectionalCollection, Value: MutableCollection {
    public func index(before i: Value.Index) -> Value.Index { wrappedValue.index(before: i) }
}
extension Binding: RandomAccessCollection where Value: MutableCollection, Value: RandomAccessCollection {}

@dynamicMemberLookup @propertyWrapper public struct Bindable<Value> {
    public var wrappedValue: Value
    public var projectedValue: Bindable<Value> { self }
    @available(*, unavailable) public init(wrappedValue: Value) { fatalError() }
}
extension Bindable where Value: AnyObject, Value: Observable {
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
    public init(_ wrappedValue: Value) { self.wrappedValue = wrappedValue }
    public init(projectedValue: Bindable<Value>) { self = projectedValue }
    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<Value, Subject>) -> Binding<Subject> {
        let object = wrappedValue
        return Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
    }
}

// MARK: Environment

public protocol EnvironmentKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

public struct EnvironmentValues {
    /// Another number for every change, so that two environments of one number are known to be the same.
    private var version = 0
    private static let versions = Counter()
    private var values: [ObjectIdentifier: (value: Any, stamp: Int)] = [:]
    public init() {}

    func isSame(as other: EnvironmentValues) -> Bool { version == other.version }
    mutating func adopt(_ previous: EnvironmentValues) {
        version = previous.version
        for (key, entry) in previous.values where values[key] != nil { values[key]!.stamp = entry.stamp }
    }
    /// What was set in the other one since it left `start`, set in this one too.
    mutating func take(_ other: EnvironmentValues, since start: EnvironmentValues) {
        for (key, entry) in other.values where start.values[key]?.stamp != entry.stamp { values[key] = entry }
        version = Self.versions.next()
    }

    public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value {
        get { values[ObjectIdentifier(key)]?.value as? K.Value ?? K.defaultValue }
        set {
            version = Self.versions.next()
            values[ObjectIdentifier(key)] = (newValue, version)
        }
    }
    subscript(object type: ObjectIdentifier) -> Any? {
        get { values[type]?.value }
        set {
            version = Self.versions.next()
            values[type] = newValue.map { ($0, version) }
        }
    }
}
private final class Counter: @unchecked Sendable {
    private var last = 0
    private let lock = NSLock()
    func next() -> Int { lock.withLock { last += 1; return last } }
}

@propertyWrapper public struct Environment<Value>: DynamicProperty {
    private let read: (EnvironmentValues) -> Value
    private var values: EnvironmentValues?
    public init(_ keyPath: KeyPath<EnvironmentValues, Value>) { read = { $0[keyPath: keyPath] } }
    public init(_ objectType: Value.Type) where Value: AnyObject, Value: Observable {
        read = {
            guard let object = $0[object: ObjectIdentifier(objectType)] as? Value else {
                fatalError("No \(objectType) in the environment: it lacks an .environment(_:)")
            }
            return object
        }
    }
    /// Nil where no view around this one was given such an object.
    public init<T: AnyObject & Observable>(_ objectType: T.Type) where Value == T? { read = { $0[object: ObjectIdentifier(objectType)] as? T } }
    public var wrappedValue: Value { read(values ?? EnvironmentValues()) }
}
extension Environment: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) { values = node.environment }
}
extension Environment: @unchecked Sendable where Value: Sendable {}

public enum ColorScheme: CaseIterable, Sendable, Hashable { case light, dark }

private enum ColorSchemeKey: EnvironmentKey { static let defaultValue = ColorScheme.light }
private enum IsEnabledKey: EnvironmentKey { static let defaultValue = true }
private enum LocaleKey: EnvironmentKey { static let defaultValue = Locale.ofTheReader }
private enum FontKey: EnvironmentKey { static let defaultValue: Font? = nil }
private enum FontWeightKey: EnvironmentKey { static let defaultValue: Font.Weight? = nil }
private enum LineLimitKey: EnvironmentKey { static let defaultValue: Int? = nil }
private enum TextAlignmentKey: EnvironmentKey { static let defaultValue = TextAlignment.leading }
private enum AccentKey: EnvironmentKey { static let defaultValue: Color? = nil }
private enum TintKey: EnvironmentKey { static let defaultValue: AnyShapeStyle? = nil }
private enum IsTintDimmedKey: EnvironmentKey { static let defaultValue = false }
private enum FontDesignKey: EnvironmentKey { static let defaultValue: Font.Design? = nil }
private enum LeastLinesKey: EnvironmentKey { static let defaultValue = 0 }

extension EnvironmentValues {
    public var colorScheme: ColorScheme { get { self[ColorSchemeKey.self] } set { self[ColorSchemeKey.self] = newValue } }
    public var isEnabled: Bool { get { self[IsEnabledKey.self] } set { self[IsEnabledKey.self] = newValue } }
    public var locale: Locale { get { self[LocaleKey.self] } set { self[LocaleKey.self] = newValue } }
    public var font: Font? { get { self[FontKey.self] } set { self[FontKey.self] = newValue } }
    public var lineLimit: Int? { get { self[LineLimitKey.self] } set { self[LineLimitKey.self] = newValue } }
    public var multilineTextAlignment: TextAlignment { get { self[TextAlignmentKey.self] } set { self[TextAlignmentKey.self] = newValue } }
    var fontWeight: Font.Weight? { get { self[FontWeightKey.self] } set { self[FontWeightKey.self] = newValue } }
    var fontDesign: Font.Design? { get { self[FontDesignKey.self] } set { self[FontDesignKey.self] = newValue } }
    var leastLines: Int { get { self[LeastLinesKey.self] } set { self[LeastLinesKey.self] = newValue } }
    /// Whether a sheet or an alert lies over the view: only what can be used has the tint.
    var isTintDimmed: Bool { get { self[IsTintDimmedKey.self] } set { self[IsTintDimmedKey.self] = newValue } }
    var accent: Color? { get { self[AccentKey.self] } set { self[AccentKey.self] = newValue } }
    var tint: AnyShapeStyle? { get { self[TintKey.self] } set { self[TintKey.self] = newValue } }
}
