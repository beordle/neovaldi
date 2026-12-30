#if os(WASI)
import Foundation
import RunLoops

/// As the part of OpenCombine has it that needs more of Foundation than a web page has.
extension NotificationCenter {
    public struct Publisher: OpenCombine.Publisher, Equatable {
        public typealias Output = Notification
        public typealias Failure = Never
        public let center: NotificationCenter, name: Notification.Name, object: AnyObject?
        public init(center: NotificationCenter, name: Notification.Name, object: AnyObject? = nil) { (self.center, self.name, self.object) = (center, name, object) }
        public func receive<S: Subscriber>(subscriber: S) where S.Input == Notification, S.Failure == Never { subscriber.receive(subscription: Listening(self, subscriber)) }
        public static func == (a: Self, b: Self) -> Bool { a.center === b.center && a.name == b.name && a.object === b.object }
    }
    public func publisher(for name: Notification.Name, object: AnyObject? = nil) -> Publisher { Publisher(center: self, name: name, object: object) }

    private final class Listening<S: Subscriber>: Subscription where S.Input == Notification, S.Failure == Never {
        private let center: NotificationCenter
        private var listener: (any NSObjectProtocol)?, subscriber: S?, demand = Subscribers.Demand.none
        init(_ publisher: Publisher, _ subscriber: S) {
            (center, self.subscriber) = (publisher.center, subscriber)
            nonisolated(unsafe) weak let me = self
            listener = center.addObserver(forName: publisher.name, object: publisher.object, queue: nil) { notification in me?.hear(notification) }
        }
        /// What nobody asked for is not kept.
        private func hear(_ notification: Notification) {
            guard let subscriber, demand > 0 else { return }
            demand -= 1
            demand += subscriber.receive(notification)
        }
        func request(_ demand: Subscribers.Demand) { self.demand += demand }
        func cancel() {
            if let listener { center.removeObserver(listener) }
            (listener, subscriber) = (nil, nil)
        }
    }
}
#endif
