import Foundation

public struct ScrollView<Content: View>: ContainerView {
    let axes: Axis.Set
    let showsIndicators: Bool
    let content: VStack<Content>
    /// The rows of a list or a form.
    var isList = false
    nonisolated public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = VStack(spacing: nil, content: content)
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { ScrollItem(node) }
}
@MainActor private final class ScrollItem<Content: View>: LayoutItem, Scrollable {
    private unowned let node: ContainerNode<ScrollView<Content>>
    init(_ node: ContainerNode<ScrollView<Content>>) {
        self.node = node
        super.init(node.graph)
        node.container = container
    }
    /// What a page says of its bar, it may say on what scrolls in it.
    override var barTraits: BarTraits { content.barTraits }
    private let places = ScrollPlaces()
    private lazy var container = LayoutContainer(graph)
    /// How far it has scrolled, as the engine told last.
    private var offset = CGPoint.zero
    /// What it was sent to while that may still turn out to lie elsewhere: views are only made when they come in sight.
    private var target: (id: AnyHashable, anchor: UnitPoint?)?
    private var wanted: CGPoint?, isNudged = false
    /// How far before its content what it scrolls begins, beside the safe area.
    private var lead = CGPoint.zero
    private var lastSize = CGSize.zero, lastContent = CGSize.zero
    private var content: LayoutItem { node.content.items[0] }
    override var parts: [LayoutItem] { [content] }
    private var margins: EdgeInsets { node.environment.contentMargins.insets(.scrollContent) }
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let margins = margins
        return ProposedViewSize(width: node.view.axes.contains(.horizontal) ? nil : proposal.width.map { max($0 - margins.leading - margins.trailing, 0) },
                                height: node.view.axes.contains(.vertical) ? nil : proposal.height.map { max($0 - margins.top - margins.bottom, 0) })
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let margins = margins
        var size = content.measure(inside(proposal))
        size.width += margins.leading + margins.trailing
        size.height += margins.top + margins.bottom
        // Along its axis it takes what it is offered; across it, what its content does.
        return CGSize(width: node.view.axes.contains(.horizontal) ? proposal.width ?? size.width : size.width,
                      height: node.view.axes.contains(.vertical) ? proposal.height ?? size.height : size.height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let margins = margins
        container.size = CGSize(width: max(frame.width - margins.leading - margins.trailing, 0), height: max(frame.height - margins.top - margins.bottom, 0))
        let offered = inside(ProposedViewSize(frame.size)), size = content.measure(offered), axes = node.view.axes
        // What scrolls goes on behind a bar at the end of the window, and to the window's edges. Its content still
        // begins and ends inside of them.
        var whole = frame
        if let safe = pass.safeArea {
            if axes.contains(.vertical), frame.maxY >= safe.inner.maxY - 0.5 { whole.size.height = max(frame.maxY, safe.outer.maxY) - frame.minY }
            if axes.contains(.vertical), safe.scrollsAbove, frame.minY <= safe.inner.minY + 0.5 {
                let top = min(frame.minY, safe.outer.minY)
                (whole.origin.y, whole.size.height) = (top, whole.maxY - top)
            }
            if axes.contains(.horizontal) {
                let left = frame.minX <= safe.inner.minX + 0.5 ? min(frame.minX, safe.outer.minX) : frame.minX
                let right = frame.maxX >= safe.inner.maxX - 0.5 ? max(frame.maxX, safe.outer.maxX) : frame.maxX
                (whole.origin.x, whole.size.width) = (left, right - left)
            }
        }
        lead = CGPoint(x: frame.minX - whole.minX + margins.leading, y: frame.minY - whole.minY + margins.top)
        let trail = CGSize(width: whole.maxX - frame.maxX + margins.trailing, height: whole.maxY - frame.maxY + margins.bottom)
        places.places = [:]
        places.finders = []
        (places.comfort, places.isWatched, places.pinsHeaders, places.axes) = (nil, false, false, axes)
        places.visible = CGRect(origin: offset, size: whole.size)
        // In the flow, not absolute: the engine takes the size of what scrolls from it.
        var document = pass.within(CGPoint(x: whole.minX - offset.x, y: whole.minY - offset.y))
        document.safeArea = nil
        document.scroll = (places, Coordinates())
        document.scrolls.append(places)
        for space in [ScrollSpace.nearest] + Axis.allCases.filter({ axes.contains($0 == .vertical ? .vertical : .horizontal) }).map({ .along($0) }) { document.spaces[AnyHashable(space)] = pass.inWindow(frame) }
        let across = max(size.width, axes.contains(.horizontal) ? 0 : container.size.width), down = axes.contains(.vertical) ? size.height : max(size.height, 0)
        document.add(elementID("document"), "view", CGRect(origin: .zero, size: CGSize(width: across + lead.x + trail.width, height: down + lead.y + trail.height))) {
            content.render(CGRect(origin: lead, size: size), offered, &$0)
        }
        document.elements[0].attributes["position"] = .string("relative")
        (lastSize, lastContent) = (container.size, size)
        if let target {
            let before = wanted
            aim(at: target.id, target.anchor)
            // What came in sight on the way there may have moved it.
            if let before, let wanted, abs(before.x - wanted.x) + abs(before.y - wanted.y) > 0.1 {
                if !isAnimated { offset = wanted }
                graph.layOutAgain()
            } else {
                wanted = before
                // Its content may have learned only now how long it is, and with that how far one can scroll.
                if !graph.needsAnotherLayout { self.target = nil }
            }
        }
        var attributes: [String: AttributeValue] = [
            "horizontal": .bool(!axes.contains(.vertical)), "accessibilityCategory": .string(node.view.isList ? "list" : "scroll"),
            "showsVerticalScrollIndicator": .bool(node.view.showsIndicators), "showsHorizontalScrollIndicator": .bool(node.view.showsIndicators),
        ]
        let indicators = node.environment.contentMargins.insets(.scrollIndicators)
        let covered = axes.contains(.vertical) ? whole.maxY - frame.maxY + indicators.bottom : whole.maxX - frame.maxX + indicators.trailing
        if covered > 0 { attributes["scrollIndicatorEndInset"] = .number(Double(covered)) }
        if places.pinsHeaders {
            attributes["nativeStickyEnabled"] = .bool(true)
            attributes["nativeStickyOffset"] = .number(Double(frame.minY - whole.minY))
        }
        if let reader = node.environment.scrollReader {
            if !reader.scrolls.contains(where: { $0.scroll === self }) { reader.scrolls.append(.init(scroll: self)) }
            // Not to where it was sent before by a user's finger since: an attribute that stays the same does nothing.
            if let wanted {
                attributes["contentOffsetX"] = .number(Double(wanted.x))
                attributes["contentOffsetY"] = .number(Double(wanted.y))
                attributes["contentOffsetAnimated"] = .bool(isAnimated)
            }
        }
        pass.add(elementID("scroll"), "scroll", whole, attributes, handlers: ["onScroll": { [weak self] in self?.scrolled(to: $0.location) }]) { $0.elements = document.elements }
    }
    private func scrolled(to offset: CGPoint) {
        guard offset != self.offset else { return }
        self.offset = offset
        let visible = CGRect(origin: offset, size: places.visible.size)
        // Most steps change nothing of what is laid out.
        if places.isWatched || places.comfort.map({ !$0.contains(visible) }) ?? false { graph.invalidatePlaces() }
    }

    private var isAnimated = false
    /// Brings a view here to a place in what shows; as little as is needed, without one.
    func scroll(to id: AnyHashable, _ anchor: UnitPoint?) -> Bool {
        guard aim(at: id, anchor) else { return false }
        target = (id, anchor)
        // The engine takes a value that it was given before for no change: a hundredth of a point makes it another.
        isNudged.toggle()
        let nudge: CGFloat = isNudged ? 0.01 : 0
        if node.view.axes.contains(.horizontal) { wanted!.x += nudge }
        if node.view.axes.contains(.vertical) { wanted!.y += nudge }
        isAnimated = Transaction.current.animation != nil
        if !isAnimated { offset = wanted! }
        graph.invalidateLayout()
        graph.backend.requestUpdate()
        return true
    }
    @discardableResult private func aim(at id: AnyHashable, _ anchor: UnitPoint?) -> Bool {
        guard let place = places.places[id] ?? places.finders.lazy.compactMap({ $0(id) }).first else { return false }
        func along(_ low: CGFloat, _ length: CGFloat, _ room: CGFloat, _ whole: CGFloat, _ anchor: CGFloat?) -> CGFloat {
            min(max(low + (anchor ?? 0) * (length - room), 0), max(whole - room, 0))
        }
        wanted = CGPoint(x: node.view.axes.contains(.horizontal) ? along(place.minX - lead.x, place.width, lastSize.width, lastContent.width, anchor?.x) : 0,
                         y: node.view.axes.contains(.vertical) ? along(place.minY - lead.y, place.height, lastSize.height, lastContent.height, anchor?.y) : 0)
        return true
    }
}

@MainActor protocol Scrollable: AnyObject { func scroll(to id: AnyHashable, _ anchor: UnitPoint?) -> Bool }
@MainActor final class ScrollReader {
    struct Entry { weak var scroll: (any Scrollable)? }
    var scrolls: [Entry] = []
}
private enum ScrollReaderKey: EnvironmentKey { static var defaultValue: ScrollReader? { nil } }
extension EnvironmentValues { fileprivate var scrollReader: ScrollReader? { get { self[ScrollReaderKey.self] } set { self[ScrollReaderKey.self] = newValue } } }

@MainActor @preconcurrency public struct ScrollViewProxy {
    let reader: ScrollReader
    /// Scrolls to the view with this identity, once the views show what they were told.
    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        reader.scrolls.removeAll { $0.scroll == nil }
        for entry in reader.scrolls where entry.scroll?.scroll(to: AnyHashable(id), anchor) == true { return }
    }
}
public struct ScrollViewReader<Content: View>: View {
    nonisolated(unsafe) let content: (ScrollViewProxy) -> Content
    @State private var reader = Holder()
    @MainActor private final class Holder { lazy var reader = ScrollReader(); nonisolated init() {} }
    nonisolated public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) { self.content = content }
    public var body: some View { content(ScrollViewProxy(reader: reader.reader)).environment(\.scrollReader, reader.reader) }
}
