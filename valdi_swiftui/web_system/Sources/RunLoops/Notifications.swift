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
}
#endif
