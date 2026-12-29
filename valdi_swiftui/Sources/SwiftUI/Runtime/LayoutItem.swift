import Foundation

/// Something that a layout measures and places, and that puts elements on the screen.
@MainActor class LayoutItem {
    unowned let graph: ViewGraph
    private var elementIDs: [String: UInt32] = [:]
    private var measured: [ProposedViewSize: CGSize] = [:]
    private var measuredGeneration = 0

    init(_ graph: ViewGraph) { self.graph = graph }

    final func measure(_ proposal: ProposedViewSize) -> CGSize {
        if measuredGeneration != graph.layoutGeneration {
            measured = [:]
            measuredGeneration = graph.layoutGeneration
        }
        if let size = measured[proposal] { return size }
        let size = computeSize(proposal)
        measured[proposal] = size
        return size
    }

    /// The size this takes when offered `proposal`. A side without a proposal is asked for its ideal length.
    func computeSize(_ proposal: ProposedViewSize) -> CGSize { .zero }
    /// Where a guide of the item lies, if the item or something in it says so.
    final func guide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        if guidesGeneration != graph.layoutGeneration {
            guides = [:]
            guidesGeneration = graph.layoutGeneration
        }
        // Kept, as a size is: a frame asks for it twice, so frames in frames would ask twice as often with each level.
        let request = GuideRequest(key: key.id, isHorizontal: key.isHorizontal, size: dimensions.size, proposal: dimensions.proposal)
        if let known = guides[request] { return known }
        let guide = computeGuide(key, dimensions)
        guides[request] = .some(guide)
        return guide
    }
    private struct GuideRequest: Hashable { let key: ObjectIdentifier; let isHorizontal: Bool; let size: CGSize; let proposal: ProposedViewSize }
    private var guides: [GuideRequest: CGFloat?] = [:], guidesGeneration = 0
    func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? { nil }
    /// Puts the elements into `pass`, for a place that `measure(proposal)` gave the size of.
    func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {}

    var priority: Double { 0 }
    /// Not nil for a `Spacer`: there is no other space around it.
    var spacer: SpacerItem? { nil }
    /// The stack that this item is in lays out along `axis`: spacers and dividers follow it, also inside of a frame or a padding.
    func join(stackAlong axis: Axis) {}
    /// The item that it stands for, where it only watches over another.
    var bare: LayoutItem { self }
    /// How the view that it is of comes and goes.
    var transition: (any TransitionHolder)? { nil }
    /// Where gestures around it are heard, if not in all of its frame, for a size that `measure(proposal)` gave.
    func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? { nil }
    func tag() -> AnyHashable? { nil }
    var presentationTraits: PresentationTraits { PresentationTraits() }
    var barTraits: BarTraits { BarTraits() }
    var tabTraits: TabTraits { TabTraits() }
    var rowTraits: RowTraits { RowTraits() }
    /// Whether it is a control out of which a menu has opened: the glass of the one becomes that of the other.
    var isOpenMenu: Bool { false }

    /// The element of this item for one purpose. An element keeps its class, so each class is another.
    final func elementID(_ purpose: String) -> UInt32 {
        if let id = elementIDs[purpose] { return id }
        let id = graph.makeElementID()
        elementIDs[purpose] = id
        return id
    }

    final func dimensions(_ proposal: ProposedViewSize) -> ViewDimensions {
        ViewDimensions(item: self, size: measure(proposal), proposal: proposal)
    }
}

/// What is free of bars, corners and cameras, in what there is around it.
struct SafeArea { var inner, outer: CGRect }

/// Where the views with an identity lie in what a scroll view scrolls.
@MainActor final class ScrollPlaces { var places: [AnyHashable: CGRect] = [:] }

/// The elements of a layout, gathered from the root down.
struct RenderPass {
    var elements: [Element] = []
    /// Both in the coordinates of this pass.
    var safeArea: SafeArea?
    var scroll: (places: ScrollPlaces, origin: CGPoint)?
    /// Where in the window the coordinates of this pass begin, the scroll views in between, and the coordinate spaces around by name.
    var origin = CGPoint.zero
    var scrolls: [ScrollOffset] = []
    var spaces: [AnyHashable: WindowPlace] = [:]
    /// The element that these are put into.
    var parent: UInt32 = 0
    var ghosts: Ghosts?
    /// What goes along with the change that is laid out, as far as it concerns what is here.
    var transaction = Transaction()
    /// What went along before each of the scopes around, for the content that they are not about.
    var outerTransactions: [Transaction] = []

    /// A pass for elements that go into others by hand.
    func fresh() -> RenderPass {
        var pass = RenderPass()
        (pass.parent, pass.ghosts, pass.transaction, pass.outerTransactions) = (parent, ghosts, transaction, outerTransactions)
        (pass.origin, pass.scrolls, pass.spaces) = (origin, scrolls, spaces)
        return pass
    }
    var elementTransaction: Transaction? { transaction.animation != nil || transaction.tracksVelocity ? transaction : nil }

    @MainActor mutating func add(_ id: UInt32, _ elementClass: String, _ frame: CGRect, _ attributes: [String: AttributeValue] = [:],
                      handlers: [String: Element.Handler] = [:], entering: [String: AttributeValue] = [:], children: (inout RenderPass) -> Void = { _ in }) {
        var inside = fresh()
        inside.parent = id
        inside.origin = CGPoint(x: origin.x + frame.minX, y: origin.y + frame.minY)
        if let safeArea {
            inside.safeArea = SafeArea(inner: safeArea.inner.offsetBy(dx: -frame.minX, dy: -frame.minY), outer: safeArea.outer.offsetBy(dx: -frame.minX, dy: -frame.minY))
        }
        if let scroll { inside.scroll = (scroll.places, CGPoint(x: scroll.origin.x + frame.minX, y: scroll.origin.y + frame.minY)) }
        children(&inside)
        ghosts?.haunt(id, &inside)
        var attributes = attributes
        attributes["position"] = .string("absolute")
        attributes["left"] = .number(frame.minX)
        attributes["top"] = .number(frame.minY)
        attributes["width"] = .number(max(0, frame.width))
        attributes["height"] = .number(max(0, frame.height))
        for name in handlers.keys { attributes[name] = .event }
        elements.append(Element(id: id, elementClass: elementClass, attributes: attributes, handlers: handlers, entering: entering, transaction: elementTransaction, children: inside.elements))
    }
}

/// An item around another.
@MainActor class WrapperItem: LayoutItem {
    var inner: LayoutItem
    init(_ inner: LayoutItem) {
        self.inner = inner
        super.init(inner.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { inner.measure(proposal) }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? { inner.guide(key, ViewDimensions(item: inner, size: dimensions.size, proposal: dimensions.proposal)) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { inner.render(frame, proposal, &pass) }
    override var priority: Double { inner.priority }
    override func join(stackAlong axis: Axis) { inner.join(stackAlong: axis) }
    override var transition: (any TransitionHolder)? { inner.transition }
    override func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? { inner.hitShape(size, proposal) }
    override func tag() -> AnyHashable? { inner.tag() }
    override var presentationTraits: PresentationTraits { inner.presentationTraits }
    override var barTraits: BarTraits { inner.barTraits }
    override var tabTraits: TabTraits { inner.tabTraits }
    override var rowTraits: RowTraits { inner.rowTraits }
    override var isOpenMenu: Bool { inner.isOpenMenu }
    func unmount() {}
}

/// The items of one view, stacked on each other where they are several.
@MainActor final class OverlapItem: LayoutItem {
    var contents: () -> [LayoutItem]
    var alignment: Alignment
    init(_ graph: ViewGraph, _ alignment: Alignment = .center, _ contents: @escaping () -> [LayoutItem]) {
        self.contents = contents
        self.alignment = alignment
        super.init(graph)
    }

    private func arrange(_ proposal: ProposedViewSize) -> (size: CGSize, frames: [(LayoutItem, CGRect)]) {
        let all = contents().map { ($0, $0.dimensions(proposal)) }
        guard !all.isEmpty else { return (.zero, []) }
        let columns = placesOnALine(all.map { $1[alignment.horizontal] }), rows = placesOnALine(all.map { $1[alignment.vertical] })
        let frames = all.indices.map { (all[$0].0, CGRect(origin: CGPoint(x: columns[$0], y: rows[$0]), size: all[$0].1.size)) }
        return (CGSize(width: frames.map(\.1.maxX).max()!, height: frames.map(\.1.maxY).max()!), frames)
    }

    override var barTraits: BarTraits { BarTraits(of: contents()) }
    override var tabTraits: TabTraits { contents().first?.tabTraits ?? TabTraits() }
    override var presentationTraits: PresentationTraits { contents().first?.presentationTraits ?? PresentationTraits() }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { arrange(proposal).size }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        combinedGuide(key, arrange(dimensions.proposal).frames.map { ($0.0, $0.1, dimensions.proposal) })
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        for (item, place) in arrange(proposal).frames { item.render(place.offsetBy(dx: frame.minX, dy: frame.minY), proposal, &pass) }
    }
}

/// Where things start that are to meet in their guides, the first of them at 0. Something endless, as when a stack asks how much
/// its views would take, has its guide endlessly far, and meets another such where it starts.
func placesOnALine(_ guides: [CGFloat]) -> [CGFloat] {
    let line = guides.max() ?? 0
    return guides.map { $0 == line ? 0 : line - $0 }
}

/// The guide of a container: what those of its children that set one say, on average.
@MainActor func combinedGuide(_ key: AlignmentKey, _ children: [(LayoutItem, CGRect, ProposedViewSize)]) -> CGFloat? {
    let values = children.compactMap { item, frame, proposal in
        item.guide(key, ViewDimensions(item: item, size: frame.size, proposal: proposal)).map { $0 + (key.isHorizontal ? frame.minX : frame.minY) }
    }
    guard !values.isEmpty else { return nil }
    // Text lines count from the first and the last line; other guides are averaged.
    if key.id == ObjectIdentifier(FirstTextBaselineID.self) { return values.min() }
    if key.id == ObjectIdentifier(LastTextBaselineID.self) { return values.max() }
    return values.reduce(0, +) / CGFloat(values.count)
}
