import Combine
import Foundation

/// Hears a publisher for as long as the view is there.
private struct Subscription<P: Publisher>: BuiltinDynamicProperty where P.Failure == Never {
    let publisher: P
    let action: (P.Output) -> Void
    private final class Slot: UnmountableSlot {
        var publisher: P
        var action: (P.Output) -> Void
        var running: AnyCancellable?
        init(_ publisher: P, _ action: @escaping (P.Output) -> Void) { (self.publisher, self.action) = (publisher, action) }
        func listen(_ graph: ViewGraph) {
            running = publisher.sink { [weak self, weak graph] value in
                let value = UncheckedBox(value)
                // At once where it is sent as it should be, and as soon as may be from any other thread.
                Task.immediate { @MainActor in
                    guard let self, let graph else { return }
                    // Some say something as soon as they are listened to, while the view is made: it is told after that.
                    if ViewGraph.evaluating.isEmpty { self.action(value.value) } else {
                        graph.afterUpdate { self.action(value.value) }
                        graph.backend.requestUpdate()
                    }
                }
            }
        }
        func unmount() { running = nil }
    }
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        guard !node.environment.isOnlyRead else {
            (slot as? Slot)?.unmount()
            slot = nil
            return
        }
        if let there = slot as? Slot {
            there.action = action
            // Another publisher is one that is made of other things.
            if isMadeOfTheSame(there.publisher, publisher) { return }
            there.publisher = publisher
            there.listen(node.graph)
        } else {
            let there = Slot(publisher, action)
            slot = there
            there.listen(node.graph)
        }
    }
}
/// Whether two values are the same number for number and object for object.
private func isMadeOfTheSame<T>(_ a: T, _ b: T) -> Bool {
    withUnsafeBytes(of: a) { a in withUnsafeBytes(of: b) { b in a.elementsEqual(b) } }
}
private struct SubscriptionModifier<P: Publisher>: ViewModifier where P.Failure == Never {
    let subscription: Subscription<P>
    nonisolated init(_ publisher: P, _ action: @escaping (P.Output) -> Void) { subscription = Subscription(publisher: publisher, action: action) }
    func body(content: Content) -> some View { content }
}

/// A view that hears a publisher.
public struct SubscriptionView<PublisherType: Publisher, Content: View>: View where PublisherType.Failure == Never {
    nonisolated(unsafe) public var content: Content
    nonisolated(unsafe) public var publisher: PublisherType
    nonisolated(unsafe) public var action: (PublisherType.Output) -> Void
    nonisolated public init(content: Content, publisher: PublisherType, action: @escaping (PublisherType.Output) -> Void) {
        (self.content, self.publisher, self.action) = (content, publisher, action)
    }
    public var body: some View { content.modifier(SubscriptionModifier(publisher, action)) }
}
extension View {
    nonisolated public func onReceive<P: Publisher>(_ publisher: P, perform action: @escaping (P.Output) -> Void) -> some View where P.Failure == Never {
        SubscriptionView(content: self, publisher: publisher, action: action)
    }
    /// Told of the new value alone.
    @available(*, deprecated, message: "Use `onChange` with a two or zero parameter action closure instead.")
    @_disfavoredOverload
    nonisolated public func onChange<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View { onChange(of: value, initial: false) { _, new in action(new) } }
}
