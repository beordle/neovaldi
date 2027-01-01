import Foundation

/// A view that lays out what its content puts into it as one item.
@MainActor protocol ContainerView: View where Body == Never {
    associatedtype Content: View
    var content: Content { get }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem
    /// Whether it takes its content as pieces, and makes those that are in sight.
    static var isLazy: Bool { get }
}
extension ContainerView {
    static var isLazy: Bool { false }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { ContainerNode(view, context) }
}

@MainActor final class ContainerNode<V: ContainerView>: _TypedNode<V> {
    private(set) var content: _TypedNode<V.Content>!
    private var item: LayoutItem!

    override init(_ view: V, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
        item = V.makeItem(self)
    }
    override var items: [LayoutItem] { [item] }
    override var isMadeLazily: Bool { V.isLazy }
    override var isWhole: Bool { true }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override func evaluate() {
        if let content {
            content.update(view.content, environment)
        } else {
            content = V.Content._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
    override func unmount() {
        guard isMounted else { return }
        super.unmount()
        item.unmount()
    }
}

public struct HStack<Content: View>: ContainerView {
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    nonisolated(unsafe) let content: Content
    nonisolated public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        StackItem(node.graph, .horizontal) { [unowned node] in (node.content.items, node.view.alignment.key, node.view.spacing) }
    }
}

public struct VStack<Content: View>: ContainerView {
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    nonisolated(unsafe) let content: Content
    nonisolated public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        StackItem(node.graph, .vertical) { [unowned node] in (node.content.items, node.view.alignment.key, node.view.spacing) }
    }
}

public struct ZStack<Content: View>: ContainerView {
    let alignment: Alignment
    nonisolated(unsafe) let content: Content
    nonisolated public init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.content = content()
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        let item = ZStackItem(node.graph)
        item.read = { [unowned node] in (node.content.items, node.view.alignment) }
        return item
    }
}

@MainActor private final class ZStackItem: LayoutItem {
    var read: () -> ([LayoutItem], Alignment) = { ([], .center) }
    private lazy var overlap = OverlapItem(graph) { [unowned self] in read().0 }
    override var parts: [LayoutItem] { read().0 }
    private var current: OverlapItem {
        overlap.alignment = read().1
        return overlap
    }
    override func computeSpacing() -> ViewSpacing { current.spacing }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { current.measure(proposal) }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? { current.guide(key, dimensions) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { current.render(frame, proposal, &pass) }
}

/// Lays out along one axis: what is least flexible is asked first, and each is offered an equal part of what is left.
struct StackArrangement {
    private(set) var size = CGSize.zero
    private(set) var children: [(LayoutItem, CGRect, ProposedViewSize)] = []

    @MainActor init(_ items: [LayoutItem], along axis: Axis, _ alignment: AlignmentKey, spacing: CGFloat?, in offered: ProposedViewSize) {
        guard !items.isEmpty else { return }
        func along(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.width : size.height }
        func proposal(_ along: CGFloat?, _ across: CGFloat?) -> ProposedViewSize {
            axis == .horizontal ? ProposedViewSize(width: along, height: across) : ProposedViewSize(width: across, height: along)
        }
        items.forEach { $0.join(stackAlong: axis) }
        let gaps = zip(items, items.dropFirst()).map { a, b in spacing ?? a.spacing.distance(to: b.spacing, along: axis) }
        let total = axis == .horizontal ? offered.width : offered.height
        let across = axis == .horizontal ? offered.height : offered.width
        let lengths = Self.share(total.map { $0 - gaps.reduce(0, +) }, items.map(\.priority)) { along(items[$0].measure(proposal($1, across))) }

        let proposals = lengths.map { proposal($0.offered, across) }
        let dimensions = items.indices.map { items[$0].dimensions(proposals[$0]) }
        let places = placesOnALine(dimensions.map { $0.item.guide(alignment, $0) ?? alignment.type.defaultValue(in: $0) })
        var position: CGFloat = 0
        for index in items.indices {
            let size = dimensions[index].size
            let origin = axis == .horizontal ? CGPoint(x: position, y: places[index]) : CGPoint(x: places[index], y: position)
            children.append((items[index], CGRect(origin: origin, size: size), proposals[index]))
            position += along(size) + (index < gaps.count ? gaps[index] : 0)
        }
        // A spacer has no say across the stack.
        let crossEnd = children.lazy.filter { $0.0.spacer == nil }.map { axis == .horizontal ? $0.1.maxY : $0.1.maxX }.max() ?? 0
        size = axis == .horizontal ? CGSize(width: position, height: crossEnd) : CGSize(width: crossEnd, height: position)
    }

    /// Divides a length between things that `measure` says the length of when they are offered one. Without a length to divide,
    /// each has its ideal one.
    @MainActor static func share(_ total: CGFloat?, _ priorities: [Double], measure: (Int, CGFloat?) -> CGFloat) -> [(offered: CGFloat?, taken: CGFloat)] {
        guard let total else { return priorities.indices.map { (nil, measure($0, nil)) } }
        guard priorities.count > 1 else { return priorities.indices.map { (max(0, total), measure($0, max(0, total))) } }
        var lengths = [(offered: CGFloat?, taken: CGFloat)](repeating: (nil, 0), count: priorities.count), left = total
        let least = priorities.indices.map { measure($0, 0) }
        // Rounded, so that the order of those that are as flexible as each other is theirs, and not that of the errors in the last digit.
        let flexibility = priorities.indices.map { ((measure($0, .infinity) - least[$0]) * 256).rounded() }
        for priority in Set(priorities).sorted(by: >) {
            let group = priorities.indices.filter { priorities[$0] == priority }.sorted { (flexibility[$0], $0) < (flexibility[$1], $1) }
            // Those that come later are sure of the least they can take.
            let reserved = priorities.indices.filter { priorities[$0] < priority }.reduce(0) { $0 + least[$1] }
            var room = left - reserved
            for (position, index) in group.enumerated() {
                let share = max(0, room / CGFloat(group.count - position)), taken = measure(index, share)
                lengths[index] = (share, taken)
                room -= taken
                left -= taken
            }
        }
        return lengths
    }
}

@MainActor final class StackItem: LayoutItem {
    override var fillsWithPart: Bool { parts.count == 1 }
    private let axis: Axis
    private let read: () -> (items: [LayoutItem], alignment: AlignmentKey, spacing: CGFloat?)

    init(_ graph: ViewGraph, _ axis: Axis, _ read: @escaping () -> (items: [LayoutItem], alignment: AlignmentKey, spacing: CGFloat?)) {
        self.axis = axis
        self.read = read
        super.init(graph)
    }
    override var parts: [LayoutItem] { read().items }

    private var arrangements: [ProposedViewSize: StackArrangement] = [:]
    private var generation = 0

    private func arrange(_ offered: ProposedViewSize) -> StackArrangement {
        if generation != graph.layoutGeneration {
            generation = graph.layoutGeneration
            arrangements = [:]
        }
        if let known = arrangements[offered] { return known }
        let (items, alignment, spacing) = read()
        let result = StackArrangement(items, along: axis, alignment, spacing: spacing, in: offered)
        arrangements[offered] = result
        return result
    }

    override func computeSpacing() -> ViewSpacing { ViewSpacing(of: read().items.map(\.spacing), along: axis) }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { arrange(proposal).size }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? { combinedGuide(key, arrange(dimensions.proposal).children) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        for (item, place, offered) in backToFront(arrange(proposal).children, \.0) {
            item.render(place.offsetBy(dx: frame.minX, dy: frame.minY), offered, &pass)
        }
    }
}

public struct Spacer: View {
    public var minLength: CGFloat?
    nonisolated public init(minLength: CGFloat? = nil) { self.minLength = minLength }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { SpacerItem($0) } }
}

@MainActor final class SpacerItem: LayoutItem {
    /// None outside a stack, where a spacer takes all there is.
    private var axis: Axis?
    private unowned let node: LeafNode<Spacer>
    init(_ node: LeafNode<Spacer>) {
        self.node = node
        super.init(node.graph)
    }
    override var spacer: SpacerItem? { self }
    /// The others are asked first, for all that is left beside the least a spacer needs.
    override var priority: Double { -.infinity }
    override func computeSpacing() -> ViewSpacing { .none }
    override func join(stackAlong axis: Axis?) { self.axis = axis }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let least = node.view.minLength ?? 8
        let width = max(least, proposal.width ?? least), height = max(least, proposal.height ?? least)
        switch axis {
        case nil: return CGSize(width: width, height: height)
        case .horizontal: return CGSize(width: width, height: 0)
        case .vertical: return CGSize(width: 0, height: height)
        }
    }
}

/// A view that is one item with nothing in it.
@MainActor final class LeafNode<V: View>: _TypedNode<V> {
    private var item: LayoutItem!
    init(_ view: V, _ context: _NodeContext, item: (LeafNode<V>) -> LayoutItem) {
        super.init(view, context)
        self.item = item(self)
        graph.invalidateLayout()
    }
    override var items: [LayoutItem] { [item] }
}
