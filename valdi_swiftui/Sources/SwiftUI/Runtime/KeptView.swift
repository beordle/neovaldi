import Foundation

/// Where a view stands that is to be the same one in every arrangement of what is around it, as the columns of a window are that is made
/// narrow and wide again.
@MainActor final class KeptPlace {
    fileprivate weak var holder: (any KeptHolder)?
    /// As deep in the tree wherever it stands: what is around it always comes before it.
    fileprivate static let depth = 1000
    nonisolated init() {}
}
@MainActor private protocol KeptHolder: _ViewNode {
    var arrangement: Int { get }
    func giveAway() -> _ViewNode?
}
/// A view that goes on with its state, and with the elements it is shown by, where it stands in another arrangement than before.
struct KeptView<Content: View>: View {
    let place: KeptPlace
    /// Within one, another that comes is new: a page that is opened again begins anew.
    let arrangement: Int
    let content: Content
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { KeptNode(view, context) }
}

private final class KeptNode<Content: View>: _TypedNode<KeptView<Content>>, KeptHolder {
    private var content: _ViewNode?
    override init(_ view: KeptView<Content>, _ context: _NodeContext) {
        super.init(view, context)
        if let last = view.place.holder, last.arrangement != view.arrangement, let there = last.giveAway() {
            there.parent = self
            content = there
        }
        view.place.holder = self
        graph.evaluate(self)
    }
    var arrangement: Int { view.arrangement }
    func giveAway() -> _ViewNode? {
        defer { content = nil }
        return content
    }
    override var items: [LayoutItem] { content?.items ?? [] }
    override var pieces: [Piece] { own(content?.pieces ?? []) }
    override var children: [_ViewNode] { isMounted ? [content].compactMap { $0 } : [] }
    override func evaluate() {
        if let content, content.update(any: view.content, environment) { return }
        content?.unmount()
        content = Content._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment, depth: max(depth, KeptPlace.depth * (outerPlaces + 1))))
    }
    /// How many of these it is in: a split view may stand in the column of another.
    private var outerPlaces: Int {
        var count = 0, node = parent
        while let there = node {
            if there is any KeptHolder { count += 1 }
            node = there.parent
        }
        return count
    }
    /// The other arrangement may only be made with the layout, and take over then.
    override func unmount() {
        super.unmount()
        graph.afterUpdate { [self] in giveAway()?.unmount() }
    }
}
