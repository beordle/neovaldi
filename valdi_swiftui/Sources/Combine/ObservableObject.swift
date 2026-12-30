import Foundation
import OpenCombine

// OpenCombine has this and `Published` as well. There an object without a published property has another publisher each time that it is asked
// for it, so that nobody hears of what it says to one.

/// An object that says when it is about to change.
public protocol ObservableObject: AnyObject {
    associatedtype ObjectWillChangePublisher: Publisher = ObservableObjectPublisher where ObjectWillChangePublisher.Failure == Never
    var objectWillChange: ObjectWillChangePublisher { get }
}
extension ObservableObject where ObjectWillChangePublisher == ObservableObjectPublisher {
    /// The same one for as long as the object lives. Its `@Published` properties send to it, and the object itself may.
    public var objectWillChange: ObservableObjectPublisher { ObjectPublishers.publisher(of: self) }
}

/// The publishers of the objects that were asked for one. An object has no room for something that its class does not declare, so they are here.
/// They go with their object where that has a `Published` that was ever set or listened to, which tells of its end; and otherwise when many
/// others have been asked for.
enum ObjectPublishers {
    private struct Entry { weak var object: AnyObject?; let publisher: ObservableObjectPublisher }
    nonisolated(unsafe) private static var entries: [ObjectIdentifier: Entry] = [:]
    /// How many there may be before those are looked for whose object is gone.
    nonisolated(unsafe) private static var room = 64
    /// To look for an object holds it for a moment. Where that turns out to be the last that held it, its properties say here that they are gone.
    private static let lock = NSRecursiveLock()

    /// Does something with the entries, and lets go of what is taken out of them only after the lock: whoever listened may go with it, and ask here.
    private static func locked<Result>(_ body: (_ removed: inout [Entry]) -> Result) -> Result {
        var removed: [Entry] = []
        lock.lock()
        let result = body(&removed)
        lock.unlock()
        withExtendedLifetime(removed) {}
        return result
    }
    /// An object that is gone may have left its address to this one.
    private static func entry(of object: AnyObject) -> ObservableObjectPublisher? { entries[ObjectIdentifier(object)].flatMap { $0.object === object ? $0.publisher : nil } }

    /// None where nobody has asked for it, or where the object has a publisher of its own.
    static func known(of object: AnyObject) -> ObservableObjectPublisher? { locked { _ in entry(of: object) } }
    static func publisher(of object: AnyObject) -> ObservableObjectPublisher {
        locked { removed in
            if let publisher = entry(of: object) { return publisher }
            if entries.count >= room {
                for (id, entry) in entries where entry.object == nil {
                    removed.append(entry)
                    entries[id] = nil
                }
                room = Swift.max(64, 2 * entries.count)
            }
            let publisher = ObservableObjectPublisher()
            if let old = entries.updateValue(Entry(object: object, publisher: publisher), forKey: ObjectIdentifier(object)) { removed.append(old) }
            return publisher
        }
    }
    /// A property of the object is gone, and with it the object, unless that has only another property in its place.
    static func propertyWent(of object: ObjectIdentifier) {
        locked { removed in
            if let entry = entries[object], entry.object == nil { removed.append(entry); entries[object] = nil }
        }
    }
}
