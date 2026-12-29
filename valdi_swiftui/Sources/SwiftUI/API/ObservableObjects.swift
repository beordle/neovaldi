@_exported import Combine
import Foundation

/// Has the view evaluated again whenever its object says that it will change.
@MainActor private final class ObjectWatch<ObjectType: ObservableObject>: UnmountableSlot {
    private(set) var object: ObjectType
    private weak var node: _ViewNode?
    private var subscription: AnyCancellable?
    init(_ object: ObjectType, _ node: _ViewNode) {
        self.object = object
        self.node = node
        watch()
    }
    func follow(_ object: ObjectType) {
        guard object !== self.object else { return }
        self.object = object
        watch()
    }
    private func watch() {
        // Before the change; the view is evaluated at the next update, after it.
        subscription = object.objectWillChange.sink { [weak self] _ in
            // At once where it is changed as it should be, and as soon as may be from any other thread.
            Task.immediate { @MainActor in self?.invalidate() }
        }
    }
    private func invalidate() { node.map { $0.graph.invalidate($0, isLive: true) } }
    func unmount() { subscription = nil }
}

@MainActor @preconcurrency @propertyWrapper public struct ObservedObject<ObjectType: ObservableObject>: DynamicProperty {
    @MainActor @preconcurrency @dynamicMemberLookup public struct Wrapper {
        let object: ObjectType
        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
        }
    }
    public var wrappedValue: ObjectType
    public init(wrappedValue: ObjectType) { self.wrappedValue = wrappedValue }
    public init(initialValue: ObjectType) { wrappedValue = initialValue }
    public var projectedValue: Wrapper { Wrapper(object: wrappedValue) }
}
extension ObservedObject: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        if let watch = slot as? ObjectWatch<ObjectType> { watch.follow(wrappedValue) } else { slot = ObjectWatch(wrappedValue, node) }
    }
}

/// An object that is made once for each place of the view, and lives as long as that place.
@MainActor @preconcurrency @propertyWrapper public struct StateObject<ObjectType: ObservableObject>: DynamicProperty {
    nonisolated(unsafe) private let make: () -> ObjectType
    private var object: ObjectType?
    nonisolated public init(wrappedValue thunk: @autoclosure @escaping () -> ObjectType) { make = thunk }
    public var wrappedValue: ObjectType { object ?? make() }
    public var projectedValue: ObservedObject<ObjectType>.Wrapper { ObservedObject.Wrapper(object: wrappedValue) }
}
extension StateObject: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        let watch = slot as? ObjectWatch<ObjectType> ?? ObjectWatch(make(), node)
        slot = watch
        object = watch.object
    }
}

// MARK: AppStorage

/// The values of the user defaults that views have open: all views of one key share one.
@MainActor private enum StoredValues {
    static var open: [String: AnyObject] = [:]
}

@propertyWrapper public struct AppStorage<Value>: DynamicProperty {
    private let key: String
    private let store: UserDefaults
    private let initial: () -> Value
    private let save: (Value) -> Void
    private var location: Location<Value>?

    private init(_ key: String, _ store: UserDefaults?, _ value: Value, load: @escaping (Any) -> Value?, plain: @escaping (Value) -> Any) {
        let store = store ?? .standard
        self.key = key
        self.store = store
        initial = { store.object(forKey: key).flatMap(load) ?? value }
        save = { store.set(plain($0), forKey: key) }
    }
    public var wrappedValue: Value {
        get { MainActor.assumeIsolated { UncheckedBox(location?.read() ?? initial()) }.value }
        nonmutating set {
            save(newValue)
            let value = UncheckedBox(newValue)
            MainActor.assumeIsolated { location?.write(value.value) }
        }
    }
    public var projectedValue: Binding<Value> { Binding(get: { wrappedValue }, set: { wrappedValue = $0 }) }
}
extension AppStorage: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        let name = "\(ObjectIdentifier(store).hashValue) \(key)"
        let location = StoredValues.open[name] as? Location<Value> ?? Location(initial())
        StoredValues.open[name] = location
        slot = location
        self.location = location
    }
}
extension AppStorage {
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Bool { self.init(key, store, wrappedValue, load: { $0 as? Bool }, plain: { $0 }) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Int { self.init(key, store, wrappedValue, load: { $0 as? Int }, plain: { $0 }) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Double { self.init(key, store, wrappedValue, load: { $0 as? Double }, plain: { $0 }) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == String { self.init(key, store, wrappedValue, load: { $0 as? String }, plain: { $0 }) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == String {
        self.init(key, store, wrappedValue, load: { ($0 as? String).flatMap(Value.init(rawValue:)) }, plain: { $0.rawValue })
    }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == Int {
        self.init(key, store, wrappedValue, load: { ($0 as? Int).flatMap(Value.init(rawValue:)) }, plain: { $0.rawValue })
    }
}

// MARK: Focus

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
/// Whether a text field has the focus, and how it says that it got or lost it.
struct FocusLink {
    let isFocused: Bool
    let report: (Bool) -> Void
}
private enum FocusKey: EnvironmentKey { static var defaultValue: FocusLink? { nil } }
extension EnvironmentValues { var focus: FocusLink? { get { self[FocusKey.self] } set { self[FocusKey.self] = newValue } } }
extension View {
    public func focused(_ condition: FocusState<Bool>.Binding) -> some View { focused(condition, equals: true) }
    public func focused<Value: Hashable>(_ binding: FocusState<Value>.Binding, equals value: Value) -> some View {
        environment(\.focus, FocusLink(isFocused: binding.wrappedValue == value) { focused in
            // The field that lost it tells after the one that got it.
            if focused { binding.wrappedValue = value } else if binding.wrappedValue == value { binding.wrappedValue = binding.none }
        })
    }
}
