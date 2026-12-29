import Foundation

@MainActor @preconcurrency public protocol App {
    associatedtype Body: Scene
    @SceneBuilder @MainActor @preconcurrency var body: Body { get }
    @MainActor @preconcurrency init()
}
extension App {
    /// Says what the app shows. The engine's host, which has the screen, starts it.
    @MainActor @preconcurrency public static func main() {
        AppRoot.current = AppRoot(view: AnyView(AppContent(app: Self())))
        UIApplication.shared._launch()
    }
}

/// What the app shows, as long as it runs: its state has a place like that of a view.
private struct AppContent<A: App>: View {
    var app: A
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { AppNode(view, context) }
}
private final class AppNode<A: App>: _TypedNode<AppContent<A>> {
    private var child: _TypedNode<AnyView>?
    private var properties = PropertyStorage()
    override init(_ view: AppContent<A>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { child?.items ?? [] }
    override var children: [_ViewNode] { child.map { [$0] } ?? [] }
    override func evaluate() {
        let root = reading {
            properties.install(in: &view.app, of: self)
            return AppDelegateStore.share(view.app.body._root())
        }
        if let child { child.update(root, environment) } else { child = AnyView._makeNode(root, _NodeContext(graph: graph, parent: self, environment: environment)) }
    }
    override func unmount() {
        super.unmount()
        properties.unmount()
    }
}

/// What the app that was started shows.
@MainActor public struct AppRoot {
    public let view: AnyView
    public internal(set) static var current: AppRoot?
}

@MainActor @preconcurrency public protocol Scene {
    associatedtype Body: Scene
    @SceneBuilder @MainActor @preconcurrency var body: Body { get }
    func _root() -> AnyView
}
extension Scene { public func _root() -> AnyView { body._root() } }
extension Never: Scene {}
@resultBuilder public enum SceneBuilder {
    public static func buildExpression<Content: Scene>(_ content: Content) -> Content { content }
    public static func buildBlock<Content: Scene>(_ content: Content) -> Content { content }
    @_disfavoredOverload
    public static func buildBlock<First: Scene, each Content: Scene>(_ first: First, _ content: repeat each Content) -> some Scene {
        var scenes: [any Scene] = [first]
        repeat scenes.append(each content)
        return TupleScene(scenes: scenes)
    }
    /// For `if #available` alone, which may leave a scene out.
    public static func buildOptional(_ scene: (any Scene & _LimitedAvailabilitySceneMarker)?) -> some Scene { OptionalScene(scene: scene) }
    public static func buildLimitedAvailability(_ scene: some Scene) -> any Scene & _LimitedAvailabilitySceneMarker { LimitedAvailabilityScene(scene: scene) }
}
public struct WindowGroup<Content: View>: Scene {
    nonisolated(unsafe) let content: Content
    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: Never { fatalError() }
    public func _root() -> AnyView { AnyView(content) }
}
