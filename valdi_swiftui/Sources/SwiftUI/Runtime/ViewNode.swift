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

    init(_ context: _NodeContext) {
        graph = context.graph
        parent = context.parent
        depth = (context.parent?.depth ?? 0) + 1
        environment = context.environment
        order = graph.nextOrder()
    }

    /// What this place puts into the layout of the container it is in: nothing, one thing or several.
    var items: [LayoutItem] { [] }
    /// The same, for a container that tells sections apart, or that makes a view when it comes in sight.
    var pieces: [Piece] { items.map { .item($0, self) } }
    /// A single item is that of the outermost place that has nothing else: what is said around it is said of it.
    final func own(_ pieces: [Piece]) -> [Piece] {
        if pieces.count == 1, case .item(let item, _) = pieces[0] { return [.item(item, self)] }
        return pieces
    }
    var children: [_ViewNode] { [] }
    /// Views that stand beside the ones in the tree: backgrounds, overlays.
    var sides: [ObjectIdentifier: _ViewNode] = [:]
    /// How often it was evaluated: what was worked out from its view still holds while this stays the same.
    fileprivate(set) var evaluations = 0
    /// For what is sized by the scroll view, the page or the window that it is in.
    var container: LayoutContainer?
    final var nearestContainer: LayoutContainer {
        var node: _ViewNode? = parent
        while let here = node {
            if let container = here.container { return container }
            node = here.parent
        }
        return graph.window
    }
    /// Whether what it puts into its container is only made when that comes to it.
    var isMadeLazily: Bool { parent?.isMadeLazily ?? false }
    /// Where it was shown last, for those who ask.
    var place: WindowFrame?

    /// Whether the container that it is in does not show it, for now or at all.
    var isLeftOut = false
    /// Whether it was taken out of the view it is in, and by whom it is shown elsewhere.
    var isPart = false
    weak var stand: _ViewNode?
    /// Whether it shows over the window, wherever the view is that brought it there.
    var isPresented: Bool { false }
    /// Whether it is among what the last layout showed.
    final var isShown: Bool {
        var node: _ViewNode? = self
        while let here = node {
            guard here.isMounted, !here.isLeftOut else { return false }
            if here.isPresented { return true }
            guard here.isPart else { node = here.parent; continue }
            guard let stand = here.stand else { return false }
            node = stand
        }
        return true
    }
    /// Notes which of the places in it a container shows. One around several is shown as long as one of them is.
    final func note(_ places: [_ViewNode], shown: [_ViewNode]) {
        for (nodes, isLeftOut) in [(places, true), (shown, false)] {
            for node in nodes {
                var node: _ViewNode? = node
                while let here = node, here !== self {
                    here.isLeftOut = isLeftOut
                    node = here.parent
                }
            }
        }
    }
    /// What a scroll view finds it by.
    var identity: AnyHashable? { nil }
    func contains(identity: AnyHashable) -> Bool { self.identity == identity || children.contains { $0.contains(identity: identity) } }

    /// Adds what this place and all in it that shows say for a preference, in their order.
    func gather<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?) {
        for child in children where !child.isLeftOut { child.gather(key, &value) }
        for side in sides.values.sorted(by: { $0.order < $1.order }) { side.gather(key, &value) }
    }
    private let order: Int

    /// Takes a new value of the view and returns true, or returns false when it is of another type.
    func update(any view: any View, _ environment: EnvironmentValues) -> Bool { false }

    /// Evaluates again what depends on state.
    func evaluate() {}
    /// Told when something in a child was evaluated without this.
    func childChanged(_ child: _ViewNode) {}

    func unmount() {
        guard isMounted else { return }
        isMounted = false
        children.forEach { $0.unmount() }
        sides.values.forEach { $0.unmount() }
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
    override var pieces: [Piece] { own(child?.pieces ?? []) }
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
    override var pieces: [Piece] { own(slots.flatMap(\.node.pieces)) }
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
    /// Whether a layout found something that the sizes it went by did not reckon with.
    private(set) var needsAnotherLayout = false
    /// What fills the window has its size.
    private(set) lazy var window = LayoutContainer(self)
    /// Told after each layout.
    private var watchers: [() -> Bool] = []
    /// How what changed since the last update moves to its new place.
    var animation: Animation?
    /// What is shown over the window, the latest last.
    var presented: [PresentedItem] = []
    /// Whether a page that was just laid out has its search field where the tab bar would be.
    var hasLowSearch = false
    /// The element that was tapped last, and where it was: what is presented comes from there.
    var lastTouch: (element: UInt32, place: CGRect)?
    var isWindowCovered: Bool {
        presented.contains { if case .menu = $0.presentation.kind { false } else { !$0.node.isLeftOut && !$0.letsThrough } }
    }
    /// Whether a text field has the focus.
    var isEditingText: Bool { editing?.isMounted == true }
    /// Whether that is one that searches.
    var isEditingSearch: Bool { editing?.environment.isSearchField == true }
    private weak var editing: _ViewNode?
    private var afterUpdate: [() -> Void] = []
    private var lastElement: UInt32 = 0
    /// How many evaluations there were of any node: as long as there is none, the tree is what it was.
    private(set) var evaluations = 0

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
        evaluations += 1
        invalidateLayout()
        track(node) { node.evaluate() }
    }
    /// What `body` reads, the node depends on.
    func track<Result>(_ node: _ViewNode, _ body: () -> Result) -> Result {
        Self.evaluating.append(node)
        defer { Self.evaluating.removeLast() }
        return withObservationTracking {
            body()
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
        guard !isMaking else { return }
        layoutGeneration += 1
        needsLayout = true
    }
    /// Something is drawn elsewhere or otherwise, while every size stays what it was measured to be.
    func invalidatePlaces() {
        needsLayout = true
        backend.requestUpdate()
    }
    /// Makes a view in the middle of a layout. It is new, so nothing that was measured before is less true for it.
    func make<Result>(_ body: () -> Result) -> Result {
        let wasMaking = isMaking
        isMaking = true
        defer { isMaking = wasMaking }
        return body()
    }
    private var isMaking = false
    func layOutAgain() { needsAnotherLayout = true }

    /// Until `tell` returns false.
    func watchLayouts(_ tell: @escaping () -> Bool) { watchers.append(tell) }
    func tellWatchers() {
        let asked = watchers
        watchers = []
        watchers = asked.filter { $0() } + watchers
    }
    private var lastOrder = 0
    func nextOrder() -> Int {
        lastOrder += 1
        return lastOrder
    }

    func setEditingText(_ isEditing: Bool, in field: _ViewNode) {
        guard isEditing ? editing !== field : editing === field else { return }
        editing = isEditing ? field : nil
        invalidateLayout()
        backend.requestUpdate()
    }

    func didLayout() {
        needsLayout = false
        if needsAnotherLayout { layoutGeneration += 1 }
        needsAnotherLayout = false
    }

    /// Runs an action that may change state once the views show what they were told.
    func afterUpdate(_ action: @escaping () -> Void) { afterUpdate.append(action) }

    var isDirty: Bool { !dirty.isEmpty || !afterUpdate.isEmpty || needsLayout }

    func evaluateDirty() {
        // From the root down: a parent's evaluation usually takes its children along.
        while let node = dirty.values.min(by: { $0.depth < $1.depth }) {
            dirty[ObjectIdentifier(node)] = nil
            guard node.isMounted else { continue }
            evaluate(node)
            var inside = node
            while let parent = inside.parent {
                parent.childChanged(inside)
                inside = parent
            }
        }
    }

    func runAfterUpdate() {
        let actions = afterUpdate
        afterUpdate = []
        actions.forEach { $0() }
    }
}
