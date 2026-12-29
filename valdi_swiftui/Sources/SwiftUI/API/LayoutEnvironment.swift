import Foundation

public enum LayoutDirection: CaseIterable, Hashable, Sendable { case leftToRight, rightToLeft }

private enum LayoutDirectionKey: EnvironmentKey { static let defaultValue = LayoutDirection.leftToRight }
extension EnvironmentValues {
    public var layoutDirection: LayoutDirection { get { self[LayoutDirectionKey.self] } set { self[LayoutDirectionKey.self] = newValue } }
}

private struct EnvironmentChange<Value>: PrimitiveModifier {
    var runsAppCode: Bool { true }
    var hasItem: Bool { false }
    let keyPath: WritableKeyPath<EnvironmentValues, Value>
    nonisolated(unsafe) let change: (inout Value) -> Void
    func environment(_ outer: EnvironmentValues) -> EnvironmentValues {
        var values = outer
        change(&values[keyPath: keyPath])
        return values
    }
}
extension View {
    nonisolated public func transformEnvironment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, transform: @escaping (inout V) -> Void) -> some View {
        modifier(EnvironmentChange(keyPath: keyPath, change: transform))
    }
}

// MARK: Mirroring

/// Whether a view is mirrored where text runs the other way. How it is laid out follows the direction in any case.
public enum LayoutDirectionBehavior: Hashable, Sendable {
    case fixed
    case mirrors(in: LayoutDirection)
    public static var mirrors: LayoutDirectionBehavior { .mirrors(in: .rightToLeft) }
}
private struct MirrorModifier: PrimitiveModifier, Equatable {
    let behavior: LayoutDirectionBehavior
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { MirrorItem(self, inner, node) }
}
@MainActor private final class MirrorItem: ModifierItem<MirrorModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard modifier.behavior == .mirrors(in: node.environment.layoutDirection) else { return inner.render(frame, proposal, &pass) }
        wrap(frame, proposal, &pass, ["scaleX": .number(-1)])
    }
}
extension View {
    nonisolated public func flipsForRightToLeftLayoutDirection(_ enabled: Bool) -> some View { layoutDirectionBehavior(enabled ? .mirrors : .fixed) }
    nonisolated public func layoutDirectionBehavior(_ behavior: LayoutDirectionBehavior) -> some View { modifier(MirrorModifier(behavior: behavior)) }
}

// MARK: Modifiers of modifiers

/// A modifier that becomes another one by what is around it.
@MainActor @preconcurrency public protocol EnvironmentalModifier: ViewModifier where Body == Never {
    associatedtype ResolvedModifier: ViewModifier
    nonisolated func resolve(in environment: EnvironmentValues) -> ResolvedModifier
}
extension EnvironmentalModifier {
    public static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> {
        ResolvedNode(view, context)
    }
}
private final class ResolvedNode<V: View, M: EnvironmentalModifier>: _TypedNode<ModifiedContent<V, M>> {
    private var content: _TypedNode<ModifiedContent<V, M.ResolvedModifier>>!
    override init(_ view: ModifiedContent<V, M>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { content.items }
    override var pieces: [Piece] { own(content.pieces) }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override func evaluate() {
        let resolved = ModifiedContent(content: view.content, modifier: reading { view.modifier.resolve(in: environment) })
        if let content { content.update(resolved, environment) } else {
            content = ModifiedContent._makeNode(resolved, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
}

@frozen public struct EmptyModifier: ViewModifier {
    public static let identity = EmptyModifier()
    nonisolated public init() {}
    public typealias Body = Never
    public static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> {
        SlotsNode(view, context) { [(key: 0, view: $0.content)] }
    }
}
