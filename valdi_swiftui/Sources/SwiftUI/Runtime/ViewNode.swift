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
    /// Whether the view is gone, and is only still seen.
    final var leaves = false
    /// Whether what is in it is on its way out, or not, whatever is around it. None where that says it.
    var isGone: Bool? { leaves ? true : nil }
    /// Nothing changes any more what is on its way out: the state that it shows may be there no longer.
    final var isLeaving: Bool {
        guard !graph.ghosts.isEmpty else { return false }
        var node = Optional(self)
        while let there = node {
            if let isGone = there.isGone { return isGone }
            node = there.parent
        }
        return false
    }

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
        children.forEach { $0.unmount() }
    }
    /// What a node of a scope changes about what goes along with a change; the root has what the change itself said.
    func scoped(_ outer: Transaction) -> Transaction { outer }
    /// The same, from what goes along with the change as a whole.
    var transactionInside: Transaction { scoped(graph.transaction(for: self)) }
}

@MainActor open class _TypedNode<V: View>: _ViewNode {
    var view: V

    init(_ view: V, _ context: _NodeContext) {
        self.view = view
        super.init(context)
        stamp = graph.makeStamp()
    }

    /// How it gets to a new value of its data, if it is one that can be animated. Looked for with the first change.
    private var motion: ViewMotion<V>??
    /// Another one for each view that it was given.
    private(set) var stamp = 0

    final func update(_ view: V, _ environment: EnvironmentValues) {
        // One that is on its way out is what it was: what it showed may be there no more.
        guard !isLeaving else { return }
        // A view that is what it was, where nothing around it changed, shows what it did.
        if environment.isSame(as: self.environment), isSameValue(view, motion??.wanted ?? self.view) { return }
        if motion == nil { motion = .some(ViewMotion<V>.make(graph)) }
        var view = view
        motion??.take(&view, after: self.view, self)
        stamp = graph.makeStamp()
        self.view = view
        self.environment = environment
        graph.evaluate(self)
    }
    /// The same view in another moment of an animation.
    final func show(_ view: V) {
        self.view = view
        graph.reevaluate(self)
    }
    override func unmount() {
        super.unmount()
        motion??.stop()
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

@MainActor func makeNode<V: View>(_ view: V, _ context: _NodeContext) -> _ViewNode { V._makeNode(view, context) }

/// Everything of one root view.
@MainActor final class ViewGraph {
    let backend: any ElementBackend
    private var dirty: [ObjectIdentifier: _ViewNode] = [:]
    /// Bumped by whatever can change a size or a place; what was measured before is not used after.
    private(set) var layoutGeneration = 1
    private(set) var needsLayout = true
    /// What goes along with the changes since the last update.
    private(set) var transaction = Transaction()
    /// Whether anything changed at all, and not only the moment of an animation.
    private(set) var hasChange = false
    /// Counts the updates that `transaction` is for, one after the other.
    private(set) var transactionNumber = 1
    /// How what changed since the last update moves to its new place.
    var animation: Animation? {
        get { transaction.animation }
        set { if !transaction.disablesAnimations { transaction.animation = newValue } }
    }
    private var awaited: [AnimationCompletion] = []
    let clock: MotionClock
    /// The views that are gone and yet to be seen.
    let ghosts = Ghosts()
    let matches = Matches()
    /// What is shown over the window, the latest last.
    var presented: [PresentedItem] = []
    var isWindowCovered: Bool {
        presented.contains { if case .menu = $0.presentation.kind { false } else { true } }
    }
    /// Whether a text field has the focus.
    private(set) var isEditingText = false
    private var afterUpdate: [() -> Void] = []
    private var lastElement: UInt32 = 0

    /// The nodes whose evaluation is running: what they read is what they depend on.
    static var evaluating: [_ViewNode] = []

    init(backend: any ElementBackend, now: @escaping () -> Double) {
        self.backend = backend
        clock = MotionClock(now: now) { [unowned backend] in backend.requestUpdate() }
    }

    private var lastStamp = 0
    func makeStamp() -> Int {
        lastStamp += 1
        return lastStamp
    }

    func makeElementID() -> UInt32 {
        lastElement += 1
        return lastElement
    }

    func evaluate(_ node: _ViewNode) {
        dirty[ObjectIdentifier(node)] = nil
        invalidateLayout()
        Self.evaluating.append(node)
        defer { Self.evaluating.removeLast() }
        withObservationTracking {
            node.evaluate()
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
        if node.isLeaving { return missed.append(node) }
        take(Transaction.current)
        hasChange = true
        dirty[ObjectIdentifier(node)] = node
        Self.changed[ObjectIdentifier(self)] = self
        backend.requestUpdate()
    }
    /// For the next moment of an animation, which is no change that would be animated itself.
    func reevaluate(_ node: _ViewNode) {
        guard node.isMounted else { return }
        dirty[ObjectIdentifier(node)] = node
        backend.requestUpdate()
    }
    /// Those with changes that are not shown yet.
    static var changed: [ObjectIdentifier: ViewGraph] = [:]
    /// A view that is to be evaluated anyway does not say so again when more of what it shows changes.
    static func changesMayContain(_ transaction: Transaction) {
        changed = changed.filter { $0.value.session != nil }
        for graph in changed.values { graph.take(transaction) }
    }
    /// The window that it is of, for as long as there is one.
    weak var session: HostingSession?
    func take(_ transaction: Transaction) {
        self.transaction.merge(transaction)
        wait(for: transaction.completions)
    }
    /// Lets an action wait for the animations that this update starts.
    func wait(for completions: [AnimationCompletion]) {
        for completion in completions where !completion.isAwaited {
            completion.isAwaited = true
            awaited.append(completion)
        }
    }
    /// What goes along with the current change at one place: scopes around it may have changed it.
    func transaction(for node: _ViewNode) -> Transaction { node.parent?.transactionInside ?? transaction }

    func invalidateLayout() {
        layoutGeneration += 1
        needsLayout = true
    }

    func setEditingText(_ isEditing: Bool) {
        guard isEditing != isEditingText else { return }
        isEditingText = isEditing
        invalidateLayout()
        backend.requestUpdate()
    }

    func didLayout() {
        needsLayout = false
        transaction = Transaction()
        hasChange = false
        transactionNumber += 1
    }
    /// Another layout for the same change: what has just come is now to move to its place.
    func layoutAgain(for transaction: Transaction) {
        self.transaction = transaction
        hasChange = true
        invalidateLayout()
    }
    /// All animations of this update have begun.
    func didUpdate() {
        let awaited = awaited
        self.awaited = []
        awaited.forEach { $0.close() }
    }

    /// Runs an action that may change state once the views show what they were told.
    func afterUpdate(_ action: @escaping () -> Void) { afterUpdate.append(action) }

    var isDirty: Bool { !dirty.isEmpty || !afterUpdate.isEmpty || needsLayout }

    func evaluateDirty() {
        // From the root down: a parent's evaluation usually takes its children along.
        while let node = dirty.values.min(by: { $0.depth < $1.depth }) {
            dirty[ObjectIdentifier(node)] = nil
            guard node.isMounted else { continue }
            if node.isLeaving { missed.append(node) } else { evaluate(node) }
        }
        Self.changed[ObjectIdentifier(self)] = nil
        if ghosts.isEmpty { missed = [] }
    }
    /// What changed about views while they were on their way out, in case they come back.
    private var missed: [_ViewNode] = []
    func catchUp() {
        let missed = missed
        self.missed = []
        missed.forEach(invalidate)
    }

    func runAfterUpdate() {
        let actions = afterUpdate
        afterUpdate = []
        actions.forEach { $0() }
    }
}
