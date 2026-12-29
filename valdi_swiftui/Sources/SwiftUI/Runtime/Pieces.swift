import Foundation

/// What a place puts into a container that goes by sections, or that makes only what is in sight.
@MainActor indirect enum Piece {
    /// One item, and the place that it comes from.
    case item(LayoutItem, _ViewNode)
    case unmade(Unmade)
    case section(SectionPiece)

    /// The view for one element, which is made when it is asked for.
    struct Unmade {
        let id: AnyHashable
        /// Whose element it is: those of one place are about as long as each other.
        let family: ObjectIdentifier
        let isMade: Bool
        let make: () -> [Piece]
    }

    /// With `now` done to each item that there is, and `later` to those that are made later.
    func map(_ now: (LayoutItem) -> LayoutItem, later: @escaping (LayoutItem) -> LayoutItem) -> Piece {
        switch self {
        case .item(let item, let node): return .item(now(item), node)
        case .unmade(let unmade):
            guard unmade.isMade else { return .unmade(Unmade(id: unmade.id, family: unmade.family, isMade: false) { unmade.make().map { $0.map(later, later: later) } }) }
            let made = unmade.make().map { $0.map(now, later: later) }
            return .unmade(Unmade(id: unmade.id, family: unmade.family, isMade: true) { made })
        case .section(var section):
            section.header = section.header.map { $0.map(now, later: later) }
            section.content = section.content.map { $0.map(now, later: later) }
            section.footer = section.footer.map { $0.map(now, later: later) }
            return .section(section)
        }
    }
}
extension [Piece] {
    /// All items with the places they come from, those of sections one after the other.
    @MainActor var flat: [(item: LayoutItem, node: _ViewNode)] {
        flatMap { piece -> [(item: LayoutItem, node: _ViewNode)] in
            switch piece {
            case .item(let item, let node): [(item, node)]
            case .unmade(let unmade): unmade.make().flat
            case .section(let section): (section.header + section.content + section.footer).flat
            }
        }
    }
}
struct SectionPiece {
    let node: _ViewNode
    var header, content, footer: [Piece]
    var values = ContainerValues()
}

/// One view for each element, told apart by the elements' identities. In a lazy container a view is made when it comes in sight,
/// and stays from then on, with its state.
final class ForEachNode<Data: RandomAccessCollection, ID: Hashable, Content: View>: _TypedNode<ForEach<Data, ID, Content>> {
    private struct Slot {
        let key: AnyHashable
        let element: Data.Element
        var node: _TypedNode<IdentifiedContent<Content>>?
    }
    private var slots: [Slot] = []

    override init(_ view: ForEach<Data, ID, Content>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }

    override func evaluate() {
        var kept: [AnyHashable: _TypedNode<IdentifiedContent<Content>>] = [:]
        for slot in slots { kept[slot.key] = slot.node }
        let waits = isMadeLazily
        slots = view.data.enumerated().map { index, element in
            let key = AnyHashable(view.id(element))
            // Two of the same identity: the second has no node of its own to keep, and is made anew.
            guard let node = kept.removeValue(forKey: key) else { return Slot(key: key, element: element, node: waits ? nil : make(key, element, index)) }
            node.update(view.identified(key, element, index), environment)
            return Slot(key: key, element: element, node: node)
        }
        kept.values.forEach { $0.unmount() }
    }
    private func make(_ key: AnyHashable, _ element: Data.Element, _ index: Int) -> _TypedNode<IdentifiedContent<Content>> {
        IdentifiedContent._makeNode(view.identified(key, element, index), _NodeContext(graph: graph, parent: self, environment: environment))
    }
    /// In the middle of a layout. What the content reads, this depends on as if it had been there from the start.
    private func node(at index: Int) -> _ViewNode {
        if let node = slots[index].node { return node }
        let node = graph.make { graph.track(self) { make(slots[index].key, slots[index].element, index) } }
        slots[index].node = node
        return node
    }

    override var items: [LayoutItem] { slots.indices.flatMap { node(at: $0).items } }
    override var pieces: [Piece] {
        if !isMadeLazily { return slots.indices.flatMap { node(at: $0).pieces } }
        return slots.enumerated().map { index, slot in
            .unmade(Piece.Unmade(id: slot.key, family: ObjectIdentifier(self), isMade: slot.node != nil) { [unowned self] in node(at: index).pieces })
        }
    }
    override var children: [_ViewNode] { slots.compactMap(\.node) }
}

/// What is sized by the thing around it that shows it: a scroll view, a page, the window.
@MainActor final class LayoutContainer {
    private unowned let graph: ViewGraph
    private var isAsked = false
    init(_ graph: ViewGraph) { self.graph = graph }
    /// Told in the middle of a layout: what went by another size is laid out again.
    var size = CGSize.zero { didSet { if size != oldValue, isAsked { graph.layOutAgain() } } }
    func read() -> CGSize {
        isAsked = true
        return size
    }
}
