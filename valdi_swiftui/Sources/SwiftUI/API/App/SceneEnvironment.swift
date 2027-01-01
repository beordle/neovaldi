import Combine
import Foundation

/// A scene with something done to the view that it shows.
struct ChangedScene<Base: Scene>: Scene {
    nonisolated(unsafe) let scene: Base
    nonisolated(unsafe) let change: (AnyView) -> AnyView
    nonisolated init(scene: Base, change: @escaping (AnyView) -> AnyView) { (self.scene, self.change) = (scene, change) }
    var body: Never { fatalError() }
    func _root() -> AnyView { change(scene._root()) }
}
extension Scene {
    /// For modules that have modifiers of scenes of their own.
    nonisolated public func _changingRoot(_ change: @escaping (AnyView) -> AnyView) -> some Scene { ChangedScene(scene: self, change: change) }
    nonisolated public func environment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some Scene { ChangedScene(scene: self) { AnyView($0.environment(keyPath, value)) } }
    nonisolated public func environment<T: AnyObject & Observable>(_ object: T?) -> some Scene { ChangedScene(scene: self) { AnyView($0.environment(object)) } }
    nonisolated public func environmentObject<T: ObservableObject>(_ object: T) -> some Scene { ChangedScene(scene: self) { AnyView($0.environmentObject(object)) } }
    nonisolated public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void) -> some Scene {
        ChangedScene(scene: self) { AnyView($0.onChange(of: value, initial: initial, action)) }
    }
    nonisolated public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some Scene {
        ChangedScene(scene: self) { AnyView($0.onChange(of: value, initial: initial, action)) }
    }
    @available(*, deprecated, message: "Use `onChange` with a two or zero parameter action closure instead.")
    @_disfavoredOverload
    nonisolated public func onChange<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some Scene {
        ChangedScene(scene: self) { AnyView($0.onChange(of: value, initial: false) { _, new in action(new) }) }
    }
}

/// Several scenes. The app has one window, which shows the first of them.
struct TupleScene: Scene {
    let scenes: [any Scene]
    var body: Never { fatalError() }
    func _root() -> AnyView { (scenes.first { ($0 as? OptionalScene)?.scene != nil || !($0 is OptionalScene) } ?? scenes[0])._root() }
}
/// A scene of an `if #available`, which is there or not.
@MainActor @preconcurrency public protocol _LimitedAvailabilitySceneMarker {}
struct LimitedAvailabilityScene<Base: Scene>: Scene, _LimitedAvailabilitySceneMarker { var scene: Base; var body: some Scene { scene } }
struct OptionalScene: Scene {
    let scene: (any Scene & _LimitedAvailabilitySceneMarker)?
    var body: Never { fatalError() }
    func _root() -> AnyView { scene?._root() ?? AnyView(EmptyView()) }
}

// MARK: Windows

/// Opens a window of the app. Where the app has only one, as on a phone, the system does nothing but say so.
@MainActor @preconcurrency public struct OpenWindowAction {
    private func refuse() { FileHandle.standardError.write(Data("openWindow: the app has one window only\n".utf8)) }
    public func callAsFunction(id: String) { refuse() }
    public func callAsFunction<D: Codable & Hashable>(value: D) { refuse() }
    public func callAsFunction<D: Codable & Hashable>(id: String, value: D) { refuse() }
}
/// Closes a window of the app. The last one stays, so there is nothing to do where the app has only one.
@MainActor @preconcurrency public struct DismissWindowAction {
    public func callAsFunction() {}
    public func callAsFunction(id: String) {}
    public func callAsFunction<D: Codable & Hashable>(id: String, value: D) {}
    public func callAsFunction<D: Codable & Hashable>(value: D) {}
}
extension EnvironmentValues {
    public var dismissWindow: DismissWindowAction { MainActor.assumeIsolated { DismissWindowAction() } }
    public var openWindow: OpenWindowAction { MainActor.assumeIsolated { OpenWindowAction() } }
    public var supportsMultipleWindows: Bool { false }
}

/// The value that a window was opened for. The app's own window has the default one, if there is one: it is made once and kept.
private struct PresentedValue<Value>: DynamicProperty {
    let initial: () -> Value?
    var location: Location<Value?>?
    var binding: Binding<Value?> { location.map { Binding(location: UncheckedBox($0)) } ?? .constant(initial()) }
}
extension PresentedValue: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        let location = slot as? Location<Value?> ?? Location(initial())
        slot = location
        self.location = location
    }
}
/// What a window shows that was opened for a value.
public struct PresentedWindowContent<Data: Codable & Hashable, Content: View>: View {
    nonisolated(unsafe) let content: (Binding<Data?>) -> Content
    nonisolated(unsafe) private var value: PresentedValue<Data>
    nonisolated init(initial: @escaping () -> Data? = { nil }, _ content: @escaping (Binding<Data?>) -> Content) { (self.content, value) = (content, PresentedValue(initial: initial)) }
    public var body: some View { content(value.binding) }
}
extension WindowGroup {
    nonisolated public init(id: String, @ViewBuilder content: () -> Content) { self.init(content: content) }
    nonisolated public init(_ title: Text, @ViewBuilder content: () -> Content) { self.init(content: content) }
    nonisolated public init(_ title: Text, id: String, @ViewBuilder content: () -> Content) { self.init(content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, id: String, @ViewBuilder content: () -> Content) { self.init(content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, id: String, @ViewBuilder content: () -> Content) { self.init(content: content) }

    /// The app's own window was not opened for a value: there is none, or the default one.
    nonisolated public init<D: Codable & Hashable, C: View>(for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C) where Content == PresentedWindowContent<D, C> {
        self.init { PresentedWindowContent(content) }
    }
    nonisolated public init<D: Codable & Hashable, C: View>(id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C) where Content == PresentedWindowContent<D, C> {
        self.init(for: type, content: content)
    }
    nonisolated public init<D: Codable & Hashable, C: View>(for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> {
        self.init {
            // There is a value from the start, and none is ever taken away.
            PresentedWindowContent(initial: defaultValue) { value in content(Binding(get: { value.wrappedValue! }, set: { value.wrappedValue = $0 })) }
        }
    }
    nonisolated public init<D: Codable & Hashable, C: View>(id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> {
        self.init(for: type, content: content, defaultValue: defaultValue)
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, @ViewBuilder content: () -> Content) { self.init(content: content) }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, id: String, @ViewBuilder content: () -> Content) { self.init(content: content) }
}
// With a title, by which systems with several windows tell them apart.
extension WindowGroup {
    nonisolated public init<D: Codable & Hashable, C: View>(_ title: Text, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content) }
    nonisolated public init<D: Codable & Hashable, C: View>(_ titleKey: LocalizedStringKey, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content) }
    @_disfavoredOverload
    nonisolated public init<D: Codable & Hashable, C: View>(_ titleResource: LocalizedStringResource, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, D: Codable & Hashable, C: View>(_ title: S, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content) }
    nonisolated public init<D: Codable & Hashable, C: View>(_ title: Text, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content, defaultValue: defaultValue) }
    nonisolated public init<D: Codable & Hashable, C: View>(_ titleKey: LocalizedStringKey, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content, defaultValue: defaultValue) }
    @_disfavoredOverload
    nonisolated public init<D: Codable & Hashable, C: View>(_ titleResource: LocalizedStringResource, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content, defaultValue: defaultValue) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, D: Codable & Hashable, C: View>(_ title: S, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content, defaultValue: defaultValue) }
    nonisolated public init<D: Codable & Hashable, C: View>(_ title: Text, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content) }
    nonisolated public init<D: Codable & Hashable, C: View>(_ titleKey: LocalizedStringKey, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content) }
    @_disfavoredOverload
    nonisolated public init<D: Codable & Hashable, C: View>(_ titleResource: LocalizedStringResource, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, D: Codable & Hashable, C: View>(_ title: S, id: String, for type: D.Type, @ViewBuilder content: @escaping (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content) }
    nonisolated public init<D: Codable & Hashable, C: View>(_ title: Text, id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content, defaultValue: defaultValue) }
    nonisolated public init<D: Codable & Hashable, C: View>(_ titleKey: LocalizedStringKey, id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content, defaultValue: defaultValue) }
    @_disfavoredOverload
    nonisolated public init<D: Codable & Hashable, C: View>(_ titleResource: LocalizedStringResource, id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content, defaultValue: defaultValue) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, D: Codable & Hashable, C: View>(_ title: S, id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping (Binding<D>) -> C, defaultValue: @escaping () -> D)
    where Content == PresentedWindowContent<D, C> { self.init(for: type, content: content, defaultValue: defaultValue) }
}

// MARK: The app's delegate

/// Makes the app's delegate, which is told when the app starts, goes and comes back. One that can be observed is in the environment of the app's views.
@MainActor @preconcurrency @propertyWrapper public struct UIApplicationDelegateAdaptor<DelegateType: NSObject & UIApplicationDelegate>: DynamicProperty {
    public let wrappedValue: DelegateType
    private var watched: ((inout AnyObject?, _ViewNode) -> Void)?
    private init(_ delegate: DelegateType) {
        wrappedValue = delegate
        AppDelegateStore.delegate = delegate
        UIApplication.shared.delegate = delegate
    }
    public init(_ delegateType: DelegateType.Type = DelegateType.self) { self.init(delegateType._make()) }
    public init(_ delegateType: DelegateType.Type = DelegateType.self) where DelegateType: ObservableObject {
        self.init(delegateType._make())
        let delegate = wrappedValue
        AppDelegateStore.share = { AnyView($0.environmentObject(delegate)) }
        watched = { slot, node in slot = ObjectWatch.following(delegate, slot, node) }
    }
    public init(_ delegateType: DelegateType.Type = DelegateType.self) where DelegateType: Observable {
        self.init(delegateType._make())
        let delegate = wrappedValue
        AppDelegateStore.share = { AnyView($0.environment(delegate)) }
    }
}
extension UIApplicationDelegateAdaptor where DelegateType: ObservableObject {
    public var projectedValue: ObservedObject<DelegateType>.Wrapper { ObservedObject.Wrapper(object: wrappedValue) }
}
extension UIApplicationDelegateAdaptor: BuiltinDynamicProperty { mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) { watched?(&slot, node) } }

/// The application holds its delegate weakly.
@MainActor enum AppDelegateStore {
    static var delegate: (any UIApplicationDelegate)?
    static var share: (AnyView) -> AnyView = { $0 }
}
