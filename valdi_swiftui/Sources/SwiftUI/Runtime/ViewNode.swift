import Foundation
@_spi(SwiftUI) import Observation

/// What a node is made with.
@MainActor public struct _NodeContext {
    let graph: ViewGraph
    weak var parent: _ViewNode?
    var environment: EnvironmentValues
    /// Whether the view stands beside those of its parent, as a background does.
    var isApart = false
    /// How deep the parent counts as, if not as deep as it is.
    var depth: Int?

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
    /// The properties of what it is made of that is no view.
    var partStorage: PartStorage?

    init(_ context: _NodeContext) {
        graph = context.graph
        parent = context.parent
        depth = (context.depth ?? context.parent?.depth ?? 0) + 1
        isApart = context.isApart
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
    /// Those that are there: it may be asked while they are being made.
    var children: [_ViewNode] { [] }
    /// Views that stand beside the ones in the tree: backgrounds, overlays.
    var sides: [ObjectIdentifier: _ViewNode] = [:]
    /// How often it was evaluated: what was worked out from its view still holds while this stays the same.
    fileprivate(set) var evaluations = 0
    /// The same, with those of what is in it that were not a part of its own.
    fileprivate(set) var evaluationsInside = 0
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
        for child in children where !child.isLeftOut && !child.leaves { child.gather(key, &value) }
        for side in sides.values.sorted(by: { $0.order < $1.order }) { side.gather(key, &value) }
    }
    private let order: Int

    /// Takes a new value of the view and returns true, or returns false when it is of another type.
    func update(any view: any View, _ environment: EnvironmentValues) -> Bool { false }

    /// Evaluates again what depends on state.
    func evaluate() {}
    /// Told when something in a child was evaluated without this.
    func childChanged(_ child: _ViewNode) {}

    private let readings = Readings()
    /// Runs code of the app's. What it reads of objects is what this node depends on; what the views in it read is theirs.
    final func reading<T>(adds: Bool = false, _ body: () -> T) -> T {
        if !adds { readings.end() }
        let number = readings.number
        // Told of every change and not only of the first: each may be another step.
        return withObservationTracking({ () -> T in
            readings.note()
            return body()
        }, willSet: { [weak self, weak graph] tracking in
            // On the main actor, as all of the app's models are.
            MainActor.assumeIsolated {
                guard let self, let graph, self.isMounted, self.readings.number == number else { return tracking.cancel() }
                if !Readings.isEnding { graph.invalidate(self, isLive: true) }
            }
        })
    }

    func unmount() {
        guard isMounted else { return }
        isMounted = false
        readings.end()
        partStorage?.unmount()
        children.forEach { $0.unmount() }
        sides.values.forEach { $0.unmount() }
    }
    /// What a node of a scope changes about what goes along with a change; the root has what the change itself said.
    func scoped(_ outer: Transaction) -> Transaction { outer }
    /// The same, from what goes along with the change as a whole.
    var transactionInside: Transaction { scoped(graph.transaction(for: self)) }
}

/// Counts the times that a node read what the app's code reads. Each reading depends on the count as well: objects hold on to who read
/// them until they are told to let go, and with the next reading all those of the last one are.
private final class Readings: Observable {
    private let registrar = ObservationRegistrar()
    private(set) var number = 0
    /// Whether one is ending. Another that it was made in the middle of hears of that too, and goes on.
    nonisolated(unsafe) private(set) static var isEnding = false
    func note() { registrar.access(self, keyPath: \.number) }
    func end() {
        number += 1
        Self.isEnding = true
        defer { Self.isEnding = false }
        registrar.withMutation(of: self, keyPath: \.number) {}
    }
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
    override var pieces: [Piece] { own(child?.pieces ?? []) }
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
    private var lastMoment = PendingChanges.moment
    /// Up to which moment what is evaluated sees the changes, in the window that is brought up to date.
    private(set) static var shownMoment: Int?
    /// Bumped by whatever can change a size or a place; what was measured before is not used after.
    private(set) var layoutGeneration = 1
    private(set) var needsLayout = true
    /// Whether a layout found something that the sizes it went by did not reckon with.
    private(set) var needsAnotherLayout = false
    /// What fills the window has its size.
    private(set) lazy var window = LayoutContainer(self)
    /// Told after each layout.
    private var watchers: [() -> Bool] = []
    /// What goes along with the changes that are being shown.
    var transaction: Transaction { step?.transaction ?? Transaction() }
    /// Whether these are changes, and not only the next moment of an animation.
    private(set) var hasChange = false
    /// Counts the steps, one after the other.
    private(set) var transactionNumber = 1
    /// Has what is being shown move to its new place, if nothing else says how. What a layout has drawn before is to be drawn again then.
    @discardableResult func animateUnlessSet(_ animation: Animation) -> Bool {
        guard let transaction = step?.transaction, transaction.animation == nil, !transaction.disablesAnimations else { return false }
        step!.transaction.animation = animation
        return true
    }
    private var awaited: [AnimationCompletion] = []
    let clock: MotionClock
    /// The views that are gone and yet to be seen.
    let ghosts = Ghosts()
    let matches = Matches(), zooms = ZoomSources()
    let touches: Touches
    /// What is shown over the window, the latest last.
    var presented: [PresentedItem] = []
    /// Whether a page that was just laid out has its search field where the tab bar would be.
    var hasLowSearch = false
    /// How much of the window lies under what is not the app's, at its bottom.
    var coveredBottom: CGFloat = 0
    /// The element that was tapped last, and where it was: what is presented comes from there.
    var lastTouch: (element: UInt32, place: CGRect)?
    var isWindowCovered: Bool {
        presented.contains { !$0.node.isLeftOut && $0.shades }
    }
    private(set) lazy var drags = Drags(self)
    let spokenGoal = SpokenGoal()
    private(set) lazy var largeContent = LargeContent(self)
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
        if changes.isLive(node) {
            waiting.insert(ObjectIdentifier(node))
            return
        }
        waiting.remove(ObjectIdentifier(node))
        step?.nodes[ObjectIdentifier(node)] = nil
        moments.nodes[ObjectIdentifier(node)] = nil
        node.evaluations += 1
        node.evaluationsInside += 1
        evaluations += 1
        invalidateLayout()
        Self.evaluating.append(node)
        defer { Self.evaluating.removeLast() }
        node.partStorage?.begin()
        node.evaluate()
        node.partStorage?.end()
    }
    /// The same for what a node only reads in the middle of a layout. With `adds`, what it read before still counts.
    func track<Result>(_ node: _ViewNode, adds: Bool = false, _ body: () -> Result) -> Result {
        Self.evaluating.append(node)
        defer { Self.evaluating.removeLast() }
        return node.reading(adds: adds, body)
    }

    /// Those that were given a new view and have yet to come to their own step.
    private var waiting: Set<ObjectIdentifier> = []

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
    /// Whether a change is being evaluated and laid out.
    var isShowing: Bool { step != nil }
    /// Has everything laid out again, and what gets another place move there.
    func moveLayout(_ animation: Animation) {
        let transaction = Transaction(animation: animation)
        PendingChanges.beginMoment()
        changes.addLayout(transaction, at: PendingChanges.moment)
        PendingChanges.beginMoment()
        didChange(transaction)
    }
    /// A view of UIKit is another by now. If that was done in an animation, it gets there with it.
    func liveLayoutChanged() {
        let transaction = Transaction.current
        changes.addLiveLayout(transaction, at: PendingChanges.moment)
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

    /// What the keys do in all of the app, whatever it shows.
    var commands: [(keys: KeyboardShortcut, perform: () -> Void)] = []
    /// Where the pointer was last seen in the window, and who is told while it moves over them.
    var pointer = CGPoint.zero
    var hovering: [ObjectIdentifier: (CGPoint) -> Void] = [:]
    /// What the views around the field with the focus say to the rest of the app.
    let focusedContents = FocusedContents()
    func setEditingText(_ isEditing: Bool, in field: _ViewNode) {
        guard isEditing ? editing !== field : editing === field else { return }
        editing = isEditing ? field : nil
        focusedContents.focused = editing
        invalidateLayout()
        backend.requestUpdate()
    }

    /// What was measured no longer holds, and nothing of it is shown yet.
    func beginAnotherLayout() {
        if needsAnotherLayout { layoutGeneration += 1 }
        needsAnotherLayout = false
        evaluateDirty()
        needsLayout = false
    }
    /// Whether what a layout made or took away has yet to be evaluated for the same change.
    var isIncomplete: Bool { needsAnotherLayout || step?.nodes.isEmpty == false }
    /// Goes on to what is to be shown next, if there is anything.
    func beginStep() -> Bool {
        if !moments.nodes.isEmpty || areArrivals || needsLayout {
            // The changes come after it: it sees what is shown by now, whatever other windows have yet to show.
            step = moments
            step!.moment = changes.isEmpty ? PendingChanges.moment : lastMoment
            moments.nodes = [:]
            hasChange = areArrivals
            areArrivals = false
        } else {
            guard let next = changes.takeFirst() else { return false }
            step = next
            hasChange = true
            if next.movesLayout || next.movesLiveLayout { invalidateLayout() }
        }
        lastMoment = step!.moment
        Self.shownMoment = lastMoment
        return true
    }
    /// The layout has everything of this step.
    func didLayout() {
        (needsLayout, needsAnotherLayout) = (false, false)
        endStep()
    }
    func endStep() {
        guard step != nil else { return }
        (step, hasChange, Self.shownMoment) = (nil, false, nil)
        transactionNumber += 1
        guard changes.isEmpty else { return }
        waiting = []
        PastValues.isShown(in: self)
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
            if node.isLeaving { missed.append(node); continue }
            if changes.postpone(node, behind: waiting) { continue }
            evaluate(node)
            var inside = node
            while let parent = inside.parent {
                parent.childChanged(inside)
                parent.evaluationsInside += 1
                inside = parent
            }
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
        focusedContents.settle()
    }
}
