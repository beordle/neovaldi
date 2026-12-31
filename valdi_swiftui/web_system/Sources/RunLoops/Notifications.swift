#if os(WASI)
import Foundation

// Foundation's `NotificationCenter` in a Wasm module only has notifications by their type. These are those by a name. A page has one
// thread, so nothing here is locked.

/// One who listens. Held by the center until it is taken away.
private final class Listener: NSObject {
    let name: Notification.Name?, block: (Notification) -> Void, queue: OperationQueue?
    private weak var sender: AnyObject?
    private let hearsOne: Bool
    init(_ name: Notification.Name?, _ sender: AnyObject?, _ queue: OperationQueue?, _ block: @escaping (Notification) -> Void) {
        (self.name, self.sender, hearsOne, self.queue, self.block) = (name, sender, sender != nil, queue, block)
    }
    func hears(_ notification: Notification) -> Bool { (name == nil || name == notification.name) && (!hearsOne || sender != nil && sender === notification.object as AnyObject?) }
}
/// The listeners of each center, which has no room for them itself.
nonisolated(unsafe) private var centers: [ObjectIdentifier: (center: NotificationCenter, listeners: [Listener])] = [:]

extension NotificationCenter {
    public func post(_ notification: Notification) {
        // One who is taken away meanwhile hears no more, and one who comes does not hear it yet.
        for listener in centers[ObjectIdentifier(self)]?.listeners ?? [] where listener.hears(notification) && centers[ObjectIdentifier(self)]!.listeners.contains(where: { $0 === listener }) {
            nonisolated(unsafe) let told = (listener, notification)
            if let queue = listener.queue { queue.addOperation { told.0.block(told.1) } } else { listener.block(notification) }
        }
    }
    public func post(name: Notification.Name, object: Any?, userInfo: [AnyHashable: Any]? = nil) { post(Notification(name: name, object: object, userInfo: userInfo)) }

    /// Listens until what it returns is given to `removeObserver(_:)`.
    public func addObserver(forName name: Notification.Name?, object: Any?, queue: OperationQueue?, using block: @Sendable @escaping (Notification) -> Void) -> any NSObjectProtocol {
        let listener = Listener(name, object as AnyObject?, queue, block)
        centers[ObjectIdentifier(self), default: (self, [])].listeners.append(listener)
        return listener
    }
    public func removeObserver(_ observer: Any) { removeObserver(observer, name: nil, object: nil) }
    public func removeObserver(_ observer: Any, name: Notification.Name?, object: Any?) {
        guard let observer = observer as? Listener, name == nil || name == observer.name else { return }
        centers[ObjectIdentifier(self)]?.listeners.removeAll { $0 === observer }
        if centers[ObjectIdentifier(self)]?.listeners.isEmpty == true { centers[ObjectIdentifier(self)] = nil }
    }

    /// Those that are posted from the moment on in which someone begins to go through them.
    public func notifications(named name: Notification.Name, object: (AnyObject & Sendable)? = nil) -> Notifications { Notifications(center: self, name: name, object: object) }

    public final class Notifications: AsyncSequence, @unchecked Sendable {
        public typealias Element = Notification
        private let center: NotificationCenter, name: Notification.Name, object: (AnyObject & Sendable)?
        fileprivate init(center: NotificationCenter, name: Notification.Name, object: (AnyObject & Sendable)?) { (self.center, self.name, self.object) = (center, name, object) }
        public func makeAsyncIterator() -> Iterator {
            let (stream, posted) = AsyncStream<Posted>.makeStream()
            let listener = center.addObserver(forName: name, object: object, queue: nil) { posted.yield(Posted(notification: $0)) }
            return Iterator(stream.makeAsyncIterator(), Listening(center, listener))
        }
        public struct Iterator: AsyncIteratorProtocol {
            private var posted: AsyncStream<Posted>.Iterator
            private let listening: Listening
            fileprivate init(_ posted: AsyncStream<Posted>.Iterator, _ listening: Listening) { (self.posted, self.listening) = (posted, listening) }
            /// Nil once the task is cancelled.
            public mutating func next() async -> Notification? { await posted.next()?.notification }
        }
        fileprivate struct Posted: @unchecked Sendable { let notification: Notification }
        /// Ends with the iterator.
        fileprivate final class Listening {
            private let center: NotificationCenter, listener: any NSObjectProtocol
            init(_ center: NotificationCenter, _ listener: any NSObjectProtocol) { (self.center, self.listener) = (center, listener) }
            deinit { center.removeObserver(listener) }
        }
    }
}
#endif
