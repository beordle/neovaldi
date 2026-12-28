import Foundation

public struct GridItem: Sendable {
    public enum Size: Sendable { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }
    public var size: Size
    public var spacing: CGFloat?
    public var alignment: Alignment?
    public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }

    /// The columns in a width: each gets an equal share of what is left, within what it can take.
    static func columns(_ items: [GridItem], in width: CGFloat) -> [(x: CGFloat, width: CGFloat, alignment: Alignment)] {
        func gap(_ item: GridItem) -> CGFloat { item.spacing ?? 8 }
        var left = width - items.dropLast().reduce(0) { $0 + gap($1) }, waiting = items.count
        var columns: [(x: CGFloat, width: CGFloat, alignment: Alignment)] = [], x: CGFloat = 0
        for case .fixed(let fixed) in items.map(\.size) {
            left -= fixed
            waiting -= 1
        }
        for item in items {
            let alignment = item.alignment ?? .center
            let share = max(left / CGFloat(max(waiting, 1)), 0)
            switch item.size {
            case .fixed(let fixed):
                columns.append((x, fixed, alignment))
                x += fixed + gap(item)
                continue
            case .flexible(let least, let most):
                let width = min(max(share, least), most)
                columns.append((x, width, alignment))
                left -= width
                x += width + gap(item)
            case .adaptive(let least, let most):
                // As many of the least width as fit, made as wide as there is room.
                let count = max(Int((share + gap(item)) / (least + gap(item))), 1)
                let width = min(max((share - CGFloat(count - 1) * gap(item)) / CGFloat(count), least), most)
                for _ in 0..<count {
                    columns.append((x, width, alignment))
                    x += width + gap(item)
                }
                left -= share
            }
            waiting -= 1
        }
        return columns
    }
}

/// Rows of cells. All of them are made at once: "lazy" is a promise about cost that this does not give yet.
public struct LazyVGrid<Content: View>: ContainerView {
    let columns: [GridItem]
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    nonisolated(unsafe) let content: Content
    nonisolated public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.columns = columns
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { GridLayoutItem(node) }
}
@MainActor private final class GridLayoutItem<Content: View>: LayoutItem {
    private unowned let node: ContainerNode<LazyVGrid<Content>>
    init(_ node: ContainerNode<LazyVGrid<Content>>) {
        self.node = node
        super.init(node.graph)
    }
    private func arrange(_ width: CGFloat) -> (size: CGSize, cells: [(LayoutItem, CGRect, ProposedViewSize)]) {
        let columns = GridItem.columns(node.view.columns, in: width), items = node.content.items
        guard !columns.isEmpty, !items.isEmpty else { return (.zero, []) }
        let used = columns.last!.x + columns.last!.width
        let margin = node.view.alignment == .leading ? 0 : node.view.alignment == .trailing ? width - used : (width - used) / 2
        var cells: [(LayoutItem, CGRect, ProposedViewSize)] = [], y: CGFloat = 0
        for start in stride(from: 0, to: items.count, by: columns.count) {
            if start > 0 { y += node.view.spacing ?? 8 }
            let row = zip(items[start..<min(start + columns.count, items.count)], columns)
            let height = row.map { $0.measure(ProposedViewSize(width: $1.width, height: nil)).height }.max() ?? 0
            for (item, column) in row {
                let offered = ProposedViewSize(width: column.width, height: height), content = item.dimensions(offered)
                let box = ViewDimensions(item: LayoutItem(graph), size: CGSize(width: column.width, height: height), proposal: offered)
                cells.append((item, CGRect(x: margin + column.x + box[column.alignment.horizontal] - content[column.alignment.horizontal],
                                           y: y + box[column.alignment.vertical] - content[column.alignment.vertical], width: content.width, height: content.height), offered))
            }
            y += height
        }
        return (CGSize(width: width, height: y), cells)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { arrange(proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 320).size }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        for (item, place, offered) in arrange(frame.width).cells { item.render(place.offsetBy(dx: frame.minX, dy: frame.minY), offered, &pass) }
    }
}

public struct LazyVStack<Content: View>: View {
    let stack: VStack<Content>
    nonisolated public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        stack = VStack(alignment: alignment, spacing: spacing, content: content)
    }
    /// It takes the whole width, as a lazy stack does, which cannot know how wide its views will be.
    public var body: some View { stack.frame(maxWidth: .infinity, alignment: Alignment(horizontal: stack.alignment, vertical: .center)) }
}
