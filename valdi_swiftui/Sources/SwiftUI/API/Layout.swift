import Foundation

/// A way of its own to lay views out. The views it gets are what its content puts into it, as a stack gets them.
@preconcurrency public protocol Layout: Animatable, Sendable {
    associatedtype Cache = Void
    typealias Subviews = LayoutSubviews
    static var layoutProperties: LayoutProperties { get }
    func makeCache(subviews: Self.Subviews) -> Self.Cache
    func updateCache(_ cache: inout Self.Cache, subviews: Self.Subviews)
    func spacing(subviews: Self.Subviews, cache: inout Self.Cache) -> ViewSpacing
    func sizeThatFits(proposal: ProposedViewSize, subviews: Self.Subviews, cache: inout Self.Cache) -> CGSize
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Self.Subviews, cache: inout Self.Cache)
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Self.Subviews, cache: inout Self.Cache) -> CGFloat?
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Self.Subviews, cache: inout Self.Cache) -> CGFloat?
}
extension Layout {
    public static var layoutProperties: LayoutProperties { LayoutProperties() }
    public func updateCache(_ cache: inout Self.Cache, subviews: Self.Subviews) { cache = makeCache(subviews: subviews) }
    public func spacing(subviews: Self.Subviews, cache: inout Self.Cache) -> ViewSpacing {
        ViewSpacing(of: subviews.map(\.spacing), along: nil)
    }
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Self.Subviews, cache: inout Self.Cache) -> CGFloat? {
        subviews.combinedGuide(guide.key, in: bounds, proposal)
    }
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Self.Subviews, cache: inout Self.Cache) -> CGFloat? {
        subviews.combinedGuide(guide.key, in: bounds, proposal)
    }
    public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View { LayoutView(layout: self, content: content()) }
}
extension Layout where Cache == Void {
    public func makeCache(subviews: Self.Subviews) -> Self.Cache { () }
}

public struct LayoutProperties: Sendable {
    /// The axis of something like a stack: spacers and dividers in it go by that.
    public var stackOrientation: Axis?
    public init() {}
}

public protocol LayoutValueKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

/// How far a view wants to be from what is on each of its sides.
public struct ViewSpacing: Sendable {
    /// None where it keeps no distance, whatever stands there: a spacer's sides.
    private var top, leading, bottom, trailing: CGFloat?
    /// Whether a text ends there: lines of text follow each other without more room between them, whoever they belong to.
    private var topIsText = false, bottomIsText = false
    private init(all length: CGFloat?) { (top, leading, bottom, trailing) = (length, length, length, length) }
    static let text = { var spacing = ViewSpacing(); (spacing.topIsText, spacing.bottomIsText) = (true, true); return spacing }()
    /// The same for a view that keeps something between itself and those edges.
    func away(from edges: Edge.Set) -> ViewSpacing {
        var spacing = self
        if edges.contains(.top) { spacing.topIsText = false }
        if edges.contains(.bottom) { spacing.bottomIsText = false }
        return spacing
    }
    public init() { self.init(all: 8) }
    /// What a container wants that holds views with these wishes: on each side what those want that stand there. In a stack that is the first and the last of them.
    init(of all: [ViewSpacing], along axis: Axis?) {
        guard let first = all.first, let last = all.last else { self.init(); return }
        self = .none
        let (start, end): (Edge.Set, Edge.Set) = switch axis { case .horizontal: (.leading, .trailing); case .vertical: (.top, .bottom); case nil: ([], []) }
        formUnion(first, edges: start)
        formUnion(last, edges: end)
        for spacing in all { formUnion(spacing, edges: .all.subtracting(start.union(end))) }
    }
    public static let zero = ViewSpacing(all: 0)
    static let none = ViewSpacing(all: nil)

    public func distance(to next: ViewSpacing, along axis: Axis) -> CGFloat {
        let sides = axis == .horizontal ? (trailing, next.leading) : (bottom, next.top)
        guard let own = sides.0, let other = sides.1, axis == .horizontal || !(bottomIsText && next.topIsText) else { return 0 }
        return max(own, other)
    }
    public mutating func formUnion(_ other: ViewSpacing, edges: Edge.Set = .all) {
        func larger(_ a: CGFloat?, _ b: CGFloat?) -> CGFloat? { a.map { max($0, b ?? $0) } ?? b }
        // One that keeps no distance does not count.
        func isText(_ a: CGFloat?, _ isA: Bool, _ b: CGFloat?, _ isB: Bool) -> Bool { a == nil ? isB : b == nil ? isA : isA && isB }
        if edges.contains(.top) { topIsText = isText(top, topIsText, other.top, other.topIsText) }
        if edges.contains(.bottom) { bottomIsText = isText(bottom, bottomIsText, other.bottom, other.bottomIsText) }
        if edges.contains(.top) { top = larger(top, other.top) }
        if edges.contains(.leading) { leading = larger(leading, other.leading) }
        if edges.contains(.bottom) { bottom = larger(bottom, other.bottom) }
        if edges.contains(.trailing) { trailing = larger(trailing, other.trailing) }
    }
    public func union(_ other: ViewSpacing, edges: Edge.Set = .all) -> ViewSpacing {
        var spacing = self
        spacing.formUnion(other, edges: edges)
        return spacing
    }
}

// MARK: Subviews

public struct LayoutSubviews: Equatable, RandomAccessCollection, Sendable {
    public typealias Element = LayoutSubview
    public typealias Index = Int
    public typealias SubSequence = LayoutSubviews
    public typealias Indices = Range<LayoutSubviews.Index>
    public typealias Iterator = IndexingIterator<LayoutSubviews>
    public var layoutDirection: LayoutDirection
    let container: LayoutContainerItem
    let items: ArraySlice<LayoutItem>

    public var startIndex: Int { items.startIndex }
    public var endIndex: Int { items.endIndex }
    public subscript(index: Int) -> LayoutSubview { LayoutSubview(container: container, item: items[index], index: index) }
    public subscript(bounds: Range<Int>) -> LayoutSubviews { LayoutSubviews(layoutDirection: layoutDirection, container: container, items: items[bounds]) }
    public subscript<S: Sequence>(indices: S) -> [LayoutSubview] where S.Element == Int { indices.map { self[$0] } }
    public static func == (a: Self, b: Self) -> Bool { a.layoutDirection == b.layoutDirection && a.items.indices == b.items.indices && zip(a.items, b.items).allSatisfy(===) }

    func combinedGuide(_ key: AlignmentKey, in bounds: CGRect, _ proposal: ProposedViewSize) -> CGFloat? {
        MainActor.assumeIsolated { container.combinedGuide(key, bounds, proposal) }
    }
}

public struct LayoutSubview: Equatable, Sendable {
    let container: LayoutContainerItem
    let item: LayoutItem
    let index: Int

    public subscript<K: LayoutValueKey>(key: K.Type) -> K.Value {
        MainActor.assumeIsolated { UncheckedBox(item.trait(ObjectIdentifier(key)) as? K.Value) }.value ?? K.defaultValue
    }
    public var priority: Double { MainActor.assumeIsolated { item.priority } }
    public var spacing: ViewSpacing { MainActor.assumeIsolated { item.spacing } }
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { MainActor.assumeIsolated { item.measure(proposal) } }
    public func dimensions(in proposal: ProposedViewSize) -> ViewDimensions { MainActor.assumeIsolated { item.dimensions(proposal) } }
    public func place(at position: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {
        MainActor.assumeIsolated { container.place(index, item, position, anchor, proposal) }
    }
    /// Shows the view nowhere, where the layout has no room for it.
    package func leaveOut() { MainActor.assumeIsolated { container.leaveOut(index) } }
    public static func == (a: Self, b: Self) -> Bool { a.container === b.container && a.item === b.item && a.index == b.index }
}

/// What a `Layout` lays out, as one item.
@MainActor final class LayoutContainerItem: LayoutItem {
    override var fillsWithPart: Bool { parts.count == 1 }
    private let read: () -> (layout: any Layout, items: [LayoutItem], direction: LayoutDirection)
    private typealias Child = (LayoutItem, CGRect, ProposedViewSize)
    private struct Request: Hashable { let size: CGSize; let proposal: ProposedViewSize }
    private var cache: Any?, generation = 0
    private var arrangements: [Request: [Child]] = [:]
    /// Where the layout has put its views so far, while it places them.
    private var placed: [Child?] = []
    private var leftOut: Set<Int> = []

    init(_ graph: ViewGraph, _ read: @escaping () -> (layout: any Layout, items: [LayoutItem], direction: LayoutDirection)) {
        self.read = read
        super.init(graph)
    }

    /// Hands a method of the layout its views and its cache, which is up to date with them.
    private func ask<Answer>(_ question: (any Layout, LayoutSubviews, inout Any) -> Answer) -> Answer {
        let (layout, items, direction) = read(), subviews = LayoutSubviews(layoutDirection: direction, container: self, items: items[...])
        if generation != graph.layoutGeneration {
            generation = graph.layoutGeneration
            arrangements = [:]
            let axis = type(of: layout).layoutProperties(of: layout).stackOrientation
            items.forEach { $0.join(stackAlong: axis) }
            cache = layout.updated(cache, subviews)
        }
        // Taken out meanwhile, so that an array in it is not copied when the layout changes it.
        var cache = cache ?? layout.updated(nil, subviews)
        self.cache = nil
        defer { self.cache = cache }
        return question(layout, subviews, &cache)
    }
    override func computeSpacing() -> ViewSpacing { ask { $0.spacing(subviews: $1, erased: &$2) } }
    override var parts: [LayoutItem] { read().items }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { ask { $0.sizeThatFits(proposal, $1, erased: &$2) } }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        // Where its views are is known before it is asked, as it goes by that unless it says something itself.
        _ = arrange(dimensions.size, dimensions.proposal)
        return ask { $0.explicitAlignment(key, CGRect(origin: .zero, size: dimensions.size), dimensions.proposal, $1, erased: &$2) }
    }
    private func arrange(_ size: CGSize, _ proposal: ProposedViewSize) -> [Child] {
        let request = Request(size: size, proposal: proposal)
        if generation == graph.layoutGeneration, let known = arrangements[request] { return known }
        let children = ask { layout, subviews, cache in
            (placed, leftOut) = (Array(repeating: nil, count: subviews.count), [])
            layout.placeSubviews(CGRect(origin: .zero, size: size), proposal, subviews, erased: &cache)
            return zip(placed, subviews.items).enumerated().compactMap { index, child -> Child? in
                guard !leftOut.contains(index) else { return nil }
                // One that the layout says nothing of is in the middle.
                return child.0 ?? (child.1, Self.frame(child.1, CGPoint(x: size.width / 2, y: size.height / 2), .center, proposal), proposal)
            }
        }
        arrangements[request] = children
        return children
    }
    private static func frame(_ item: LayoutItem, _ position: CGPoint, _ anchor: UnitPoint, _ proposal: ProposedViewSize) -> CGRect {
        let size = item.measure(proposal)
        return CGRect(origin: CGPoint(x: position.x - anchor.x * size.width, y: position.y - anchor.y * size.height), size: size)
    }
    func place(_ index: Int, _ item: LayoutItem, _ position: CGPoint, _ anchor: UnitPoint, _ proposal: ProposedViewSize) {
        guard placed.indices.contains(index) else { return }
        placed[index] = (item, Self.frame(item, position, anchor, proposal), proposal)
    }
    func leaveOut(_ index: Int) { leftOut.insert(index) }
    func combinedGuide(_ key: AlignmentKey, _ bounds: CGRect, _ proposal: ProposedViewSize) -> CGFloat? {
        SwiftUI.combinedGuide(key, arrange(bounds.size, proposal)).map { $0 + (key.isHorizontal ? bounds.minX : bounds.minY) }
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        for (item, place, offered) in backToFront(arrange(frame.size, proposal), \.0) { item.render(place.offsetBy(dx: frame.minX, dy: frame.minY), offered, &pass) }
    }
}

/// The methods of a layout whose type, and whose cache's, is known to nobody who calls them.
extension Layout {
    private func with<Answer>(_ erased: inout Any, _ body: (inout Cache) -> Answer) -> Answer {
        var cache = erased as! Cache
        defer { erased = cache }
        return body(&cache)
    }
    static func layoutProperties(of layout: any Layout) -> LayoutProperties { (layout as? AnyLayout).map { type(of: $0.layout).layoutProperties } ?? layoutProperties }
    func updated(_ erased: Any?, _ subviews: LayoutSubviews) -> Any {
        guard var cache = erased as? Cache else { return makeCache(subviews: subviews) }
        updateCache(&cache, subviews: subviews)
        return cache
    }
    func spacing(subviews: LayoutSubviews, erased: inout Any) -> ViewSpacing { with(&erased) { spacing(subviews: subviews, cache: &$0) } }
    func sizeThatFits(_ proposal: ProposedViewSize, _ subviews: LayoutSubviews, erased: inout Any) -> CGSize {
        with(&erased) { sizeThatFits(proposal: proposal, subviews: subviews, cache: &$0) }
    }
    func placeSubviews(_ bounds: CGRect, _ proposal: ProposedViewSize, _ subviews: LayoutSubviews, erased: inout Any) {
        with(&erased) { placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &$0) }
    }
    func explicitAlignment(_ key: AlignmentKey, _ bounds: CGRect, _ proposal: ProposedViewSize, _ subviews: LayoutSubviews, erased: inout Any) -> CGFloat? {
        with(&erased) {
            key.isHorizontal ? explicitAlignment(of: HorizontalAlignment(key.type), in: bounds, proposal: proposal, subviews: subviews, cache: &$0)
                : explicitAlignment(of: VerticalAlignment(key.type), in: bounds, proposal: proposal, subviews: subviews, cache: &$0)
        }
    }
}

struct LayoutView<L: Layout, Content: View>: ContainerView {
    var layout: L
    nonisolated(unsafe) let content: Content
    nonisolated init(layout: L, content: Content) {
        self.layout = layout
        self.content = content
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        LayoutContainerItem(node.graph) { [unowned node] in (node.view.layout, node.content.items, node.environment.layoutDirection) }
    }
}

/// One layout or another, chosen as the app runs: the views in it stay the same ones.
@frozen public struct AnyLayout: Layout {
    var layout: any Layout
    public init<L: Layout>(_ layout: L) { self.layout = (layout as? AnyLayout)?.layout ?? layout }

    public struct Cache {
        fileprivate var type: ObjectIdentifier
        fileprivate var inner: Any
    }
    private var type: ObjectIdentifier { ObjectIdentifier(Swift.type(of: layout)) }
    public func makeCache(subviews: Subviews) -> Cache { Cache(type: type, inner: layout.updated(nil, subviews)) }
    public func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = Cache(type: type, inner: layout.updated(cache.type == type ? cache.inner : nil, subviews))
    }
    public func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { layout.spacing(subviews: subviews, erased: &cache.inner) }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize { layout.sizeThatFits(proposal, subviews, erased: &cache.inner) }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        layout.placeSubviews(bounds, proposal, subviews, erased: &cache.inner)
    }
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? {
        layout.explicitAlignment(guide.key, bounds, proposal, subviews, erased: &cache.inner)
    }
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? {
        layout.explicitAlignment(guide.key, bounds, proposal, subviews, erased: &cache.inner)
    }
}

// MARK: What a view says to the layout it is in

/// A value for the container around, kept by what is put around the view.
struct TraitModifier: PrimitiveModifier {
    let key: ObjectIdentifier
    nonisolated(unsafe) let value: Any
    nonisolated init<K>(_ key: K.Type, _ value: Any) {
        self.key = ObjectIdentifier(key)
        self.value = value
    }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { TraitItem(self, inner, node) }
}
@MainActor private final class TraitItem: ModifierItem<TraitModifier> {
    override var spacer: SpacerItem? { inner.spacer }
    override func trait(_ key: ObjectIdentifier) -> Any? { key == modifier.key ? modifier.value : inner.trait(key) }
}
extension View {
    nonisolated public func layoutValue<K: LayoutValueKey>(key: K.Type, value: K.Value) -> some View { modifier(TraitModifier(key, value)) }
}
