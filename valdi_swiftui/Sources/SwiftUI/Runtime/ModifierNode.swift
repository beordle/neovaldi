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
    override var pieces: [Piece] { own(child?.pieces ?? []) }
    override var children: [_ViewNode] { child.map { [$0] } ?? [] }
    override func evaluate() {
        let body = reading {
            properties.install(in: &view.modifier, of: self)
            return view.modifier.body(content: _ViewModifier_Content(view: view.content, stamp: stamp))
        }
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
    /// Whether its environment is made by code of the app's, which may read objects.
    var runsAppCode: Bool { get }
    var hasItem: Bool { get }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem
    /// Told once when its content came, after each change and once when it went.
    func mounted(_ graph: ViewGraph, _ environment: EnvironmentValues)
    func changed(from old: Self, _ graph: ViewGraph)
    func unmounted(_ graph: ViewGraph, _ environment: EnvironmentValues)
    /// Whether it says something of a section as a whole, and not of the views in it.
    func change(_ section: inout SectionPiece) -> Bool
    /// Whether it has a say in what its content says for a preference, and that.
    var changesPreferences: Bool { get }
    /// What a scroll view finds its content by.
    var identity: AnyHashable? { get }
    func change<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?, _ node: _ViewNode)
}
extension PrimitiveModifier {
    func environment(_ outer: EnvironmentValues) -> EnvironmentValues { outer }
    var hasItem: Bool { true }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { inner }
    func change(_ section: inout SectionPiece) -> Bool { false }
    var changesPreferences: Bool { false }
    var runsAppCode: Bool { false }
    var identity: AnyHashable? { nil }
    func change<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?, _ node: _ViewNode) {}
    func mounted(_ graph: ViewGraph, _ environment: EnvironmentValues) {}
    func changed(from old: Self, _ graph: ViewGraph) {}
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
        if !environment.isOnlyRead { view.modifier.mounted(graph, environment) }
    }
    override var items: [LayoutItem] {
        let inner = content.items
        // A modifier without an item of its own leaves the content's as they are.
        guard hasItem else { return inner }
        var used: [ObjectIdentifier: LayoutItem] = [:]
        let items = inner.map { wrap($0, &used) }
        keep(used)
        return items
    }
    override var pieces: [Piece] {
        let inner = content.pieces
        guard hasItem else { return own(inner) }
        var used: [ObjectIdentifier: LayoutItem] = [:]
        let pieces = inner.map { piece -> Piece in
            if case .section(var section) = piece, view.modifier.change(&section) { return .section(section) }
            return piece.map { wrap($0, &used) } later: { [unowned self] item in
                var ignored: [ObjectIdentifier: LayoutItem] = [:]
                return wrap(item, &ignored)
            }
        }
        keep(used)
        return own(pieces)
    }
    private func wrap(_ item: LayoutItem, _ used: inout [ObjectIdentifier: LayoutItem]) -> LayoutItem {
        let key = ObjectIdentifier(item)
        if view.modifier.hasItem {
            if wrappers[key] == nil { wrappers[key] = (item.bare as? SectionItem).map { ModifiedSectionItem($0) { [unowned self] in make($0) } } ?? make(item) }
        } else if wrappers[key] == nil { wrappers[key] = DirectionItem(item) }
        let wrapper = wrappers[key]!
        (wrapper as? DirectionItem)?.isRightToLeft = inside.layoutDirection == .rightToLeft
        used[key] = wrapper
        return wrapper
    }
    private func make(_ item: LayoutItem) -> LayoutItem {
        let wrapper = view.modifier.makeItem(item, self)
        (wrapper as? any ModifierUpdatable)?.bring()
        return wrapper
    }
    private func keep(_ used: [ObjectIdentifier: LayoutItem]) {
        for (key, wrapper) in wrappers where used[key] == nil { wrapper.unmount() }
        wrappers = used
    }
    /// One that turns the direction of the layout needs an item for that, whatever else it does.
    private var hasItem: Bool { view.modifier.hasItem || turns }
    private var turns = false
    override func gather<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?) {
        guard view.modifier.changesPreferences else { return super.gather(key, &value) }
        var own: K.Value?
        super.gather(key, &own)
        view.modifier.change(key, &own, self)
        if let own { K.add(own, to: &value) }
    }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override var identity: AnyHashable? { view.modifier.identity }
    private var inside = EnvironmentValues()
    override func evaluate() {
        var inside = view.modifier.runsAppCode ? reading { view.modifier.environment(environment) } : view.modifier.environment(environment)
        // The same change of the same environment gives the same environment.
        if content != nil, outer.isSame(as: environment), isSameValue(view.modifier, last) { inside.adopt(self.inside) }
        self.inside = inside
        turns = !view.modifier.hasItem && inside.layoutDirection != environment.layoutDirection
        outer = environment
        if let content {
            content.update(view.content, inside)
            for case let wrapper as any ModifierUpdatable in wrappers.values {
                wrapper.take(view.modifier)
                wrapper.bring()
            }
            if !environment.isOnlyRead { view.modifier.changed(from: last, graph) }
        } else {
            content = V._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: inside))
        }
        last = view.modifier
    }
    override func unmount() {
        guard isMounted else { return }
        super.unmount()
        wrappers.values.forEach { $0.unmount() }
        if !environment.isOnlyRead { view.modifier.unmounted(graph, environment) }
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
    private var overlap: OverlapItem?
    private var made: (owner: ObjectIdentifier, evaluations: Int, token: AnyHashable?)?
    /// The view is made anew only after `owner` was evaluated, or with another `token`: what else it is made of.
    func item(_ view: @autoclosure () -> any View, _ alignment: Alignment, _ owner: _ViewNode, token: AnyHashable? = nil) -> LayoutItem {
        if let made, made.owner == ObjectIdentifier(owner), made.evaluations == owner.evaluations, made.token == token, node?.isMounted == true, let overlap {
            overlap.alignment = alignment
            return overlap
        }
        made = (ObjectIdentifier(owner), owner.evaluations, token)
        let view = view()
        if let node, node.isMounted, node.parent === owner, node.update(any: view, owner.environment) {} else {
            node?.unmount()
            node = makeNode(view, _NodeContext(graph: owner.graph, parent: owner, environment: owner.environment, isApart: true))
            owner.sides[ObjectIdentifier(self)] = node
            overlap = OverlapItem(owner.graph, alignment) { [unowned node = node!] in node.items }
            overlap!.node = node
            found = nil
        }
        overlap!.alignment = alignment
        return overlap!
    }
    /// The controls in the view, which is not shown. Kept until something in it is evaluated: a layout alone changes nothing about them.
    func controls(_ view: any View, _ owner: _ViewNode, _ pass: RenderPass) -> [Element.Control] {
        let item = item(view, .center, owner)
        if let found, found.evaluations == node!.evaluationsInside { return found.controls }
        let controls = item.controls(pass)
        // What is evaluated in the course of it is part of it.
        found = (node!.evaluationsInside, controls)
        return controls
    }
    private var found: (evaluations: Int, controls: [Element.Control])?
    /// The parts of the view, each to be placed by itself. After `item`.
    var parts: [LayoutItem] { node?.items ?? [] }
    /// Before its owner goes: with that, it goes by itself.
    func unmount() {
        node?.parent?.sides[ObjectIdentifier(self)] = nil
        node?.unmount()
        (node, overlap, made, found) = (nil, nil, nil, nil)
    }
}

/// What lies in it is laid out from the right, or again from the left.
@MainActor final class DirectionItem: WrapperItem {
    var isRightToLeft = false
    override var spacer: SpacerItem? { inner.spacer }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        pass.add(elementID("direction"), "view", frame, isRightToLeft: isRightToLeft) { [inner] inside in
            inner.render(CGRect(origin: .zero, size: frame.size), proposal, &inside)
        }
    }
}
