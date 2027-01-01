import Foundation

/// Stands for a view within what an app makes of it: in a transition, an animator, a body that is animated by itself.
public struct PlaceholderContentView<Value>: View {
    nonisolated(unsafe) let view: any View
    /// Lets the view it stands for alone in what the scope around it does to transactions.
    var restores = false
    /// The transition that it is in the body of.
    var holder: UncheckedBox<Holder>?
    struct Holder { weak var node: (any TransitionHolder)? }
    nonisolated init(view: any View, restores: Bool = false, holder: UncheckedBox<Holder>? = nil) {
        self.view = view
        self.restores = restores
        self.holder = holder
    }
    package nonisolated init(standingFor view: any View) { self.init(view: view) }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { PlaceholderNode(view, context) }
}
extension PlaceholderContentView: Equatable {
    nonisolated public static func == (a: Self, b: Self) -> Bool {
        func same<V>(_ one: V) -> Bool { (b.view as? V).map { isSameValue(one, $0) } ?? false }
        return a.restores == b.restores && a.holder?.value.node === b.holder?.value.node && same(a.view)
    }
}

@MainActor protocol StandInNode: _ViewNode {
    var restores: Bool { get }
    var holder: (any TransitionHolder)? { get }
}
private final class PlaceholderNode<Value>: _TypedNode<PlaceholderContentView<Value>>, StandInNode {
    private var content: _ViewNode!
    private lazy var places = Shells { [unowned self] in PlaceholderItem(PlaceItem($0), restores: restores) }
    override init(_ view: PlaceholderContentView<Value>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    var restores: Bool { view.restores }
    var holder: (any TransitionHolder)? { view.holder?.value.node }
    /// What the transition is about goes with it, while the transition itself goes on.
    override var isGone: Bool? { holder?.leaves(as: true) ?? super.isGone }
    override var transactionInside: Transaction {
        guard restores else { return super.transactionInside }
        // From the scope that it stands in the body of; others may lie between them.
        var skipped = 0, node = parent
        while let there = node {
            if (there as? any StandInNode)?.restores == true { skipped += 1 }
            if (there as? any ScopeNode)?.isBody == true {
                if skipped == 0 { return graph.transaction(for: there) }
                skipped -= 1
            }
            node = there.parent
        }
        return super.transactionInside
    }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override var items: [LayoutItem] {
        guard restores || view.holder != nil else { return content.items }
        let items = places.around(content.items)
        rest()
        return items
    }
    override var pieces: [Piece] {
        guard restores || view.holder != nil else { return own(content.pieces) }
        let pieces = places.around(content.pieces)
        rest()
        return own(pieces)
    }
    private func rest() {
        let isStill = isGone == true && !graph.matches.isAny(in: self)
        for place in places.all.values { (place.inner as? PlaceItem)?.isFrozen = isStill }
    }
    override func evaluate() {
        if let content, content.update(any: view.view, environment) { return }
        content?.unmount()
        content = makeNode(view.view, _NodeContext(graph: graph, parent: self, environment: environment))
    }
}
@MainActor private final class PlaceholderItem: WrapperItem {
    private let restores: Bool
    init(_ inner: LayoutItem, restores: Bool) {
        self.restores = restores
        super.init(inner)
    }
    override var bare: LayoutItem { inner.bare }
    override var spacer: SpacerItem? { inner.spacer }
    /// A transition in the content is that of another view.
    override var transition: (any TransitionHolder)? { restores ? inner.transition : nil }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard restores, let outer = pass.outerTransactions.popLast() else { return inner.render(frame, proposal, &pass) }
        let scoped = pass.transaction
        pass.transaction = outer
        inner.render(frame, proposal, &pass)
        pass.transaction = scoped
        pass.outerTransactions.append(outer)
    }
}

// MARK: Transactions of a part of the tree

/// Changes what goes along with a change of state, for the content.
struct TransactionModifier: ViewModifier {
    typealias Body = Never
    /// Only when this changes, if there is one.
    let value: (any Equatable)?
    /// Whether the content has places that this is not about.
    var isBody = false
    let transform: (inout Transaction) -> Void
    static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> { TransactionNode(view, context) }
}
@MainActor protocol ScopeNode: _ViewNode { var isBody: Bool { get } }

private final class TransactionNode<V: View>: _TypedNode<ModifiedContent<V, TransactionModifier>>, ScopeNode {
    private var content: _TypedNode<V>!
    private lazy var scopes = Shells { [unowned self] in
        let scope = ScopeItem($0) { [unowned self] in scoped($0) }
        scope.isBody = isBody
        return scope
    }
    private var last: (any Equatable)?
    private var changed = 0
    private var known: (number: Int, transaction: Transaction)?

    override init(_ view: ModifiedContent<V, TransactionModifier>, _ context: _NodeContext) {
        last = view.modifier.value
        super.init(view, context)
        graph.evaluate(self)
    }
    var isBody: Bool { view.modifier.isBody }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override func scoped(_ outer: Transaction) -> Transaction {
        let number = graph.transactionNumber
        // The next moment of a movement is no change that would move there in turn.
        guard graph.hasChange, view.modifier.value == nil || changed == number else { return outer }
        if let known, known.number == number { return known.transaction }
        var inside = outer
        view.modifier.transform(&inside)
        graph.wait(for: inside.completions)
        known = (number, inside)
        return inside
    }
    override func evaluate() {
        func isOther<E: Equatable>(_ old: E) -> Bool { (view.modifier.value as? E) != old }
        if let last, isOther(last) { (changed, known) = (graph.transactionNumber, nil) }
        last = view.modifier.value
        if let content { content.update(view.content, environment) } else {
            content = V._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
    override var items: [LayoutItem] { scopes.around(content.items) }
    override var pieces: [Piece] { own(scopes.around(content.pieces)) }
}
/// Gives what is in it another transaction.
@MainActor final class ScopeItem: WrapperItem {
    var isBody = false
    private let scoped: (Transaction) -> Transaction
    private weak var transitionNode: (any TransitionHolder)?
    /// How much of it is seen, where a transition only fades it.
    private let opacity: () -> Double?
    init(_ inner: LayoutItem, holder: (any TransitionHolder)? = nil, opacity: @escaping () -> Double? = { nil }, _ scoped: @escaping (Transaction) -> Transaction) {
        (self.scoped, self.opacity) = (scoped, opacity)
        transitionNode = holder
        super.init(inner)
    }
    override var bare: LayoutItem { inner.bare }
    override var spacer: SpacerItem? { inner.spacer }
    override var transition: (any TransitionHolder)? { transitionNode ?? inner.transition }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let outer = pass.transaction
        pass.transaction = scoped(outer)
        if isBody { pass.outerTransactions.append(outer) }
        if let opacity = opacity() {
            pass.add(elementID("fading"), "view", frame, ["opacity": .number(opacity)]) { inner.render(CGRect(origin: .zero, size: frame.size), proposal, &$0) }
        } else { inner.render(frame, proposal, &pass) }
        if isBody { pass.outerTransactions.removeLast() }
        pass.transaction = outer
    }
}

// MARK: The view of a transition

struct TransitionModifier: ViewModifier {
    typealias Body = Never
    let transition: any Transition
    static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> { TransitionNode(view, context) }
}

private final class TransitionNode<V: View>: _TypedNode<ModifiedContent<V, TransitionModifier>>, TransitionHolder {
    private var content: _ViewNode!
    private var phase = TransitionPhase.identity
    private var current = (number: 0, transaction: Transaction())
    /// Whether it does not move what comes or goes.
    private var isStill = false
    private var fades: Bool { isStill && transition._hasMotion(isInsertion: phase != .didDisappear) }
    private lazy var scopes = Shells { [unowned self] in
        ScopeItem($0, holder: self, opacity: { [unowned self] in isStill ? fades && !phase.isIdentity ? 0 : 1 : nil }) { [unowned self] in scoped($0) }
    }
    override init(_ view: ModifiedContent<V, TransitionModifier>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    var transition: any Transition { view.modifier.transition }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override var isGone: Bool? { phase == .didDisappear ? false : super.isGone }
    override func scoped(_ outer: Transaction) -> Transaction { current.number == graph.transactionNumber ? current.transaction : outer }

    func enter(_ phase: TransitionPhase, _ transaction: Transaction) {
        self.phase = phase
        current = (graph.transactionNumber, transaction)
        graph.reevaluate(self)
    }
    override func evaluate() {
        // The view stays the same value from phase to phase.
        let inner = _TransitionContent(view: view.content, stamp: stamp)
        func open<T: Transition>(_ transition: T) -> any View {
            transition.body(content: PlaceholderContentView(view: inner, holder: UncheckedBox(.init(node: self))), phase: fades ? .identity : phase)
        }
        // Who wants less motion sees it fade. The view keeps its place in the transition, and its state, if that changes meanwhile.
        isStill = environment.accessibilityReduceMotion && (transition._hasMotion(isInsertion: true) || transition._hasMotion(isInsertion: false))
        let body = reading { open(transition) }
        if let content, content.update(any: body, environment) { return }
        content?.unmount()
        content = makeNode(body, _NodeContext(graph: graph, parent: self, environment: environment))
    }
    override var items: [LayoutItem] { scopes.around(content.items) }
    override var pieces: [Piece] { own(scopes.around(content.pieces)) }
    fileprivate var goes: Bool { phase == .didDisappear }
}
extension TransitionHolder {
    /// Says yes for the content of a transition that is on its way out, and nothing for others.
    fileprivate func leaves(as answer: Bool) -> Bool? { isGone == false ? answer : nil }
}
/// The view that a transition is of, as one value for as long as it is given the same.
struct _TransitionContent: View, Equatable {
    nonisolated(unsafe) let view: any View
    let stamp: Int
    var body: Never { fatalError() }
    nonisolated static func == (a: Self, b: Self) -> Bool { a.stamp == b.stamp }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        SlotsNode(view, context, isChanging: false) { [(key: 0, view: $0.view)] }
    }
}
