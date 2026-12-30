#if !canImport(ObjectiveC)
import Combine
import Foundation

// Foundation's way to hear of a property that changes, which stands on Objective-C, where there is none. A class whose objects say when a
// property of theirs has another value adopts `_KeyValueObserved`; only those can be observed.

public struct NSKeyValueObservingOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let new = Self(rawValue: 1), old = Self(rawValue: 2), initial = Self(rawValue: 4), prior = Self(rawValue: 8)
}
public enum NSKeyValueChange: UInt, Sendable { case setting = 1, insertion, removal, replacement }
public struct NSKeyValueObservedChange<Value> {
    public typealias Kind = NSKeyValueChange
    public let kind: Kind
    /// Those that the options ask for.
    public let newValue, oldValue: Value?
    public let indexes: IndexSet?
    public let isPrior: Bool
}

/// Goes on for as long as something refers to it, and to the object.
public final class NSKeyValueObservation: NSObject, @unchecked Sendable {
    private let number: Int
    fileprivate init(_ number: Int) { self.number = number }
    public func invalidate() { observers.remove(number) }
    deinit { invalidate() }
}

/// Of objects that tell `_announce` each time that something that may be observed is another.
public protocol _KeyValueObserved: NSObject {}
extension _KeyValueObserved {
    /// The handler is called in the thread of the change, and only for a value that is another.
    public func observe<Value>(_ keyPath: KeyPath<Self, Value>, options: NSKeyValueObservingOptions = [], changeHandler: @escaping (Self, NSKeyValueObservedChange<Value>) -> Void) -> NSKeyValueObservation {
        func change(_ old: Value?, _ new: Value?, isPrior: Bool = false) -> NSKeyValueObservedChange<Value> {
            NSKeyValueObservedChange(kind: .setting, newValue: options.contains(.new) && !isPrior ? new : nil, oldValue: options.contains(.old) ? old : nil, indexes: nil, isPrior: isPrior)
        }
        var last = self[keyPath: keyPath]
        let number = observers.add(self, keyPath) { [weak self] isNamed in
            guard let self else { return }
            let new = self[keyPath: keyPath], old = last
            // A path may lead on into another object, of which only its values tell whether it is meant.
            guard areEqual(old, new).map(!) ?? isNamed else { return }
            last = new
            // The change is there already; who wants to be told of it before is told of what was.
            if options.contains(.prior) { changeHandler(self, change(old, nil, isPrior: true)) }
            changeHandler(self, change(old, new))
        }
        if options.contains(.initial) { changeHandler(self, change(nil, last)) }
        return NSKeyValueObservation(number)
    }
    public func publisher<Value>(for keyPath: KeyPath<Self, Value>, options: NSKeyValueObservingOptions = [.initial, .new]) -> NSObject.KeyValueObservingPublisher<Self, Value> {
        NSObject.KeyValueObservingPublisher(object: self, keyPath: keyPath, options: options)
    }
    public func _announce(_ keyPath: PartialKeyPath<Self>) { observers.tell(self, keyPath) }
}

/// Nil for what has no equality.
private func areEqual<Value>(_ a: Value, _ b: Value) -> Bool? {
    func compare<E: Equatable>(_ a: E) -> Bool { a == (b as? E) }
    return (a as? any Equatable).map { compare($0) }
}

private final class Observers: @unchecked Sendable {
    private struct Observer {
        let number: Int, keyPath: AnyKeyPath, check: (Bool) -> Void
        weak var object: AnyObject?
    }
    private let lock = NSRecursiveLock()
    private var all: [Observer] = [], last = 0
    func add(_ object: AnyObject, _ keyPath: AnyKeyPath, _ check: @escaping (Bool) -> Void) -> Int {
        lock.withLock {
            last += 1
            all.append(Observer(number: last, keyPath: keyPath, check: check, object: object))
            return last
        }
    }
    func remove(_ number: Int) { lock.withLock { all.removeAll { $0.number == number } } }
    func tell(_ object: AnyObject, _ keyPath: AnyKeyPath) {
        for observer in lock.withLock({ all }) {
            // One may be gone because of what another did.
            guard lock.withLock({ all.contains { $0.number == observer.number } }) else { continue }
            if observer.object == nil { remove(observer.number) } else { observer.check(observer.object === object && observer.keyPath == keyPath) }
        }
    }
}
private let observers = Observers()

extension NSObject {
    /// The values of a property, the one that it has now first.
    public struct KeyValueObservingPublisher<Subject: NSObject, Value>: Publisher where Subject: _KeyValueObserved {
        public typealias Output = Value
        public typealias Failure = Never
        public let object: Subject
        public let keyPath: KeyPath<Subject, Value>
        public let options: NSKeyValueObservingOptions
        public init(object: Subject, keyPath: KeyPath<Subject, Value>, options: NSKeyValueObservingOptions) { (self.object, self.keyPath, self.options) = (object, keyPath, options) }
        public func receive<S: Subscriber>(subscriber: S) where S.Input == Value, S.Failure == Never {
            let values = ObservedValues(subscriber)
            subscriber.receive(subscription: values)
            values.begin(object, keyPath, options)
        }
    }
}
private final class ObservedValues<S: Subscriber>: Subscription where S.Failure == Never {
    private var subscriber: S?, observation: NSKeyValueObservation?
    private var demand = Subscribers.Demand.none, waiting: S.Input?
    init(_ subscriber: S) { self.subscriber = subscriber }
    func begin<Subject: _KeyValueObserved>(_ object: Subject, _ keyPath: KeyPath<Subject, S.Input>, _ options: NSKeyValueObservingOptions) {
        guard subscriber != nil else { return }
        let observation = object.observe(keyPath, options: options.union(.new)) { [weak self] _, change in if let value = change.newValue { self?.take(value) } }
        if subscriber != nil { self.observation = observation }
    }
    /// Only the last is kept for one who does not want any yet.
    private func take(_ value: S.Input) {
        guard demand > .none, let subscriber else { return waiting = value }
        demand -= 1
        demand += subscriber.receive(value)
    }
    func request(_ demand: Subscribers.Demand) {
        self.demand += demand
        guard let value = waiting else { return }
        waiting = nil
        take(value)
    }
    func cancel() { (subscriber, observation, waiting) = (nil, nil, nil) }
}
#endif
