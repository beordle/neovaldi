import Foundation

@MainActor @preconcurrency public protocol App {
    associatedtype Body: Scene
    @SceneBuilder @MainActor @preconcurrency var body: Body { get }
    @MainActor @preconcurrency init()
}
extension App {
    /// Says what the app shows. The engine's host, which has the screen, starts it.
    @MainActor @preconcurrency public static func main() {
        let app = Self()
        AppRoot.current = AppRoot(view: AnyView(app.body._root()))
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
}
public struct WindowGroup<Content: View>: Scene {
    nonisolated(unsafe) let content: Content
    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: Never { fatalError() }
    public func _root() -> AnyView { AnyView(content) }
}
