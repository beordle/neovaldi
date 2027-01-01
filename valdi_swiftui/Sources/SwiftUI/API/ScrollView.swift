import CoreGraphics
import Foundation

public struct ScrollView<Content: View>: View {
    nonisolated(unsafe) public var content: Content
    public var axes: Axis.Set
    /// The rows of a list or a form.
    var isList = false
    /// Nothing where the environment decides.
    private var indicators: Bool?
    nonisolated public var showsIndicators: Bool { get { indicators ?? true } set { indicators = newValue } }
    nonisolated public init(_ axes: Axis.Set = .vertical, @ViewBuilder content: () -> Content) { self.init(axes, nil, content) }
    nonisolated public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool, @ViewBuilder content: () -> Content) { self.init(axes, showsIndicators, content) }
    nonisolated private init(_ axes: Axis.Set, _ showsIndicators: Bool?, _ content: () -> Content) {
        (self.axes, indicators, self.content) = (axes, showsIndicators, content())
    }
    public var body: some View {
        // What is said of the scrolling of this one is not said of those in it.
        Scroller(axes: axes, isList: isList, showsIndicators: indicators, content: VStack(spacing: nil) { content }.modifier(EnvironmentModifier(value: 0) { values, _ in values.scroll = values.scroll.inside }))
    }
}
private struct Scroller<Content: View>: ContainerView {
    let axes: Axis.Set
    let isList: Bool
    let showsIndicators: Bool?
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { ScrollItem(node) }
}

@MainActor private final class ScrollItem<Content: View>: LayoutItem, Scrollable {
    override var fillsWithPart: Bool { false }
    private unowned let node: ContainerNode<Scroller<Content>>
    init(_ node: ContainerNode<Scroller<Content>>) {
        self.node = node
        super.init(node.graph)
        node.container = container
    }
    private let places = ScrollPlaces()
    private lazy var container = LayoutContainer(graph)
    private var wanted: CGPoint?, isNudged = false, isAnimated = false
    /// What it was sent to while that may still turn out to lie elsewhere: views are only made when they come in sight.
    private var target: ScrollRequest?
    /// How far before its content what it scrolls begins, beside the safe area and below bars.
    private var lead = CGPoint.zero, trail = CGSize.zero
    /// Whether what it scrolls runs from the right to the left.
    private var isMirrored = false
    private var room = CGSize.zero, contentSize = CGSize.zero
    /// Where the engine said that it is, and what it does.
    private var offset = CGPoint.zero {
        didSet {
            places.moved.width += isMirrored ? offset.x - oldValue.x : oldValue.x - offset.x
            places.moved.height += oldValue.y - offset.y
        }
    }
    private var phase = ScrollPhase.idle, velocity: CGVector?
    /// The axes along which the engine is still taking it to where it is wanted.
    private var underway: Axis.Set = []
    /// Whether the user moved it since it was last sent somewhere, and where that was.
    private var isMoved = false, applied: ScrollRequest?, hasStarted = false
    private var isPulled = false, isRefreshing = false
    private let spinner = SideView(), index = SideView()

    override func unmount() { spinner.unmount(); index.unmount() }
    private var content: LayoutItem { node.content.items[0] }
    override var parts: [LayoutItem] { [content] }
    private var axes: Axis.Set { node.view.axes }
    private var settings: ScrollSettings { node.environment.scroll }
    private var margins: EdgeInsets { node.environment.contentMargins.insets(.scrollContent) }
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let inside = proposal.less(margins)
        return ProposedViewSize(width: axes.contains(.horizontal) ? nil : inside.width, height: axes.contains(.vertical) ? nil : inside.height)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let margins = margins
        var size = content.measure(inside(proposal))
        size.width += margins.leading + margins.trailing
        size.height += margins.top + margins.bottom
        // Along its axis it takes what it is offered; across it, what its content does.
        return CGSize(width: axes.contains(.horizontal) ? proposal.width ?? size.width : size.width, height: axes.contains(.vertical) ? proposal.height ?? size.height : size.height)
    }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let settings = settings, margins = margins, isVertical = axes.contains(.vertical), isBoth = isVertical && axes.contains(.horizontal)
        container.size = CGSize(width: max(frame.width - margins.leading - margins.trailing, 0), height: max(frame.height - margins.top - margins.bottom, 0))
        let offered = inside(ProposedViewSize(frame.size)), size = content.measure(offered)
        // What scrolls goes on behind the bars at the ends of the window, and to its edges. Its content still begins and ends inside of them.
        var whole = frame, under: UnderBar?, above: CGFloat = 0
        if let safe = pass.safeArea {
            if isVertical, frame.maxY >= safe.inner.maxY - 0.5 { whole.size.height = max(frame.maxY, safe.outer.maxY) - frame.minY }
            if isVertical, frame.minY <= safe.inner.minY + 0.5, safe.outer.minY < frame.minY {
                whole = CGRect(x: whole.minX, y: safe.outer.minY, width: whole.width, height: whole.maxY - safe.outer.minY)
                above = safe.above
                // A title does not scroll away from above a bar of the app's that stays.
                if let bar = pass.underBar, !bar.isTaken, above == 0 { under = bar }
            }
            // To the sides also what only scrolls up and down: something in it may reach there.
            let left = frame.minX <= safe.inner.minX + 0.5 ? min(frame.minX, safe.outer.minX) : frame.minX
            let right = frame.maxX >= safe.inner.maxX - 0.5 ? max(frame.maxX, safe.outer.maxX) : frame.maxX
            (whole.origin.x, whole.size.width) = (left, right - left)
        }
        under?.isTaken = true
        let covered = frame.minY - whole.minY - (under?.title ?? 0) - above, waiting: CGFloat = isRefreshing && !isPulled ? 60 : 0
        lead = CGPoint(x: frame.minX - whole.minX + margins.leading, y: frame.minY - whole.minY + waiting + margins.top)
        trail = CGSize(width: whole.maxX - frame.maxX + margins.trailing, height: whole.maxY - frame.maxY + margins.bottom)
        (room, contentSize) = (container.size, size)
        // Content that is smaller than the room stands where it is told to, else in the middle across the axes that scroll.
        var start = lead
        if let anchor = settings.anchors[.alignment] {
            if axes.contains(.horizontal) { start.x += max(room.width - size.width, 0) * anchor.x }
            if isVertical { start.y += max(room.height - size.height, 0) * anchor.y }
        }
        if let under, under.title > 0, node.view.isList, let sections = content.bare.parts.first?.bare as? SectionStackItem { start.y -= sections.roomBelowTitle }
        let before = places.visibilities
        (places.places, places.finders, places.targets, places.visibilities, places.index) = ([:], [], [], [], [])
        (places.comfort, places.isWatched, places.pinsHeaders, places.holdsHeader, places.axes) = (nil, false, false, false, axes)
        let edges = edges(frame, whole, under, pass.safeArea, settings)
        // A header that stays below the bars has the same behind it.
        places.edge = edges.contains { $0.edge == .top } ? covered + above : nil
        places.turns = edges.compactMap { $0.edge == .top ? EdgeBlur.start : $0.edge == .bottom ? most.y - EdgeBlur.start : nil }
        places.sideTurns = edges.compactMap { $0.edge == .leading ? EdgeBlur.start : $0.edge == .trailing ? most.x - EdgeBlur.start : nil }
        places.visible = CGRect(origin: offset, size: whole.size)
        places.place = settings.isClipDisabled ? nil : pass.place(of: whole)
        places.seen = CGRect(origin: CGPoint(x: offset.x + lead.x, y: offset.y + lead.y), size: room)
        // In the flow, not absolute: the engine takes the size of what scrolls from it.
        let document = CGSize(width: max(size.width, axes.contains(.horizontal) ? 0 : room.width) + start.x + trail.width, height: size.height + start.y + trail.height)
        var flow = pass.within(CGPoint(x: whole.minX - offset.x, y: whole.minY - offset.y))
        // Along the way that it scrolls no edge of the window is near what is in it, but across it is.
        flow.safeArea = axes.contains(.horizontal) || whole.width <= frame.width + 0.5 ? nil
            : SafeArea(inner: CGRect(x: frame.minX - whole.minX, y: 0, width: frame.width, height: document.height), outer: CGRect(x: 0, y: 0, width: whole.width, height: document.height),
                       blurs: pass.safeArea?.blurs.filter { $0.key == .leading || $0.key == .trailing } ?? [:])
        flow.scroll = (places, Coordinates())
        flow.scrolls.append(places)
        isMirrored = flow.window.isMirrored
        for space in [ScrollSpace.nearest] + Axis.allCases.filter({ axes.contains($0 == .vertical ? .vertical : .horizontal) }).map({ .along($0) }) { flow.spaces[AnyHashable(space)] = pass.place(of: frame) }
        flow.add(elementID("document"), "view", CGRect(origin: .zero, size: document)) { inside in
            inside.underBar = nil
            if let under, under.title > 0 { under.drawTitle(CGRect(x: frame.minX - whole.minX, y: covered + waiting, width: frame.width, height: under.title), &inside) }
            content.render(CGRect(origin: start, size: size), offered, &inside)
            if isPulled || isRefreshing {
                let place = CGRect(x: lead.x + frame.width / 2 - 14, y: covered + waiting - 44, width: 28, height: 28)
                spinner.item(_Spinner(), .center, node).render(place, ProposedViewSize(place.size), &inside)
            }
        }
        flow.elements[0].attributes["position"] = .string("relative")
        settle(settings, gone: before.filter { old in !places.visibilities.contains { $0.item === old.item } })

        var attributes: [String: AttributeValue] = ["horizontal": .bool(!isVertical), "accessibilityCategory": .string(node.view.isList ? "list" : "scroll")]
        attributes["showsVerticalScrollIndicator"] = .bool(node.view.showsIndicators ?? settings.verticalIndicators.shows)
        attributes["showsHorizontalScrollIndicator"] = .bool(node.view.showsIndicators ?? settings.horizontalIndicators.shows)
        let indicators = node.environment.contentMargins.insets(.scrollIndicators), after = isVertical ? whole.maxY - frame.maxY + indicators.bottom : whole.maxX - frame.maxX + indicators.trailing
        if after > 0 { attributes["scrollIndicatorEndInset"] = .number(Double(after)) }
        if places.pinsHeaders {
            attributes["nativeStickyEnabled"] = .bool(true)
            attributes["nativeStickyOffset"] = .number(Double(covered + above))
        }
        // In a sheet that is to grow first, the finger moves the sheet.
        if !settings.isEnabled || isVertical && node.environment.sheet?.growsFirst == true { attributes["scrollEnabled"] = .bool(false) }
        for (name, bounce) in [("bouncesVerticalWithSmallContent", isVertical ? settings.verticalBounce : .automatic), ("bouncesHorizontalWithSmallContent", isVertical ? .automatic : settings.horizontalBounce)] where bounce != .automatic {
            attributes[name] = .bool(bounce == .always)
        }
        if settings.isClipDisabled { attributes["slowClipping"] = .bool(false) }
        if settings.keyboard == .immediately || settings.keyboard == .interactively { attributes["dismissKeyboardOnDrag"] = .bool(true) }
        if isPaged(settings) { attributes["pagingEnabled"] = .bool(true) }
        if settings.edgeEffects[.top] == .hard, covered > 1, under != nil || above > 0, !settings.isClipDisabled { pass.underBar?.isHard = true }
        /// What goes on under a bar blurs away below its words. Where nothing does, at rest and at the end, nothing is there.
        func drawEdges(_ pass: inout RenderPass) {
            for (edge, place) in edges {
                let isUnder = switch edge {
                case .top: offset.y >= EdgeBlur.start
                case .bottom: offset.y < most.y - EdgeBlur.start
                case .leading: offset.x >= EdgeBlur.start
                case .trailing: offset.x < most.x - EdgeBlur.start
                }
                guard isUnder else { continue }
                let hidden = edge == .bottom ? min(graph.coveredBottom / place.height, 1) : 0
                pass.add(elementID("\(edge) edge"), "ValdiVariableBlurView", place,
                         EdgeBlur.attributes(node.view.isList ? node.environment.listLook.background : .background, in: node.environment, at: edge, hidden: Double(hidden), isMirrored: pass.window.isMirrored,
                                             goesOn: edge == .top && places.holdsHeader && pass.safeArea?.blurs[.top] == 0))
            }
        }
        graph.spokenGoal.scrolls.append(.init(scroll: self))
        if let reader = node.environment.scrollReader, !reader.scrolls.contains(where: { $0.scroll === self }) { reader.scrolls.append(.init(scroll: self)) }
        if let wanted {
            attributes["contentOffsetX"] = .number(Double(wanted.x))
            attributes["contentOffsetY"] = .number(Double(wanted.y))
            attributes["contentOffsetAnimated"] = .bool(isAnimated)
        }
        let handlers = handlers(settings, under?.scrolled)
        guard isBoth else {
            pass.add(elementID("scroll"), "scroll", whole, attributes, handlers: handlers) { $0.elements = flow.elements }
            drawEdges(&pass)
            drawFlash(whole, settings, after: after, &pass)
            return drawIndex(frame, &pass)
        }
        // The engine scrolls along one axis: one that scrolls to the sides stands in one that scrolls up and down, and a finger moves one of them.
        attributes["contentOffsetX"] = nil
        pass.add(elementID("scroll"), "scroll", whole, attributes, handlers: handlers) { outer in
            var sideways = outer.fresh()
            sideways.add(elementID("sideways"), "scroll", CGRect(x: 0, y: 0, width: whole.width, height: max(document.height, whole.height)), [
                "horizontal": .bool(true), "showsHorizontalScrollIndicator": .bool(false), "scrollEnabled": .bool(settings.isEnabled),
            ].merging(wanted.map { ["contentOffsetX": .number(Double($0.x)), "contentOffsetAnimated": .bool(isAnimated)] } ?? [:]) { $1 },
                         handlers: [
                            "onScroll": { [unowned self] in scrolled(CGPoint(x: $0.location.x, y: offset.y), along: .horizontal, nil) },
                            "onScrollEnd": { [unowned self] _ in if underway.contains(.horizontal) { ended(along: .horizontal) } },
                         ]) { $0.elements = flow.elements }
            sideways.elements[0].attributes["position"] = .string("relative")
            outer.elements = sideways.elements
        }
        drawEdges(&pass)
        drawFlash(whole, settings, after: after, &pass)
    }

    /// Where bars and the status bar lie over what it scrolls, as far as they reach.
    private func edges(_ frame: CGRect, _ whole: CGRect, _ under: UnderBar?, _ safe: SafeArea?, _ settings: ScrollSettings) -> [(edge: Edge, place: CGRect)] {
        guard let safe, !settings.isClipDisabled else { return [] }
        return Edge.allCases.compactMap { edge in
            guard let plain = safe.blurs[edge], settings.edgeEffects[edge] != .hidden, axes.contains(edge == .top || edge == .bottom ? .vertical : .horizontal) else { return nil }
            // The navigation bar gets a background then, but not a bar of the app's below it.
            if edge == .top, settings.edgeEffects[edge] == .hard, safe.above <= plain { return nil }
            var place = whole
            switch edge {
            case .top: place.size.height = frame.minY - whole.minY - (under?.title ?? 0) - plain
            case .bottom: (place.origin.y, place.size.height) = (frame.maxY + plain, whole.maxY - frame.maxY - plain)
            case .leading: place.size.width = frame.minX - whole.minX - plain
            case .trailing: (place.origin.x, place.size.width) = (frame.maxX + plain, whole.maxX - frame.maxX - plain)
            }
            return min(place.width, place.height) > 1 ? (edge, place) : nil
        }
    }

    /// What the bars last lit up for; nil before it was shown. And how often they did, while they do.
    private var flashed: [UncheckedBox<any Equatable>]?, flash: Int?, flashCount = 0
    /// Of the update in which it lights up, however often that lays it out.
    private var fading: Transaction?
    /// Lights up the bar that the engine draws where it is, as bright as while a finger scrolls, and lets it fade.
    private func drawFlash(_ whole: CGRect, _ settings: ScrollSettings, after: CGFloat, _ pass: inout RenderPass) {
        func isSame<E: Equatable>(_ a: E, _ b: any Equatable) -> Bool { (b as? E) == a }
        let asks = flashed.map { zip($0, settings.flashes).contains { old, new in
            let old: any Equatable = old.value
            return !isSame(old, new.value)
        } } ?? settings.flashesOnAppear
        flashed = settings.flashes
        if asks {
            let number = flashCount, end = AnimationCompletion(.logicallyComplete) { [weak self] in
                guard let self, flash == number else { return }
                flash = nil
                graph.invalidatePlaces()
            }
            (flash, flashCount) = (number, number + 1)
            fading = Transaction(animation: .easeOut(duration: 0.4).delay(0.7))
            fading!.completions = [end]
            graph.wait(for: [end])
            graph.afterUpdate { [weak self] in self?.fading = nil }
        }
        guard let number = flash else { return }
        let isVertical = axes.contains(.vertical), extent = isVertical ? whole.height : whole.width
        guard node.view.showsIndicators ?? (isVertical ? settings.verticalIndicators : settings.horizontalIndicators).shows,
              let bar = ScrollBar.place(extent: extent, less: max(after, 0), range: isVertical ? most.y : most.x, offset: isVertical ? offset.y : offset.x) else { return flash = nil }
        let thick = ScrollBar.thickness, away = ScrollBar.fromEdge
        let place = isVertical ? CGRect(x: pass.window.isMirrored ? whole.minX + away - thick : whole.maxX - away, y: whole.minY + bar.lowerBound, width: thick, height: bar.upperBound - bar.lowerBound)
            : CGRect(x: whole.minX + bar.lowerBound, y: whole.maxY - away, width: bar.upperBound - bar.lowerBound, height: thick)
        let around = pass.transaction
        pass.transaction = fading ?? Transaction()
        pass.add(elementID("flash \(number % 2)"), "view", place, ["background": .string("rgba(255, 255, 255, 1)"), "borderRadius": .number(Double(thick / 2)), "opacity": .number(0), "touchEnabled": .bool(false)],
                 entering: ["opacity": .number(ScrollBar.flash)]) { _ in }
        pass.transaction = around
    }

    /// The names of the sections below each other at the edge of a list: a finger on one goes there.
    private func drawIndex(_ frame: CGRect, _ pass: inout RenderPass) {
        let sections = places.index
        guard !sections.isEmpty, node.environment.sectionIndexVisibility != .hidden else { return }
        let each = min(16, frame.height / CGFloat(sections.count)), height = each * CGFloat(sections.count)
        let place = CGRect(x: frame.maxX - 20, y: frame.midY - height / 2, width: 20, height: height)
        func go(_ event: ElementEvent) {
            let section = min(max(Int(event.location.y / each), 0), sections.count - 1)
            withAnimation(nil) { _ = scroll(to: sections[section].id, .top) }
        }
        let isChinese = node.environment.locale.identifier.hasPrefix("zh")
        pass.add(elementID("index"), "view", place, ["accessibilityCategory": .string("tab-list"), "accessibilityLabel": .string(isChinese ? "分区索引" : "Section index")], handlers: ["onTap": { go($0) }, "onDrag": { go($0) }]) { bar in
            let labels = VStack(spacing: 0) { ForEach(sections.indices, id: \.self) { sections[$0].label.frame(width: 20, height: each) } }
            index.item(labels.font(.system(size: 11, weight: .semibold)).foregroundStyle(TintShapeStyle()).lineLimit(1), .center, node, token: sections.map { [AnyHashable($0.label.text), AnyHashable(each)] }).render(CGRect(origin: .zero, size: place.size), ProposedViewSize(place.size), &bar)
        }
    }

    // MARK: Where it is sent

    /// Decides about the offset, once everything in it has its place.
    private func settle(_ settings: ScrollSettings, gone: [ScrollPlaces.Watch]) {
        if let request = target { aim(at: request) }
        let isFirst = !hasStarted
        hasStarted = true
        if let link = settings.position {
            if link.request == nil { applied = nil }
            if let request = link.request, request != applied || !isMoved { if send(to: request, isFirst: isFirst) { applied = request; isMoved = false } }
        } else if isFirst || !isMoved, let anchor = settings.anchors[.initialOffset] ?? nil, applied == nil {
            // As far as its content goes, until the user has moved it.
            go(to: CGPoint(x: anchor.x * most.x, y: anchor.y * most.y), animated: false)
        } else if isMoved, phase == .idle, let anchor = settings.anchors[.sizeChanges] ?? nil, let last = lastMost, last != most {
            // Where it was at that end of its content, it stays there.
            if abs(offset.y - anchor.y * last.y) < 1, abs(offset.x - anchor.x * last.x) < 1 { go(to: CGPoint(x: anchor.x * most.x, y: anchor.y * most.y), animated: false) }
        }
        lastMost = most
        // What it was sent to may have to be made first.
        if CGRect(origin: offset, size: places.visible.size) != places.visible { graph.layOutAgain() }
        guard !settings.listeners.isEmpty || !places.visibilities.isEmpty || !gone.isEmpty else { return }
        let geometry = geometry
        node.afterUpdate { [weak self] in
            guard let self else { return }
            settings.listeners.forEach { $0.geometry?(geometry) }
            gone.forEach { $0.tell(0) }
            tellWatchers()
        }
    }
    private var lastMost: CGPoint?
    /// The furthest offset.
    private var most: CGPoint { CGPoint(x: axes.contains(.horizontal) ? max(contentSize.width - room.width, 0) : 0, y: axes.contains(.vertical) ? max(contentSize.height - room.height, 0) : 0) }

    /// As near to a point as its content goes.
    private func reachable(_ point: CGPoint) -> CGPoint {
        CGPoint(x: axes.contains(.horizontal) ? min(max(point.x, 0), most.x) : 0, y: axes.contains(.vertical) ? min(max(point.y, 0), most.y) : 0)
    }

    private func place(of id: AnyHashable) -> CGRect? { places.places[id] ?? places.finders.lazy.compactMap { $0(id) }.first }
    private func goal(_ request: ScrollRequest) -> CGPoint? {
        var goal = offset
        switch request {
        case .id(let id, let anchor):
            guard let place = place(of: id) else { return nil }
            // Without an anchor, as little as is needed.
            func along(_ low: CGFloat, _ length: CGFloat, _ room: CGFloat, _ now: CGFloat, _ anchor: CGFloat?) -> CGFloat {
                if let anchor { return low + anchor * (length - room) }
                return low < now ? low : low + length > now + room ? min(low, low + length - room) : now
            }
            goal = CGPoint(x: along(place.minX - lead.x, place.width, room.width, goal.x, anchor?.x), y: along(place.minY - lead.y, place.height, room.height, goal.y, anchor?.y))
        case .edge(let edge):
            switch edge {
            case .top: goal.y = 0
            case .bottom: goal.y = most.y
            case .leading: goal.x = 0
            case .trailing: goal.x = most.x
            }
        case .point(let x, let y): goal = CGPoint(x: x ?? goal.x, y: y ?? goal.y)
        }
        return reachable(goal)
    }
    private func send(to request: ScrollRequest, isFirst: Bool = false) -> Bool {
        guard let goal = goal(request) else { return false }
        go(to: goal, animated: !isFirst && (graph.transaction.animation != nil || phase == .animating))
        return true
    }
    /// Once more for what it is on the way to: what came in sight there may have moved it.
    private func aim(at request: ScrollRequest) {
        if let wanted, let goal = goal(request), abs(goal.x - wanted.x) + abs(goal.y - wanted.y) > 0.1 { go(to: goal, animated: isAnimated) }
        // Its content may learn only now how long it is, and with that how far one can scroll.
        else if !graph.needsAnotherLayout { target = nil }
    }
    private func go(to goal: CGPoint, animated: Bool) {
        let goal = reachable(goal)
        if let wanted, abs(wanted.x - goal.x) < 0.02, abs(wanted.y - goal.y) < 0.02 {
            guard isMoved else { return }
            // The engine takes a value that it was given before for no change: a hundredth of a point makes it another.
            isNudged.toggle()
        } else if wanted == nil, goal == .zero, !isMoved { return }
        let nudge: CGFloat = isNudged ? 0.01 : 0
        wanted = CGPoint(x: axes.contains(.horizontal) ? goal.x + nudge : 0, y: axes.contains(.vertical) ? goal.y + nudge : 0)
        isAnimated = animated
        // On the way there, the engine tells where it is. Of a place that it is at already it tells nothing, so there is no way to it.
        if animated {
            if abs(goal.x - offset.x) > 0.02 { underway.insert(.horizontal) }
            if abs(goal.y - offset.y) > 0.02 { underway.insert(.vertical) }
            guard underway.isEmpty else { return change(to: .animating) }
        } else { underway = [] }
        offset = wanted!
        if phase == .animating { change(to: .idle) }
    }
    /// Brings a view here to a place in what shows; as little as is needed to see all of it, without one.
    func scroll(to id: AnyHashable, _ anchor: UnitPoint?) -> Bool {
        guard let goal = goal(.id(id, anchor)) else { return false }
        target = .id(id, anchor)
        isMoved = true
        go(to: goal, animated: Transaction.current.animation != nil)
        graph.invalidateLayout()
        graph.backend.requestUpdate()
        return true
    }

    // MARK: What the user does

    private var geometry: ScrollGeometry {
        ScrollGeometry(contentOffset: CGPoint(x: offset.x - lead.x, y: offset.y - lead.y), contentSize: contentSize,
                       contentInsets: EdgeInsets(top: lead.y, leading: lead.x, bottom: trail.height, trailing: trail.width),
                       containerSize: CGSize(width: room.width + lead.x + trail.width, height: room.height + lead.y + trail.height))
    }
    private func isPaged(_ settings: ScrollSettings) -> Bool { settings.paged && lead == .zero && trail == .zero }

    /// Each event is a call from the engine: beside where it is, only what someone waits for is asked for.
    private func handlers(_ settings: ScrollSettings, _ told: ((CGFloat) -> Void)?) -> [String: Element.Handler] {
        let snaps = settings.behavior != nil && !isPaged(settings), refreshes = node.environment.refresh != nil && axes.contains(.vertical)
        let listens = !settings.listeners.isEmpty || !places.visibilities.isEmpty || settings.position != nil || refreshes || settings.anchors[.sizeChanges] != nil || snaps
            // To go as little as is needed, it has to know where it is.
            || node.environment.scrollReader != nil
        var handlers: [String: Element.Handler] = [:]
        let isBoth = axes == [.horizontal, .vertical], axis: Axis.Set = axes.contains(.vertical) ? .vertical : .horizontal
        handlers["onScroll"] = { [unowned self] in scrolled(isBoth ? CGPoint(x: offset.x, y: $0.location.y) : $0.location, along: axis, told) }
        guard listens || settings.anchors[.initialOffset] != nil else { return handlers }
        handlers["onDragStart"] = { [unowned self] _ in
            velocity = nil
            started = offset
            underway = []
            change(to: .interacting)
            wasMoved()
        }
        handlers["onDragEnd"] = { [unowned self] event in
            let speed = CGVector(dx: event.number("velocityX"), dy: event.number("velocityY"))
            velocity = speed
            change(to: .decelerating)
            if isPulled { refresh() }
            if snaps, let behavior = settings.behavior { snap(behavior, speed) }
        }
        handlers["onScrollEnd"] = { [unowned self] _ in ended(along: axis) }
        return handlers
    }
    private var started = CGPoint.zero
    private func wasMoved() {
        isMoved = true
        settings.position?.moved?()
    }
    private func ended(along axis: Axis.Set) {
        underway.remove(axis)
        guard underway.isEmpty else { return }
        velocity = nil
        change(to: .idle)
    }

    private func scrolled(_ location: CGPoint, along axis: Axis.Set, _ told: ((CGFloat) -> Void)?) {
        guard location != offset else { return }
        // From here on the engine lights it up.
        if flash != nil { flash = nil; graph.invalidatePlaces() }
        // No finger comes before the turn of a wheel. But the engine also tells of where it was sent, to about a point, and of an end that came nearer.
        if !isMoved, !underway.contains(axis) {
            let rest = reachable(wanted ?? .zero)
            if abs(axis == .vertical ? location.y - rest.y : location.x - rest.x) >= 1 { wasMoved() }
        }
        if axes.contains(.vertical) { node.environment.tabBar?.scrolled(from: offset.y, to: location.y, most: most.y) }
        let before = offset
        offset = location
        // Most steps change nothing of what is laid out.
        if places.isWatched || axes.contains(.vertical) && places.turns.contains(where: { (before.y >= $0) != (location.y >= $0) }) || places.sideTurns.contains(where: { (before.x >= $0) != (location.x >= $0) }) || places.comfort.map({ !$0.contains(CGRect(origin: location, size: places.visible.size)) }) ?? false { graph.invalidatePlaces() }
        told?(offset.y)
        let settings = settings, geometry = geometry
        settings.listeners.forEach { $0.geometry?(geometry) }
        tellWatchers()
        if isMoved, let link = settings.position, let report = link.report {
            let id = firstTarget(link.anchor)
            // A position asks for nothing more by then, if maybe only after the next layout.
            if link.moved == nil { applied = id.map { .id($0, link.anchor) } }
            report(id)
        }
        if node.environment.refresh != nil, phase == .interacting, !isRefreshing, !isPulled, offset.y < -70 {
            isPulled = true
            graph.invalidateLayout()
            graph.backend.requestUpdate()
        }
    }
    private func tellWatchers() {
        let listeners = settings.listeners.compactMap(\.visible)
        guard !places.visibilities.isEmpty || !listeners.isEmpty else { return }
        let seen = CGRect(x: offset.x + lead.x, y: offset.y + lead.y, width: room.width, height: room.height)
        for (_, place, tell) in places.visibilities {
            let shared = seen.intersection(place)
            tell(shared.isNull || place.isEmpty ? 0 : Double(shared.width * shared.height / (place.width * place.height)))
        }
        guard !listeners.isEmpty else { return }
        let shares = targets.map { target in
            let shared = seen.intersection(target.place)
            return (id: target.id, share: shared.isNull || target.place.isEmpty ? 0 : Double(shared.width * shared.height / (target.place.width * target.place.height)))
        }
        listeners.forEach { $0(shares) }
    }
    /// The views that it can come to rest at: those of a target layout, or all that have an identity.
    private var targets: [(id: AnyHashable, place: CGRect)] {
        let ids = places.targets.isEmpty ? places.places.keys.filter { !($0.base is SectionID) } : places.targets, isDown = axes.contains(.vertical)
        return ids.compactMap { id in places.places[id].map { (id, $0) } }.sorted { isDown ? ($0.1.minY, $0.1.minX) < ($1.1.minY, $1.1.minX) : ($0.1.minX, $0.1.minY) < ($1.1.minX, $1.1.minY) }
    }
    private func firstTarget(_ anchor: UnitPoint?) -> AnyHashable? {
        let point = CGPoint(x: offset.x + lead.x + (anchor?.x ?? 0) * room.width, y: offset.y + lead.y + (anchor?.y ?? 0) * room.height), isDown = axes.contains(.vertical)
        let targets = targets
        // The first one that is not gone past that point, or for an anchor the one that lies there.
        return targets.first { (isDown ? $0.place.maxY - point.y : $0.place.maxX - point.x) > (anchor == nil ? 0.5 * (isDown ? $0.place.height : $0.place.width) : 0) }?.id ?? targets.last?.id
    }
    private func snap(_ behavior: any ScrollTargetBehavior, _ speed: CGVector) {
        // Past either end it comes back by itself.
        guard offset.x >= 0, offset.y >= 0, offset.x <= most.x, offset.y <= most.y else { return }
        func rect(_ point: CGPoint) -> CGRect { CGRect(origin: CGPoint(x: min(max(point.x, 0), most.x), y: min(max(point.y, 0), most.y)), size: room) }
        let isDown = axes.contains(.vertical), limits = behavior.properties(context: ScrollTargetBehaviorPropertiesContext(axes: axes, environment: node.environment)).limitsScrolls
        // How far it goes by itself, for so many seconds of its speed.
        let way: CGFloat = limits ? 0.25 : 0.5, natural = rect(CGPoint(x: offset.x + (isDown ? 0 : speed.dx * way), y: offset.y + (isDown ? speed.dy * way : 0)))
        var target = ScrollTarget(rect: natural, anchor: nil)
        behavior.updateTarget(&target, context: ScrollTargetBehaviorContext(originalTarget: ScrollTarget(rect: rect(started), anchor: nil), velocity: speed, contentSize: contentSize, containerSize: room, axes: axes,
                                                                            environment: node.environment, places: targets.map { $0.place.offsetBy(dx: -lead.x, dy: -lead.y) }))
        guard target.rect.origin != natural.origin || limits || behavior.alwaysRests else { return }
        isMoved = true
        go(to: target.rect.origin, animated: true)
        graph.invalidatePlaces()
    }
    private func change(to next: ScrollPhase) {
        guard next != phase else { return }
        let last = phase, context = ScrollPhaseChangeContext(geometry: geometry, velocity: velocity)
        phase = next
        let listeners = settings.listeners
        if listeners.contains(where: { $0.phase != nil }) { node.afterUpdate { listeners.forEach { $0.phase?(last, next, context) } }; graph.backend.requestUpdate() }
    }
    private func refresh() {
        guard let action = node.environment.refresh else { return }
        (isPulled, isRefreshing) = (false, true)
        graph.moveLayout(.snappy(duration: 0.25))
        Task { @MainActor [weak self] in
            await action()
            guard let self, node.isMounted else { return }
            isRefreshing = false
            graph.moveLayout(.snappy(duration: 0.3))
        }
    }
}

@MainActor protocol Scrollable: AnyObject { func scroll(to id: AnyHashable, _ anchor: UnitPoint?) -> Bool }
@MainActor final class ScrollReader {
    struct Entry { weak var scroll: (any Scrollable)? }
    var scrolls: [Entry] = []
}
private enum ScrollReaderKey: EnvironmentKey { static var defaultValue: ScrollReader? { nil } }
extension EnvironmentValues { fileprivate var scrollReader: ScrollReader? { get { self[ScrollReaderKey.self] } set { self[ScrollReaderKey.self] = newValue } } }

public struct ScrollViewProxy {
    let reader: ScrollReader
    /// Scrolls to the view with this identity, once the views show what they were told.
    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        let id = UncheckedBox(AnyHashable(id))
        MainActor.assumeIsolated {
            reader.scrolls.removeAll { $0.scroll == nil }
            for entry in reader.scrolls where entry.scroll?.scroll(to: id.value, anchor) == true { return }
        }
    }
}
public struct ScrollViewReader<Content: View>: View {
    nonisolated(unsafe) let content: (ScrollViewProxy) -> Content
    @State private var reader = Holder()
    @MainActor private final class Holder { lazy var reader = ScrollReader(); nonisolated init() {} }
    nonisolated public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) { self.content = content }
    public var body: some View { content(ScrollViewProxy(reader: reader.reader)).environment(\.scrollReader, reader.reader) }
}

/// The engine's blur, with a veil of the color of the page, over what goes on behind a bar and behind the header that stays below it.
/// The numbers were measured on the genuine system under a navigation bar. Under a tab bar, a toolbar and a search field at the bottom there
/// is nothing, measured too (`SafeArea.blurs`). The status bar alone, and a `safeAreaBar` at any edge, of which Apple says that it extends the
/// effect, have the same numbers, mirrored, and were not measured. The engine's own components have them too, in `GLASS_EDGE_BLUR`
/// (valdi_glass/glass_kit/src/GlassEdgeFade.ts), as Swift and TSX cannot share them: change both, `GlassEdgeFade.spec.ts` there compares them.
enum EdgeBlur {
    /// How far something has to be scrolled before anything is there.
    static let start: CGFloat = 0.5
    /// The mip level of the blur, how much of the page's color lies over it, and the share of the way from the edge that has all of both.
    static let level = 3.0, veil = 0.6, full = 0.7
    /// About the same all the way from the edge, and gone at the end, unless something of the kind `goesOn` there. Of what lies at the edge
    /// the share `hidden` is under a browser's bars, and does not count.
    @MainActor static func attributes(_ ground: Color, in environment: EnvironmentValues, at edge: Edge = .top, hidden: Double = 0, isMirrored: Bool = false, goesOn: Bool = false) -> [String: AttributeValue] {
        var (first, last) = goesOn ? (1.0, 2.0) : (1 - (1 - full) * (1 - hidden), 1.0)
        // Counted from the top and from the left.
        if edge == .bottom || edge == (isMirrored ? .leading : .trailing) { (first, last) = (1 - first, 1 - last) }
        let isUpright = edge == .top || edge == .bottom
        return [
            "varBlurGradX0": .number(isUpright ? 0 : first), "varBlurGradX1": .number(isUpright ? 0 : last), "varBlurGradY0": .number(isUpright ? first : 0), "varBlurGradY1": .number(isUpright ? last : 0),
            "varBlurMaxLod": .number(level), "glassTint": .string(ground.resolved(in: environment).opacity(veil).css), "touchEnabled": .bool(false),
        ]
    }
}

/// Where the engine draws the bar of what scrolls, along its axis, from the start of that. The numbers are the engine's.
enum ScrollBar {
    static let thickness: CGFloat = 3.5, fromEdge: CGFloat = 7
    /// What brings the bar from how it is at rest to how it is while it moves.
    static let flash = 1 - (1 - 0.44) / (1 - 0.16)
    static func place(extent: CGFloat, less end: CGFloat, range: CGFloat, offset: CGFloat) -> Range<CGFloat>? {
        let length = extent - end, inset: CGFloat = 6
        guard length > 28, range > 4 else { return nil }
        let track = max(12, length - inset * 2), over = max(0, -offset, offset - range)
        let bar = max(10, max(22, track * min(max(extent / (extent + range), 0.06), 0.9)) - over * 0.35)
        let start = inset + min(max(offset / range, 0), 1) * max(0, track - bar)
        return start..<(start + bar)
    }
}
