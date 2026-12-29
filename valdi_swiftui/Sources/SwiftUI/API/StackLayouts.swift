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
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { ViewThatFitsItem(node.graph) { [unowned node] in (node.content.items, node.view.axes) } }
}
@MainActor private final class ViewThatFitsItem: LayoutItem {
    private let read: () -> ([LayoutItem], Axis.Set)
    init(_ graph: ViewGraph, _ read: @escaping () -> ([LayoutItem], Axis.Set)) {
        self.read = read
        super.init(graph)
    }
    private func choice(_ proposal: ProposedViewSize) -> LayoutItem? {
        let (items, axes) = read()
        // Asked for its ideal length on the axes it must fit, and for what it makes of the offer on the other.
        let ideal = ProposedViewSize(width: axes.contains(.horizontal) ? nil : proposal.width, height: axes.contains(.vertical) ? nil : proposal.height)
        return items.dropLast().first { item in
            let size = item.measure(ideal)
            return !(axes.contains(.horizontal) && size.width > proposal.width ?? .infinity) && !(axes.contains(.vertical) && size.height > proposal.height ?? .infinity)
        } ?? items.last
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { choice(proposal)?.measure(proposal) ?? .zero }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        choice(dimensions.proposal).flatMap { $0.guide(key, ViewDimensions(item: $0, size: dimensions.size, proposal: dimensions.proposal)) }
    }
    override func join(stackAlong axis: Axis?) { read().0.forEach { $0.join(stackAlong: axis) } }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { choice(proposal)?.render(frame, proposal, &pass) }
}
