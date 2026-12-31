import Foundation

/// How a value stands in the user defaults.
struct StoredFormat<Value> {
    let load: (Any) -> Value?
    /// Nil for a value that is none: then there is no entry.
    let plain: (Value) -> Any?

    static func asItIs() -> StoredFormat { StoredFormat(load: { $0 as? Value }, plain: { $0 }) }
    static func optional<Wrapped>(_ format: StoredFormat<Wrapped>) -> StoredFormat where Value == Wrapped? {
        StoredFormat(load: { .some(format.load($0)) }, plain: { $0.flatMap(format.plain) })
    }
}
extension StoredFormat where Value: RawRepresentable {
    static var raw: StoredFormat { StoredFormat(load: { ($0 as? Value.RawValue).flatMap(Value.init(rawValue:)) }, plain: { $0.rawValue }) }
}
extension StoredFormat where Value: Codable {
    /// As the text of its parts.
    static var coded: StoredFormat {
        StoredFormat(load: { ($0 as? String).flatMap { try? JSONDecoder().decode(Value.self, from: Data($0.utf8)) } }, plain: { (try? JSONEncoder().encode($0)).map { String(decoding: $0, as: UTF8.self) } })
    }
}
extension StoredFormat where Value == URL {
    /// As its text: not every system's defaults keep one otherwise.
    static var address: StoredFormat { StoredFormat(load: { ($0 as? String).flatMap(URL.init(string:)) }, plain: { $0.absoluteString }) }
}

/// One entry of the user defaults and the views that show it, which follow it whoever changes it.
@MainActor final class StoredEntry {
    /// As it stands there. Values of the app's own types need not be comparable; what they are stored as is.
    struct Plain: Equatable {
        let value: Any?
        static func == (a: Plain, b: Plain) -> Bool {
            guard let a = a.value, let b = b.value else { return a.value == nil && b.value == nil }
            // Lists and dictionaries have no way to compare themselves; the classes behind them do.
            guard let a = a as? AnyHashable, let b = b as? AnyHashable else { return NSArray(array: [a]).isEqual(NSArray(array: [b])) }
            return a == b || (a.base as? Double)?.isNaN == true && (b.base as? Double)?.isNaN == true
        }
    }
    private struct Place: Hashable { let store: ObjectIdentifier; let key: String }
    private struct Weak { weak var entry: StoredEntry? }
    private static var open: [Place: Weak] = [:]
    /// This system's defaults tell nobody of a change. So they are looked at after whatever happens to a view and before each frame, and
    /// for what the app does by itself in between, a request that was answered, now and then as long as a view shows one of them.
    private static var watch: Task<Void, Never>?
    private static func keepWatch() {
        guard watch == nil else { return }
        watch = Task { @MainActor in
            while !open.isEmpty {
                try? await Task.sleep(nanoseconds: 500_000_000)
                refreshAll()
            }
            watch = nil
        }
    }
    static func refreshAll() {
        guard !open.isEmpty else { return }
        for (place, there) in open { if let entry = there.entry { entry.refresh() } else { open[place] = nil } }
    }

    /// All views of one key share one.
    static func at(_ key: String, in store: UserDefaults) -> StoredEntry {
        // An entry keeps its store, so that no other one can have the same identity while it is there.
        let place = Place(store: ObjectIdentifier(store), key: key)
        if let entry = open[place]?.entry { return entry }
        let entry = StoredEntry(key, store)
        open[place] = Weak(entry: entry)
        keepWatch()
        return entry
    }

    private let key: String, store: UserDefaults
    private let location: Location<Plain>
    private init(_ key: String, _ store: UserDefaults) {
        (self.key, self.store) = (key, store)
        location = Location(Plain(value: store.object(forKey: key)))
    }
    var plain: Plain { location.read() }
    func refresh() { location.write(Plain(value: store.object(forKey: key))) }
}

/// A value in the user defaults as a property of a view has it.
private struct StoredValue<Value> {
    let key: String
    var store: UserDefaults?
    let initial: Value
    let format: StoredFormat<Value>
    /// What a view keeps of it: the value is made of what is stored once for each change.
    @MainActor private final class Slot {
        var entry: StoredEntry
        var made: (from: StoredEntry.Plain, value: Value?)?
        init(_ entry: StoredEntry) { self.entry = entry }
    }
    private var slot: Slot?

    init(key: String, store: UserDefaults?, initial: Value, format: StoredFormat<Value>) { (self.key, self.store, self.initial, self.format) = (key, store, initial, format) }
    func read() -> Value {
        guard let slot else { return (store ?? .standard).object(forKey: key).flatMap(format.load) ?? initial }
        return MainActor.assumeIsolated {
            let plain = slot.entry.plain
            if let made = slot.made, made.from == plain { return UncheckedBox(made.value ?? initial) }
            let value = plain.value.flatMap(format.load)
            slot.made = (plain, value)
            return UncheckedBox(value ?? initial)
        }.value
    }
    func write(_ value: Value) {
        let store = store ?? .standard
        if let plain = format.plain(value) { store.set(plain, forKey: key) } else { store.removeObject(forKey: key) }
        MainActor.assumeIsolated { slot?.entry.refresh() }
    }
    @MainActor mutating func bind(_ place: inout AnyObject?) {
        let entry = StoredEntry.at(key, in: store ?? .standard)
        let slot = place as? Slot ?? Slot(entry)
        slot.entry = entry
        place = slot
        self.slot = slot
    }
}

private enum AppStorageKey: EnvironmentKey { static let defaultValue: UserDefaults? = nil }
extension EnvironmentValues { fileprivate var appStorage: UserDefaults? { get { self[AppStorageKey.self] } set { self[AppStorageKey.self] = newValue } } }
extension View {
    /// Where `@AppStorage` in the view keeps what it has, unless it names a place itself.
    nonisolated public func defaultAppStorage(_ store: UserDefaults) -> some View { modifier(EnvironmentModifier(value: store) { $0.appStorage = $1 }) }
}
extension Scene {
    nonisolated public func defaultAppStorage(_ store: UserDefaults) -> some Scene { ChangedScene(scene: self) { AnyView($0.defaultAppStorage(store)) } }
}

/// A value that the app keeps in its user defaults.
@propertyWrapper public struct AppStorage<Value>: DynamicProperty {
    private var value: StoredValue<Value>
    private let store: UserDefaults?
    private init(_ key: String, _ store: UserDefaults?, _ initial: Value, _ format: StoredFormat<Value>) {
        value = StoredValue(key: key, store: store, initial: initial, format: format)
        self.store = store
    }
    public var wrappedValue: Value { get { value.read() } nonmutating set { value.write(newValue) } }
    public var projectedValue: Binding<Value> { Binding(get: { wrappedValue }, set: { wrappedValue = $0 }) }
}
extension AppStorage: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        value.store = store ?? node.environment.appStorage
        value.bind(&slot)
    }
}
extension AppStorage: @unchecked Sendable where Value: Sendable {}
extension AppStorage {
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Bool { self.init(key, store, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Int { self.init(key, store, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Double { self.init(key, store, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == String { self.init(key, store, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == URL { self.init(key, store, wrappedValue, .address) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Date { self.init(key, store, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Data { self.init(key, store, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == Int { self.init(key, store, wrappedValue, .raw) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == String { self.init(key, store, wrappedValue, .raw) }
}
extension AppStorage {
    init(coded key: String, _ store: UserDefaults?, _ initial: Value) where Value: Codable { self.init(key, store, initial, .coded) }
    public init<RowValue: Identifiable>(wrappedValue: Value = TableColumnCustomization<RowValue>(), _ key: String, store: UserDefaults? = nil) where Value == TableColumnCustomization<RowValue> { self.init(coded: key, store, wrappedValue) }
}
extension AppStorage where Value: ExpressibleByNilLiteral {
    public init(_ key: String, store: UserDefaults? = nil) where Value == Bool? { self.init(key, store, nil, .optional(.asItIs())) }
    public init(_ key: String, store: UserDefaults? = nil) where Value == Int? { self.init(key, store, nil, .optional(.asItIs())) }
    public init(_ key: String, store: UserDefaults? = nil) where Value == Double? { self.init(key, store, nil, .optional(.asItIs())) }
    public init(_ key: String, store: UserDefaults? = nil) where Value == String? { self.init(key, store, nil, .optional(.asItIs())) }
    public init(_ key: String, store: UserDefaults? = nil) where Value == URL? { self.init(key, store, nil, .optional(.address)) }
    public init(_ key: String, store: UserDefaults? = nil) where Value == Date? { self.init(key, store, nil, .optional(.asItIs())) }
    public init(_ key: String, store: UserDefaults? = nil) where Value == Data? { self.init(key, store, nil, .optional(.asItIs())) }
}
extension AppStorage {
    public init<R: RawRepresentable>(_ key: String, store: UserDefaults? = nil) where Value == R?, R.RawValue == String { self.init(key, store, nil, .optional(.raw)) }
    public init<R: RawRepresentable>(_ key: String, store: UserDefaults? = nil) where Value == R?, R.RawValue == Int { self.init(key, store, nil, .optional(.raw)) }
}

enum SceneValues {
    /// The app has one window. Its values are not among the app's defaults, for they go with the window: the host, which keeps them
    /// with that, says by which name they are found.
    nonisolated(unsafe) static let store = UserDefaults(suiteName: ProcessInfo.processInfo.environment["SCENE_STORAGE"] ?? "SceneStorage")
}

/// A value of the app's window that is there again when the app is started the next time.
@propertyWrapper public struct SceneStorage<Value>: DynamicProperty {
    private var value: StoredValue<Value>
    private init(_ key: String, _ initial: Value, _ format: StoredFormat<Value>) {
        // The prefix: what the app has registered for its defaults is found in any.
        value = StoredValue(key: "SceneStorage \(key)", store: SceneValues.store, initial: initial, format: format)
    }
    public var wrappedValue: Value { get { value.read() } nonmutating set { value.write(newValue) } }
    public var projectedValue: Binding<Value> { Binding(get: { wrappedValue }, set: { wrappedValue = $0 }) }
}
extension SceneStorage: BuiltinDynamicProperty { mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) { value.bind(&slot) } }
extension SceneStorage: @unchecked Sendable where Value: Sendable {}
extension SceneStorage {
    init(coded key: String, _ initial: Value) where Value: Codable { self.init(key, initial, .coded) }
    public init<RowValue: Identifiable>(wrappedValue: Value = TableColumnCustomization<RowValue>(), _ key: String) where Value == TableColumnCustomization<RowValue> { self.init(coded: key, wrappedValue) }
}
extension SceneStorage {
    public init(wrappedValue: Value, _ key: String) where Value == Bool { self.init(key, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String) where Value == Int { self.init(key, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String) where Value == Double { self.init(key, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String) where Value == String { self.init(key, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String) where Value == URL { self.init(key, wrappedValue, .address) }
    public init(wrappedValue: Value, _ key: String) where Value == Date { self.init(key, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String) where Value == Data { self.init(key, wrappedValue, .asItIs()) }
    public init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == Int { self.init(key, wrappedValue, .raw) }
    public init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == String { self.init(key, wrappedValue, .raw) }
}
extension SceneStorage where Value: ExpressibleByNilLiteral {
    public init(_ key: String) where Value == Bool? { self.init(key, nil, .optional(.asItIs())) }
    public init(_ key: String) where Value == Int? { self.init(key, nil, .optional(.asItIs())) }
    public init(_ key: String) where Value == Double? { self.init(key, nil, .optional(.asItIs())) }
    public init(_ key: String) where Value == String? { self.init(key, nil, .optional(.asItIs())) }
    public init(_ key: String) where Value == URL? { self.init(key, nil, .optional(.address)) }
    public init(_ key: String) where Value == Date? { self.init(key, nil, .optional(.asItIs())) }
    public init(_ key: String) where Value == Data? { self.init(key, nil, .optional(.asItIs())) }
}
extension SceneStorage {
    public init<R: RawRepresentable>(_ key: String) where Value == R?, R.RawValue == String { self.init(key, nil, .optional(.raw)) }
    public init<R: RawRepresentable>(_ key: String) where Value == R?, R.RawValue == Int { self.init(key, nil, .optional(.raw)) }
}
