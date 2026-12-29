import Foundation
@_spi(SwiftUI) import Observation

/// What a node is made with.
@MainActor public struct _NodeContext {
    let graph: ViewGraph
    weak var parent: _ViewNode?
    var environment: EnvironmentValues
    /// Whether the view stands beside those of its parent, as a background does.
    var isApart = false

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
    /// Whether it is no part of what is done to all that is in its parent.
    final let isApart: Bool
    /// Whether what is in it is one thing to what is around it.
    var isWhole: Bool { false }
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
        isApart = context.isApart
        environment = context.environment
    }

    /// What this place puts into the layout of the container it is in: nothing, one thing or several.
    var items: [LayoutItem] { [] }
    var children: [_ViewNode] { [] }

    /// Takes a new value of the view and returns true, or returns false when it is of another type.
    func update(any view: any View, _ environment: EnvironmentValues) -> Bool { false }

    /// Evaluates again what depends on state.
    func evaluate() {}

    /// Counts the times that this read what the app's code reads.
    private var readings = 0
    /// Runs code of the app's. What it reads of objects is what this node depends on; what the views in it read is theirs.
    final func reading<T>(_ body: () -> T) -> T {
        readings += 1
        let number = readings
        // Told of every change and not only of the first: each may be another step.
        return withObservationTracking(body, willSet: { [weak self, weak graph] tracking in
            // On the main actor, as all of the app's models are.
            MainActor.assumeIsolated {
                guard let self, let graph, self.isMounted, self.readings == number else { return tracking.cancel() }
                graph.invalidate(self, isLive: true)
            }
        })
    }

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
        let body = reading {
            properties.install(in: &view, of: self)
            return view.body
        }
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
    /// What changed since the last update.
    private var changes = PendingChanges()
    /// Views in another moment of an animation, and those that have just come and are now to move to their places.
    private var moments = PendingChanges.Step(transaction: Transaction(), moment: -1)
    private var areArrivals = false
    /// The step that is being evaluated and laid out.
    private var step: PendingChanges.Step?
    /// Up to which moment what is evaluated sees the changes, in the window that is brought up to date.
    private(set) static var shownMoment: Int?
    /// Bumped by whatever can change a size or a place; what was measured before is not used after.
    private(set) var layoutGeneration = 1
    private(set) var needsLayout = true
    /// What goes along with the changes that are being shown.
    var transaction: Transaction { step?.transaction ?? Transaction() }
    /// Whether these are changes, and not only the next moment of an animation.
    private(set) var hasChange = false
    /// Counts the steps, one after the other.
    private(set) var transactionNumber = 1
    /// Has what is being shown move to its new place, if nothing else says how.
    func animateUnlessSet(_ animation: Animation) {
        guard let transaction = step?.transaction, transaction.animation == nil, !transaction.disablesAnimations else { return }
        step!.transaction.animation = animation
    }
    private var awaited: [AnimationCompletion] = []
    let clock: MotionClock
    /// The views that are gone and yet to be seen.
    let ghosts = Ghosts()
    let matches = Matches()
    let touches: Touches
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
        touches = Touches { [unowned backend] in backend.requestUpdate() }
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
        // Its object is ahead of what is being shown: it keeps what it is given until its own step comes.
        if changes.isLive(node) { return }
        step?.nodes[ObjectIdentifier(node)] = nil
        moments.nodes[ObjectIdentifier(node)] = nil
        invalidateLayout()
        Self.evaluating.append(node)
        defer { Self.evaluating.removeLast() }
        node.evaluate()
    }

    /// Has a node evaluated with the next update, for a change that is made now. `isLive` where it reads an object.
    func invalidate(_ node: _ViewNode, isLive: Bool = false) {
        guard node.isMounted else { return }
        if node.isLeaving { return missed.append(node) }
        let transaction = Transaction.current
        if isLive { changes.addLive(node, transaction, at: PendingChanges.moment) } else { changes.add(node, transaction, at: PendingChanges.moment) }
        didChange(transaction)
    }
    /// The same for a change that was made at an earlier moment, and that the node only reads now.
    func invalidate(_ node: _ViewNode, by transaction: Transaction, at moment: Int) {
        changes.add(node, transaction, at: moment)
        didChange(transaction)
    }
    /// Has everything laid out again, and what gets another place move there.
    func moveLayout(_ animation: Animation) {
        let transaction = Transaction(animation: animation)
        PendingChanges.beginMoment()
        changes.addLayout(transaction, at: PendingChanges.moment)
        PendingChanges.beginMoment()
        didChange(transaction)
    }
    private func didChange(_ transaction: Transaction) {
        PastValues.wait(for: self)
        wait(for: transaction.completions)
        backend.requestUpdate()
    }
    /// For the next moment of an animation, which is no change that would be animated itself.
    func reevaluate(_ node: _ViewNode) {
        guard node.isMounted else { return }
        if step != nil { step!.nodes[ObjectIdentifier(node)] = node } else { moments.nodes[ObjectIdentifier(node)] = node }
        backend.requestUpdate()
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

    /// Goes on to what is to be shown next, if there is anything.
    func beginStep() -> Bool {
        if !moments.nodes.isEmpty || areArrivals || needsLayout {
            // The changes come after it.
            step = moments
            moments.nodes = [:]
            hasChange = areArrivals
            areArrivals = false
        } else {
            guard let next = changes.takeFirst() else { return false }
            step = next
            hasChange = true
            if next.movesLayout { invalidateLayout() }
        }
        Self.shownMoment = step!.moment
        return true
    }
    /// The layout has everything of this step.
    func didLayout() {
        needsLayout = false
        endStep()
    }
    func endStep() {
        guard step != nil else { return }
        (step, hasChange, Self.shownMoment) = (nil, false, nil)
        transactionNumber += 1
        if changes.isEmpty { PastValues.isShown(in: self) }
    }
    /// How many steps there are to be shown.
    var pendingSteps: Int { changes.steps.count + 1 }
    /// Another layout for the same change: what has just come is now to move to its place.
    func layoutAgain() {
        areArrivals = true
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

    var isDirty: Bool { !changes.isEmpty || !moments.nodes.isEmpty || !afterUpdate.isEmpty || needsLayout }

    /// Evaluates what the step is about.
    func evaluateDirty() {
        // From the root down: a parent's evaluation usually takes its children along.
        while let node = step?.nodes.values.min(by: { $0.depth < $1.depth }) {
            step!.nodes[ObjectIdentifier(node)] = nil
            guard node.isMounted else { continue }
            if node.isLeaving { missed.append(node) } else { evaluate(node) }
        }
        if ghosts.isEmpty { missed = [] }
    }
    /// What changed about views while they were on their way out, in case they come back.
    private var missed: [_ViewNode] = []
    func catchUp() {
        let missed = missed
        self.missed = []
        missed.forEach(reevaluate)
    }

    func runAfterUpdate() {
        let actions = afterUpdate
        afterUpdate = []
        actions.forEach { $0() }
    }
}
