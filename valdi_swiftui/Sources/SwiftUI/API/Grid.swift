import Foundation

/// Rows whose cells stand below each other in columns. All of them are made at once.
@frozen public struct Grid<Content: View>: ContainerView {
    let layout: GridLayout
    nonisolated(unsafe) let content: Content
    nonisolated public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        layout = GridLayout(alignment: alignment, horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing)
        self.content = content()
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        LayoutContainerItem(node.graph) { [unowned node] in (node.view.layout, node.content.items, node.environment.layoutDirection) }
    }
}

/// The cells of one row. What is put on the row is put on each of them; outside of a grid it is a group.
@frozen public struct GridRow<Content: View>: View {
    nonisolated(unsafe) let content: Content
    let alignment: VerticalAlignment?
    nonisolated public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.alignment = alignment
    }
    public var body: some View { content.modifier(GridRowModifier(alignment: alignment)) }
}
private struct GridRowModifier: PrimitiveModifier, Equatable {
    let alignment: VerticalAlignment?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { GridCellItem(self, inner, node) }
}
/// Which row a cell is in: all that its row made say the same.
private struct GridRowTrait {
    let row: ObjectIdentifier
    let alignment: VerticalAlignment?
}
@MainActor private final class GridCellItem: ModifierItem<GridRowModifier> {
    override var spacer: SpacerItem? { inner.spacer }
    override func trait(_ key: ObjectIdentifier) -> Any? {
        key == ObjectIdentifier(GridRowTrait.self) ? GridRowTrait(row: ObjectIdentifier(node), alignment: modifier.alignment) : inner.trait(key)
    }
}

private enum GridColumns {}
private enum GridAnchor {}
private enum GridUnsized {}
private enum GridColumnGuide {}
extension View {
    nonisolated public func gridCellColumns(_ count: Int) -> some View { modifier(TraitModifier(GridColumns.self, count)) }
    nonisolated public func gridCellAnchor(_ anchor: UnitPoint) -> some View { modifier(TraitModifier(GridAnchor.self, anchor)) }
    nonisolated public func gridCellUnsizedAxes(_ axes: Axis.Set) -> some View { modifier(TraitModifier(GridUnsized.self, axes)) }
    nonisolated public func gridColumnAlignment(_ guide: HorizontalAlignment) -> some View { modifier(TraitModifier(GridColumnGuide.self, guide)) }
}

@frozen public struct GridLayout: Layout {
    public var alignment: Alignment
    public var horizontalSpacing: CGFloat?
    public var verticalSpacing: CGFloat?
    public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        self.alignment = alignment
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }
    public struct Cache { fileprivate var known: [ProposedViewSize: GridArrangement] = [:] }
    public func makeCache(subviews: Subviews) -> Cache { Cache() }
    private func arrange(_ subviews: Subviews, _ proposal: ProposedViewSize, _ cache: inout Cache) -> GridArrangement {
        if let known = cache.known[proposal] { return known }
        let arrangement = MainActor.assumeIsolated { GridArrangement(Array(subviews.items), self, proposal) }
        cache.known[proposal] = arrangement
        return arrangement
    }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize { arrange(subviews, proposal, &cache).size }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        for (subview, (origin, offered)) in zip(subviews, arrange(subviews, proposal, &cache).cells) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: offered)
        }
    }
}

private struct GridArrangement: Sendable {
    private(set) var size = CGSize.zero
    private(set) var cells: [(origin: CGPoint, offered: ProposedViewSize)] = []

    @MainActor private struct Cell {
        let item: LayoutItem
        let row: Int, column: Int
        var span: Int
        let anchor: UnitPoint?
        let unsized: Axis.Set
        /// Whether it stands in no row, and so is as wide as the grid.
        let isAlone: Bool
        /// In several columns there is no one guide to go by: such a cell has its content at a point, as one that says so itself.
        var goesByPoint: Bool { anchor != nil || span > 1 || isAlone }
    }

    @MainActor init(_ items: [LayoutItem], _ layout: GridLayout, _ proposal: ProposedViewSize) {
        guard !items.isEmpty else { return }
        var all: [Cell] = [], rowGuides: [VerticalAlignment] = [], last: ObjectIdentifier?, column = 0, columnCount = 1
        for item in items {
            func trait<K, V>(_ key: K.Type) -> V? { item.trait(ObjectIdentifier(key)) as? V }
            let row: GridRowTrait? = trait(GridRowTrait.self)
            if row == nil || row!.row != last {
                rowGuides.append(row?.alignment ?? layout.alignment.vertical)
                column = 0
            }
            last = row?.row
            // A view in no row is one, as wide as the grid.
            let span = row == nil ? 0 : max(trait(GridColumns.self) ?? 1, 1)
            all.append(Cell(item: item, row: rowGuides.count - 1, column: column, span: span, anchor: trait(GridAnchor.self), unsized: trait(GridUnsized.self) ?? [], isAlone: row == nil))
            column += span
            columnCount = max(columnCount, column)
        }
        for index in all.indices where all[index].span == 0 { all[index].span = columnCount }

        let acrossGap = layout.horizontalSpacing ?? 8, downGap = layout.verticalSpacing ?? 8
        var columnGuides = Array(repeating: layout.alignment.horizontal, count: columnCount)
        for cell in all { if let guide = cell.item.trait(ObjectIdentifier(GridColumnGuide.self)) as? HorizontalAlignment { columnGuides[cell.column] = guide } }

        // Columns share the width as the views of a stack do; each is as wide as the widest of its cells wants to be.
        let single = Dictionary(grouping: all.filter { $0.span == 1 && !$0.unsized.contains(.horizontal) }, by: \.column)
        var widths = StackArrangement.share(proposal.width.map { $0 - CGFloat(columnCount - 1) * acrossGap }, Array(repeating: 0, count: columnCount)) { column, width in
            single[column]?.map { $0.item.measure(ProposedViewSize(width: width, height: nil)).width }.max() ?? 0
        }.map(\.taken)
        func width(_ cell: Cell) -> CGFloat { widths[cell.column..<cell.column + cell.span].reduce(0, +) + CGFloat(cell.span - 1) * acrossGap }
        for cell in all.sorted(by: { $0.span < $1.span }) where cell.span > 1 && !cell.unsized.contains(.horizontal) {
            // It is offered what the other columns leave, and makes its own wider if it takes more than they are.
            let own = width(cell), rest = widths.reduce(0, +) + CGFloat(columnCount - 1) * acrossGap - own
            let more = cell.item.measure(ProposedViewSize(width: proposal.width.map { max($0 - rest, own) }, height: nil)).width - own
            if more > 0 { for column in cell.column..<cell.column + cell.span { widths[column] += more / CGFloat(cell.span) } }
        }

        // Rows share the height in the same way.
        let rows = Dictionary(grouping: all, by: \.row)
        let heights = StackArrangement.share(proposal.height.map { $0 - CGFloat(rowGuides.count - 1) * downGap }, Array(repeating: 0, count: rowGuides.count)) { row, height in
            let sized = rows[row]!.filter { !$0.unsized.contains(.vertical) }.map { (cell: $0, content: $0.item.dimensions(ProposedViewSize(width: width($0), height: height))) }
            let onLine = rowGuides[row].isBaseline ? sized.filter { !$0.cell.goesByPoint }.map(\.content) : []
            return max(zip(placesOnALine(onLine.map { $0[rowGuides[row]] }), onLine).map { $0 + $1.height }.max() ?? 0, sized.map(\.content.height).max() ?? 0)
        }.map(\.taken)

        var lefts: [CGFloat] = [], tops: [CGFloat] = [], x: CGFloat = 0, y: CGFloat = 0
        for width in widths { lefts.append(x); x += width + acrossGap }
        for height in heights { tops.append(y); y += height + downGap }
        size = CGSize(width: x - acrossGap, height: y - downGap)

        for (row, guide) in rowGuides.enumerated() {
            let inRow = rows[row]!, boxes = inRow.map { CGSize(width: width($0), height: heights[row]) }
            let contents = zip(inRow, boxes).map { $0.item.dimensions(ProposedViewSize($1)) }
            let onLine = guide.isBaseline ? inRow.indices.filter { !inRow[$0].goesByPoint } : []
            let lines = Dictionary(uniqueKeysWithValues: zip(onLine, placesOnALine(onLine.map { contents[$0][guide] })))
            for (index, cell) in inRow.enumerated() {
                let content = contents[index], box = ViewDimensions(item: LayoutItem(cell.item.graph), size: boxes[index], proposal: ProposedViewSize(boxes[index]))
                var place: CGPoint
                let across = columnGuides[cell.column]
                if cell.goesByPoint {
                    // Where the guides lie in the cell, unless it says where.
                    let anchor = cell.anchor ?? UnitPoint(x: box.width > 0 ? box[across] / box.width : 0, y: box.height > 0 ? box[guide] / box.height : 0)
                    place = CGPoint(x: anchor.x * (box.width - content.width), y: anchor.y * (box.height - content.height))
                } else {
                    place = CGPoint(x: box[across] - content[across], y: lines[index] ?? box[guide] - content[guide])
                }
                place.x += lefts[cell.column]
                place.y += tops[row]
                cells.append((place, ProposedViewSize(boxes[index])))
            }
        }
    }
}
extension VerticalAlignment { fileprivate var isBaseline: Bool { self == .firstTextBaseline || self == .lastTextBaseline } }
