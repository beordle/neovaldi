import Foundation

/// What a page of a `TabView` says about its tab.
@MainActor struct TabTraits {
    enum Look: Hashable { case chosen, usual, chosenIcon, icon }
    /// Its label in one of the looks, in the colors that the bar is to have. While the tabs are edited it can be moved to another place, and another before it.
    var label: ((_ look: Look, _ scheme: ColorScheme, _ edit: TabMove?) -> LayoutItem)?
    var entry = _TabEntry(label: EmptyView())
    /// Its title as a word, for where the label is not drawn.
    var name: String?
    /// Another one each time that something else may be said of it.
    var stamp = 0
    var isSearch: Bool { entry.role?.isSearch == true }
}
struct TabItemModifier: PrimitiveModifier {
    nonisolated(unsafe) var entry: _TabEntry
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { TabItemItem(self, inner, node) }
}
@MainActor private final class TabItemItem: ModifierItem<TabItemModifier> {
    private let side = SideView()
    override var tabTraits: TabTraits {
        var entry = modifier.entry
        entry.badge = entry.badge ?? inner.tabTraits.entry.badge
        return TabTraits(label: { [unowned self] look, scheme, edit in
            let color = look == .chosen || look == .chosenIcon ? AnyShapeStyle(ChosenTabStyle()) : AnyShapeStyle(Color.primary), hasTitle = look == .chosen || look == .usual
            let label = TabLabelView(label: AnyView(modifier.entry.label), hasTitle: hasTitle).foregroundStyle(color)
            let view = if let edit { edit.dress(AnyView(label.frame(maxWidth: .infinity, maxHeight: .infinity))) } else { modifier.entry.dressings.reduce(AnyView(label)) { $1($0, false) } }
            return side.item(view.environment(\.isEnabled, true).environment(\.colorScheme, scheme), .center, node, token: [AnyHashable(look), AnyHashable(scheme), AnyHashable(edit?.id)])
        }, entry: entry, name: (entry.label as? DefaultTabLabel)?.name(node.environment) ?? plainText(of: entry.label, in: node.environment)?.text, stamp: node.evaluations)
    }
    override func unmount() { side.unmount() }
}
/// The badge of a page that stands beside its `tabItem`.
struct TabBadgeModifier: PrimitiveModifier {
    let text: String?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { TabBadgeItem(self, inner, node) }
}
@MainActor private final class TabBadgeItem: ModifierItem<TabBadgeModifier> {
    override var tabTraits: TabTraits {
        var traits = inner.tabTraits
        traits.entry.badge = modifier.text
        return traits
    }
}
/// The tint, a little lighter on the dark glass of the bar.
private struct ChosenTabStyle: ShapeStyle {
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        let tint = TintShapeStyle()._resolve(in: environment)
        guard environment.colorScheme == .dark, case .color(let color) = tint.paint else { return tint }
        return _ResolvedStyle(paint: .color(color.mixed(with: Color.RGBA(red: 1, green: 1, blue: 1, opacity: color.opacity), by: 0.12)))
    }
}
/// A label, or an image and a text that stand in a `tabItem` by themselves.
private struct TabLabelView: View {
    let label: AnyView
    let hasTitle: Bool
    static var icon: Font { .system(size: 22.8, weight: .medium) }
    static var title: Font { .system(size: 10, weight: .medium) }
    var body: some View {
        VStack(spacing: 1.8) {
            Pick(texts: false, content: label.labelStyle(TabLabelStyle(hasTitle: hasTitle)).font(Self.icon)).symbolVariant(.fill)
            if hasTitle { Pick(texts: true, content: label.font(Self.title).lineLimit(1)) }
        }
    }
    private struct Pick<Content: View>: ContainerView {
        let texts: Bool
        let content: Content
        var body: Never { fatalError() }
        static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { OverlapItem(node.graph, .center) { [unowned node] in node.content.items.filter { $0.isText == node.view.texts } } }
    }
}
private struct TabLabelStyle: LabelStyle {
    let hasTitle: Bool
    func makeBody(configuration: Configuration) -> some View {
        // The titles are on one line, however high their icons are.
        VStack(spacing: 1.8) {
            configuration.icon.font(TabLabelView.icon).symbolVariant(.fill).frame(height: 27)
            if hasTitle { configuration.title.font(TabLabelView.title).lineLimit(1) }
        }
    }
}

/// Whether a bar is small, and what makes it so. Known to the pages that scroll.
@MainActor final class TabBarState {
    var direction = 0
    fileprivate(set) var isSmall = false
    fileprivate var changed: (() -> Void)?
    private var way: CGFloat = 0
    /// How far a finger moves a page before the bar follows.
    private static let least: CGFloat = 24
    func scrolled(from last: CGFloat, to next: CGFloat, most: CGFloat) {
        guard next >= 0, next <= most else { return }
        let step = next - last
        way = way * step < 0 ? step : way + step
        let wants = next <= 0 ? false : way > Self.least ? direction > 0 : way < -Self.least ? direction < 0 : isSmall
        set(wants)
    }
    fileprivate func set(_ isSmall: Bool) {
        guard isSmall != self.isSmall else { return }
        self.isSmall = isSmall
        way = 0
        changed?()
    }
}
@MainActor final class TabBarHolder { lazy var bar = TabBarState(); var before: AnyHashable?; nonisolated init() {} }

struct TabStack<Content: View>: ContainerView {
    let selected: AnyHashable?
    let select: (AnyHashable) -> Void
    let bar: TabBarState
    /// Where the tabs can stand in a sidebar.
    let sidebar: TabSidebarEdge?
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { TabStackItem(node) }
}
@MainActor private final class TabStackItem<Content: View>: LayoutItem {
    private let height: CGFloat = 62, margin: CGFloat = 21, each: CGFloat = 92, inset: CGFloat = 4, gap: CGFloat = 8, small: CGFloat = 48
    /// How far the pane behind the chosen tab reaches over its neighbors.
    private let reach: CGFloat = 6.67
    private unowned let node: ContainerNode<TabStack<Content>>
    private let accessory = SideView(), sidebar = SideView(), sidebarButton = SideView()
    /// Whether the sidebar was there: it is made when it is asked for, and stays.
    private var hadSidebar = false
    /// The page that searched last had a field where the bar is, and the tab that was left for it.
    private var fieldTakesBar = false, last: AnyHashable?
    init(_ node: ContainerNode<TabStack<Content>>) {
        self.node = node
        super.init(node.graph)
        node.container = container
        node.view.bar.changed = { [weak self] in
            guard let graph = self?.graph else { return }
            graph.moveLayout(.snappy(duration: 0.35))
        }
    }
    private lazy var container = LayoutContainer(graph)
    override func unmount() { accessory.unmount(); sidebar.unmount(); sidebarButton.unmount() }
    private var all: [LayoutItem] { node.content.items }
    private func key(_ item: LayoutItem) -> AnyHashable { PagesView<Content>.key(item) }
    private var chosen: LayoutItem? { all.first { key($0) == node.view.selected } ?? all.first { $0.tabTraits.entry.isThere } ?? all.first }
    override var barTraits: BarTraits { BarTraits() }
    override var presentationTraits: PresentationTraits { chosen?.presentationTraits ?? PresentationTraits() }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions(by: chosen?.measure(proposal) ?? .zero) }

    private func tab(_ item: LayoutItem) -> TabArrangement.Tab { TabArrangement.Tab(id: key(item), traits: item.tabTraits) }
    override func render(_ whole: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard let chosen else { return }
        let edge = node.view.sidebar, isEditing = edge?.isEditing == true
        let arrangement = TabArrangement(edge == nil ? [] : all.map(tab), edge?.customization)
        let width = edge.map { showSidebar($0, arrangement, whole, chosen, &pass, isBehind: true) } ?? 0, isOver = node.environment.isWindowTall
        let frame = whole.inside(EdgeInsets(top: 0, leading: isOver ? 0 : width, bottom: 0, trailing: 0))
        showPage(chosen, frame, under: isOver ? width : 0, edge, arrangement, isEditing, &pass)
        if let edge { _ = showSidebar(edge, arrangement, whole, chosen, &pass, isBehind: false) }
    }
    /// How wide it is. It lies over the page, which begins beside it but where the window is higher than wide.
    private func showSidebar(_ edge: TabSidebarEdge, _ arrangement: TabArrangement, _ frame: CGRect, _ chosen: LayoutItem, _ pass: inout RenderPass, isBehind: Bool) -> CGFloat {
        guard edge.isShown || hadSidebar else { return 0 }
        hadSidebar = true
        let selected = key(chosen)
        if isBehind {
            var token = all.flatMap { [AnyHashable($0.tabTraits.stamp), key($0)] }
            token += [AnyHashable(selected), AnyHashable(edge.isEditing)]
            let view = SplitColumn(width: 320, isGlass: true, isShown: edge.isShown) {
                TabSidebar(arrangement: arrangement, selected: selected, select: { [weak self] in self?.choose($0) }, edge: edge)
                    .environment(\.sidebarToggle, SidebarToggle(isAtEnd: true, column: column, toggle: { [weak self] in self?.node.view.sidebar?.show(false) })).environment(\.tabSidebar, TabSidebarSettings())
            }
            return sidebar.item(view, .topLeading, node, token: token).measure(ProposedViewSize(width: nil, height: frame.height)).width
        }
        guard let item = sidebar.parts.first else { return 0 }
        if edge.isShown, node.environment.isWindowTall {
            pass.add(elementID("away"), "view", pass.safeArea?.outer ?? frame, ["accessibilityNavigation": .string("ignored")], handlers: ["onTap": { [unowned self] _ in node.view.sidebar?.show(false) }])
        }
        let offered = ProposedViewSize(width: nil, height: frame.height), size = item.measure(offered)
        item.render(CGRect(origin: frame.origin, size: size), offered, &pass)
        return 0
    }
    private let column = SidebarColumn()
    /// Where a tab goes that is let go of over this one, while the tabs are edited.
    private func move(_ item: LayoutItem) -> TabMove {
        let settings = tab(item).settings, id = settings.behavior(inSidebar: false).canMove ? settings.id : nil
        return TabMove(id: id) { [weak self] moved in
            guard let self, let customization = node.view.sidebar?.settings.customization else { return }
            withAnimation(.snappy(duration: 0.3)) { customization.wrappedValue = TabArrangement(self.all.map { self.tab($0) }, customization.wrappedValue).puttingIntoBar(moved.id, before: id) }
        }
    }

    /// `covered` is how much of the frame's beginning lies under the sidebar.
    private func showPage(_ chosen: LayoutItem, _ frame: CGRect, under covered: CGFloat, _ edge: TabSidebarEdge?, _ arrangement: TabArrangement, _ isEditing: Bool, _ pass: inout RenderPass) {
        let hasBar = edge?.isShown != true || isEditing
        let items: [LayoutItem] = if edge == nil { all.filter { $0.tabTraits.entry.isThere } } else { arrangement.bar.compactMap { tab in all.first { key($0) == tab.id } } }
        let pages = node.content.pieces.flat
        node.note(pages.map(\.node), shown: pages.filter { $0.item === chosen }.map(\.node))
        let look = chosen.barTraits.looks[.tab]
        var environment = node.environment
        environment.colorScheme = look?.colorScheme ?? environment.colorScheme
        let isAbove = environment.horizontalSizeClass == .regular, searches = !isAbove && chosen.tabTraits.isSearch
        // From the edge of what can be seen of the window: the bar lies partly beside the safe area.
        let window = pass.safeArea?.outer ?? frame, end = isAbove ? max(window.minY, frame.minY - margin / 2) : max(window.maxY - graph.coveredBottom, frame.maxY) - margin
        let extra = environment.tabAccessory == nil ? 0 : small + gap
        func show(_ takesBar: Bool) -> CGFloat {
            let taken = takesBar || !hasBar || chosen.barTraits.hidesTabBar == true && !isEditing ? 0 : isAbove ? height + margin / 2 : max(frame.maxY - end + height, 0), low = taken == 0 && hasBar ? 0 : extra
            let room = CGRect(x: frame.minX, y: frame.minY + (isAbove ? taken : 0), width: frame.width, height: max(frame.height - taken - low, 0))
            let offered = ProposedViewSize(room.size), size = chosen.measure(offered), around = pass.safeArea
            container.size = room.size
            // The bar floats: a page's background goes on behind it.
            var blurs = around?.blurs ?? [.top: 0]
            let isPainted = taken > 0 && look?.paint(in: environment) != nil
            if isAbove, taken > 0 { blurs[.top] = isPainted ? nil : 0 }
            // Below, what goes on under it and under what stands over it is seen as it is.
            blurs[.bottom] = isPainted && !isAbove ? nil : blurs[.bottom].map { $0 + frame.maxY - room.maxY }
            pass.safeArea = SafeArea(inner: room, outer: around?.outer ?? frame, blurs: blurs)
            graph.hasLowSearch = false
            chosen.render(CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
            pass.safeArea = around
            return taken
        }
        let before = pass.elements.count
        var taken = show(searches && fieldTakesBar)
        if searches, graph.hasLowSearch != fieldTakesBar {
            // Only the page itself knows whether it has a field there.
            fieldTakesBar = graph.hasLowSearch
            pass.elements.removeSubrange(before...)
            taken = show(fieldTakesBar)
        }
        guard case .glass(let glass) = GlassStyle(glass: .regular)._resolve(in: environment).paint else { return }
        if searches, fieldTakesBar {
            guard !graph.isEditingText, let back = items.first(where: { key($0) == last && $0 !== chosen }) ?? items.first(where: { $0 !== chosen }) else { return }
            return circle(back, CGRect(x: frame.minX + 16, y: frame.maxY - 48, width: 44, height: 44), .icon, glass, environment, &pass) { [unowned self] in choose(key(back)) }
        }
        if !searches { last = key(chosen) }
        guard taken > 0 else { return showAccessory(isAbove && !hasBar ? environment : nil, frame, glass, &pass) }
        if let paint = look?.paint(in: environment) {
            // Behind the bar and what is beside the safe area there, from edge to edge.
            let place = isAbove ? CGRect(x: window.minX, y: window.minY, width: window.width, height: frame.minY + taken - window.minY)
                : CGRect(x: window.minX, y: frame.maxY - taken, width: window.width, height: max(window.maxY, frame.maxY) - frame.maxY + taken)
            draw(Path(CGRect(origin: .zero, size: place.size)), _ResolvedStyle(paint: paint), place, &pass, purpose: "bar")
        }

        let search = isAbove ? nil : items.first { $0.tabTraits.entry.role == .prominent } ?? items.first { $0.tabTraits.isSearch }, tabs = items.filter { $0 !== search }, isSmall = node.view.bar.isSmall && !isAbove && node.view.bar.direction != 0
        let line = isAbove ? frame.minY + margin / 4 + height / 2 : end - (isSmall ? small : height) / 2
        // What brings the sidebar stands at the beginning of the line, where there can be one: in a wide window. The tabs have the rest of the line.
        let toggle = edge?.isShown == false ? CGRect(x: frame.minX + margin / 2, y: line - BarGroup.height / 2, width: BarGroup.height, height: BarGroup.height) : nil
        var left = max(frame.minX + margin, (toggle?.maxX ?? frame.minX + covered) + gap), right = frame.maxX - margin
        if let search {
            let side = isSmall ? small : height
            right -= side
            circle(search, CGRect(x: right, y: line - side / 2, width: side, height: side), search === chosen ? .chosenIcon : .icon, glass, environment, &pass) { [unowned self] in choose(key(search)) }
            right -= gap
        }
        if isSmall {
            circle(chosen === search ? tabs.first ?? chosen : chosen, CGRect(x: left, y: line - small / 2, width: small, height: small), .chosenIcon, glass, environment, &pass) { [unowned self] in node.view.bar.set(false) }
            left += small + gap
        } else if !tabs.isEmpty {
            let width = min(each * CGFloat(tabs.count), max(right - left, 0))
            // In the middle, or as near to it as there is room.
            drawBar(tabs, chosen, CGRect(x: search == nil ? min(max(frame.midX - width / 2, left), right - width) : left, y: line - height / 2, width: width, height: height), glass, environment, isEditing, &pass)
        }
        if let toggle {
            let scheme = environment.colorScheme
            let item = sidebarButton.item(Button { [weak self] in self?.node.view.sidebar?.show(true) } label: { Label(environment.locale.identifier.hasPrefix("zh") ? "边栏" : "Sidebar", systemImage: "sidebar.left").labelStyle(.iconOnly) }.buttonStyle(BarButtonStyle(isOfSystem: true)).environment(\.colorScheme, scheme), .center, node, token: scheme)
            BarGroup.pane(elementID("toggle"), toggle, glass, &pass)
            item.render(toggle, ProposedViewSize(toggle.size), &pass)
        }
        showAccessory(environment, isSmall ? CGRect(x: left, y: line - small / 2, width: right - left, height: small) : frame, isSmall: isSmall, over: isAbove ? frame.maxY : line - height / 2, glass, &pass)
    }
    private func showAccessory(_ environment: EnvironmentValues?, _ frame: CGRect, isSmall: Bool = false, over line: CGFloat? = nil, _ glass: GlassPaint, _ pass: inout RenderPass) {
        guard let environment, let view = environment.tabAccessory else { return }
        let width = min(frame.width - 2 * margin, 560)
        let place = isSmall ? frame : CGRect(x: frame.midX - width / 2, y: (line ?? frame.maxY) - gap - small, width: width, height: small)
        pass.add(elementID("accessory"), "LiquidGlassView", place, glass.attributes.merging(["borderRadius": .number(Double(small / 2)), "squircleN": .number(4), "slowClipping": .bool(true)]) { $1 }, handlers: ["onTap": { _ in }]) { [unowned self] in
            let placement = isSmall ? TabViewBottomAccessoryPlacement.inline : .expanded, offered = ProposedViewSize(place.size)
            let item = accessory.item(view.environment(\.tabViewBottomAccessoryPlacement, placement).environment(\.isInTabs, false).environment(\.colorScheme, environment.colorScheme), .center, node, token: [AnyHashable(placement), AnyHashable(environment.colorScheme)]), size = item.measure(offered)
            item.render(CGRect(x: (place.width - size.width) / 2, y: (small - size.height) / 2, width: size.width, height: size.height), offered, &$0)
        }
    }
    private func choose(_ value: AnyHashable) {
        guard value != chosen.map(key) else { return }
        withAnimation(.snappy(duration: 0.3)) { node.view.select(value) }
    }
    /// What a tab does and tells, wherever it is drawn; and its label in the middle of `size`, with its badge.
    private func show(_ item: LayoutItem, _ look: TabTraits.Look, _ purpose: String, _ elementClass: String, _ place: CGRect, _ around: [String: AttributeValue], _ environment: EnvironmentValues, isEditing: Bool = false, _ pass: inout RenderPass, act: @escaping () -> Void) {
        let traits = item.tabTraits, isIcon = look == .icon || look == .chosenIcon
        var attributes = around
        attributes["accessibilityCategory"] = .string("button")
        attributes["accessibilityStateSelected"] = .bool(look == .chosen || look == .chosenIcon)
        let entry = traits.entry
        for (name, words) in [("accessibilityId", entry.identifier), ("accessibilityLabel", entry.name), ("accessibilityValue", entry.said), ("accessibilityHint", entry.hint)] { if let words { attributes[name] = .string(words) } }
        if entry.isDisabled { attributes.merge(["opacity": .number(0.35), "accessibilityStateDisabled": .bool(true)]) { $1 } }
        // Its title is not drawn, but told.
        if isIcon, entry.name == nil, let name = traits.name { attributes["accessibilityLabel"] = .string(name) }
        pass.add(item.elementID(purpose), elementClass, place, attributes, 
                 // On a pane of its own nothing goes through to the page behind it.
                 handlers: !entry.isDisabled ? ["onTap": { _ in act() }] : isIcon ? ["onTap": { _ in }] : [:]) { tab in
            let offered = ProposedViewSize(width: isIcon ? place.width : place.width - 4, height: place.height), label = traits.label?(look, environment.colorScheme, isEditing ? move(item) : nil), size = label?.measure(offered) ?? .zero
            label?.render(CGRect(x: (place.width - size.width) / 2, y: (place.height - size.height) / 2, width: size.width, height: size.height), offered, &tab)
            guard let badge = entry.badge else { return }
            let font = Font.system(size: 11, weight: .semibold).attribute, text = graph.backend.measureText(badge, font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size
            let pill = CGRect(x: place.width / 2 + 6, y: 5, width: max(text.width + 8, 17), height: 17)
            tab.add(item.elementID("badge"), "view", pill, ["background": .string(Color.red.resolved(in: environment).css), "borderRadius": .number(8.5), "squircleN": .number(2)]) {
                $0.add(item.elementID("badge text"), "label", CGRect(x: (pill.width - text.width) / 2, y: (17 - text.height) / 2, width: text.width, height: text.height),
                       ["value": .string(badge), "font": .string(font), "color": .string("white"), "numberOfLines": .number(1)])
            }
        }
        if let last = pass.elements.last, last.attributes["accessibilityLabel"] == nil, let name = last.controlName { pass.elements[pass.elements.count - 1].attributes["accessibilityLabel"] = .string(name) }
    }
    /// One tab on a pane of its own.
    private func circle(_ item: LayoutItem, _ place: CGRect, _ look: TabTraits.Look, _ glass: GlassPaint, _ environment: EnvironmentValues, _ pass: inout RenderPass, act: @escaping () -> Void) {
        show(item, look, "tab pane", "LiquidGlassView", place, glass.attributes.merging(["borderRadius": .number(Double(place.height / 2)), "squircleN": .number(2)]) { $1 }, environment, &pass, act: act)
    }
    private func drawBar(_ items: [LayoutItem], _ chosen: LayoutItem, _ bar: CGRect, _ glass: GlassPaint, _ environment: EnvironmentValues, _ isEditing: Bool, _ pass: inout RenderPass) {
        let one = (bar.width - 2 * (inset + reach)) / CGFloat(items.count)
        pass.add(elementID("tabs"), "LiquidGlassView", bar, glass.attributes.merging(["borderRadius": .number(Double(height / 2)), "squircleN": .number(4), "accessibilityCategory": .string("tab-list")]) { a, _ in a },
                 // What lies between the tabs is the bar's, not the page's behind it.
                 handlers: ["onTap": { _ in }]) { inside in
            if let index = items.firstIndex(where: { $0 === chosen }) {
                inside.add(elementID("thumb"), "view", CGRect(x: inset + CGFloat(index) * one, y: inset, width: one + 2 * reach, height: height - 2 * inset), [
                    "background": .string(Color.tabThumb.resolved(in: environment).css), "borderRadius": .number(Double(height / 2 - inset)), "squircleN": .number(4), "touchEnabled": .bool(false),
                ])
            }
            for (index, item) in items.enumerated() {
                let value = key(item), place = CGRect(x: inset + reach + CGFloat(index) * one, y: 0, width: one, height: height)
                show(item, item === chosen ? .chosen : .usual, "tab", "view", place, [:], environment, isEditing: isEditing, &inside) { [unowned self] in choose(value) }
            }
        }
    }
}

/// Pages beside each other. The engine turns them; a dot stands for each.
struct PageStack<Content: View>: ContainerView {
    let selected: AnyHashable?
    let select: (AnyHashable) -> Void
    let paging: _TabPaging
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { PageStackItem(node) }
}
@MainActor private final class PageStackItem<Content: View>: LayoutItem {
    private unowned let node: ContainerNode<PageStack<Content>>
    init(_ node: ContainerNode<PageStack<Content>>) {
        self.node = node
        super.init(node.graph)
        node.container = container
    }
    private lazy var container = LayoutContainer(graph)
    /// Where the engine was sent last, and whether the user has moved it since.
    private var sent: CGFloat?, isMoved = false, isNudged = false
    private func key(_ item: LayoutItem) -> AnyHashable { PagesView<Content>.key(item) }
    private var items: [LayoutItem] { node.content.items.filter { $0.tabTraits.entry.isThere } }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions(by: items.first?.measure(proposal) ?? .zero) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let items = items, environment = node.environment, offered = ProposedViewSize(frame.size), selected = node.view.selected
        let index = items.firstIndex { key($0) == selected } ?? 0, goal = CGFloat(index) * frame.width
        var attributes: [String: AttributeValue] = ["horizontal": .bool(true), "pagingEnabled": .bool(true), "showsHorizontalScrollIndicator": .bool(false), "accessibilityCategory": .string("scroll")]
        // Those beside the chosen one are drawn, for a finger that turns them, and have not appeared.
        let pages = node.content.pieces.flat
        node.note(pages.map(\.node), shown: items.isEmpty ? [] : pages.filter { $0.item === items[index] }.map(\.node))
        if !environment.scroll.isEnabled { attributes["scrollEnabled"] = .bool(false) }
        if isMoved, let sent, abs(sent - goal) < 0.5 { isNudged.toggle() }
        attributes["contentOffsetX"] = .number(Double(goal + (isNudged ? 0.01 : 0)))
        if sent != nil, pass.transaction.animation != nil { attributes["contentOffsetAnimated"] = .bool(true) }
        sent = goal
        isMoved = false
        container.size = frame.size
        var flow = pass.within(CGPoint(x: frame.minX - goal, y: frame.minY))
        flow.safeArea = nil
        flow.add(elementID("pages"), "view", CGRect(x: 0, y: 0, width: frame.width * CGFloat(items.count), height: frame.height)) { inside in
            for (place, item) in items.enumerated() {
                let size = item.measure(offered)
                item.render(CGRect(x: CGFloat(place) * frame.width + (frame.width - size.width) / 2, y: (frame.height - size.height) / 2, width: size.width, height: size.height), offered, &inside)
            }
        }
        flow.elements[0].attributes["position"] = .string("relative")
        pass.add(elementID("scroll"), "scroll", frame, attributes, handlers: ["onScrollEnd": { [unowned self] event in
            let items = items, page = min(max(Int((event.number("x") / Double(max(frame.width, 1))).rounded()), 0), items.count - 1)
            guard page >= 0, key(items[page]) != (node.view.selected ?? items.first.map(key)) else { return }
            isMoved = true
            node.view.select(key(items[page]))
        }]) { $0.elements = flow.elements }
        let mode = node.view.paging.index.mode
        if mode == .always || mode == .automatic && items.count > 1 { dots(items, index, frame, environment, &pass) }
    }
    private func dots(_ items: [LayoutItem], _ index: Int, _ frame: CGRect, _ environment: EnvironmentValues, _ pass: inout RenderPass) {
        let size: CGFloat = 8, step: CGFloat = 17, width = CGFloat(items.count) * step + 11, place = CGRect(x: frame.midX - width / 2, y: frame.maxY - 38, width: width, height: 26)
        let isChinese = environment.locale.identifier.hasPrefix("zh")
        var attributes: [String: AttributeValue] = ["accessibilityCategory": .string("slider"), "accessibilityValue": .string(isChinese ? "第 \(index + 1) 页，共 \(items.count) 页" : "Page \(index + 1) of \(items.count)"),
                                                    "accessibilityLabel": .string(isChinese ? "页面" : "Pages")]
        if environment.indexHasBackground { attributes.merge(["background": .string(Color.fill.resolved(in: environment).css), "borderRadius": .number(13)]) { $1 } }
        // A tap on either side of the dots turns a page.
        pass.add(elementID("index"), "view", place, attributes, handlers: ["onTap": { [unowned self] event in
            let items = items, next = index + (event.number("x") > Double(width / 2) ? 1 : -1)
            if items.indices.contains(next) { withAnimation(.snappy(duration: 0.35)) { node.view.select(key(items[next])) } }
        }]) {
            for (place, item) in items.enumerated() {
                let color = place == index ? Color.primary.opacity(environment.indexHasBackground ? 1 : 0.85) : Color.tertiary
                $0.add(item.elementID("dot"), "view", CGRect(x: 5.5 + CGFloat(place) * step + (step - size) / 2, y: 9, width: size, height: size), ["background": .string(color.resolved(in: environment).css), "borderRadius": .number(Double(size / 2)), "squircleN": .number(2)])
            }
        }
    }
}
