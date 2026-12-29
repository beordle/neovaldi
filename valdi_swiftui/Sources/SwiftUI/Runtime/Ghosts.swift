import Foundation

/// The item of a view that may come and go. At rest it is as if it were not there; it remembers where it was drawn last,
/// as that is where the view stays while it goes.
@MainActor final class PlaceItem: WrapperItem {
    private struct Place {
        let parent: UInt32, index: Int, frame: CGRect, proposal: ProposedViewSize, safeArea: SafeArea?
        var elements: [Element]
    }
    private var place: Place?
    /// Which update it came with, to fade in with that; unless it has a transition of its own.
    var cameWith = 0
    /// Draws what it drew last, whatever has become of the state behind it.
    var isFrozen = false
    private var isFading = false

    var parent: UInt32? { place?.parent }
    var index: Int { place?.index ?? 0 }
    override var bare: LayoutItem { inner.bare }
    override var hitShape: ((CGSize) -> HitShape)? { inner.hitShape }
    override var spacer: SpacerItem? { inner.spacer }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { isFrozen ? place?.frame.size ?? .zero : inner.measure(proposal) }

    /// Shows what goes, over or under what stays, where it was. Nothing of it can be used any more.
    func renderGone(_ pass: inout RenderPass, isStill: Bool) {
        guard let place else { return }
        let first = pass.elements.count
        isFading = inner.transition == nil
        isFrozen = isFading && isStill
        let kept = place
        pass.safeArea = place.safeArea
        render(place.frame, place.proposal, &pass)
        self.place = kept
        for index in first..<pass.elements.count {
            pass.elements[index].attributes["touchEnabled"] = .bool(false)
            pass.elements[index].attributes["accessibilityNavigation"] = .string("ignored")
            if isFading { pass.elements[index].attributes["opacity"] = .number(0) }
        }
    }
    func comeBack() { (isFading, isFrozen) = (false, false) }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let first = pass.elements.count
        if isFrozen, let place {
            for var element in place.elements {
                element.move(by: CGPoint(x: frame.minX - place.frame.minX, y: frame.minY - place.frame.minY))
                element.transaction = pass.elementTransaction
                pass.elements.append(element)
            }
            return
        }
        inner.render(frame, proposal, &pass)
        if cameWith == graph.transactionNumber, inner.transition == nil {
            for index in first..<pass.elements.count where pass.elements[index].entering["opacity"] == nil { pass.elements[index].entering["opacity"] = .number(0) }
        }
        place = Place(parent: pass.parent, index: first, frame: frame, proposal: proposal, safeArea: pass.safeArea, elements: Array(pass.elements[first...]))
    }
}

/// A view that is gone and is still seen, until its transition is over.
@MainActor final class Ghost {
    let node: _ViewNode
    let key: AnyHashable
    let places: [ObjectIdentifier: PlaceItem]
    let transaction: Transaction
    /// The update that it went with.
    let number: Int
    var isOver = false
    /// Whether something in it goes to the place of another view.
    let isMatched: Bool
    /// The last layout it was seen in.
    fileprivate var seen = 0
    fileprivate let ended: (Ghost) -> Void
    init(_ node: _ViewNode, key: AnyHashable, _ places: [ObjectIdentifier: PlaceItem], _ transaction: Transaction, _ number: Int, ended: @escaping (Ghost) -> Void) {
        isMatched = node.graph.matches.isAny(in: node)
        (self.node, self.key, self.places, self.transaction, self.number, self.ended) = (node, key, places, transaction, number, ended)
    }
}

/// All ghosts of a window, by the element that they are in.
@MainActor final class Ghosts {
    private var all: [Ghost] = []
    var isEmpty: Bool { all.isEmpty }
    /// The views that came with the last layout, and are to move to their places with the next.
    private(set) var arrivals: [(node: _ViewNode, action: () -> Void)] = []

    func add(_ ghost: Ghost) { all.append(ghost) }
    func remove(_ ghost: Ghost) { all.removeAll { $0 === ghost } }
    func arrive(_ node: _ViewNode, _ action: @escaping () -> Void = {}) { arrivals.append((node, action)) }
    func takeArrivals() -> [(node: _ViewNode, action: () -> Void)] {
        defer { arrivals = [] }
        return arrivals
    }
    func end(_ ghost: Ghost) {
        guard !ghost.isOver else { return }
        ghost.isOver = true
        remove(ghost)
        ghost.ended(ghost)
        ghost.node.unmount()
        ghost.node.graph.invalidateLayout()
        ghost.node.graph.backend.requestUpdate()
    }

    /// Puts those into an element that were in it.
    func haunt(_ parent: UInt32, _ pass: inout RenderPass) {
        guard !all.isEmpty else { return }
        for ghost in all where ghost.node.isMounted {
            // Hands each item what its modifier has become.
            if ghost.places.values.contains(where: { $0.transition != nil }) { _ = ghost.node.items }
            for place in ghost.places.values.filter({ $0.parent == parent }).sorted(by: { $0.index < $1.index }) {
                var alone = pass.fresh()
                alone.parent = parent
                alone.transaction = ghost.number == ghost.node.graph.transactionNumber ? ghost.transaction : Transaction()
                place.renderGone(&alone, isStill: !ghost.isMatched)
                pass.elements.insert(contentsOf: alone.elements, at: min(place.index, pass.elements.count))
                ghost.seen = ghost.node.graph.transactionNumber
            }
        }
    }
    /// Those whose surroundings are gone as well are gone with them.
    func forgetUnseen(_ number: Int) { for ghost in all where ghost.seen != number { end(ghost) } }
}

/// The node of a view with a transition.
@MainActor protocol TransitionHolder: _ViewNode {
    var transition: any Transition { get }
    func enter(_ phase: TransitionPhase, _ transaction: Transaction)
}

/// Children that are told apart by their place: a tuple's, a branch's, an erased view's.
final class SlotsNode<V: View>: _TypedNode<V> {
    private struct Slot {
        let key: AnyHashable
        let node: _ViewNode
        var places: [ObjectIdentifier: PlaceItem] = [:]
        var cameWith = 0
    }
    private var slots: [Slot] = []
    private var ghosts: [Ghost] = []
    private var isNew = true
    /// Whether its children may come and go, and not only change.
    private let isChanging: Bool
    private let read: (V) -> [(key: AnyHashable, view: any View)]

    init(_ view: V, _ context: _NodeContext, isChanging: Bool = true, read: @escaping (V) -> [(key: AnyHashable, view: any View)]) {
        self.read = read
        self.isChanging = isChanging
        super.init(view, context)
        graph.evaluate(self)
        isNew = false
    }

    override var items: [LayoutItem] {
        guard isChanging else { return slots.flatMap(\.node.items) }
        var all: [LayoutItem] = []
        for index in slots.indices {
            var used: [ObjectIdentifier: PlaceItem] = [:]
            for item in slots[index].node.items {
                let place = slots[index].places[ObjectIdentifier(item)] ?? PlaceItem(item)
                place.cameWith = slots[index].cameWith
                used[ObjectIdentifier(item)] = place
                all.append(place)
            }
            slots[index].places = used
        }
        return all
    }
    override var children: [_ViewNode] { slots.map(\.node) + ghosts.map(\.node) }

    override func evaluate() {
        var kept: [AnyHashable: Slot] = [:]
        for slot in slots { kept[slot.key] = slot }
        var next: [Slot] = []
        for (key, view) in read(view) {
            // Two of the same identity: the second has no node of its own to keep, and is made anew.
            if let slot = kept.removeValue(forKey: key) {
                if slot.node.update(any: view, environment) {
                    next.append(slot)
                    continue
                }
                dismiss(slot)
            } else if let slot = comeBack(key, view) {
                next.append(slot)
                continue
            }
            next.append(make(key, view))
        }
        for slot in slots where kept[slot.key]?.node === slot.node { dismiss(slot) }
        slots = next
    }

    private func make(_ key: AnyHashable, _ view: any View) -> Slot {
        var slot = Slot(key: key, node: makeNode(view, _NodeContext(graph: graph, parent: self, environment: environment)))
        guard isChanging, !isNew, environment.isOnScreen else { return slot }
        let transaction = graph.transaction(for: slot.node)
        if transaction.animation != nil { slot.cameWith = graph.transactionNumber }
        for holder in slot.node.items.compactMap(\.transition) {
            guard let animated = holder.transition.animated(transaction, isInsertion: true) else { continue }
            holder.enter(.willAppear, Transaction())
            graph.ghosts.arrive(holder) { holder.enter(.identity, animated) }
        }
        return slot
    }

    /// Takes a view away: at once, or with a transition where the change is animated.
    private func dismiss(_ slot: Slot) {
        guard isChanging, environment.isOnScreen, slot.places.values.contains(where: { $0.parent != nil }) else { return slot.node.unmount() }
        let outer = graph.transaction(for: slot.node), places = Array(slot.places.values)
        // Each may bring an animation of its own; what has no transition fades with that of the change.
        let transactions = places.compactMap { place in place.transition.map { $0.transition.animated(outer, isInsertion: false) } ?? (outer.animation == nil ? nil : outer) }
        guard !transactions.isEmpty, transactions.allSatisfy({ $0.animation?.plan?.length != .infinity }) else { return slot.node.unmount() }
        weak var going: Ghost?
        let end = AnimationCompletion(.removed) { [ghosts = graph.ghosts] in going.map(ghosts.end) }
        graph.wait(for: [end])
        func awaited(_ transaction: Transaction) -> Transaction {
            var transaction = transaction
            transaction.completions.append(end)
            return transaction
        }
        let ghost = Ghost(slot.node, key: slot.key, slot.places, awaited(outer), graph.transactionNumber) { [weak self] ghost in self?.ghosts.removeAll { $0 === ghost } }
        going = ghost
        slot.node.leaves = true
        ghosts.append(ghost)
        graph.ghosts.add(ghost)
        for holder in places.compactMap(\.transition) { holder.enter(.didDisappear, awaited(holder.transition.animated(outer, isInsertion: false) ?? Transaction())) }
    }
    /// The same view again, while it still goes: it turns round.
    private func comeBack(_ key: AnyHashable, _ view: any View) -> Slot? {
        guard let ghost = ghosts.last(where: { $0.key == key }) else { return nil }
        ghost.node.leaves = false
        guard ghost.node.update(any: view, environment) else {
            ghost.node.leaves = true
            return nil
        }
        // The end of its way out is not waited for any more.
        ghost.isOver = true
        graph.catchUp()
        graph.ghosts.remove(ghost)
        ghosts.removeAll { $0 === ghost }
        let outer = graph.transaction(for: ghost.node)
        for place in ghost.places.values {
            place.comeBack()
            place.transition.map { $0.enter(.identity, $0.transition.animated(outer, isInsertion: true) ?? Transaction()) }
        }
        return Slot(key: key, node: ghost.node, places: ghost.places)
    }
}
