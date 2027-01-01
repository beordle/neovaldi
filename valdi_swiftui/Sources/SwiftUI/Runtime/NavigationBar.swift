import Foundation

/// What the first thing that scrolls on a page does with the bar over it: it goes on below it, and takes the large title along.
@MainActor final class UnderBar {
    /// How high the large title is; none where there is none.
    let title: CGFloat
    let drawTitle: (CGRect, inout RenderPass) -> Void
    let scrolled: ((CGFloat) -> Void)?
    var isTaken = false
    /// The bar gets a background of its own, instead of a blur of what is under it.
    var isHard = false
    init(title: CGFloat, drawTitle: @escaping (CGRect, inout RenderPass) -> Void, scrolled: ((CGFloat) -> Void)?) {
        (self.title, self.drawTitle, self.scrolled) = (title, drawTitle, scrolled)
    }
}

/// Items of a bar beside each other on one pane of glass, or the room between two such groups.
@MainActor enum BarGroup {
    case items([LayoutItem], hasPane: Bool)
    case gap(isFlexible: Bool)

    static func of(_ entries: [BarEntry]) -> [BarGroup] {
        var groups: [BarGroup] = [], isOpen = false
        for entry in entries {
            if case .space(let sizing) = entry.kind {
                groups.append(.gap(isFlexible: sizing.isFlexible))
                isOpen = false
                continue
            }
            let hasPane = entry.hasPane && !entry.placement.isStrong
            if entry.placement.standsAlone { isOpen = false }
            for part in entry.parts {
                if part.spacer != nil {
                    groups.append(.gap(isFlexible: true))
                    isOpen = false
                } else if isOpen, case .items(let items, hasPane)? = groups.last { groups[groups.count - 1] = .items(items + [part], hasPane: hasPane) } else {
                    groups.append(.items([part], hasPane: hasPane))
                    isOpen = true
                }
            }
            if entry.placement.standsAlone { isOpen = false }
        }
        return groups
    }
    nonisolated static let height: CGFloat = 44, gap: CGFloat = 12
    /// Around a symbol on a pane, and between the rooms of two of them.
    private static let around: CGFloat = 12, between: CGFloat = 8
    /// From the end of a pane to what is no button, as far as to the words of one.
    private static let margin: CGFloat = 16
    private static let offered = ProposedViewSize(width: nil, height: height)
    /// The items that show something, how large they are, and how wide the room is that each has, and where in it it stands.
    private typealias Place = (item: LayoutItem, size: CGSize, room: CGFloat, x: CGFloat, isSymbol: Bool)
    private func places(_ height: CGFloat) -> [Place] {
        guard case .items(let items, let hasPane) = self else { return [] }
        let shown = items.map { ($0, $0.measure(Self.offered)) }.filter { $0.1.width > 0 }
        return shown.map { item, size in
            guard hasPane else { return (item, size, size.width, 0, false) }
            let edges = item.dimensions(Self.offered), start = edges[explicit: HorizontalAlignment(BarButtonsStartID.self)], end = edges[explicit: HorizontalAlignment(BarButtonsEndID.self)]
            if size.width <= Self.height {
                // A button as large as a finger needs says how much of that it shows.
                let first = start ?? -Self.around, last = end ?? size.width + Self.around
                return shown.count > 1 ? (item, size, last - first + Self.between, Self.between / 2 - first, true) : (item, size, max(size.width, height), max(height - size.width, 0) / 2, true)
            }
            let before = start.map { $0 < 1 } == true ? 0 : Self.margin, after = end.map { $0 > size.width - 1 } == true ? 0 : Self.margin
            return (item, size, before + size.width + after, before, false)
        }
    }
    private func ends(_ places: [Place]) -> (CGFloat, CGFloat) {
        func end(_ place: Place?) -> CGFloat { places.count > 1 && place?.isSymbol == true ? Self.between / 2 : 0 }
        return (end(places.first), end(places.last))
    }
    /// On a pane that is `height` high.
    func width(_ height: CGFloat = BarGroup.height) -> CGFloat {
        if case .gap(let isFlexible) = self { return isFlexible ? 0 : Self.gap }
        let places = places(height), (first, last) = ends(places)
        return places.reduce(0) { $0 + $1.room } - first - last
    }
    func render(x: CGFloat, y: CGFloat, height: CGFloat = BarGroup.height, _ glass: GlassPaint?, _ pass: inout RenderPass) {
        guard case .items(let items, let hasPane) = self else { return }
        let places = places(height), width = width(height)
        // While a menu is open over the only one, its glass is that of the menu.
        guard width > 0, items.count > 1 || !items[0].isOpenMenu else { return }
        if hasPane { Self.pane(items[0].elementID("pane"), CGRect(x: x, y: y - height / 2, width: width, height: height), glass, &pass) }
        var x = x - ends(places).0
        for (item, size, room, start, _) in places {
            item.render(CGRect(x: x + start, y: y - size.height / 2, width: size.width, height: size.height), Self.offered, &pass)
            x += room
        }
    }
    static func pane(_ id: UInt32, _ place: CGRect, _ glass: GlassPaint?, _ pass: inout RenderPass) {
        guard let glass else { return }
        pass.add(id, "LiquidGlassView", place, glass.attributes.merging(["borderRadius": .number(Double(place.height / 2)), "squircleN": .number(4), "touchEnabled": .bool(false)]) { a, _ in a })
    }
    /// Along a bar of its own: flexible room is shared, and without any the groups are spread evenly.
    static func renderRow(_ groups: [BarGroup], in frame: CGRect, y: CGFloat, height: CGFloat, _ glass: GlassPaint?, _ pass: inout RenderPass) {
        let shown = groups.filter { if case .items = $0 { $0.width(height) > 0 } else { true } }
        let flexible = shown.count { if case .gap(true) = $0 { true } else { false } }
        guard flexible > 0 else {
            let panes = shown.filter { if case .items = $0 { true } else { false } }
            for (index, group) in panes.enumerated() {
                group.render(x: frame.minX + (CGFloat(index) + 0.5) * frame.width / CGFloat(panes.count) - group.width(height) / 2, y: y, height: height, glass, &pass)
            }
            return
        }
        let left = max(frame.width - shown.reduce(0) { $0 + $1.width(height) }, 0)
        var x = frame.minX
        for group in shown {
            group.render(x: x, y: y, height: height, glass, &pass)
            if case .gap(true) = group { x += left / CGFloat(flexible) } else { x += group.width(height) }
        }
    }
}

/// The bars of one page: its title and buttons above it, and buttons below it.
@MainActor struct NavigationBar {
    let page: LayoutItem
    let traits: BarTraits
    let mode: ToolbarTitleDisplayMode
    let state: PageState
    let back: (() -> Void)?
    let node: _ViewNode
    /// That of the bar at the top, and that of the one at the bottom.
    private let environment, lowEnvironment: EnvironmentValues
    /// And that of the buttons at the top, which stand on glass over whatever the page is filled with.
    private let glassEnvironment: EnvironmentValues
    init(page: LayoutItem, traits: BarTraits, mode: ToolbarTitleDisplayMode, state: PageState, back: (() -> Void)?, node: _ViewNode) {
        (self.page, self.traits, self.mode, self.state, self.back, self.node) = (page, traits, mode, state, back, node)
        var top = node.environment, low = node.environment
        if let scheme = traits.looks[.navigation]?.colorScheme { top.colorScheme = scheme }
        if let scheme = traits.looks[.bottom]?.colorScheme { low.colorScheme = scheme }
        var onGlass = top
        if traits.looks[.navigation]?.colorScheme == nil, traits.looks[.navigation]?.paint(in: top) == nil, let isDark = traits.isOnDark { onGlass.colorScheme = isDark ? .dark : .light }
        (environment, lowEnvironment, glassEnvironment) = (top, low, onGlass)
    }

    /// The row of its buttons, and the room below it.
    private var row: CGFloat { BarGroup.height }
    private let below: CGFloat = 10
    /// From the edges of the bar to its buttons: in a wide window they stand closer to them, and as close as its panes do.
    private var margin: CGFloat { environment.horizontalSizeClass == .regular && !environment.isInSheet ? 10 : 16 }
    /// And to the large title, and from that to what is below it.
    private static let belowTitle: CGFloat = 8
    private func titleMargin(_ width: CGFloat) -> CGFloat { width >= 414 ? 20 : 16 }
    private var overhead: CGFloat { environment.isInSheet ? 16 : 0 }
    private var bar: CGFloat { overhead + row + below }
    /// Where an inspector beside the page begins, which goes on under the bar: no large title takes room from it.
    var inspectorTop: CGFloat { min(top, bar) }
    private var graph: ViewGraph { page.graph }

    private func entries(_ sides: ToolbarItemPlacement.Side...) -> [BarEntry] {
        traits.items.filter { sides.contains($0.placement.side) && !($0.isSidebarToggle && (traits.removed.contains(.sidebarToggle) || environment.sidebarToggle?.column.hasToggle == false)) }.map { entry in
            var entry = entry
            let isLow = switch entry.placement.side { case .bottom, .status, .keyboard: true; default: false }
            entry.titleAlignment = isTitleLeading ? .leading : .center
            entry.colorScheme = isLow ? traits.looks[.bottom]?.colorScheme : glassEnvironment.colorScheme == node.environment.colorScheme ? nil : glassEnvironment.colorScheme
            return entry
        }
    }
    private var isTitleLeading: Bool { traits.titleAlignment.map { $0 == .leading } ?? (mode == .inlineLarge || traits.role?.isEditor == true) }
    private var title: String? { traits.removed.contains(.title) || traits.title?.isEmpty != false ? nil : traits.title }
    private var isLarge: Bool { mode == .large && (title != nil || !entries(.largeTitle).isEmpty) }
    private enum SearchPlace { case drawer, fixedDrawer, bottom, trailing, middle }
    /// Where the search field stands: at the end of a phone's window, unless tabs are there; beside the buttons of a wide one.
    private var searchPlace: SearchPlace? {
        guard let search = traits.search, traits.removed.isDisjoint(with: [.search]) else { return nil }
        let isWide = environment.horizontalSizeClass == .regular
        switch search.place {
        case .drawer(let isAlways): return isAlways ? .fixedDrawer : .drawer
        case .principal: return .middle
        case .automatic, .toolbar:
            // Beside other columns it is above what it searches.
            if isWide { return environment.columnLink != nil ? .drawer : .trailing }
            return environment.isInTabs ? .drawer : .bottom
        }
    }
    /// While the user searches at the top, the field takes the place of the title and the buttons.
    private var isOnlySearch: Bool { traits.search.map { $0.isSearching && !$0.keepsBar } == true && (searchPlace == .drawer || searchPlace == .fixedDrawer) }
    private var searchHeight: CGFloat { searchPlace == .drawer || searchPlace == .fixedDrawer ? traits.search!.height : 0 }
    /// The room of a large title, with the line below it.
    private var largeHeight: CGFloat { !isLarge || isOnlySearch ? 0 : titleEnd + (hasLargeSubtitle ? 20 : 0) + Self.belowTitle }
    private var hasLargeSubtitle: Bool { traits.subtitle != nil || !entries(.largeSubtitle).isEmpty }
    /// Where the large title ends, below the bar. What is said under it comes right after it, and the room to the page after both.
    private var titleEnd: CGFloat { hasLargeSubtitle ? 52 : 44 }
    /// What scrolls away with the page: the large title, and a search field that does not stay.
    private var titleHeight: CGFloat { largeHeight + (searchPlace == .drawer && !isOnlySearch ? searchHeight : 0) }
    /// How much of the page's height its bar takes.
    var top: CGFloat {
        if traits.hidesBar == true || traits.isStack { return 0 }
        if isOnlySearch { return overhead + searchHeight }
        let hasBar = back != nil || traits.title != nil || !entries(.leading, .middle, .trailing, .overflow, .title, .subtitle, .largeTitle).isEmpty
        return hasBar || searchPlace == .trailing || searchPlace == .middle ? bar + titleHeight + (searchPlace == .fixedDrawer ? searchHeight : 0) : searchHeight
    }
    private var low: [BarEntry] {
        if graph.isEditingText { return entries(.keyboard) }
        if traits.hidesBottomBar == true { return [] }
        // What a status says stands in the middle of the bar.
        let status = entries(.status), rest = entries(.bottom)
        guard !status.isEmpty else { return rest }
        let gap = BarEntry(placement: .bottomBar, kind: .space(.flexible), hasPane: false, make: { _, _ in [] })
        return rest.prefix(rest.count / 2) + [gap] + status + [gap] + rest.dropFirst(rest.count / 2)
    }
    private var hasLowSearch: Bool { searchPlace == .bottom && !(graph.isEditingText && !graph.isEditingSearch) }
    /// What stands at the end of the window is a little larger than in the bar at its top, and as far from that end as from the sides;
    /// but not above a keyboard, tabs or a search field that is in use.
    private func lowLine(_ frame: CGRect, _ pass: RenderPass) -> (height: CGFloat, margin: CGFloat, end: CGFloat) {
        let side: CGFloat = 28, isAlone = !environment.isInTabs && environment.searchLead == 0 && (pass.safeArea?.below ?? 0) == 0
        if graph.isEditingText { return (row, margin, frame.maxY - (hasLowSearch ? 4 : 0)) }
        if traits.search?.isSearching == true { return (row, margin, frame.maxY - 4) }
        return (48, isAlone ? side : margin, isAlone ? max(frame.maxY - 4, min((pass.safeArea?.outer.maxY ?? 0) - graph.coveredBottom - side, frame.maxY + side)) : frame.maxY - 4)
    }
    var bottom: CGFloat {
        if hasLowSearch { return row + max(traits.search!.height - SearchTraits.height, 0) + 8 }
        return low.isEmpty ? 0 : graph.isEditingText ? row : row + 8
    }
    /// The buttons in a column of glass stand on that.
    private func glass(_ environment: EnvironmentValues) -> GlassPaint? {
        if environment.isInGlassColumn { return nil }
        guard case .glass(let glass) = GlassStyle(glass: .regular)._resolve(in: environment).paint else { fatalError("Glass is glass") }
        return glass
    }

    /// What all of a page but its bar lies in, where that is wider than the page.
    struct Room { let frame: CGRect; let attributes: [String: AttributeValue]; let handlers: [String: Element.Handler] }
    /// The bar goes on over what is `besides` the page.
    func show(_ frame: CGRect, besides: CGFloat, in place: Room?, _ pass: inout RenderPass, ground: (inout RenderPass) -> Void) {
        // Those that a search or a hidden bar leaves no room are there all the same: what they present stays, whenever it came.
        for entry in entries(.leading, .middle, .trailing, .title, .subtitle, .largeTitle, .largeSubtitle, .bottom, .status) { _ = entry.parts }
        let top = top, room = CGRect(x: frame.minX, y: frame.minY + top, width: frame.width, height: max(frame.height - top - bottom, 0))
        let offered = ProposedViewSize(room.size), size = page.measure(offered), around = pass.safeArea
        state.container.size = room.size
        // With a background of its own the bar is no place to go on under.
        let look = traits.looks[.navigation] ?? BarLook(), isOpen = top > 0 && look.paint(in: environment) == nil
        let under = isOpen ? UnderBar(title: titleHeight, drawTitle: { drawTitleRoom(in: $0, &$1) }, scrolled: isLarge && !isOnlySearch ? collapse : nil) : nil
        func content(_ pass: inout RenderPass) {
            ground(&pass)
            var blurs = around?.blurs ?? [.top: 0]
            if top > 0 { blurs[.top] = isOpen ? 0 : nil }
            // What goes on under what is low is seen as it is.
            if bottom > 0 { blurs[.bottom] = traits.looks[.bottom]?.paint(in: lowEnvironment) == nil ? blurs[.bottom].map { $0 + bottom } : nil }
            (pass.safeArea, pass.underBar) = (SafeArea(inner: room, outer: around?.outer ?? frame, blurs: blurs), under)
            page.render(CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
            pass.underBar = nil
            traits.search?.suggestions?.render(room, offered, &pass)
            pass.safeArea = around
        }
        if let place { pass.add(page.elementID("page room"), "view", place.frame, place.attributes, handlers: place.handlers, children: content) } else { content(&pass) }
        let low = low
        if bottom > 0, let paint = traits.looks[.bottom]?.paint(in: lowEnvironment) {
            let height = max(around?.outer.maxY ?? frame.maxY, frame.maxY) - (frame.maxY - bottom)
            page.draw(Path(CGRect(x: 0, y: 0, width: frame.width, height: height)), _ResolvedStyle(paint: paint), CGRect(x: frame.minX, y: frame.maxY - bottom, width: frame.width, height: height), &pass, purpose: "low bar")
        }
        if hasLowSearch { showLowSearch(low, frame, &pass) } else if !low.isEmpty {
            let (height, margin, end) = lowLine(frame, pass)
            BarGroup.renderRow(BarGroup.of(low), in: frame.insetBy(dx: margin, dy: 0), y: end - height / 2, height: height, glass(lowEnvironment), &pass)
        }
        guard top > 0 else {
            state.isCollapsed = false
            return
        }
        let isTaken = under?.isTaken == true
        if !isTaken { state.isCollapsed = false }
        if let paint = look.paint(in: environment, isNeeded: under?.isHard == true) {
            let above = around.map { min($0.outer.minY, frame.minY) } ?? frame.minY, height = frame.minY + (isTaken ? top - titleHeight : top) - above
            page.draw(Path(CGRect(x: 0, y: 0, width: frame.width, height: height)), _ResolvedStyle(paint: paint), CGRect(x: frame.minX, y: above, width: frame.width, height: height), &pass, purpose: "bar")
        }
        // Once its title scrolls with the page, the bar is only the row of its buttons.
        let height = isTaken ? top - titleHeight : top
        guard height > 0 else { return }
        var attributes: [String: AttributeValue] = ["accessibilityCategory": .string("navigation-bar")]
        if let title { attributes["accessibilityLabel"] = .string(title) }
        // What goes on under the bar is not touched through it: a finger on the bar moves the sheet that it is in, not the page.
        pass.add(page.elementID("navigation bar"), "view", CGRect(x: frame.minX, y: frame.minY, width: frame.width + besides, height: height), attributes, handlers: ["onTap": { _ in }]) {
            if isOnlySearch || top == searchHeight { return drawSearch(CGRect(x: 0, y: height - searchHeight, width: frame.width, height: searchHeight), &$0) }
            showRow(CGSize(width: frame.width + besides, height: height), end: besides > 0 ? 2 * margin : margin, &$0)
            if searchPlace == .fixedDrawer { drawSearch(CGRect(x: 0, y: height - searchHeight, width: frame.width, height: searchHeight), &$0) }
            if !isTaken { drawTitleRoom(in: CGRect(x: 0, y: bar, width: frame.width, height: titleHeight), &$0) }
        }
    }
    /// What the page is scrolled by tells whether the large title has gone. It stays with the element that scrolls, and holds no view.
    private var collapse: (CGFloat) -> Void {
        { [weak state, unowned graph, end = largeHeight - 14] y in
            guard let state, state.isCollapsed != (y > end) else { return }
            state.isCollapsed = y > end
            graph.moveLayout(.easeInOut(duration: 0.2))
        }
    }

    private func drawTitleRoom(in frame: CGRect, _ pass: inout RenderPass) {
        if largeHeight > 0 { drawLargeTitle(in: CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: largeHeight), &pass) }
        if searchPlace == .drawer, !isOnlySearch { drawSearch(CGRect(x: frame.minX, y: frame.maxY - searchHeight, width: frame.width, height: searchHeight), &pass) }
    }
    private func drawSearch(_ place: CGRect, onGlass: Bool = false, _ pass: inout RenderPass) {
        traits.search?.field(onGlass).render(place, ProposedViewSize(place.size), &pass)
    }
    /// The field at the end of the window, between the buttons there.
    private func showLowSearch(_ low: [BarEntry], _ frame: CGRect, _ pass: inout RenderPass) {
        let search = traits.search!, (height, side, end) = lowLine(frame, pass), line = end - height / 2, glass = glass(lowEnvironment)
        let index = low.firstIndex { $0.kind == .standard(.search) } ?? low.count
        let before = BarGroup.of(Array(low[..<index])).filter { $0.width(height) > 0 }, after = BarGroup.of(Array(low[min(index + 1, low.count)...])).filter { $0.width(height) > 0 }
        var left = frame.minX + side + (graph.isEditingText ? 0 : environment.searchLead), right = frame.maxX - side
        if environment.searchLead > 0 { graph.hasLowSearch = true }
        if !search.isSearching {
            for group in before { group.render(x: left, y: line, height: height, glass, &pass); left += group.width(height) + BarGroup.gap }
            for group in after.reversed() { right -= group.width(height); group.render(x: right, y: line, height: height, glass, &pass); right -= BarGroup.gap }
        }
        if search.isMinimized {
            return BarGroup.items([search.button], hasPane: true).render(x: right - height, y: line, height: height, glass, &pass)
        }
        // The field has its margins itself.
        let scopes = search.height - SearchTraits.height
        drawSearch(CGRect(x: left - margin, y: end - height - scopes, width: right - left + 2 * margin, height: height + scopes), onGlass: true, &pass)
    }

    /// What stands at the start, in the middle and at the end of the bar in so much room. Where that is too little, those of the lowest priority go into the menu, the last of them first.
    private func sides(_ room: CGFloat) -> (leading: [BarGroup], center: [BarGroup], trailing: [BarGroup]) {
        let secondary = entries(.overflow), isWide = environment.horizontalSizeClass == .regular && traits.role?.isEditor == true
        func isInBar(_ entry: BarEntry) -> Bool { isWide && !entry.isAlwaysInMenu && entry.custom?.toolbar?.isShown != false }
        let all = entries(.trailing)
        var parts = [entries(.leading), secondary.filter(isInBar), all.filter { !$0.placement.isPinned } + all.filter(\.placement.isPinned)]
        // What the user has taken out is only there where it is always to be had.
        var rows = secondary.filter { !isInBar($0) && ($0.custom?.toolbar?.isShown != false || $0.custom?.isAlwaysAvailable == true) }
        let search = searchPlace == .trailing ? row + BarGroup.gap : 0
        func groups(_ entries: [BarEntry]) -> [BarGroup] { BarGroup.of(entries).filter { if case .gap = $0 { false } else { $0.width() > 0 } } }
        while true {
            // The menu is made once it is known what is in it, and takes no more than this.
            let hasMenu = !rows.isEmpty || isWide && secondary.contains { $0.custom?.toolbar != nil }
            if parts.flatMap(groups).reduce(search - BarGroup.gap + (hasMenu ? BarGroup.height : 0), { $0 + $1.width() + BarGroup.gap }) > room {
                var least: (side: Int, index: Int)?
                for side in [1, 0, 2] { for (index, entry) in parts[side].enumerated() where entry.canLeave && entry.parts.contains(where: { $0.measure(.unspecified).width > 0 }) && (least.map { entry.priority <= parts[$0.side][$0.index].priority } ?? true) { least = (side, index) } }
                if let least { rows.insert(parts[least.side].remove(at: least.index), at: 0); continue }
            }
            return (groups(parts[0]), groups(parts[1]), groups(parts[2] + (menu(rows, isWide ? secondary : []).map { [$0] } ?? [])))
        }
    }
    /// The one menu at the end of the bar, with what is not in the bar, and with what the user can change about it.
    private func menu(_ rows: [BarEntry], _ secondary: [BarEntry]) -> BarEntry? {
        let host = node.environment
        func view(_ row: (view: AnyView, owner: _ViewNode, place: AnyHashable)) -> AnyView { AnyView(row.view.carried(from: row.owner.environment, since: host)) }
        var editors: [ToolbarEditor] = []
        for entry in secondary {
            guard let toolbar = entry.custom?.toolbar, !editors.contains(where: { $0.id == toolbar.id }) else { continue }
            let items = secondary.compactMap { entry in entry.custom.flatMap { custom in custom.toolbar?.id == toolbar.id ? entry.row.map { ToolbarEditor.Item(id: custom.id, custom: custom, isShown: custom.toolbar!.isShown, view: view($0)) } : nil } }
            if items.contains(where: { $0.custom.behavior.canMove }) { editors.append(ToolbarEditor(id: toolbar.id, items: items, changes: toolbar.changes, change: toolbar.change)) }
        }
        guard !rows.isEmpty || !editors.isEmpty else {
            state.overflow.unmount()
            return nil
        }
        let shown = rows.compactMap(\.row), scheme = glassEnvironment.colorScheme
        let token = shown.map { [$0.place, AnyHashable($0.owner.evaluations)] as [AnyHashable] } + [[AnyHashable(scheme)]] + (editors.isEmpty ? [] : secondary.compactMap(\.row).map { [$0.place, AnyHashable($0.owner.evaluations)] })
        let view = OverflowMenu(rows: shown.map { OverflowRow(id: $0.place, view: view($0)) }, editors: editors).buttonStyle(BarButtonStyle()).labelStyle(BarLabelStyle()).environment(\.isInBar, true).environment(\.colorScheme, scheme)
            .environment(\.outsideBar, OutsideBar(labelStyle: host.labelStyle, colorScheme: host.colorScheme, dynamicTypeSize: host.dynamicTypeSize)).environment(\.dynamicTypeSize, .large)
        _ = state.overflow.item(view, .center, node, token: AnyHashable(token))
        return BarEntry(placement: .secondaryAction, kind: .view, hasPane: true, make: { [state] _, _ in state.overflow.parts })
    }
    private func showRow(_ size: CGSize, end: CGFloat, _ pass: inout RenderPass) {
        let line = overhead + row / 2, glass = glass(glassEnvironment)
        var left = margin, right = size.width - end
        let middle = (left + right) / 2
        if let back {
            let place = CGRect(x: left, y: line - row / 2, width: row, height: row), icon = CGRect(x: 5.5, y: 7.3, width: 30, height: 30)
            BarGroup.pane(page.elementID("back pane"), place, glass, &pass)
            pass.add(page.elementID("back"), "view", place, ["accessibilityCategory": .string("button"), "accessibilityLabel": .string(environment.locale.identifier.hasPrefix("zh") ? "返回" : "Back")],
                     handlers: ["onTap": { _ in back() }]) {
                $0.add(page.elementID("back icon"), "shape", icon, [
                    "path": .numbers(SymbolDrawing.path(iconOutlines["chevronLeft"]!, in: CGRect(origin: .zero, size: icon.size)).numbers(icon.size)),
                    "strokeColor": .string(Color.primary.resolved(in: glassEnvironment).css), "strokeWidth": .number(2.6), "strokeCap": .string("round"), "strokeJoin": .string("round"),
                ])
            }
            left = place.maxX + BarGroup.gap
        }
        let sides = sides(right - left)
        for group in sides.leading {
            group.render(x: left, y: line, glass, &pass)
            left += group.width() + BarGroup.gap
        }
        for group in sides.trailing.reversed() {
            right -= group.width()
            group.render(x: right, y: line, glass, &pass)
            right -= BarGroup.gap
        }
        if let search = traits.search, searchPlace == .trailing {
            let width = search.isMinimized ? row : min(280, max(right - left, 0))
            if search.isMinimized { BarGroup.items([search.button], hasPane: true).render(x: right - width, y: line, glass, &pass) } else {
                drawSearch(CGRect(x: right - width - margin, y: line - row / 2, width: width + 2 * margin, height: row), onGlass: true, &pass)
            }
            right -= width + BarGroup.gap
        }
        if !sides.center.isEmpty {
            // Between what stands at the ends, in the middle where that is free.
            let width = sides.center.reduce(0) { $0 + $1.width() + BarGroup.gap } - BarGroup.gap, start = max(min(middle - width / 2, right - width), left)
            var x = start
            for group in sides.center {
                group.render(x: x, y: line, glass, &pass)
                x += group.width() + BarGroup.gap
            }
            right = start - BarGroup.gap
        }
        if searchPlace == .middle { return drawSearch(CGRect(x: left - margin, y: line - row / 2, width: right - left + 2 * margin, height: row), onGlass: true, &pass) }
        let room = max(right - left, 0), isLeading = isTitleLeading
        /// In the middle where that is free, else between the buttons.
        func place(_ size: CGSize, y: CGFloat) -> CGRect {
            let width = min(size.width, room), x = isLeading ? left : max(min(middle, right - width / 2), left + width / 2) - width / 2
            return CGRect(x: x, y: y - size.height / 2, width: width, height: size.height)
        }
        let principal = entries(.middle, .title).flatMap(\.parts)
        for item in principal {
            let offered = ProposedViewSize(width: room, height: row), size = item.measure(offered)
            item.render(place(size, y: line), offered, &pass)
        }
        guard principal.isEmpty, title != nil, !isLarge || state.isCollapsed || state.isRenaming else { return }
        if traits.renames != nil || traits.titleMenu != nil { return showTitleMenu(line, room, place, &pass) }
        let font = mode == .inlineLarge ? Font.title.bold() : .headline, entering: [String: AttributeValue] = isLarge ? ["opacity": .number(0)] : [:]
        let words = measure(title!, font), below = traits.subtitle.map { measure($0, .caption) }, offset: CGFloat = below == nil ? 0 : 8
        label("title", title!, font, .primary, place(words, y: line - offset), entering, &pass)
        if let subtitle = traits.subtitle, let below { label("subtitle", subtitle, .caption, .secondary, place(below, y: line + 10), entering, &pass) }
        for item in entries(.subtitle).flatMap(\.parts) where traits.subtitle == nil {
            let size = item.measure(ProposedViewSize(width: room, height: nil))
            item.render(place(size, y: line + 16), ProposedViewSize(width: room, height: nil), &pass)
        }
    }
    private func showTitleMenu(_ line: CGFloat, _ room: CGFloat, _ place: (CGSize, CGFloat) -> CGRect, _ pass: inout RenderPass) {
        let offered = ProposedViewSize(width: room, height: row)
        let item: LayoutItem
        if state.isRenaming, let renames = traits.renames {
            item = state.titleField.item(TitleField(title: renames) { rename(false) }, .center, node)
        } else {
            let owner = traits.titleMenu?.owner
            item = state.titleMenu.item(TitleMenu(title: title ?? "", subtitle: traits.subtitle, rename: traits.renames == nil ? nil : { rename(true) }, items: traits.titleMenu.map { [host = node.environment] in AnyView(AnyView(anyView: $0.view).carried(from: $0.owner.environment, since: host)) }),
                                        .center, node, token: [AnyHashable(title), AnyHashable(traits.subtitle), owner.map { AnyHashable($0.evaluations) }])
        }
        item.render(place(item.measure(offered), line), offered, &pass)
    }
    private func rename(_ isRenaming: Bool) {
        state.isRenaming = isRenaming
        graph.invalidateLayout()
        graph.backend.requestUpdate()
    }

    private func measure(_ text: String, _ font: Font) -> CGSize { graph.backend.measureText(text, font: font.attribute, maxWidth: nil, maxLines: 1, letterSpacing: 0).size }
    private func label(_ purpose: String, _ text: String, _ font: Font, _ color: Color, _ place: CGRect, _ entering: [String: AttributeValue] = [:], _ pass: inout RenderPass) {
        pass.add(page.elementID(purpose), "label", place, ["value": .string(text), "font": .string(font.attribute), "numberOfLines": .number(1), "color": .string(color.resolved(in: environment).css)], entering: entering)
    }
    private func drawLargeTitle(in frame: CGRect, _ pass: inout RenderPass) {
        let margin = titleMargin(frame.width), room = max(frame.width - 2 * margin, 0), offered = ProposedViewSize(width: room, height: nil), own = entries(.largeTitle).flatMap(\.parts)
        for item in own {
            let size = item.measure(offered)
            item.render(CGRect(x: frame.minX + margin, y: frame.minY + titleEnd - size.height, width: size.width, height: size.height), offered, &pass)
        }
        if own.isEmpty, let title {
            let size = measure(title, .largeTitle.bold())
            label("large title", title, .largeTitle.bold(), .primary, CGRect(x: frame.minX + margin, y: frame.minY + titleEnd - size.height, width: min(size.width, room), height: size.height), [:], &pass)
        }
        if let item = entries(.largeSubtitle).flatMap(\.parts).first {
            let size = item.measure(offered)
            item.render(CGRect(x: frame.minX + margin, y: frame.minY + titleEnd, width: size.width, height: size.height), offered, &pass)
        } else if let subtitle = traits.subtitle {
            let size = measure(subtitle, .subheadline)
            label("large subtitle", subtitle, .subheadline, .secondary, CGRect(x: frame.minX + margin, y: frame.minY + titleEnd, width: min(size.width, room), height: size.height), [:], &pass)
        }
    }
}

/// A title that opens a menu.
private struct TitleMenu: View {
    let title: String
    let subtitle: String?
    let rename: (() -> Void)?
    let items: AnyView?
    @Environment(\.locale) private var locale
    var body: some View {
        Menu {
            if let items { items }
            if let rename { Button { rename() } label: { Label(locale.identifier.hasPrefix("zh") ? "重新命名" : "Rename", systemImage: "pencil") } }
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Text(verbatim: title).font(.headline).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.secondary).frame(width: 17, height: 17).background(Color.fill, in: Circle())
                }
                if let subtitle { Text(verbatim: subtitle).font(.caption).foregroundStyle(Color.secondary) }
            }
        }.buttonStyle(.plain)
    }
}
private struct TitleField: View {
    let title: Binding<String>
    let done: () -> Void
    @FocusState private var isFocused: Bool
    var body: some View {
        TextField("", text: title).focused($isFocused).multilineTextAlignment(.center).font(.headline).onSubmit(done)
            .padding(.horizontal, 12).frame(width: 200, height: 34).background(Color.faintFill, in: Capsule())
            .onAppear { isFocused = true }.onChange(of: isFocused) { _, isFocused in if !isFocused { done() } }
    }
}
