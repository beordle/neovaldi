import Foundation

// MARK: The rows of a menu

/// Where things stand in a menu, and how it groups them, whether they are buttons or the choices of a picker.
@MainActor enum MenuRows {
    static let row: CGFloat = 42, inset: CGFloat = 28, icon: CGFloat = 24, iconGap: CGFloat = 12
    static let margin: CGFloat = 10, line: CGFloat = 21, lineInset: CGFloat = 24
    enum Part { case row(LayoutItem), title(LayoutItem), line(below: LayoutItem) }

    /// A section and the choices of a picker are groups, a divider starts one; between two there is a line.
    static func parts(_ items: [LayoutItem], areChoices: Bool = false) -> [Part] {
        var parts: [Part] = [], last: LayoutItem?, isApart = false
        func add(_ item: LayoutItem, _ part: Part) {
            if isApart, let last { parts.append(.line(below: last)) }
            isApart = false
            parts.append(part)
            last = item
        }
        func walk(_ items: [LayoutItem]) {
            for item in items {
                if item.bare is DividerItem { isApart = true } else if let section = item.bare as? SectionItem {
                    let (title, rows, note) = section.read()
                    isApart = true
                    title.forEach { add($0, .title($0)) }
                    walk(rows)
                    note.forEach { add($0, .title($0)) }
                    isApart = true
                } else {
                    let isGroup = item.bare is any MenuGroup
                    if isGroup { isApart = true }
                    // What is no control is only read: it has not the height of a row, nor its margins.
                    add(item, isGroup || areChoices || item.measure(ProposedViewSize(width: nil, height: nil)).height >= row ? .row(item) : .title(item))
                    if isGroup { isApart = true }
                }
            }
        }
        walk(items)
        return parts
    }
    /// The first ones at the bottom, each title still above what it is of.
    static func upsideDown(_ parts: [Part]) -> [Part] {
        var groups: [(titles: [Part], rows: [Part])] = [([], [])], lines: [Part] = []
        for part in parts {
            switch part {
            case .line: lines.append(part); groups.append(([], []))
            case .title: if groups[groups.count - 1].rows.isEmpty { groups[groups.count - 1].titles.append(part) } else { groups[groups.count - 1].rows.append(part) }
            case .row: groups[groups.count - 1].rows.append(part)
            }
        }
        var result: [Part] = []
        for (index, group) in groups.enumerated().reversed() {
            result += group.titles + group.rows.reversed()
            if index > 0 { result.append(lines[index - 1]) }
        }
        return result
    }
    static func drawLine(below item: LayoutItem, _ frame: CGRect, _ environment: EnvironmentValues, _ pass: inout RenderPass) {
        pass.add(item.elementID("group line"), "view", CGRect(x: frame.minX + lineInset, y: frame.midY - 0.5, width: max(frame.width - 2 * lineInset, 0), height: 1),
                 ["background": .string(Color.rowSeparator.resolved(in: environment).css)])
    }
}
/// Rows that belong together in a menu.
@MainActor protocol MenuGroup {}

struct MenuStack<Content: View>: ContainerView {
    let content: Content
    let isUpsideDown: @MainActor () -> Bool
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { MenuStackItem(node.graph) { [unowned node] in (node.content.items, node.environment, node.view.isUpsideDown()) } }
}
@MainActor private final class MenuStackItem: LayoutItem {
    private let read: () -> ([LayoutItem], EnvironmentValues, Bool)
    init(_ graph: ViewGraph, _ read: @escaping () -> ([LayoutItem], EnvironmentValues, Bool)) {
        self.read = read
        super.init(graph)
    }
    private func title(_ width: CGFloat?) -> ProposedViewSize { ProposedViewSize(width: width.map { max($0 - 2 * MenuRows.inset, 0) }, height: nil) }
    private func size(_ part: MenuRows.Part, _ width: CGFloat?) -> CGSize {
        switch part {
        case .row(let item): return item.measure(ProposedViewSize(width: width, height: nil))
        case .title(let item):
            let size = item.measure(title(width))
            return CGSize(width: size.width + 2 * MenuRows.inset, height: size.height + 12)
        case .line: return CGSize(width: 0, height: MenuRows.line)
        }
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let sizes = MenuRows.parts(read().0).map { size($0, proposal.width) }
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0, height: sizes.reduce(2 * MenuRows.margin) { $0 + $1.height })
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let (items, environment, isUpsideDown) = read(), parts = MenuRows.parts(items)
        var y = frame.minY + MenuRows.margin
        for part in isUpsideDown ? MenuRows.upsideDown(parts) : parts {
            let size = size(part, frame.width), place = CGRect(x: frame.minX, y: y, width: frame.width, height: size.height)
            switch part {
            case .row(let item): item.render(CGRect(origin: place.origin, size: size), ProposedViewSize(width: frame.width, height: nil), &pass)
            case .title(let item): item.render(CGRect(x: place.minX + MenuRows.inset, y: y + 6, width: size.width - 2 * MenuRows.inset, height: size.height - 12), title(frame.width), &pass)
            case .line(let above): MenuRows.drawLine(below: above, place, environment, &pass)
            }
            y += size.height
        }
    }
}
