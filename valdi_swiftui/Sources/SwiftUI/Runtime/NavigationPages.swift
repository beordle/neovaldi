import Foundation

/// The pages of a navigation stack over each other, each under its bar.
struct BarredView<Content: View>: ContainerView {
    let content: Content
    let path: PathAccess
    let model: StackModel
    /// Its pages lead back to each other, and its first one to what the whole stack stands on.
    let outerBack: (() -> Void)?
    /// The field of a `searchable` around the stack.
    let search: SearchSlot?
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { BarredItem(node) }
}

private struct PageKey: Hashable { let index: Int; let value: AnyHashable }
/// What a page keeps while it is there.
@MainActor final class PageState {
    let page = SideView(), titleMenu = SideView(), titleField = SideView()
    /// Whether the large title has scrolled away under the bar.
    var isCollapsed = false
    var isRenaming = false
    /// What on it is sized by the page.
    let container: LayoutContainer
    init(_ graph: ViewGraph) { container = LayoutContainer(graph) }
    func unmount() { [page, titleMenu, titleField].forEach { $0.unmount() } }
}

@MainActor private final class BarredItem<Content: View>: LayoutItem {
    private struct Page {
        let item: LayoutItem
        let traits: BarTraits
        let mode: ToolbarTitleDisplayMode
        /// What takes this page away again, for the path: how many of its values.
        let leave: () -> Int
    }
    private unowned let node: ContainerNode<BarredView<Content>>
    private lazy var content = OverlapItem(graph) { [unowned node] in node.content.items }
    private var kept: [AnyHashable: SideView] = [:]
    private var states: [ObjectIdentifier: PageState] = [:]
    private var known: (generation: Int, pages: [Page])?
    private var lastCount: Int?
    /// How far the finger has moved the page in front, while it does.
    private var drag: CGFloat?
    private var width: CGFloat = 0

    init(_ node: ContainerNode<BarredView<Content>>) {
        self.node = node
        super.init(node.graph)
        content.node = node
    }

    override func unmount() {
        kept.values.forEach { $0.unmount() }
        states.values.forEach { $0.unmount() }
        (kept, states, known) = ([:], [:], nil)
    }

    private struct Missing: View {
        var body: some View { Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(Color.secondary) }
    }
    private var pages: [Page] {
        if let known, known.generation == graph.layoutGeneration { return known.pages }
        let model = node.view.model, path = node.view.path
        (model.item, model.path) = (self, path)
        // Links whose values the path has lost took their pages along.
        for lost in model.pushed.filter({ $0.depth > path.values.count }) { model.pushed.removeAll { $0.id == lost.id }; node.afterUpdate(lost.gone) }
        var pages: [Page] = [], used: Set<AnyHashable> = []
        func add(_ item: LayoutItem, _ leave: @escaping () -> Int) {
            let traits = item.barTraits
            pages.append(Page(item: item, traits: traits, mode: traits.mode ?? pages.last?.mode ?? .large, leave: leave))
            if let next = traits.next { add(next.page, { next.back(); return 0 }) }
        }
        func show(_ key: AnyHashable, _ token: AnyHashable, _ make: () -> any View, _ leave: @escaping () -> Int) {
            used.insert(key)
            let side = kept[key] ?? SideView()
            kept[key] = side
            let index = pages.count, back = { [unowned self] in goBack(to: index - 1) }
            add(side.item(AnyView(anyView: make()).modifier(PageScope()).modifier(PageEnvironment(back: back)).id(key), .center, node, token: token), leave)
        }
        func links(_ depth: Int) {
            for pushed in model.pushed where pushed.depth == depth {
                show(AnyHashable(pushed.id), AnyHashable([pushed.version, pages.count]), { pushed.view }) { [unowned model] in
                    model.pushed.removeAll { $0.id == pushed.id }
                    pushed.gone()
                    return 0
                }
            }
        }
        add(content) { 0 }
        links(0)
        for (index, value) in path.values.enumerated() {
            // The one that is declared nearest to the root counts.
            var found: (view: any View, owner: _ViewNode)?
            for destination in pages.flatMap(\.traits.destinations) { if let view = destination.make(value) { found = (view, destination.owner); break } }
            let token = [found.map { AnyHashable(ObjectIdentifier($0.owner)) }, found.map { AnyHashable($0.owner.evaluations) }, AnyHashable(pages.count)]
            show(AnyHashable(PageKey(index: index, value: AnyHashable(value))), AnyHashable(token), { found?.view ?? Missing() }) { 1 }
            links(index + 1)
        }
        for (key, side) in kept where !used.contains(key) {
            side.unmount()
            kept[key] = nil
        }
        // Making the views may have counted the layout on.
        known = (graph.layoutGeneration, pages)
        let destinations = pages.flatMap(\.traits.destinations)
        model.make = { value in destinations.lazy.compactMap { $0.make(value) }.first }
        return pages
    }
    /// Leaves all pages over this one.
    private func goBack(to index: Int) {
        let pages = pages
        guard index + 1 < pages.count, index >= 0 else { return }
        withAnimation(.push) {
            let values = pages[(index + 1)...].reversed().reduce(0) { $0 + $1.leave() }
            if values > 0 { node.view.path.removeLast(values) }
        }
        graph.invalidateLayout()
        graph.backend.requestUpdate()
    }

    override var barTraits: BarTraits {
        // What is around it, a bar of tabs, asks the page that shows.
        var traits = BarTraits()
        traits.hidesTabBar = pages.last?.traits.hidesTabBar
        traits.looks[.tab] = pages.last?.traits.looks[.tab]
        traits.isStack = true
        return traits
    }
    private func bar(_ page: Page, _ index: Int) -> NavigationBar {
        let state = states[ObjectIdentifier(page.item)] ?? PageState(graph)
        (page.item.bare as? OverlapItem)?.node?.container = state.container
        states[ObjectIdentifier(page.item)] = state
        let back: (() -> Void)? = page.traits.hidesBack == true || page.traits.isStack ? nil : index > 0 ? { [unowned self] in goBack(to: index - 1) } : node.view.outerBack
        var traits = page.traits
        if index == 0, traits.search == nil { traits.search = node.view.search?.read?() }
        return NavigationBar(page: page.item, traits: traits, mode: page.mode, state: state, back: back, node: node)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let bar = bar(pages[0], 0), bars = bar.top + bar.bottom
        let inside = content.measure(ProposedViewSize(width: proposal.width, height: proposal.height.map { max($0 - bars, 0) }))
        return CGSize(width: proposal.width ?? inside.width, height: proposal.height ?? inside.height + bars)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let pages = pages, background = Color.background.resolved(in: node.environment).css
        if let lastCount, lastCount != pages.count, graph.animateUnlessSet(.push) { graph.layOutAgain() }
        if lastCount != pages.count { drag = nil }
        lastCount = pages.count
        states = states.filter { state in
            if pages.contains(where: { ObjectIdentifier($0.item) == state.key }) { return true }
            state.value.unmount()
            return false
        }
        // A page covers the one before it, with what lies beside the safe area where the stack touches that.
        var whole = frame
        if let safe = pass.safeArea {
            let left = frame.minX <= safe.inner.minX + 0.5 ? min(frame.minX, safe.outer.minX) : frame.minX, right = frame.maxX >= safe.inner.maxX - 0.5 ? max(frame.maxX, safe.outer.maxX) : frame.maxX
            let top = frame.minY <= safe.inner.minY + 0.5 ? min(frame.minY, safe.outer.minY) : frame.minY, bottom = frame.maxY >= safe.inner.maxY - 0.5 ? max(frame.maxY, safe.outer.maxY) : frame.maxY
            whole = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }
        let inside = frame.offsetBy(dx: -whole.minX, dy: -whole.minY)
        width = whole.width
        for (index, page) in pages.enumerated() {
            let isLast = index == pages.count - 1
            var attributes: [String: AttributeValue] = [:]
            if index > 0 { attributes["background"] = .string(background) }
            if let drag, isLast { attributes["translationX"] = .number(Double(drag)) }
            if !isLast {
                // It lies a little to the left, and comes back as the one over it goes.
                let shown = index == pages.count - 2 ? (drag ?? 0) / max(width, 1) : 0
                attributes["translationX"] = .number(-0.3 * Double(width) * Double(1 - shown))
                attributes["accessibilityNavigation"] = .string("ignored")
            }
            var handlers: [String: Element.Handler] = [:]
            if index > 0 { handlers["onTap"] = { _ in } }
            let canSwipe = isLast && page.traits.hidesBack != true && (index > 0 || node.view.outerBack != nil && !page.traits.isStack)
            if canSwipe, index > 0 { handlers["onDrag"] = { [unowned self] in swipe($0) } }
            pass.add(page.item.elementID("page"), "view", whole, attributes, handlers: handlers, entering: index > 0 ? ["translationX": .number(Double(whole.width))] : [:],
                     leaving: isLast && index > 0 ? Element.Leaving(attributes: ["translationX": .number(Double(whole.width))], animation: .push, owner: (page.item.bare as? OverlapItem)?.node ?? node) : nil) {
                bar(page, index).show(inside, &$0)
                // Some views are only made, or chosen, once their place is known.
                if !page.item.barTraits.hasSameBar(as: page.traits) { graph.layOutAgain() }
            }
        }
    }
    /// The page follows a finger that moves to the right, wherever it lies on it.
    private func swipe(_ event: ElementEvent) {
        let x = CGFloat(event.number("deltaX")), y = CGFloat(event.number("deltaY"))
        if event.state == 0 || drag == nil, event.state != 2 {
            guard event.state == 0, x > abs(y) else { return }
        }
        guard drag != nil || event.state != 2 else { return }
        if event.state != 2 {
            drag = max(x, 0)
            return graph.invalidatePlaces()
        }
        let isGoing = x + CGFloat(event.number("velocityX")) * 0.15 > width / 2
        drag = nil
        if isGoing { goBack(to: pages.count - 2) } else { graph.moveLayout(.push) }
    }
}
