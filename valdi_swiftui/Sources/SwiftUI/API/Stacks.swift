import Foundation

/// A view that lays out what its content puts into it as one item.
@MainActor protocol ContainerView: View where Body == Never {
    associatedtype Content: View
    var content: Content { get }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem
}
extension ContainerView {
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
    override var children: [_ViewNode] { [content] }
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
    override var barTraits: BarTraits { BarTraits(of: read().0) }
    private var current: OverlapItem {
        overlap.alignment = read().1
        return overlap
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { current.measure(proposal) }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? { current.guide(key, dimensions) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { current.render(frame, proposal, &pass) }
}

/// Lays out along one axis: what is least flexible is asked first, and each is offered an equal part of what is left.
@MainActor final class StackItem: LayoutItem {
    private static let defaultSpacing: CGFloat = 8
    private let axis: Axis
    private let read: () -> (items: [LayoutItem], alignment: AlignmentKey, spacing: CGFloat?)

    init(_ graph: ViewGraph, _ axis: Axis, _ read: @escaping () -> (items: [LayoutItem], alignment: AlignmentKey, spacing: CGFloat?)) {
        self.axis = axis
        self.read = read
        super.init(graph)
    }
    override var barTraits: BarTraits { BarTraits(of: read().items) }

    private struct Arrangement {
        var size = CGSize.zero
        var children: [(LayoutItem, CGRect, ProposedViewSize)] = []
    }
    private var arrangements: [ProposedViewSize: Arrangement] = [:]
    private var generation = 0

    private func along(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.width : size.height }
    private func proposal(_ along: CGFloat?, _ across: CGFloat?) -> ProposedViewSize {
        axis == .horizontal ? ProposedViewSize(width: along, height: across) : ProposedViewSize(width: across, height: along)
    }

    private func arrange(_ offered: ProposedViewSize) -> Arrangement {
        if generation != graph.layoutGeneration {
            generation = graph.layoutGeneration
            arrangements = [:]
        }
        if let known = arrangements[offered] { return known }
        let result = compute(offered)
        arrangements[offered] = result
        return result
    }

    private func compute(_ offered: ProposedViewSize) -> Arrangement {
        let (items, alignment, spacing) = read()
        guard !items.isEmpty else { return Arrangement() }
        items.forEach { $0.join(stackAlong: axis) }
        let gaps = zip(items, items.dropFirst()).map { a, b in
            spacing ?? (a.spacer != nil || b.spacer != nil ? 0 : Self.defaultSpacing)
        }
        let total = axis == .horizontal ? offered.width : offered.height
        let across = axis == .horizontal ? offered.height : offered.width
        var proposals = [ProposedViewSize](repeating: proposal(nil, across), count: items.count)

        if let total {
            var left = total - gaps.reduce(0, +)
            let isAlone = items.count == 1
            let least = items.map { isAlone ? 0 : along($0.measure(proposal(0, across))) }
            let flexibility = items.indices.map { isAlone ? 0 : along(items[$0].measure(proposal(.infinity, across))) - least[$0] }
            let priorities = Set(items.map(\.priority)).sorted(by: >)
            for priority in priorities {
                let group = items.indices.filter { items[$0].priority == priority }.sorted { (flexibility[$0], $0) < (flexibility[$1], $1) }
                // Those that come later are sure of the least they can take.
                let reserved = items.indices.filter { items[$0].priority < priority }.reduce(0) { $0 + least[$1] }
                var room = left - reserved
                for (position, index) in group.enumerated() {
                    let share = max(0, room / CGFloat(group.count - position))
                    proposals[index] = proposal(share, across)
                    let taken = along(items[index].measure(proposals[index]))
                    room -= taken
                    left -= taken
                }
            }
        }

        let dimensions = items.indices.map { items[$0].dimensions(proposals[$0]) }
        let places = placesOnALine(dimensions.map { $0.item.guide(alignment, $0) ?? alignment.type.defaultValue(in: $0) })
        var result = Arrangement()
        var position: CGFloat = 0
        for index in items.indices {
            let size = dimensions[index].size
            let cross = places[index]
            let origin = axis == .horizontal ? CGPoint(x: position, y: cross) : CGPoint(x: cross, y: position)
            let frame = CGRect(origin: origin, size: size)
            result.children.append((items[index], frame, proposals[index]))
            position += along(size) + (index < gaps.count ? gaps[index] : 0)
        }
        // A spacer has no say across the stack.
        let measured = result.children.filter { $0.0.spacer == nil }
        let crossEnd = measured.map { axis == .horizontal ? $0.1.maxY : $0.1.maxX }.max() ?? 0
        result.size = axis == .horizontal ? CGSize(width: position, height: crossEnd) : CGSize(width: crossEnd, height: position)
        return result
    }

    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { arrange(proposal).size }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? { combinedGuide(key, arrange(dimensions.proposal).children) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        for (item, place, offered) in arrange(proposal).children {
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
    override func join(stackAlong axis: Axis) { self.axis = axis }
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

// MARK: GeometryReader

@MainActor public struct GeometryProxy {
    public let size: CGSize
    let frame: CGRect
}

public struct GeometryReader<Content: View>: View {
    public nonisolated(unsafe) var content: (GeometryProxy) -> Content
    nonisolated public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) { self.content = content }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { GeometryNode(view, context) }
}

/// Its content is made once its place is known, in the middle of a layout.
@MainActor private final class GeometryNode<Content: View>: _TypedNode<GeometryReader<Content>> {
    private var content: _TypedNode<Content>?
    private var item: GeometryItem!
    private var size: CGSize?

    override init(_ view: GeometryReader<Content>, _ context: _NodeContext) {
        super.init(view, context)
        item = GeometryItem(graph)
        item.resolve = { [unowned self] size in contentItems(size) }
        graph.invalidateLayout()
    }
    override var items: [LayoutItem] { [item] }
    override var children: [_ViewNode] { content.map { [$0] } ?? [] }
    override func evaluate() {
        guard let size else { return }
        let value = view.content(GeometryProxy(size: size, frame: CGRect(origin: .zero, size: size)))
        if let content { content.update(value, environment) } else {
            content = Content._makeNode(value, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
    private func contentItems(_ size: CGSize) -> [LayoutItem] {
        if size != self.size {
            self.size = size
            graph.evaluate(self)
        }
        return content?.items ?? []
    }
}

@MainActor private final class GeometryItem: LayoutItem {
    var resolve: (CGSize) -> [LayoutItem] = { _ in [] }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let inside = ProposedViewSize(frame.size)
        for item in resolve(frame.size) { item.render(CGRect(origin: frame.origin, size: item.measure(inside)), inside, &pass) }
    }
}
