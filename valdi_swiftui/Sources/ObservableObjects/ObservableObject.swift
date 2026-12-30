import Foundation
@_exported import OpenCombine

// OpenCombine has these three as well. There an object without a published property has another publisher each time that it is asked for it, so
// that nobody hears of what it says to one. They are a module of their own so that `Foundation` can bring them along without the rest of Combine.

/// An object that says when it is about to change.
public protocol ObservableObject: AnyObject {
    associatedtype ObjectWillChangePublisher: Publisher = ObservableObjectPublisher where ObjectWillChangePublisher.Failure == Never
    var objectWillChange: ObjectWillChangePublisher { get }
}
extension ObservableObject where ObjectWillChangePublisher == ObservableObjectPublisher {
    /// The same one for as long as the object lives. Its `@Published` properties send to it, and the object itself may.
    public var objectWillChange: ObservableObjectPublisher { ObjectPublishers.publisher(of: self) }
}

public final class ObservableObjectPublisher: Publisher {
    public typealias Output = Void
    public typealias Failure = Never
    private let subject = PassthroughSubject<Void, Never>()
    public init() {}
    public func receive<S: Subscriber>(subscriber: S) where S.Input == Void, S.Failure == Never { subject.receive(subscriber: subscriber) }
    public func send() { subject.send() }
}

/// The publishers of the objects that were asked for one.
enum ObjectPublishers {
    private struct Entry { weak var object: AnyObject?; let publisher: ObservableObjectPublisher }
    nonisolated(unsafe) private static var entries: [ObjectIdentifier: Entry] = [:]
    /// How many there may be before those are looked for whose object is gone.
    nonisolated(unsafe) private static var room = 64
    private static let lock = NSLock()

    /// None where nobody has asked for it, or where the object has a publisher of its own.
    static func known(of object: AnyObject) -> ObservableObjectPublisher? {
        lock.lock()
        defer { lock.unlock() }
        // An object that is gone may have left its address to this one.
        return entries[ObjectIdentifier(object)].flatMap { $0.object === object ? $0.publisher : nil }
    }
    static func publisher(of object: AnyObject) -> ObservableObjectPublisher {
        if let publisher = known(of: object) { return publisher }
        lock.lock()
        defer { lock.unlock() }
        if entries.count >= room {
            entries = entries.filter { $0.value.object != nil }
            room = Swift.max(64, 2 * entries.count)
        }
        let publisher = ObservableObjectPublisher()
        entries[ObjectIdentifier(object)] = Entry(object: object, publisher: publisher)
        return publisher
    }
}
