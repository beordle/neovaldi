import Foundation

/// The stacks as layouts, to be chosen between in an `AnyLayout`.
@frozen public struct HStackLayout: Layout {
    public var alignment: VerticalAlignment
    public var spacing: CGFloat?
    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
    public typealias Cache = _StackLayoutCache
    public static var layoutProperties: LayoutProperties { .along(.horizontal) }
    public func makeCache(subviews: Subviews) -> Cache { Cache() }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        cache.arrange(subviews, .horizontal, alignment.key, spacing, proposal).size
    }
    public func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { ViewSpacing(of: subviews.map(\.spacing), along: .horizontal) }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        cache.arrange(subviews, .horizontal, alignment.key, spacing, proposal).place(subviews, bounds)
    }
}
@frozen public struct VStackLayout: Layout {
    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
    public typealias Cache = _StackLayoutCache
    public static var layoutProperties: LayoutProperties { .along(.vertical) }
    public func makeCache(subviews: Subviews) -> Cache { Cache() }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        cache.arrange(subviews, .vertical, alignment.key, spacing, proposal).size
    }
    public func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { ViewSpacing(of: subviews.map(\.spacing), along: .vertical) }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        cache.arrange(subviews, .vertical, alignment.key, spacing, proposal).place(subviews, bounds)
    }
}
extension LayoutProperties {
    static func along(_ axis: Axis) -> LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = axis
        return properties
    }
}
/// What a stack has worked out for each size it was offered.
public struct _StackLayoutCache {
    private var known: [ProposedViewSize: StackArrangement] = [:]
    init() {}
    mutating func arrange(_ subviews: LayoutSubviews, _ axis: Axis, _ alignment: AlignmentKey, _ spacing: CGFloat?, _ proposal: ProposedViewSize) -> StackArrangement {
        if let known = known[proposal] { return known }
        let result = MainActor.assumeIsolated { UncheckedBox(StackArrangement(Array(subviews.items), along: axis, alignment, spacing: spacing, in: proposal)) }.value
        known[proposal] = result
        return result
    }
}
extension StackArrangement {
    fileprivate func place(_ subviews: LayoutSubviews, _ bounds: CGRect) {
        for (subview, (_, frame, proposal)) in zip(subviews, children) { subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: proposal) }
    }
}

@frozen public struct ZStackLayout: Layout {
    public var alignment: Alignment
    public init(alignment: Alignment = .center) { self.alignment = alignment }
    private func arrange(_ subviews: Subviews, _ proposal: ProposedViewSize) -> (size: CGSize, frames: [CGRect]) {
        MainActor.assumeIsolated {
            let (size, frames) = OverlapItem.arrange(Array(subviews.items), alignment, proposal)
            return (size, frames.map(\.1))
        }
    }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { arrange(subviews, proposal).size }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for (subview, frame) in zip(subviews, arrange(subviews, proposal).frames) { subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: proposal) }
    }
}

// MARK: ViewThatFits

/// Shows the first of its views whose ideal size has room, or the last.
public struct ViewThatFits<Content: View>: ContainerView {
    let axes: Axis.Set
    nonisolated(unsafe) let content: Content
    nonisolated public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.content = content()
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { ViewThatFitsItem(node) { [unowned node] in (node.content.pieces.flat, node.view.axes) } }
}
@MainActor private final class ViewThatFitsItem: LayoutItem {
    private typealias View = (item: LayoutItem, node: _ViewNode)
    private unowned let node: _ViewNode
    private let read: () -> ([(item: LayoutItem, node: _ViewNode)], Axis.Set)
    private weak var shown: LayoutItem?
    init(_ node: _ViewNode, _ read: @escaping () -> ([(item: LayoutItem, node: _ViewNode)], Axis.Set)) {
        self.node = node
        self.read = read
        super.init(node.graph)
    }
    private func choice(_ proposal: ProposedViewSize) -> View? {
        let (views, axes) = read()
        // Asked for its ideal length on the axes it must fit, and for what it makes of the offer on the other.
        let ideal = ProposedViewSize(width: axes.contains(.horizontal) ? nil : proposal.width, height: axes.contains(.vertical) ? nil : proposal.height)
        return views.dropLast().first { view in
            let size = view.item.measure(ideal)
            return !(axes.contains(.horizontal) && size.width > proposal.width ?? .infinity) && !(axes.contains(.vertical) && size.height > proposal.height ?? .infinity)
        } ?? views.last
    }
    override var parts: [LayoutItem] { read().0.map(\.item).filter { $0 === shown } }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { choice(proposal)?.item.measure(proposal) ?? .zero }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        choice(dimensions.proposal).flatMap { $0.item.guide(key, ViewDimensions(item: $0.item, size: dimensions.size, proposal: dimensions.proposal)) }
    }
    override func join(stackAlong axis: Axis?) { read().0.forEach { $0.item.join(stackAlong: axis) } }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let view = choice(proposal)
        shown = view?.item
        // The others are there to be measured, and else as if they were not.
        node.note(read().0.map(\.node), shown: view.map { [$0.node] } ?? [])
        view?.item.render(frame, proposal, &pass)
    }
}
