import Foundation

@MainActor @preconcurrency public protocol ViewModifier {
    associatedtype Body: View
    typealias Content = _ViewModifier_Content<Self>
    @ViewBuilder @MainActor @preconcurrency func body(content: Content) -> Body
    static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>>
}
extension ViewModifier {
    public static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> {
        BodyModifierNode(view, context)
    }
}
extension ViewModifier where Body == Never {
    public func body(content: Content) -> Never { fatalError("\(Self.self) has no body") }
}

public struct ModifiedContent<Content, Modifier> {
    public var content: Content
    public var modifier: Modifier
    nonisolated public init(content: Content, modifier: Modifier) {
        self.content = content
        self.modifier = modifier
    }
}
extension ModifiedContent: View where Content: View, Modifier: ViewModifier {
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { Modifier._makeNode(view, context) }
}
extension View {
    nonisolated public func modifier<T: ViewModifier>(_ modifier: T) -> ModifiedContent<Self, T> { ModifiedContent(content: self, modifier: modifier) }
}

/// What a modifier's body calls its content: the view it was put on, wherever the body puts it.
public struct _ViewModifier_Content<Modifier: ViewModifier>: View, Equatable {
    let view: any View
    /// Which value of the view it is: a modifier that changes leaves its content as it is.
    let stamp: Int
    public var body: Never { fatalError() }
    nonisolated public static func == (a: Self, b: Self) -> Bool { a.stamp == b.stamp }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        SlotsNode(view, context, isChanging: false) { [(key: 0, view: $0.view)] }
    }
}

private final class BodyModifierNode<V: View, M: ViewModifier>: _TypedNode<ModifiedContent<V, M>> {
    private var child: _TypedNode<M.Body>?
    private var properties = PropertyStorage()

    override init(_ view: ModifiedContent<V, M>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { child?.items ?? [] }
    override var children: [_ViewNode] { child.map { [$0] } ?? [] }
    override func evaluate() {
        properties.install(in: &view.modifier, of: self)
        let body = reading { view.modifier.body(content: _ViewModifier_Content(view: view.content, stamp: stamp)) }
        if let child { child.update(body, environment) } else {
            child = M.Body._makeNode(body, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
    override func unmount() {
        super.unmount()
        properties.unmount()
    }
}

/// A modifier that the runtime carries out: on each item of its content, and on the environment around it.
@MainActor protocol PrimitiveModifier: ViewModifier where Body == Never {
    func environment(_ outer: EnvironmentValues) -> EnvironmentValues
    var hasItem: Bool { get }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem
    /// Told once when its content came, after each change and once when it went.
    func mounted(_ graph: ViewGraph, _ environment: EnvironmentValues)
    func changed(from old: Self, _ graph: ViewGraph)
    func environmentChanged(from old: EnvironmentValues, to new: EnvironmentValues, _ graph: ViewGraph)
    func unmounted(_ graph: ViewGraph, _ environment: EnvironmentValues)
}
extension PrimitiveModifier {
    func environment(_ outer: EnvironmentValues) -> EnvironmentValues { outer }
    var hasItem: Bool { true }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { inner }
    func mounted(_ graph: ViewGraph, _ environment: EnvironmentValues) {}
    func changed(from old: Self, _ graph: ViewGraph) {}
    func environmentChanged(from old: EnvironmentValues, to new: EnvironmentValues, _ graph: ViewGraph) {}
    func unmounted(_ graph: ViewGraph, _ environment: EnvironmentValues) {}
    public static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> {
        PrimitiveModifierNode(view, context)
    }
}

private final class PrimitiveModifierNode<V: View, M: PrimitiveModifier>: _TypedNode<ModifiedContent<V, M>> {
    private var content: _TypedNode<V>!
    private var wrappers: [ObjectIdentifier: LayoutItem] = [:]
    private var last: M
    private var outer: EnvironmentValues

    override init(_ view: ModifiedContent<V, M>, _ context: _NodeContext) {
        last = view.modifier
        outer = context.environment
        super.init(view, context)
        graph.evaluate(self)
        view.modifier.mounted(graph, environment)
    }
    override var items: [LayoutItem] {
        let inner = content.items
        // A modifier without an item of its own leaves the content's as they are.
        guard view.modifier.hasItem else { return inner }
        var used: [ObjectIdentifier: LayoutItem] = [:]
        let items = inner.map { item in
            if let wrapper = wrappers[ObjectIdentifier(item)] {
                used[ObjectIdentifier(item)] = wrapper
                return wrapper
            }
            let wrapper = view.modifier.makeItem(item, self)
            (wrapper as? any ModifierUpdatable)?.bring()
            used[ObjectIdentifier(item)] = wrapper
            return wrapper
        }
        for (key, wrapper) in wrappers where used[key] == nil { (wrapper as? WrapperItem)?.unmount() }
        wrappers = used
        return items
    }
    override var children: [_ViewNode] { [content] }
    private var inside = EnvironmentValues()
    override func evaluate() {
        var inside = view.modifier.environment(environment)
        // The same change of the same environment gives the same environment.
        if content != nil, outer.isSame(as: environment), isSameValue(view.modifier, last) { inside.adopt(self.inside) }
        self.inside = inside
        let previous = outer
        outer = environment
        if let content {
            if !previous.isSame(as: environment) { view.modifier.environmentChanged(from: previous, to: environment, graph) }
            content.update(view.content, inside)
            for case let wrapper as any ModifierUpdatable in wrappers.values {
                wrapper.take(view.modifier)
                wrapper.bring()
            }
            view.modifier.changed(from: last, graph)
        } else {
            content = V._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: inside))
        }
        last = view.modifier
    }
    override func unmount() {
        guard isMounted else { return }
        super.unmount()
        wrappers.values.forEach { ($0 as? WrapperItem)?.unmount() }
        view.modifier.unmounted(graph, environment)
    }
}

@MainActor protocol ModifierUpdatable: AnyObject {
    func take(_ modifier: Any)
    func bring()
}

/// The item of a modifier, with the modifier's latest value.
@MainActor class ModifierItem<M: ViewModifier>: WrapperItem, ModifierUpdatable {
    var modifier: M
    unowned let node: _ViewNode
    init(_ modifier: M, _ inner: LayoutItem, _ node: _ViewNode) {
        self.modifier = modifier
        self.node = node
        super.init(inner)
    }
    func take(_ modifier: Any) { self.modifier = modifier as! M }
    /// Brings the views that it has besides its content up to date. They are evaluated with the tree, as the content is: what comes
    /// and goes in them has begun to when they are laid out.
    func bring() {}

    /// Puts the content into an element of its own, for what is done to the content as a whole.
    final func wrap(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass, _ attributes: [String: AttributeValue],
                    handlers: [String: Element.Handler] = [:]) {
        pass.add(elementID("view"), "view", frame, attributes, handlers: handlers) { inside in
            inner.render(CGRect(origin: .zero, size: frame.size), proposal, &inside)
        }
    }
}

/// A view that an item brings along: a background, an overlay.
@MainActor final class SideView {
    private var node: _ViewNode?
    private(set) var item: OverlapItem!
    init(_ graph: ViewGraph) { item = OverlapItem(graph) { [unowned self] in node?.items ?? [] } }
    /// Has it show a view, with what is around its owner.
    func show(_ view: any View, _ alignment: Alignment, _ owner: _ViewNode) {
        item.alignment = alignment
        if let node, node.update(any: view, owner.environment) { return }
        node?.unmount()
        node = makeNode(view, _NodeContext(graph: owner.graph, parent: owner, environment: owner.environment, isApart: true))
    }
    func unmount() { node?.unmount() }
}
