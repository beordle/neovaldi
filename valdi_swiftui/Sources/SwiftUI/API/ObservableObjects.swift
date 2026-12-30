import Combine
// Of Combine an app only gets these with SwiftUI, and imports it for the rest: a type of its own may be called `Subscription`.
@_exported import protocol OpenCombine.ObservableObject
@_exported import class OpenCombine.ObservableObjectPublisher
@_exported import struct OpenCombine.Published
import Foundation

/// Has the view evaluated again whenever its object says that it will change.
@MainActor final class ObjectWatch<ObjectType: ObservableObject>: UnmountableSlot {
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
    /// The watch over an object that may be another one now, or none.
    static func following(_ object: ObjectType?, _ slot: AnyObject?, _ node: _ViewNode) -> AnyObject? {
        let watch = slot as? ObjectWatch<ObjectType>
        guard let object else { watch?.unmount(); return nil }
        guard let watch else { return ObjectWatch(object, node) }
        watch.follow(object)
        return watch
    }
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

/// An object that a view around this one was given with `environmentObject(_:)`.
@MainActor @preconcurrency @propertyWrapper public struct EnvironmentObject<ObjectType: ObservableObject>: DynamicProperty {
    @MainActor @preconcurrency @dynamicMemberLookup public struct Wrapper {
        let object: ObjectType
        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
        }
    }
    private var object: ObjectType?
    public init() {}
    public var wrappedValue: ObjectType {
        guard let object else { fatalError("No \(ObjectType.self) in the environment: it lacks an .environmentObject(_:)") }
        return object
    }
    public var projectedValue: Wrapper { Wrapper(object: wrappedValue) }
}
extension EnvironmentObject: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        // A view may have one that it does not ask for: only reading it needs it to be there.
        object = node.environment[object: ObjectIdentifier(ObjectType.self)] as? ObjectType
        slot = ObjectWatch.following(object, slot, node)
    }
}
extension View {
    nonisolated public func environmentObject<T: ObservableObject>(_ object: T) -> some View {
        modifier(EnvironmentModifier(value: object) { $0[object: ObjectIdentifier(T.self)] = $1 })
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
