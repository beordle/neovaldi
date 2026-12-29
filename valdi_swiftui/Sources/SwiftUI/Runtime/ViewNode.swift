import Foundation

/// What a node is made with.
@MainActor public struct _NodeContext {
    let graph: ViewGraph
    weak var parent: _ViewNode?
    var environment: EnvironmentValues

    func child(of node: _ViewNode, _ environment: EnvironmentValues? = nil) -> _NodeContext {
        _NodeContext(graph: graph, parent: node, environment: environment ?? node.environment)
    }
}

/// A place in the view tree. It outlives the view values that go through it: they are made anew by every
/// evaluation of a body, while the node keeps the state, the children and the elements that belong to the place.
@MainActor open class _ViewNode {
    unowned let graph: ViewGraph
    weak var parent: _ViewNode?
    let depth: Int
    var environment: EnvironmentValues
    private(set) var isMounted = true
    /// Counts its evaluations: what was made of its view and its environment is still right while this stays the same.
    fileprivate(set) var evaluations = 0
    /// The properties of what it is made of that is no view.
    var parts: PartStorage?

    init(_ context: _NodeContext) {
        graph = context.graph
        parent = context.parent
        depth = (context.parent?.depth ?? 0) + 1
        environment = context.environment
    }

    /// What this place puts into the layout of the container it is in: nothing, one thing or several.
    var items: [LayoutItem] { [] }
    var children: [_ViewNode] { [] }

    /// Takes a new value of the view and returns true, or returns false when it is of another type.
    func update(any view: any View, _ environment: EnvironmentValues) -> Bool { false }

    /// Evaluates again what depends on state.
    func evaluate() {}

    func unmount() {
        guard isMounted else { return }
        isMounted = false
        parts?.unmount()
        children.forEach { $0.unmount() }
    }
}

@MainActor open class _TypedNode<V: View>: _ViewNode {
    var view: V

    init(_ view: V, _ context: _NodeContext) {
        self.view = view
        super.init(context)
    }

    final func update(_ view: V, _ environment: EnvironmentValues) {
        // A view that is what it was, where nothing around it changed, shows what it did.
        if environment.isSame(as: self.environment), isSameValue(view, self.view) { return }
        self.view = view
        self.environment = environment
        graph.evaluate(self)
    }

    final override func update(any view: any View, _ environment: EnvironmentValues) -> Bool {
        guard let view = view as? V else { return false }
        update(view, environment)
        return true
    }
}

/// Whether two values are known to be the same. False when they cannot be compared.
func isSameValue<T>(_ a: T, _ b: T) -> Bool {
    if let a = a as? any Equatable { return isEqual(a, b) }
    guard _isPOD(T.self) else { return false }
    return withUnsafeBytes(of: a) { a in withUnsafeBytes(of: b) { b in a.elementsEqual(b) } }
}

private func isEqual<E: Equatable>(_ a: E, _ b: Any) -> Bool { (b as? E) == a }

/// A view with a body.
final class CompositeNode<V: View>: _TypedNode<V> {
    private var child: _TypedNode<V.Body>?
    private var properties = PropertyStorage()

    override init(_ view: V, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }

    override var items: [LayoutItem] { child?.items ?? [] }
    override var children: [_ViewNode] { child.map { [$0] } ?? [] }

    override func evaluate() {
        properties.install(in: &view, of: self)
        let body = view.body
        if let child {
            child.update(body, environment)
        } else {
            child = V.Body._makeNode(body, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }

    override func unmount() {
        super.unmount()
        properties.unmount()
    }
}

/// Children that are told apart by their place: a tuple's, a branch's, an erased view's.
final class SlotsNode<V: View>: _TypedNode<V> {
    private var slots: [(key: AnyHashable, node: _ViewNode)] = []
    private let read: (V) -> [(key: AnyHashable, view: any View)]

    init(_ view: V, _ context: _NodeContext, read: @escaping (V) -> [(key: AnyHashable, view: any View)]) {
        self.read = read
        super.init(view, context)
        graph.evaluate(self)
    }

    override var items: [LayoutItem] { slots.flatMap(\.node.items) }
    override var children: [_ViewNode] { slots.map(\.node) }

    override func evaluate() {
        var kept: [AnyHashable: _ViewNode] = [:]
        for slot in slots { kept[slot.key] = slot.node }
        var next: [(key: AnyHashable, node: _ViewNode)] = []
        for (key, view) in read(view) {
            // Two of the same identity: the second has no node of its own to keep, and is made anew.
            if let node = kept.removeValue(forKey: key) {
                if node.update(any: view, environment) {
                    next.append((key, node))
                    continue
                }
                node.unmount()
            }
            next.append((key, makeNode(view, _NodeContext(graph: graph, parent: self, environment: environment))))
        }
        kept.values.forEach { $0.unmount() }
        slots = next
    }
}

@MainActor func makeNode<V: View>(_ view: V, _ context: _NodeContext) -> _ViewNode { V._makeNode(view, context) }

/// Everything of one root view.
@MainActor final class ViewGraph {
    let backend: any ElementBackend
    private var dirty: [ObjectIdentifier: _ViewNode] = [:]
    /// Bumped by whatever can change a size or a place; what was measured before is not used after.
    private(set) var layoutGeneration = 1
    private(set) var needsLayout = true
    /// How what changed since the last update moves to its new place.
    var animation: Animation?
    /// What is shown over the window, the latest last.
    var presented: [PresentedItem] = []
    /// Whether a page that was just laid out has its search field where the tab bar would be.
    var hasLowSearch = false
    /// The element that was tapped last, and where it was: what is presented comes from there.
    var lastTouch: (element: UInt32, place: CGRect)?
    var isWindowCovered: Bool {
        presented.contains { if case .menu = $0.presentation.kind { false } else { !$0.letsThrough } }
    }
    /// Whether a text field has the focus.
    var isEditingText: Bool { editing?.isMounted == true }
    /// Whether that is one that searches.
    var isEditingSearch: Bool { editing?.environment.isSearchField == true }
    private weak var editing: _ViewNode?
    private var afterUpdate: [() -> Void] = []
    private var lastElement: UInt32 = 0

    /// The nodes whose evaluation is running: what they read is what they depend on.
    static var evaluating: [_ViewNode] = []

    init(backend: any ElementBackend) { self.backend = backend }

    func makeElementID() -> UInt32 {
        lastElement += 1
        return lastElement
    }

    func evaluate(_ node: _ViewNode) {
        dirty[ObjectIdentifier(node)] = nil
        node.evaluations += 1
        invalidateLayout()
        Self.evaluating.append(node)
        defer { Self.evaluating.removeLast() }
        withObservationTracking {
            node.parts?.begin()
            node.evaluate()
            node.parts?.end()
        } onChange: { [weak self, weak node] in
            // `willSet` of an @Observable property, on the main actor as all of the App's models are.
            MainActor.assumeIsolated {
                guard let self, let node else { return }
                self.invalidate(node)
            }
        }
    }

    func invalidate(_ node: _ViewNode) {
        guard node.isMounted else { return }
        if let animation = Transaction.current.animation { self.animation = animation }
        dirty[ObjectIdentifier(node)] = node
        backend.requestUpdate()
    }

    func invalidateLayout() {
        layoutGeneration += 1
        needsLayout = true
    }

    /// Something is drawn elsewhere or otherwise, while every size stays what it was measured to be.
    func invalidatePlaces() {
        needsLayout = true
        backend.requestUpdate()
    }

    func setEditingText(_ isEditing: Bool, in field: _ViewNode) {
        guard isEditing ? editing !== field : editing === field else { return }
        editing = isEditing ? field : nil
        invalidateLayout()
        backend.requestUpdate()
    }

    func didLayout() { needsLayout = false }

    /// Runs an action that may change state once the views show what they were told.
    func afterUpdate(_ action: @escaping () -> Void) { afterUpdate.append(action) }

    var isDirty: Bool { !dirty.isEmpty || !afterUpdate.isEmpty || needsLayout }

    func evaluateDirty() {
        // From the root down: a parent's evaluation usually takes its children along.
        while let node = dirty.values.min(by: { $0.depth < $1.depth }) {
            dirty[ObjectIdentifier(node)] = nil
            if node.isMounted { evaluate(node) }
        }
    }

    func runAfterUpdate() {
        let actions = afterUpdate
        afterUpdate = []
        actions.forEach { $0() }
    }
}
