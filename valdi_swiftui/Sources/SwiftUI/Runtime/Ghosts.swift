import Foundation

/// The item of a view that may come and go. At rest it is as if it were not there; it remembers where it was drawn last,
/// as that is where the view stays while it goes.
@MainActor final class PlaceItem: WrapperItem {
    private struct Place {
        let around: RenderPass, index: Int, frame: CGRect, proposal: ProposedViewSize
        var elements: [Element]
    }
    private var place: Place?
    /// Which update it came with, to fade in with that; unless it has a transition of its own.
    var cameWith = 0
    /// Draws what it drew last, whatever has become of the state behind it.
    var isFrozen = false
    private var isFading = false

    var parent: UInt32? { place?.around.parent }
    /// A pass for what is drawn there.
    var around: RenderPass? { place?.around }
    var index: Int { place?.index ?? 0 }
    override var bare: LayoutItem { inner.bare }
    override var spacer: SpacerItem? { inner.spacer }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { isFrozen ? place?.frame.size ?? .zero : inner.measure(proposal) }

    /// Shows what goes, over or under what stays, where it was. Nothing of it can be used any more.
    func renderGone(_ pass: inout RenderPass, isStill: Bool) {
        guard let place else { return }
        let first = pass.elements.count
        isFading = inner.transition == nil
        isFrozen = isFading && isStill
        let kept = place
        pass.safeArea = place.around.safeArea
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
        var around = pass.fresh()
        around.safeArea = pass.safeArea
        place = Place(around: around, index: first, frame: frame, proposal: proposal, elements: Array(pass.elements[first...]))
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
                pass.elements.insert(contentsOf: elements(of: ghost, at: place, &alone), at: min(place.index, pass.elements.count))
            }
        }
    }
    private func elements(of ghost: Ghost, at place: PlaceItem, _ alone: inout RenderPass) -> [Element] {
        let number = ghost.node.graph.transactionNumber
        alone.transaction = ghost.number == number ? ghost.transaction : Transaction()
        place.renderGone(&alone, isStill: !ghost.isMatched)
        ghost.seen = number
        return alone.elements
    }

    /// The layout before.
    private var last: Element?
    /// Brings those back whose view had elements around it for itself alone, as an effect on each view of a group has: these are gone
    /// with the view, and stand here again for as long as it is seen.
    func finish(_ root: inout Element, _ number: Int) {
        defer { last = root }
        let unseen = all.filter { $0.seen != number && $0.node.isMounted }
        guard !unseen.isEmpty, let last else { return }
        var there = root.ids
        for ghost in unseen {
            for place in ghost.places.values.sorted(by: { $0.index < $1.index }) {
                guard let parent = place.parent, !there.contains(parent), let way = last.way(to: parent), let from = way.lastIndex(where: { there.contains($0.element.id) }),
                      var alone = place.around else { continue }
                let shown = elements(of: ghost, at: place, &alone)
                guard shown.allSatisfy({ $0.ids.isDisjoint(with: there) }) else { continue }
                var elements = shown
                for (step, _) in way[(from + 1)...].reversed() {
                    var shell = step
                    shell.children = elements
                    for name in shell.handlers.keys { shell.attributes[name] = nil }
                    (shell.handlers, shell.transaction, shell.entering) = ([:], nil, [:])
                    shell.attributes["touchEnabled"] = .bool(false)
                    shell.attributes["accessibilityNavigation"] = .string("ignored")
                    elements = [shell]
                }
                root.insert(elements, into: way[from].element.id, at: way[from + 1].index)
                elements.forEach { there.formUnion($0.ids) }
            }
        }
    }
    /// Those whose surroundings are gone as well are gone with them.
    func forgetUnseen(_ number: Int) { for ghost in all where ghost.seen != number { end(ghost) } }
}

extension Element {
    fileprivate var ids: Set<UInt32> { children.reduce(into: [id]) { $0.formUnion($1.ids) } }
    /// The elements from this one down to another, and where each stands among its siblings.
    fileprivate func way(to id: UInt32, index: Int = 0) -> [(element: Element, index: Int)]? {
        if self.id == id { return [(self, index)] }
        for (place, child) in children.enumerated() { if let way = child.way(to: id, index: place) { return [(self, index)] + way } }
        return nil
    }
    @discardableResult fileprivate mutating func insert(_ elements: [Element], into id: UInt32, at index: Int) -> Bool {
        if self.id == id {
            children.insert(contentsOf: elements, at: min(index, children.count))
            return true
        }
        return children.indices.contains { children[$0].insert(elements, into: id, at: index) }
    }
}

/// The node of a view with a transition.
@MainActor protocol TransitionHolder: _ViewNode {
    var transition: any Transition { get }
    func enter(_ phase: TransitionPhase, _ transaction: Transaction)
}
/// The transition of a view that comes or goes inside of what has one: that is done to each of several views, not to all of them as one.
private struct SharedTransition: Transition {
    nonisolated(unsafe) weak var holder: (any TransitionHolder)?
    nonisolated init(holder: any TransitionHolder) { self.holder = holder }
    nonisolated func _animation(isInsertion: Bool) -> Animation? {
        MainActor.assumeIsolated { holder?.transition }?._animation(isInsertion: isInsertion)
    }
    func body(content: Content, phase: TransitionPhase) -> AnyView {
        func open(_ transition: some Transition) -> AnyView { AnyView(transition.apply(content: content, phase: phase)) }
        return holder.map { open($0.transition) } ?? AnyView(content)
    }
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
        let holder = isChanging ? sharedHolder : nil
        for (key, view) in reading({ read(view) }) {
            let view = holder.map { Self.with(SharedTransition(holder: $0), view) } ?? view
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

    /// What has a transition around these views, with nothing between that makes one of them.
    private var sharedHolder: (any TransitionHolder)? {
        var node: _ViewNode = self
        while !node.isApart, let parent = node.parent, !parent.isWhole {
            // Not for what the transition itself puts around them.
            if parent is any TransitionHolder { return nil }
            if let holder = (parent as? any StandInNode)?.holder { return holder }
            node = parent
        }
        return nil
    }
    private static func with(_ transition: SharedTransition, _ view: any View) -> any View {
        func open<Shown: View>(_ view: Shown) -> any View { view.modifier(TransitionModifier(transition: transition)) }
        return open(view)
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
