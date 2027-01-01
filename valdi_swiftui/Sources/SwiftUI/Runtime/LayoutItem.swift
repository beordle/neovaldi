import Foundation

/// Something that a layout measures and places, and that puts elements on the screen.
@MainActor class LayoutItem {
    unowned let graph: ViewGraph
    /// Which of the places that show it does: one thing cannot be at two.
    weak var holder: _ViewNode?
    private var elementIDs: [String: UInt32] = [:]
    private var measured: [ProposedViewSize: CGSize] = [:]
    private var measuredGeneration = 0

    init(_ graph: ViewGraph) { self.graph = graph }
    private(set) lazy var pictureShelf = PictureShelf()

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
    /// How far in front of the others in its container it is drawn. Nothing outside of that container knows of it.
    var zIndex: Double { 0 }
    /// Not nil for a `Spacer`: there is no other space around it.
    var spacer: SpacerItem? { nil }
    /// How far it wants to be from what stands beside it.
    final var spacing: ViewSpacing {
        // Kept, as a size is: that of a stack is made of those in it.
        if let wish, wish.generation == graph.layoutGeneration { return wish.spacing }
        let spacing = computeSpacing()
        wish = (spacing, graph.layoutGeneration)
        return spacing
    }
    private var wish: (spacing: ViewSpacing, generation: Int)?
    func computeSpacing() -> ViewSpacing { ViewSpacing() }
    /// The stack that this item is in lays out along `axis`, if it does along one: spacers and dividers follow it, also inside
    /// of a frame or a padding.
    func join(stackAlong axis: Axis?) {}
    /// What the item says to the container it is in, by the type of the key.
    func trait(_ key: ObjectIdentifier) -> Any? { nil }
    /// The shape that was given to what is shown of it elsewhere.
    func contentShape(_ kind: ContentShapeKinds) -> (any Shape)? { nil }
    /// The item that it stands for, where it only watches over another.
    var bare: LayoutItem { self }
    /// How the view that it is of comes and goes.
    var transition: (any TransitionHolder)? { nil }
    /// Where gestures around it are heard, if not in all of its frame, for a size that `measure(proposal)` gave.
    func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? { nil }
    func tag() -> AnyHashable? { nil }
    /// Whether a scroll view that looks for `identity` finds it here.
    func has(identity: AnyHashable) -> Bool { false }
    /// The items in it that show, as far as that is known before it is laid out: a container says no more itself about a bar or a sheet around it than they do.
    var parts: [LayoutItem] { [] }
    /// The first one that says something counts.
    var presentationTraits: PresentationTraits { parts.reduce(PresentationTraits()) { $0.over($1.presentationTraits) } }
    var barTraits: BarTraits {
        var traits = BarTraits(of: parts)
        if !fillsWithPart { traits.isStack = false }
        return traits
    }
    /// Whether what is in it may be all of a page: a stack of pages is not, that scrolls or stands beside something, and leaves the page its own bar.
    var fillsWithPart: Bool { true }
    var tabTraits: TabTraits { TabTraits() }
    var isText: Bool { false }
    var rowTraits: RowTraits { RowTraits(of: parts) }
    /// Whether it is a control out of which a menu has opened: the glass of the one becomes that of the other.
    var isOpenMenu: Bool { false }

    /// Its place in the tree is gone. An item that brings views along by itself unmounts them.
    func unmount() {}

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
struct SafeArea {
    var inner, outer: CGRect
    /// How much of what lies above it is taken by what the app put there: a title does not scroll away from above that.
    var above: CGFloat = 0
    /// And how much of what lies below it: a bar there stands over that, and not beside the safe area as far as the window goes.
    var below: CGFloat = 0
    /// The sides where what scrolls on behind them is blurred, and how far outside of `inner` that ends: between the two is what
    /// the app put there without a bar, and what goes on behind that is seen as it is. Under a status bar and a navigation bar it always
    /// is blurred, at the other sides only under a `safeAreaBar`, and nowhere under a bar that is painted. Under a tab bar, a toolbar and
    /// a search field at the bottom it is not: on genuine iPhones what scrolls is sharp around their glass to the end of the window.
    var blurs: [Edge: CGFloat] = [.top: 0]
}

/// What a scroll view tells what it scrolls, and hears from it. Places are in what is scrolled.
@MainActor final class ScrollPlaces {
    /// Where the views with an identity lie, and who else may know of one that is not made yet.
    var places: [AnyHashable: CGRect] = [:]
    var finders: [(AnyHashable) -> CGRect?] = []
    var axes: Axis.Set = []
    /// What shows of it, with what is behind the bars, and without.
    var visible = CGRect.zero, seen = CGRect.zero
    /// As long as what shows lies in here, nothing has to be laid out for a scroll.
    var comfort: CGRect?
    /// How far all scrolls together have moved what is in it across the window.
    var moved = CGSize.zero
    /// Where the scroll view itself is, unless what it scrolls shows beyond it.
    var place: WindowPlace?
    /// Whether something goes by each step of a scroll.
    var isWatched = false
    /// Whether the header of a section stays at the top, and whether one stays there now, with things going on behind it.
    var pinsHeaders = false, holdsHeader = false
    /// How far down from the top of what shows a bar takes what goes on behind it out of sight. None where no bar does.
    var edge: CGFloat?
    /// The offsets, along the way that it scrolls, at which something is laid out in another way.
    var turns: [CGFloat] = []
    /// And those across it.
    var sideTurns: [CGFloat] = []
    /// Those that it comes to rest at, where some view says so.
    var targets: [AnyHashable] = []
    /// How many views with an identity the one being drawn lies in, within the layout whose views are targets.
    private var depth: Int?
    /// Notes where a view with an identity is, and draws it.
    func note(_ id: AnyHashable, _ place: CGRect, _ draw: () -> Void) {
        places[id] = place
        guard let depth else { return draw() }
        // The outermost ones are what it rests at.
        if depth == 0 { targets.append(id) }
        self.depth = depth + 1
        draw()
        self.depth = depth
    }
    func collectTargets(_ draw: () -> Void) {
        let around = depth
        depth = 0
        draw()
        depth = around
    }
    /// Shuts the one row that stands open with its actions, as soon as another one opens.
    var openRow: (element: UInt32, shut: () -> Void)?
    /// Views that want to know how much of them can be seen.
    var visibilities: [Watch] = []
    typealias Watch = (item: LayoutItem, place: CGRect, tell: (Double) -> Void)
    /// The sections of a list that its index leads to.
    var index: [(label: Text, id: AnyHashable)] = []
}

/// From where places are counted, and whether from there to the left: the engine counts `left` from the side where a line begins.
struct Coordinates: Equatable {
    var origin = CGPoint.zero
    var isMirrored = false
    /// A place that is counted here, as those around count it.
    func outside(_ place: CGRect) -> CGRect {
        CGRect(x: isMirrored ? origin.x - place.maxX : origin.x + place.minX, y: origin.y + place.minY, width: place.width, height: place.height)
    }
    /// And the other way round.
    func inside(_ place: CGRect) -> CGRect {
        CGRect(x: isMirrored ? origin.x - place.maxX : place.minX - origin.x, y: place.minY - origin.y, width: place.width, height: place.height)
    }
    func outside(_ point: CGPoint) -> CGPoint { outside(CGRect(origin: point, size: .zero)).origin }
    func inside(_ point: CGPoint) -> CGPoint { inside(CGRect(origin: point, size: .zero)).origin }
    /// Those of what lies in here.
    func with(_ own: Coordinates) -> Coordinates { Coordinates(origin: outside(own.origin), isMirrored: isMirrored != own.isMirrored) }
}
/// Where something lies in the window, counted from the left, and from which side it counts what is in it.
@usableFromInline struct WindowFrame: Equatable {
    var frame = CGRect.zero
    var isMirrored = false
    var coordinates: Coordinates { Coordinates(origin: CGPoint(x: isMirrored ? frame.maxX : frame.minX, y: frame.minY), isMirrored: isMirrored) }
}

/// Where something lies in the window: where the layout put it, and as far from there as the scroll views around it have moved it since.
struct WindowPlace {
    let laid: WindowFrame
    private let scrolls: [(places: ScrollPlaces, moved: CGSize)]
    @MainActor init(_ laid: WindowFrame, _ scrolls: [ScrollPlaces]) { (self.laid, self.scrolls) = (laid, scrolls.map { ($0, $0.moved) }) }
    /// Whether a point of the window is inside of all the scroll views around it: what they cut off is not there.
    @MainActor func isShown(at point: CGPoint) -> Bool { scrolls.allSatisfy { $0.places.place?.now.frame.contains(point) ?? true } }
    @MainActor var now: WindowFrame {
        WindowFrame(frame: scrolls.reduce(laid.frame) { $0.offsetBy(dx: $1.places.moved.width - $1.moved.width, dy: $1.places.moved.height - $1.moved.height) }, isMirrored: laid.isMirrored)
    }
}

/// The elements of a layout, gathered from the root down.
struct RenderPass {
    var elements: [Element] = []
    /// Both in the coordinates of this pass.
    var safeArea: SafeArea?
    var scroll: (places: ScrollPlaces, coordinates: Coordinates)?
    /// Its own, in the window, and which places there have a name.
    var window = Coordinates()
    var spaces: [AnyHashable: WindowPlace] = [:]
    /// Every scroll view around.
    var scrolls: [ScrollPlaces] = []
    /// The shape that the views here are in, for those that are concentric to it.
    var container: ContainerShape?
    /// The bar that the page is under, until something that scrolls has taken it up.
    var underBar: UnderBar?
    /// The place of a column at the end of the page, for the navigation stack that the page is: its bar goes over both.
    var inspector: InspectorPlace?

    /// The element that these are put into.
    var parent: UInt32 = 0
    /// Those of the window. What is laid out keeps its pass, and they keep what may leave: they are not a pass's to hold.
    unowned var ghosts: Ghosts?
    /// What goes along with the change that is laid out, as far as it concerns what is here.
    var transaction = Transaction()
    /// What went along before each of the scopes around, for the content that they are not about.
    var outerTransactions: [Transaction] = []
    var elementTransaction: Transaction? { transaction.animation != nil || transaction.tracksVelocity ? transaction : nil }

    /// A pass for elements that go into others by hand: it knows where it is, and tells no scroll view what is in it.
    func fresh() -> RenderPass {
        var pass = RenderPass()
        (pass.parent, pass.ghosts, pass.transaction, pass.outerTransactions) = (parent, ghosts, transaction, outerTransactions)
        (pass.window, pass.scrolls, pass.spaces) = (window, scrolls, spaces)
        return pass
    }
    /// One for what lies in an element that begins here.
    func within(_ start: CGPoint) -> RenderPass { within(Coordinates(origin: start)) }
    private func within(_ own: Coordinates) -> RenderPass {
        var inside = fresh()
        inside.window = window.with(own)
        inside.underBar = underBar
        if var safeArea {
            (safeArea.inner, safeArea.outer) = (own.inside(safeArea.inner), own.inside(safeArea.outer))
            inside.safeArea = safeArea
        }
        if let scroll { inside.scroll = (scroll.places, scroll.coordinates.with(own)) }
        if var container {
            container.frame = own.inside(container.frame)
            inside.container = container
        }
        return inside
    }
    func inWindow(_ frame: CGRect) -> WindowFrame { WindowFrame(frame: window.outside(frame), isMirrored: window.isMirrored) }
    @MainActor func place(of frame: CGRect) -> WindowPlace { WindowPlace(inWindow(frame), scrolls) }

    /// With `isRightToLeft` all that lies in the element is laid out in that direction, else as around it.
    @MainActor mutating func add(_ id: UInt32, _ elementClass: String, _ frame: CGRect, _ attributes: [String: AttributeValue] = [:], isRightToLeft: Bool? = nil,
                      handlers: [String: Element.Handler] = [:], entering: [String: AttributeValue] = [:], leaving: Element.Leaving? = nil,
                      children: (inout RenderPass) -> Void = { _ in }) {
        let turns = isRightToLeft.map { $0 != window.isMirrored } ?? false
        var inside = within(Coordinates(origin: CGPoint(x: turns ? frame.maxX : frame.minX, y: frame.minY), isMirrored: turns))
        inside.parent = id
        children(&inside)
        ghosts?.haunt(id, &inside)
        var attributes = attributes
        if let isRightToLeft { attributes["direction"] = .string(isRightToLeft ? "rtl" : "ltr") }
        attributes["position"] = .string("absolute")
        attributes["left"] = .number(frame.minX)
        attributes["top"] = .number(frame.minY)
        attributes["width"] = .number(max(0, frame.width))
        attributes["height"] = .number(max(0, frame.height))
        for name in handlers.keys { attributes[name] = .event }
        // Glass gives way as it moves. A pane that holds something cuts it to its box, and has to stay as that is.
        if elementClass == "LiquidGlassView", attributes["slowClipping"] == .bool(true) { attributes["glassRigid"] = .bool(true) }
        elements.append(Element(id: id, elementClass: elementClass, attributes: attributes, handlers: handlers, entering: entering, leaving: leaving, transaction: elementTransaction, children: inside.elements))
        if let leaving { ghosts?.mayLeave[id] = leaving }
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
    override var zIndex: Double { inner.zIndex }
    override func computeSpacing() -> ViewSpacing { inner.spacing }
    override func join(stackAlong axis: Axis?) { inner.join(stackAlong: axis) }
    override func trait(_ key: ObjectIdentifier) -> Any? { inner.trait(key) }
    override var transition: (any TransitionHolder)? { inner.transition }
    override func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? { inner.hitShape(size, proposal) }
    override func contentShape(_ kind: ContentShapeKinds) -> (any Shape)? { inner.contentShape(kind) }
    override func tag() -> AnyHashable? { inner.tag() }
    override func has(identity: AnyHashable) -> Bool { inner.has(identity: identity) }
    override var parts: [LayoutItem] { [inner] }
    override var barTraits: BarTraits { inner.barTraits }
    override var tabTraits: TabTraits { inner.tabTraits }
    override var isText: Bool { inner.isText }
    override var rowTraits: RowTraits { inner.rowTraits }
    override var isOpenMenu: Bool { inner.isOpenMenu }
}

/// The items of one view, stacked on each other where they are several.
@MainActor final class OverlapItem: LayoutItem {
    var contents: () -> [LayoutItem]
    var alignment: Alignment
    /// The place that they come from, where that is known.
    weak var node: _ViewNode?
    init(_ graph: ViewGraph, _ alignment: Alignment = .center, _ contents: @escaping () -> [LayoutItem]) {
        self.contents = contents
        self.alignment = alignment
        super.init(graph)
    }

    private func arrange(_ proposal: ProposedViewSize) -> (size: CGSize, frames: [(LayoutItem, CGRect)]) { Self.arrange(contents(), alignment, proposal) }
    static func arrange(_ items: [LayoutItem], _ alignment: Alignment, _ proposal: ProposedViewSize) -> (size: CGSize, frames: [(LayoutItem, CGRect)]) {
        let all = items.map { ($0, $0.dimensions(proposal)) }
        guard !all.isEmpty else { return (.zero, []) }
        let columns = placesOnALine(all.map { $1[alignment.horizontal] }), rows = placesOnALine(all.map { $1[alignment.vertical] })
        let frames = all.indices.map { (all[$0].0, CGRect(origin: CGPoint(x: columns[$0], y: rows[$0]), size: all[$0].1.size)) }
        return (CGSize(width: frames.map(\.1.maxX).max()!, height: frames.map(\.1.maxY).max()!), frames)
    }

    override var parts: [LayoutItem] { contents() }
    override func computeSpacing() -> ViewSpacing { ViewSpacing(of: contents().map(\.spacing), along: nil) }
    override var tabTraits: TabTraits { contents().first?.tabTraits ?? TabTraits() }
    override var barTraits: BarTraits {
        let contents = contents()
        return contents.count == 1 ? contents[0].barTraits : BarTraits(of: contents)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { arrange(proposal).size }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        combinedGuide(key, arrange(dimensions.proposal).frames.map { ($0.0, $0.1, dimensions.proposal) })
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        for (item, place) in backToFront(arrange(proposal).frames, \.0) { item.render(place.offsetBy(dx: frame.minX, dy: frame.minY), proposal, &pass) }
    }
}

/// What a container draws first comes first. Those of the same index stay as they are.
@MainActor func backToFront<Child>(_ children: [Child], _ item: (Child) -> LayoutItem) -> [Child] {
    let indices = children.map { item($0).zIndex }
    guard indices.contains(where: { $0 != 0 }) else { return children }
    return children.indices.sorted { (indices[$0], $0) < (indices[$1], $1) }.map { children[$0] }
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
    return key.combined(values)
}
