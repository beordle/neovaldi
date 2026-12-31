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
    let places: Shells<PlaceItem>
    let transaction: Transaction
    /// The update that it went with.
    let number: Int
    var isOver = false
    /// Whether something in it goes to the place of another view.
    let isMatched: Bool
    /// The views that show what is in it somewhere else, if it was taken apart: they fade out or move away in its place, and it only
    /// keeps its state for them.
    let stands: [_ViewNode]
    /// The last layout it was seen in.
    fileprivate var seen = 0
    fileprivate let ended: (Ghost) -> Void
    init(_ node: _ViewNode, key: AnyHashable, _ places: Shells<PlaceItem>, stands: [_ViewNode] = [], _ transaction: Transaction, _ number: Int, ended: @escaping (Ghost) -> Void) {
        self.stands = stands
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
    /// The window is gone, and with it what was on its way out: no animation will ever end that.
    func close() {
        let going = all
        (all, arrivals, departures, mayLeave, couldLeave, last) = ([], [], [], [:], [:], nil)
        for ghost in going { ghost.node.unmount() }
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
        for ghost in all where ghost.node.isMounted && ghost.stands.isEmpty {
            // Hands each item what its modifier has become.
            if ghost.places.all.values.contains(where: { $0.transition != nil }) { _ = ghost.node.items }
            for place in ghost.places.all.values.filter({ $0.parent == parent }).sorted(by: { $0.index < $1.index }) {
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
        gone.formUnion(alone.elements.map(\.id))
        return alone.elements
    }

    /// The elements that ghosts have put into this layout.
    private var gone: Set<UInt32> = []
    /// Something that a view only lent its place to, as a scroll view does to the title of the page, is where it is now, and not with the ghost as well.
    private func takeBack(_ root: inout Element) {
        guard !gone.isEmpty else { return }
        var there: Set<UInt32> = []
        func see(_ element: Element) {
            guard !gone.contains(element.id) else { return }
            there.insert(element.id)
            element.children.forEach(see)
        }
        func prune(_ element: inout Element, _ isGone: Bool) {
            element.children.removeAll { child in (isGone || gone.contains(child.id)) && !there.insert(child.id).inserted }
            for index in element.children.indices { prune(&element.children[index], isGone || gone.contains(element.children[index].id)) }
        }
        see(root)
        prune(&root, false)
        gone = []
    }

    // MARK: What the framework itself shows, and takes away

    /// The elements of this layout and of the one before that do not just go away: pages, and what is presented.
    var mayLeave: [UInt32: Element.Leaving] = [:]
    private var couldLeave: [UInt32: Element.Leaving] = [:]
    /// Those that are on their way out, as they were seen last. Nothing is behind them any more.
    private struct Departure { var element: Element; let parent: UInt32, index: Int, owner: AnyObject }
    private var departures: [Departure] = []
    var isDeparting: Bool { !departures.isEmpty }
    private func depart(_ root: inout Element, _ graph: ViewGraph) {
        for (id, leaving) in couldLeave.sorted(by: { $0.key < $1.key }) where mayLeave[id] == nil && !mayLeave.values.contains(where: { $0.owner === leaving.owner }) {
            guard !graph.transaction.disablesAnimations, let way = last?.way(to: id), way.count > 1, root.way(to: id) == nil else { continue }
            var transaction = graph.transaction
            if (transaction.animation?.plan?.length ?? .infinity) == .infinity { transaction.animation = leaving.animation }
            let end = AnimationCompletion(.removed) { [weak self, unowned graph] in
                self?.departures.removeAll { $0.element.id == id }
                graph.invalidateLayout()
                graph.backend.requestUpdate()
            }
            graph.wait(for: [end])
            var element = way.last!.element.still
            element.attributes.merge(leaving.attributes) { $1 }
            let late = leaving.late?()
            if let late {
                element.attributes.merge(late.attributes) { $1 }
                element.change(late.inside, transaction)
            }
            element.attributes["touchEnabled"] = .bool(false)
            element.attributes["accessibilityNavigation"] = .string("ignored")
            transaction.completions.append(end)
            element.transaction = transaction
            departures.append(Departure(element: element, parent: way[way.count - 2].element.id, index: way.last!.index, owner: leaving.owner))
        }
        guard isDeparting else { return }
        let there = root.ids
        // What they were in may be gone meanwhile, and they with it.
        departures.removeAll { there.contains($0.element.id) || !there.contains($0.parent) }
        for index in departures.indices {
            root.insert([departures[index].element], into: departures[index].parent, at: departures[index].index)
            gone.insert(departures[index].element.id)
            departures[index].element.settle()
        }
    }

    /// The layout before.
    private var last: Element?
    /// Brings those back whose view had elements around it for itself alone, as an effect on each view of a group has: these are gone
    /// with the view, and stand here again for as long as it is seen.
    func finish(_ root: inout Element, _ number: Int, _ graph: ViewGraph) {
        defer {
            takeBack(&root)
            (last, couldLeave) = (root, mayLeave)
        }
        depart(&root, graph)
        let unseen = all.filter { $0.seen != number && $0.node.isMounted && $0.stands.isEmpty }
        guard !unseen.isEmpty, let last else { return }
        var there = root.ids
        for ghost in unseen {
            for place in ghost.places.all.values.sorted(by: { $0.index < $1.index }) {
                guard let parent = place.parent, !there.contains(parent), let way = last.way(to: parent), let from = way.lastIndex(where: { there.contains($0.element.id) }),
                      var alone = place.around else { continue }
                let shown = elements(of: ghost, at: place, &alone)
                guard shown.allSatisfy({ $0.ids.isDisjoint(with: there) }) else { continue }
                var elements = shown
                for (step, _) in way[(from + 1)...].reversed() {
                    var shell = step
                    shell.children = []
                    shell = shell.still
                    shell.children = elements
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
    func forgetUnseen(_ number: Int) {
        for ghost in all where ghost.stands.isEmpty ? ghost.seen != number : !ghost.stands.contains(where: { $0.isMounted && $0.isLeaving }) { end(ghost) }
    }
}

extension Element {
    /// The same, with nothing behind it that would hear of it or change it.
    fileprivate var still: Element {
        var still = self
        for name in handlers.keys { still.attributes[name] = nil }
        (still.handlers, still.transaction, still.entering, still.leaving, still.growth) = ([:], nil, [:], nil, nil)
        still.children = children.map(\.still)
        return still
    }
    /// Has some of the elements in it go somewhere else.
    fileprivate mutating func change(_ inside: [UInt32: (attributes: [String: AttributeValue], animation: Animation?)], _ transaction: Transaction) {
        for index in children.indices {
            if let (attributes, animation) = inside[children[index].id] {
                children[index].attributes.merge(attributes) { $1 }
                var own = transaction
                if let animation { own.animation = animation }
                children[index].transaction = own
            }
            children[index].change(inside, transaction)
        }
    }
    /// What has set out is not sent again.
    fileprivate mutating func settle() {
        transaction = nil
        for index in children.indices where children[index].transaction != nil { children[index].settle() }
    }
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
    func _hasMotion(isInsertion: Bool) -> Bool { holder?.transition._hasMotion(isInsertion: isInsertion) ?? false }
    func body(content: Content, phase: TransitionPhase) -> AnyView {
        func open(_ transition: some Transition) -> AnyView { AnyView(transition.apply(content: content, phase: phase)) }
        return holder.map { open($0.transition) } ?? AnyView(content)
    }
}

/// Children that are told apart by their place: a tuple's, a branch's, an erased view's, or by the identities of the elements that they
/// are made of.
final class SlotsNode<V: View>: _TypedNode<V> {
    typealias Child = (key: AnyHashable, view: () -> any View)
    @MainActor private final class Slot {
        let key: AnyHashable
        /// Not there yet in a lazy container, until it comes in sight. It stays from then on, with its state.
        var node: _ViewNode?
        var view: () -> any View
        /// The step that it came with, if that was not the first.
        var number = 0
        /// The step in which it fades in.
        var cameWith = 0
        let places: Shells<PlaceItem>
        init(_ key: AnyHashable, _ places: Shells<PlaceItem>? = nil, _ view: @escaping () -> any View) {
            (self.key, self.places, self.view) = (key, places ?? Shells { PlaceItem($0) }, view)
        }
    }
    private var slots: [Slot] = []
    private var ghosts: [Ghost] = []
    private var isNew = true
    /// Whether its children may come and go, and not only change.
    private let isChanging: Bool
    /// Whether a child may wait until it comes in sight.
    private let mayWait: Bool
    private let read: (V) -> [Child]

    init(_ view: V, _ context: _NodeContext, isChanging: Bool = true, mayWait: Bool = false, children: @escaping (V) -> [Child]) {
        (read, self.isChanging, self.mayWait) = (children, isChanging, mayWait)
        super.init(view, context)
        graph.evaluate(self)
        isNew = false
    }
    convenience init(_ view: V, _ context: _NodeContext, isChanging: Bool = true, read: @escaping (V) -> [(key: AnyHashable, view: any View)]) {
        self.init(view, context, isChanging: isChanging) { read($0).map { child in (child.key, { child.view }) } }
    }

    override var items: [LayoutItem] {
        slots.flatMap { slot in
            let items = node(of: slot).items
            return isChanging ? slot.places.around(items, update(slot)) : items
        }
    }
    override var pieces: [Piece] {
        guard mayWait, isMadeLazily else { return own(slots.flatMap(pieces)) }
        return slots.map { slot in
            .unmade(Piece.Unmade(id: slot.key, family: ObjectIdentifier(self), isMade: slot.node != nil) { [unowned self] in pieces(of: slot) })
        }
    }
    private func pieces(of slot: Slot) -> [Piece] {
        let pieces = node(of: slot).pieces
        return isChanging ? slot.places.around(pieces, update(slot)) : pieces
    }
    private func update(_ slot: Slot) -> (PlaceItem) -> Void { { [unowned slot] in $0.cameWith = slot.cameWith } }
    override var children: [_ViewNode] { slots.compactMap(\.node) + ghosts.map(\.node) }

    override func evaluate() {
        var kept: [AnyHashable: Slot] = [:]
        for slot in slots { if let twin = kept.updateValue(slot, forKey: slot.key) { twin.node?.unmount() } }
        var next: [Slot] = []
        let holder = isChanging ? sharedHolder : nil, waits = mayWait && isMadeLazily
        // The views are made in here as well: what they read, this depends on.
        let given = reading {
            read(view).map { child in
                let made = { [weak holder] in holder.map { Self.with(SharedTransition(holder: $0), child.view()) } ?? child.view() }
                return (key: child.key, make: made, view: waits && kept[child.key]?.node == nil ? nil : made())
            }
        }
        for (key, make, view) in given {
            // Two of the same identity: the second has no node of its own to keep, and is made anew.
            if let slot = kept.removeValue(forKey: key) {
                slot.view = make
                guard let node = slot.node, let view else {
                    next.append(slot)
                    continue
                }
                if node.update(any: view, environment) {
                    next.append(slot)
                    continue
                }
                dismiss(slot)
            } else if let slot = comeBack(key, view ?? make()) {
                slot.view = make
                next.append(slot)
                continue
            }
            let slot = Slot(key, nil, make)
            if !isNew { slot.number = graph.transactionNumber }
            if let view { put(view, into: slot) }
            next.append(slot)
        }
        for slot in slots where kept[slot.key] === slot { dismiss(slot) }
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
    /// One that waited is made in the middle of a layout. What its view reads, this depends on as if it had been there from the start.
    private func node(of slot: Slot) -> _ViewNode {
        if let node = slot.node { return node }
        graph.make { put(graph.track(self, adds: true) { slot.view() }, into: slot) }
        return slot.node!
    }
    private func put(_ view: any View, into slot: Slot) {
        let node = makeNode(view, _NodeContext(graph: graph, parent: self, environment: environment))
        slot.node = node
        // One that was there all the time, and only comes in sight, does not come with a transition.
        guard isChanging, slot.number != 0, slot.number == graph.transactionNumber, isShown, !environment.isOnlyRead else { return }
        let transaction = graph.transaction(for: node)
        if transaction.animation != nil { slot.cameWith = graph.transactionNumber }
        for holder in node.items.compactMap(\.transition) {
            guard let animated = holder.transition.animated(transaction, isInsertion: true) else { continue }
            holder.enter(.willAppear, Transaction())
            graph.ghosts.arrive(holder) { holder.enter(.identity, animated) }
        }
    }

    /// Takes a view away: at once, or with a transition where the change is animated.
    private func dismiss(_ slot: Slot) {
        guard let node = slot.node else { return }
        let places = Array(slot.places.all.values)
        guard isChanging, isShown, places.contains(where: { $0.parent != nil }) else { return node.unmount() }
        let outer = graph.transaction(for: node)
        // Each may bring an animation of its own; what has no transition fades with that of the change.
        let transactions = places.compactMap { place in place.transition.map { $0.transition.animated(outer, isInsertion: false) } ?? (outer.animation == nil ? nil : outer) }
        guard !transactions.isEmpty, transactions.allSatisfy({ $0.animation?.plan?.length != .infinity }) else { return node.unmount() }
        let stands = stands(of: node)
        guard stands.isEmpty else { return leave(node, Ghost(node, key: slot.key, slot.places, stands: stands, outer, graph.transactionNumber) { [weak self] ghost in self?.ghosts.removeAll { $0 === ghost } }) }
        weak var going: Ghost?
        let end = AnimationCompletion(.removed) { [weak ghosts = graph.ghosts] in if let going { ghosts?.end(going) } }
        graph.wait(for: [end])
        func awaited(_ transaction: Transaction) -> Transaction {
            var transaction = transaction
            transaction.completions.append(end)
            return transaction
        }
        let ghost = Ghost(node, key: slot.key, slot.places, awaited(outer), graph.transactionNumber) { [weak self] ghost in self?.ghosts.removeAll { $0 === ghost } }
        going = ghost
        leave(node, ghost)
        for holder in places.compactMap(\.transition) { holder.enter(.didDisappear, awaited(holder.transition.animated(outer, isInsertion: false) ?? Transaction())) }
    }
    private func leave(_ node: _ViewNode, _ ghost: Ghost) {
        node.leaves = true
        ghosts.append(ghost)
        graph.ghosts.add(ghost)
    }
    /// Where the parts of a view are shown, if somebody has taken the view apart that it is in.
    private func stands(of node: _ViewNode) -> [_ViewNode] {
        var around: _ViewNode? = node
        while let here = around, here.parent?.isWhole == false {
            if here.isPart { return here.stand.map { [$0] } ?? [] }
            around = here.parent
        }
        func inside(_ here: _ViewNode) -> [_ViewNode] { here.isPart ? here.stand.map { [$0] } ?? [] : here.isWhole ? [] : here.children.flatMap(inside) }
        // A part of something that was taken apart in this view itself goes with it.
        return inside(node).filter { !$0.isInside(node) }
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
        let slot = Slot(key, ghost.places) { view }
        slot.node = ghost.node
        guard ghost.stands.isEmpty else { return slot }
        for place in ghost.places.all.values {
            place.comeBack()
            place.transition.map { $0.enter(.identity, $0.transition.animated(outer, isInsertion: true) ?? Transaction()) }
        }
        return slot
    }
}
