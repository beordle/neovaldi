import Foundation

/// A view of several that are told apart: those of a `TabView` are its pages.
@MainActor protocol PageParts {
    typealias Parts = [(key: AnyHashable, view: any View)]
    /// Nothing where they are known only once there are nodes.
    var pageParts: Parts? { get }
}
extension Group: PageParts where Content: View { var pageParts: Parts? { [(0, content)] } }
extension Optional: PageParts where Wrapped: View { var pageParts: Parts? { map { [(0, $0)] } ?? [] } }
extension ForEach: PageParts where Content: View { var pageParts: Parts? { (data as? any PieceSource)?.isResolved == false ? nil : elements.map { ($0.key, $0.view()) } } }
extension AnyView: PageParts { var pageParts: Parts? { [(0, view)] } }
extension _ConditionalContent: PageParts where TrueContent: View, FalseContent: View {
    var pageParts: Parts? { switch storage { case .yes(let content): [(true, content)]; case .no(let content): [(false, content)] } }
}

/// The pages of a `TabView`, each in an environment that says whether it is the chosen one.
struct PagesView<Content: View>: View {
    let content: Content
    let selected: AnyHashable?
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { PagesNode(view, context) }

    /// What an item is chosen by.
    static func key(_ item: LayoutItem) -> AnyHashable { item.tag() ?? AnyHashable(ObjectIdentifier(item)) }
}
private final class PagesNode<Content: View>: _TypedNode<PagesView<Content>> {
    private var pages: [(key: AnyHashable, view: any View, node: _ViewNode)] = []
    override init(_ view: PagesView<Content>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { pages.flatMap(\.node.items) }
    override var pieces: [Piece] { pages.flatMap(\.node.pieces) }
    override var children: [_ViewNode] { pages.map(\.node) }

    private func parts(_ view: any View, _ path: [AnyHashable]) -> [(key: AnyHashable, view: any View)] {
        let inner: [(key: AnyHashable, view: any View)]
        if let many = view as? any ManyViews { inner = many.views.enumerated().map { (AnyHashable($0), $1) } } else if let parts = (view as? any PageParts)?.pageParts { inner = parts } else { return [(AnyHashable(path), view)] }
        return inner.flatMap { parts($0.view, path + [$0.key]) }
    }
    override func evaluate() {
        var hidden = environment
        hidden.isChosenPage = false
        var kept: [AnyHashable: _ViewNode] = [:]
        for page in pages { kept[page.key] = page.node }
        var next: [(key: AnyHashable, view: any View, node: _ViewNode)] = []
        for (key, view) in reading({ parts(view.content, []) }) {
            if let node = kept.removeValue(forKey: key) {
                // Which one is chosen is known only once all are there.
                if node.update(any: view, node.environment.isChosenPage ? environment : hidden) { next.append((key, view, node)); continue }
                node.unmount()
            }
            next.append((key, view, makeNode(view, _NodeContext(graph: graph, parent: self, environment: hidden))))
        }
        kept.values.forEach { $0.unmount() }
        pages = next
        let chosen = environment.isChosenPage ? pages.firstIndex { $0.node.items.contains { PagesView<Content>.key($0) == view.selected } } ?? pages.firstIndex { $0.node.items.first?.tabTraits.entry.isThere == true } ?? pages.firstIndex { !$0.node.items.isEmpty } : nil
        // First the page that goes is told, then the one that comes.
        for (index, page) in pages.enumerated() where index != chosen && page.node.environment.isChosenPage { _ = page.node.update(any: page.view, hidden) }
        if let chosen, !pages[chosen].node.environment.isChosenPage { _ = pages[chosen].node.update(any: pages[chosen].view, environment) }
    }
}

private enum IsChosenPageKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues { var isChosenPage: Bool { get { self[IsChosenPageKey.self] } set { self[IsChosenPageKey.self] = newValue } } }
