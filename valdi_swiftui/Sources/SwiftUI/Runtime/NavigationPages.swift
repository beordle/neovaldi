import Foundation

/// The pages of a navigation stack over each other, each under its bar.
struct BarredView: ContainerView {
    let content: StackPage
    let path: PathAccess
    let model: StackModel
    /// Its pages lead back to each other, and its first one to what the whole stack stands on.
    let outerBack: (() -> Void)?
    /// Or to the list of tabs that its tab is in, as long as it is there.
    let more: MoreLink?
    /// The field of a `searchable` around the stack.
    let search: SearchSlot?
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { BarredItem(node) }
}

/// The view of one page.
struct StackPage: View {
    let view: any View
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { PageNode(view, context) }
}
/// It is the stack that shows a page, whichever view brought it. One that another page covers has disappeared, though it is still drawn.
private final class PageNode: _TypedNode<StackPage> {
    private var content: _ViewNode!
    private(set) weak var stack: _ViewNode?
    override init(_ view: StackPage, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { content.items }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override var isWhole: Bool { true }
    override func evaluate() {
        if let content, content.update(any: view.view, environment) { return }
        content?.unmount()
        content = makeNode(view.view, _NodeContext(graph: graph, parent: self, environment: environment))
    }
    func lies(in stack: _ViewNode, isCovered: Bool) {
        self.stack = stack
        (isPart, stand) = (true, isCovered ? nil : stack)
    }
}
extension _ViewNode {
    /// Whether it shows but for the pages that lie over its own: what it presents comes all the same.
    var isInPlace: Bool {
        var node: _ViewNode? = self
        while let here = node {
            guard here.isMounted, !here.isLeftOut else { return false }
            if here.isPresented { return true }
            guard let around = here.isPart ? (here as? PageNode)?.stack ?? here.stand : here.parent else { return !here.isPart }
            node = around
        }
        return true
    }
}

private struct PageKey: Hashable { let index: Int; let value: AnyHashable }
/// What a page keeps while it is there.
@MainActor final class PageState {
    let page = SideView(), overflow = SideView(), titleMenu = SideView(), titleField = SideView(), ground = SideView()
    /// Whether the large title has scrolled away under the bar.
    var isCollapsed = false
    var isRenaming = false
    /// What on it is sized by the page.
    let container: LayoutContainer
    init(_ graph: ViewGraph) { container = LayoutContainer(graph) }
    func unmount() { [page, overflow, titleMenu, titleField, ground].forEach { $0.unmount() } }
}

@MainActor private final class BarredItem: LayoutItem, StackPages {
    private struct Page {
        let item: LayoutItem
        let node: PageNode?
        let traits: BarTraits
        let mode: ToolbarTitleDisplayMode
        let origin: Origin
        /// What keeps it, where the stack does that itself.
        let side: SideView?
    }
    private enum Origin {
        case root
        case value(AnyHashable, index: Int)
        case link(LinkPlace)
        /// A view on the page before brought it, and can take it away.
        case view(back: () -> Void)
    }
    private unowned let node: ContainerNode<BarredView>
    private lazy var content = OverlapItem(graph) { [unowned node] in node.content.items }
    private var kept: [AnyHashable: SideView] = [:]
    private var states: [ObjectIdentifier: PageState] = [:]
    private var known: (generation: Int, pages: [Page])?
    private var lastCount: Int?, lastAnimation = Animation.push
    /// How far the finger has moved the page in front, while it does.
    private var drag: CGFloat?
    /// And one that grew out of a view.
    private var pull: ZoomPull?
    private var finger = PageDrag()
    /// The page that lies in front: what a finger does to it is not done to the next.
    private weak var front: AnyObject?
    private var isMirrored = false
    private var extent = CGSize.zero
    private var width: CGFloat { extent.width }

    init(_ node: ContainerNode<BarredView>) {
        self.node = node
        super.init(node.graph)
        content.node = node
    }

    override func unmount() {
        kept.values.forEach { $0.unmount() }
        states.values.forEach { $0.unmount() }
        graph.zooms.open([], by: self)
        (kept, states, known) = ([:], [:], nil)
        // Their views may know the stack in turn.
        node.view.model.pushed = []
    }

    private struct Missing: View {
        var body: some View { Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(Color.secondary) }
    }
    private var pages: [Page] {
        if let known, known.generation == graph.layoutGeneration { return known.pages }
        let model = node.view.model
        model.item = self
        // Links whose values the path has lost took their pages along.
        for lost in model.pushed.filter({ $0.depth > path.values.count }) { model.pushed.removeAll { $0.place === lost.place }; node.afterUpdate(lost.gone) }
        var pages: [Page] = [], used: Set<AnyHashable> = []
        func add(_ item: LayoutItem, _ page: _ViewNode?, _ origin: Origin, _ side: SideView? = nil) {
            let traits = item.barTraits
            pages.append(Page(item: item, node: page as? PageNode, traits: traits, mode: traits.mode ?? pages.last?.mode ?? .large, origin: origin, side: side))
            if let next = traits.next { add(next.page, (next.page as? OverlapItem)?.node, .view(back: next.back)) }
        }
        func show(_ key: AnyHashable, _ token: AnyHashable, _ make: () -> any View, _ origin: Origin) {
            used.insert(key)
            let side = kept[key] ?? SideView()
            kept[key] = side
            // The page may ask for it when it has long gone, and another one lies where it was.
            let back = { [weak self, weak side] in
                guard let self, let side, let index = self.known?.pages.firstIndex(where: { $0.side === side }) else { return }
                self.leave(index)
            }
            let item = side.item(StackPage(view: AnyView(anyView: make()).modifier(SidebarToggleModifier()).modifier(PageScope()).modifier(PageEnvironment(back: back)).id(key)), .center, node, token: token)
            add(item, (item as? OverlapItem)?.node, origin, side)
        }
        func links(_ depth: Int) {
            for pushed in model.pushed where pushed.depth == depth { show(AnyHashable(pushed.place), AnyHashable(pushed.version), { pushed.view }, .link(pushed.place)) }
        }
        add(content, node.content, .root)
        links(0)
        for (index, value) in path.values.enumerated() {
            // The one that is declared nearest to the root counts.
            var found: (view: any View, owner: _ViewNode)?
            for destination in pages.flatMap(\.traits.destinations) { if let view = destination.make(value) { found = (view, destination.owner); break } }
            let token = [found.map { AnyHashable(ObjectIdentifier($0.owner)) }, found.map { AnyHashable($0.owner.evaluations) }], value = AnyHashable(value)
            show(AnyHashable(PageKey(index: index, value: value)), AnyHashable(token), { found?.view ?? Missing() }, .value(value, index: index))
            links(index + 1)
        }
        for (key, side) in kept where !used.contains(key) {
            side.unmount()
            kept[key] = nil
        }
        // Making the views may have counted the layout on.
        known = (graph.layoutGeneration, pages)
        return pages
    }
    var path: PathAccess { node.view.path }
    func page(of value: Any) -> (any View)? { (known?.pages ?? []).lazy.flatMap(\.traits.destinations).compactMap { $0.make(value) }.first }

    /// Leaves a page and all that lie over it. What was asked for before may not be laid out yet: one that has gone is not left again.
    private func leave(_ index: Int) {
        guard let pages = known?.pages, pages.indices.contains(index), isThere(pages[index]) else { return }
        let model = node.view.model
        withAnimation(animation(pages.last)) {
            var first: Int?
            for page in pages[index...].reversed() {
                switch page.origin {
                case .root: break
                case .value(_, let index): first = index
                case .link(let place): model.leave(place)
                case .view(let back): back()
                }
            }
            if let first { path.cut(to: first) }
        }
        model.changed()
    }
    private func transition(_ page: Page?) -> _NavigationTransitionKind.Kind { page?.traits.transition?.kind(in: node.environment) ?? .automatic }
    private func animation(_ page: Page?) -> Animation { if case .zoom = transition(page) { ZoomFlight.animation } else { .push } }
    private func isThere(_ page: Page) -> Bool {
        switch page.origin {
        case .root: return false
        case .value(let value, let index):
            let now = path.now()
            return now.indices.contains(index) && AnyHashable(now[index]) == value
        case .link(let place): return node.view.model.isPushed(place)
        case .view: return true
        }
    }

    override var barTraits: BarTraits {
        // What is around it, a bar of tabs, asks the page that shows.
        var traits = BarTraits()
        traits.hidesTabBar = pages.last?.traits.hidesTabBar
        traits.looks[.tab] = pages.last?.traits.looks[.tab]
        // And a column how wide the page wants it.
        traits.columnWidth = pages.last?.traits.columnWidth ?? pages.first?.traits.columnWidth
        // A split view asks whether there is to be a button for its sidebar.
        if pages.contains(where: { $0.traits.removed.contains(.sidebarToggle) }) { traits.removed = [.sidebarToggle] }
        traits.isStack = true
        return traits
    }
    /// The page that shows is asked first, and those under it for what that leaves open.
    override var presentationTraits: PresentationTraits { pages.reversed().reduce(PresentationTraits()) { traits, page in
        // How a page comes is said to the stack.
        var own = page.item.presentationTraits
        own.transition = nil
        return traits.over(own)
    } }
    private var outerBack: (() -> Void)? { node.view.outerBack ?? node.view.more?.back }
    private func bar(_ page: Page, _ index: Int, _ inspector: InspectorColumn? = nil) -> NavigationBar {
        let state = states[ObjectIdentifier(page.item)] ?? PageState(graph)
        (page.item.bare as? OverlapItem)?.node?.container = state.container
        states[ObjectIdentifier(page.item)] = state
        let back: (() -> Void)? = page.traits.hidesBack == true || page.traits.isStack ? nil : index > 0 ? { [weak self] in self?.leave(index) } : outerBack
        var traits = page.traits
        if index == 0, traits.search == nil { traits.search = node.view.search?.read?() }
        if var beside = inspector?.barTraits {
            let items = traits.items + beside.items
            beside.fill(from: traits)
            beside.items = items
            traits = beside
        }
        return NavigationBar(page: page.item, traits: traits, mode: page.mode, state: state, back: back, node: node)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let bar = bar(pages[0], 0), bars = bar.top + bar.bottom
        let inside = content.measure(ProposedViewSize(width: proposal.width, height: proposal.height.map { max($0 - bars, 0) }))
        return CGSize(width: proposal.width ?? inside.width, height: proposal.height ?? inside.height + bars)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let pages = pages, background = Color.background.resolved(in: node.environment).css
        // On glass no page covers another: the one below fades away instead.
        let isOnGlass = node.environment.isInGlassColumn
        if let lastCount, lastCount != pages.count, graph.animateUnlessSet(lastCount < pages.count ? animation(pages.last) : lastAnimation) { graph.layOutAgain() }
        isMirrored = pass.window.isMirrored
        let front: AnyObject = pages[pages.count - 1].node ?? pages[pages.count - 1].item
        if lastCount != pages.count || self.front !== front {
            self.front = front
            (drag, pull) = (nil, nil)
            finger.stop()
        }
        (lastCount, lastAnimation) = (pages.count, animation(pages.last))
        // What a page has grown out of is not seen meanwhile. Told before those are drawn.
        let keys = Set(pages.dropFirst().compactMap { if case .zoom(let key) = transition($0) { key } else { nil } })
        if graph.zooms.open(keys, by: self) { graph.layOutAgain() }
        states = states.filter { state in
            if pages.contains(where: { ObjectIdentifier($0.item) == state.key }) { return true }
            state.value.unmount()
            return false
        }
        let around = pass.safeArea, hasInspector = pass.inspector != nil, inspector = pass.inspector?.column, all = frame
        var frame = frame
        pass.inspector = nil
        let besides = inspector?.part(&frame, &pass) ?? 0
        if let inspector {
            // Below the pages, over which their bars go on.
            let top = bar(pages[pages.count - 1], pages.count - 1, inspector).inspectorTop
            inspector.render(CGRect(x: frame.maxX, y: all.minY + top, width: besides, height: max(all.height - top, 0)), around: around, isUnderBar: top > 0, &pass)
        }
        defer { pass.safeArea = around }
        defer { inspector?.drawLine(at: frame.maxX, frame, around: around, &pass) }
        // A page covers the one before it, with what lies beside the safe area where the stack touches that.
        var whole = frame
        if let safe = pass.safeArea {
            let left = frame.minX <= safe.inner.minX + 0.5 ? min(frame.minX, safe.outer.minX) : frame.minX, right = frame.maxX >= safe.inner.maxX - 0.5 ? max(frame.maxX, safe.outer.maxX) : frame.maxX
            let top = frame.minY <= safe.inner.minY + 0.5 ? min(frame.minY, safe.outer.minY) : frame.minY, bottom = frame.maxY >= safe.inner.maxY - 0.5 ? max(frame.maxY, safe.outer.maxY) : frame.maxY
            whole = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }
        let inside = frame.offsetBy(dx: -whole.minX, dy: -whole.minY)
        extent = whole.size
        for (index, page) in pages.enumerated() {
            let isLast = index == pages.count - 1
            // The one below has come back as soon as a finger pulls the last one aside.
            page.node?.lies(in: node, isCovered: !isLast && (drag == nil && pull == nil || index < pages.count - 2))
            var attributes: [String: AttributeValue] = [:]
            if index > 0, !isOnGlass { attributes["background"] = .string(background) }
            if let drag, isLast { attributes["translationX"] = .number(Double(drag)) }
            if !isLast, case .automatic = transition(pages[index + 1]) {
                // It lies a little to the left, and comes back as the one over it goes.
                let shown = index == pages.count - 2 ? (drag ?? 0) / max(width, 1) : 0
                attributes["translationX"] = .number(-0.3 * Double(width) * Double(1 - shown))
                if isOnGlass { attributes["opacity"] = .number(Double(shown)) }
            } else if !isLast, isOnGlass { attributes["opacity"] = .number(index == pages.count - 2 && (drag != nil || pull != nil) ? 1 : 0) }
            if !isLast { attributes["accessibilityNavigation"] = .string("ignored") }
            var handlers: [String: Element.Handler] = [:]
            if index > 0 { handlers["onTap"] = { _ in } }
            let canSwipe = isLast && page.traits.hidesBack != true && (index > 0 || outerBack != nil && !page.traits.isStack)
            if canSwipe, index > 0 { handlers["onDrag"] = { [weak self] in self?.swipe($0) } }
            // Where its bar goes on over a column beside it, only the rest of it lies on the page below.
            var place = whole, room: NavigationBar.Room?
            if hasInspector {
                let ground = attributes.removeValue(forKey: "background").map { ["background": $0] } ?? [:]
                room = NavigationBar.Room(frame: CGRect(origin: .zero, size: whole.size), attributes: ground, handlers: handlers)
                (handlers, place.size.width) = ([:], whole.width + besides)
            }
            func content(_ shown: inout RenderPass) {
                bar(page, index, inspector).show(inside, besides: besides, in: room, &shown) { [states] shown in
                    guard let (view, owner) = page.traits.ground, let ground = states[ObjectIdentifier(page.item)]?.ground else { return }
                    // To the edges of the window, under all that is on the page.
                    let safe = shown.safeArea
                    shown.safeArea = nil
                    ground.item(view, .center, owner).render(CGRect(origin: .zero, size: whole.size), ProposedViewSize(whole.size), &shown)
                    shown.safeArea = safe
                }
                if !isLast { for index in shown.elements.indices { shown.elements[index].giveUpFocus() } }
                // Some views are only made, or chosen, once their place is known.
                if !page.item.barTraits.hasSameBar(as: page.traits) { graph.layOutAgain() }
            }
            switch index > 0 ? transition(page) : .automatic {
            case .zoom(let key):
                // Nothing is seen beside it at rest: what fills it fades with it.
                let ground = attributes.removeValue(forKey: "background").map { ["background": $0] } ?? [:]
                pass.addZoomed(page.item, place, key, isLast ? pull : nil, attributes, ground: ground, handlers: handlers, owner: page.node ?? node, content)
            case let kind:
                let away: [String: AttributeValue] = if case .crossFade = kind { ["opacity": .number(0)] } else { ["translationX": .number(Double(whole.width))] }
                pass.add(page.item.elementID("page"), "view", place, attributes, handlers: handlers, entering: index > 0 ? away : [:],
                         leaving: isLast && index > 0 ? Element.Leaving(attributes: away, animation: .push, owner: page.node ?? node) : nil, children: content)
            }
            pass.elements[pass.elements.count - 1].isBehind = !isLast
        }
    }
    /// The page follows a finger that moves to the right, wherever it lies on it.
    private func swipe(_ event: ElementEvent) {
        if case .zoom = transition(known?.pages.last) {
            let (next, ends, goes) = ZoomPull.after(event, pull, &finger, extent, isMirrored: isMirrored)
            guard next != pull else { return }
            pull = next
            // It goes from where it was drawn last: where the finger has let go of it.
            if goes { return leave((known?.pages.count ?? 0) - 1) }
            return ends ? graph.moveLayout(ZoomFlight.animation) : graph.invalidatePlaces()
        }
        guard let way = finger.follow(event, isWanted: { $0 > abs($1) }) else { return }
        if event.state != 2 {
            drag = max(way.x, 0)
            return graph.invalidatePlaces()
        }
        drag = nil
        if way.endX > width / 2 { leave((known?.pages.count ?? 0) - 1) } else { graph.moveLayout(.push) }
    }
}
extension Element {
    /// The keyboard does not stay with a field that is covered.
    fileprivate mutating func giveUpFocus() {
        if attributes["focused"] == .bool(true) { attributes["focused"] = .bool(false) }
        for index in children.indices { children[index].giveUpFocus() }
    }
}
