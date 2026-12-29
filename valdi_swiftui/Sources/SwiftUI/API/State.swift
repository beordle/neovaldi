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
    public init?(_ base: Binding<Value?>) {
        guard let value = base.wrappedValue else { return nil }
        self.init(get: { base.wrappedValue ?? value }, set: { base.wrappedValue = $0 })
    }
    public var wrappedValue: Value {
        get { read() }
        nonmutating set {
            if transaction.animation != nil { withTransaction(transaction) { write(newValue, transaction) } } else { write(newValue, transaction) }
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
    private var values: [ObjectIdentifier: Any] = [:]
    /// The version that each value came with.
    fileprivate var stamps: [ObjectIdentifier: Int] = [:]
    public init() {}

    func isSame(as other: EnvironmentValues) -> Bool { version == other.version }
    mutating func adopt(_ previous: EnvironmentValues) { (version, stamps) = (previous.version, previous.stamps) }

    public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value {
        get { values[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set {
            values[ObjectIdentifier(key)] = newValue
            version = Self.versions.next()
            stamps[ObjectIdentifier(key)] = version
        }
    }
    subscript(object type: ObjectIdentifier) -> Any? {
        get { values[type] }
        set {
            values[type] = newValue
            version = Self.versions.next()
            stamps[type] = version
        }
    }
}
/// What the way from one place of the tree to another put into the environment.
struct EnvironmentOverlay: Equatable {
    private let base, values: EnvironmentValues
    init(from base: EnvironmentValues, to values: EnvironmentValues) { (self.base, self.values) = (base, values) }
    static func == (a: Self, b: Self) -> Bool { a.base.isSame(as: b.base) && a.values.isSame(as: b.values) }
    /// What a view set for itself between the two goes before it.
    func apply(to given: EnvironmentValues) -> EnvironmentValues {
        var result = given
        for (key, stamp) in values.stamps where stamp != base.stamps[key] && given.stamps[key] == base.stamps[key] { result.copy(key, from: values) }
        return result
    }
}
extension EnvironmentValues {
    fileprivate mutating func copy(_ key: ObjectIdentifier, from other: EnvironmentValues) {
        values[key] = other.values[key]
        stamps[key] = other.stamps[key]
        // The number of the pair: the same two always give the same.
        version = Self.versions.next()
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
    public var wrappedValue: Value { read(values ?? EnvironmentValues()) }
}
extension Environment: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) { values = node.environment }
}
extension Environment: @unchecked Sendable where Value: Sendable {}

public enum ColorScheme: CaseIterable, Sendable, Hashable { case light, dark }

private enum ColorSchemeKey: EnvironmentKey { static let defaultValue = ColorScheme.light }
private enum IsEnabledKey: EnvironmentKey { static let defaultValue = true }
private enum LocaleKey: EnvironmentKey { static let defaultValue = UserDefaults.standard.string(forKey: "AppleLocale").map(Locale.init(identifier:)) ?? .current }
private enum FontKey: EnvironmentKey { static let defaultValue: Font? = nil }
private enum FontWeightKey: EnvironmentKey { static let defaultValue: Font.Weight? = nil }
private enum LineLimitKey: EnvironmentKey { static let defaultValue: Int? = nil }
private enum TextAlignmentKey: EnvironmentKey { static let defaultValue = TextAlignment.leading }
private enum ForegroundKey: EnvironmentKey { static let defaultValue: AnyShapeStyle? = nil }
private enum TintKey: EnvironmentKey { static let defaultValue: AnyShapeStyle? = nil }
private enum IsTintDimmedKey: EnvironmentKey { static let defaultValue = false }
private enum FontDesignKey: EnvironmentKey { static let defaultValue: Font.Design? = nil }
private enum LeastLinesKey: EnvironmentKey { static let defaultValue = 0 }
private enum IsOnScreenKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    public var colorScheme: ColorScheme { get { self[ColorSchemeKey.self] } set { self[ColorSchemeKey.self] = newValue } }
    public var isEnabled: Bool { get { self[IsEnabledKey.self] } set { self[IsEnabledKey.self] = newValue } }
    public var locale: Locale { get { self[LocaleKey.self] } set { self[LocaleKey.self] = newValue } }
    public var font: Font? { get { self[FontKey.self] } set { self[FontKey.self] = newValue } }
    public var lineLimit: Int? { get { self[LineLimitKey.self] } set { self[LineLimitKey.self] = newValue } }
    public var multilineTextAlignment: TextAlignment { get { self[TextAlignmentKey.self] } set { self[TextAlignmentKey.self] = newValue } }
    var fontWeight: Font.Weight? { get { self[FontWeightKey.self] } set { self[FontWeightKey.self] = newValue } }
    var fontDesign: Font.Design? { get { self[FontDesignKey.self] } set { self[FontDesignKey.self] = newValue } }
    var foreground: AnyShapeStyle? { get { self[ForegroundKey.self] } set { self[ForegroundKey.self] = newValue } }
    var leastLines: Int { get { self[LeastLinesKey.self] } set { self[LeastLinesKey.self] = newValue } }
    /// Whether what is around a view is shown: a tab that another one is chosen over is there, and is not.
    var isOnScreen: Bool { get { self[IsOnScreenKey.self] } set { self[IsOnScreenKey.self] = newValue } }
    /// Whether a sheet or an alert lies over the view: only what can be used has the tint.
    var isTintDimmed: Bool { get { self[IsTintDimmedKey.self] } set { self[IsTintDimmedKey.self] = newValue } }
    var tint: AnyShapeStyle? { get { self[TintKey.self] } set { self[TintKey.self] = newValue } }
}
