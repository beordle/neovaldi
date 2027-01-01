import Foundation

#if !canImport(Darwin)
/// A method that is called by its name in Objective-C. There is none here, so it holds the method itself: `Selector(Coordinator.handleTap(_:))` is what
/// tools/app_package.py makes of `#selector(handleTap(_:))`, which needs Objective-C to compile.
public struct Selector {
    /// Calls the method of an object with as much of what there is to tell as it takes. False if it is not one of that object.
    public let _call: @MainActor (Any, [Any?]) -> Bool
    public init<Target, Result>(_ method: @escaping @MainActor (Target) -> () -> Result) {
        _call = { target, _ in
            guard let target = target as? Target else { return false }
            _ = method(target)()
            return true
        }
    }
    public init<Target, Sender>(_ method: @escaping @MainActor (Target) -> (Sender) -> Void) {
        _call = { target, given in
            guard let target = target as? Target, let sender = given.first.flatMap({ $0 }) as? Sender else { return false }
            method(target)(sender)
            return true
        }
    }
    /// With the event that it came of, which there is none of.
    public init<Target, Sender, Event>(_ method: @escaping @MainActor (Target) -> (Sender, Event?) -> Void) {
        _call = { target, given in
            guard let target = target as? Target, let sender = given.first.flatMap({ $0 }) as? Sender else { return false }
            method(target)(sender, nil)
            return true
        }
    }
    /// One that is told what came of something, such as `image(_:didFinishSavingWithError:contextInfo:)`.
    public init<Target, Thing, Failure, Context>(_ method: @escaping @MainActor (Target) -> (Thing, Failure, Context) -> Void) {
        _call = { target, given in
            guard given.count == 3 else { return false }
            // Either kind of pointer is the same thing for Objective-C, which also gives none where a method does not expect that: here that is one to nowhere.
            let pointer = given[2] as? UnsafeMutableRawPointer
            let context = given[2] as? Context ?? UnsafeRawPointer(pointer) as? Context ?? UnsafeRawPointer(bitPattern: 1) as? Context ?? UnsafeMutableRawPointer(bitPattern: 1) as? Context
            guard let target = target as? Target, let thing = given[0] as? Thing, let failure = given[1] as? Failure, let context else { return false }
            method(target)(thing, failure, context)
            return true
        }
    }
}

/// Who listens by a method of theirs. They are not kept for that, and need not say when they go.
private final class MethodListeners: @unchecked Sendable {
    struct One {
        weak var listener: AnyObject?
        let name: NSNotification.Name?, token: any NSObjectProtocol
        weak var object: AnyObject?
        let hasObject: Bool
    }
    static let shared = MethodListeners()
    private let lock = NSLock()
    private var all: [(center: ObjectIdentifier, one: One)] = []
    func add(_ one: One, _ center: NotificationCenter) {
        let gone = lock.withLock {
            let gone = all.filter { $0.one.listener == nil && $0.center == ObjectIdentifier(center) }
            all.removeAll { $0.one.listener == nil && $0.center == ObjectIdentifier(center) }
            all.append((ObjectIdentifier(center), one))
            return gone
        }
        gone.forEach { center.removeObserver($0.one.token) }
    }
    func remove(_ listener: AnyObject, _ name: NSNotification.Name?, _ object: AnyObject?, _ center: NotificationCenter) -> Bool {
        func isMeant(_ at: (center: ObjectIdentifier, one: One)) -> Bool {
            at.center == ObjectIdentifier(center) && at.one.listener === listener && (name == nil || at.one.name == name) && (object == nil || at.one.object === object)
        }
        let (gone, isKnown) = lock.withLock {
            let (gone, isKnown) = (all.filter(isMeant), all.contains { $0.one.listener === listener })
            all.removeAll(where: isMeant)
            return (gone, isKnown)
        }
        gone.forEach { center.removeObserver($0.one.token) }
        return isKnown
    }
}
extension NotificationCenter {
    /// Calls a method with each notification, for as long as the listener is there. What is posted on the main thread is heard at once, and the rest on it soon after.
    public func addObserver(_ observer: Any, selector aSelector: Selector, name aName: NSNotification.Name?, object anObject: Any?) {
        let object = anObject.map { $0 as AnyObject }
        let listener = observer as AnyObject, call = MethodCall(listener, aSelector)
        let token = addObserver(forName: aName, object: anObject, queue: nil) { call($0) }
        MethodListeners.shared.add(.init(listener: listener, name: aName, token: token, object: object, hasObject: object != nil), self)
    }
    /// Ends what an object listens to by its methods, or what the token of a closure stands for.
    public func removeObserver(_ observer: AnyObject) {
        if !MethodListeners.shared.remove(observer, nil, nil, self) { removeObserver(observer as Any, name: nil, object: nil) }
    }
    public func removeObserver(_ observer: AnyObject, name aName: NSNotification.Name?, object anObject: Any?) {
        if !MethodListeners.shared.remove(observer, aName, anObject.map { $0 as AnyObject }, self) { removeObserver(observer as Any, name: aName, object: anObject) }
    }
}
/// A method of an object that may have gone by the time it is called.
private final class MethodCall: @unchecked Sendable {
    private weak var target: AnyObject?
    private let method: Selector
    init(_ target: AnyObject, _ method: Selector) { (self.target, self.method) = (target, method) }
    func callAsFunction(_ notification: Notification) {
        nonisolated(unsafe) let notification = notification
        let call = { @Sendable @MainActor in if let target = self.target { _ = self.method._call(target, [notification]) } }
        if Thread.isMainThread { MainActor.assumeIsolated(call) } else { Task { @MainActor in call() } }
    }
}
#endif
