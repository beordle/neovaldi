import Foundation

public struct PinnedScrollableViews: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let sectionHeaders = PinnedScrollableViews(rawValue: 1), sectionFooters = PinnedScrollableViews(rawValue: 2)
}

/// A stack that makes a view when a scroll view brings it in sight.
public struct LazyVStack<Content: View>: ContainerView {
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let pinnedViews: PinnedScrollableViews
    nonisolated(unsafe) let content: Content
    nonisolated public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }
    static var isLazy: Bool { true }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        LazyItem(node) { [unowned node] in
            let view = node.view, alignment = Alignment(horizontal: view.alignment, vertical: .center)
            return LazySetup(pieces: node.content.pieces, axis: .vertical, lanes: nil, alignment: alignment, spacing: view.spacing, pinned: view.pinnedViews)
        }
    }
}
public struct LazyHStack<Content: View>: ContainerView {
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    let pinnedViews: PinnedScrollableViews
    nonisolated(unsafe) let content: Content
    nonisolated public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }
    static var isLazy: Bool { true }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        LazyItem(node) { [unowned node] in
            let view = node.view, alignment = Alignment(horizontal: .center, vertical: view.alignment)
            return LazySetup(pieces: node.content.pieces, axis: .horizontal, lanes: nil, alignment: alignment, spacing: view.spacing, pinned: view.pinnedViews)
        }
    }
}

public struct LazyVGrid<Content: View>: ContainerView {
    let columns: [GridItem]
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let pinnedViews: PinnedScrollableViews
    nonisolated(unsafe) let content: Content
    nonisolated public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.columns = columns
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }
    static var isLazy: Bool { true }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        LazyItem(node) { [unowned node] in
            let view = node.view, alignment = Alignment(horizontal: view.alignment, vertical: .center)
            return LazySetup(pieces: node.content.pieces, axis: .vertical, lanes: view.columns, alignment: alignment, spacing: view.spacing, pinned: view.pinnedViews)
        }
    }
}
public struct LazyHGrid<Content: View>: ContainerView {
    let rows: [GridItem]
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    let pinnedViews: PinnedScrollableViews
    nonisolated(unsafe) let content: Content
    nonisolated public init(rows: [GridItem], alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.rows = rows
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }
    static var isLazy: Bool { true }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        LazyItem(node) { [unowned node] in
            let view = node.view, alignment = Alignment(horizontal: .center, vertical: view.alignment)
            return LazySetup(pieces: node.content.pieces, axis: .horizontal, lanes: view.rows, alignment: alignment, spacing: view.spacing, pinned: view.pinnedViews)
        }
    }
}

struct LazySetup {
    let pieces: [Piece]
    let axis: Axis
    /// The columns of a grid that grows down, or the rows of one that grows across; none in a stack.
    let lanes: [GridItem]?
    let alignment: Alignment
    let spacing: CGFloat?
    let pinned: PinnedScrollableViews
}

/// Lines of views, one after another. Only those in sight are made and measured: the others count with the length that they had
/// when they were, or with the mean of those that are known.
@MainActor final class LazyItem: LayoutItem {
    override var fillsWithPart: Bool { parts.count == 1 }
    private unowned let node: _ViewNode
    private let read: () -> LazySetup
    private var lengths: [ObjectIdentifier: CGFloat] = [:]
    private var mean: CGFloat?
    /// How long the views of an element are together, by the place whose element it is. `isWhole` if they are sections, which share no line.
    private var families: [ObjectIdentifier: (length: CGFloat, isWhole: Bool)] = [:]
    /// Those that showed last, which are measured each time.
    private var inSight: Set<ObjectIdentifier> = []

    init(_ node: _ViewNode, _ read: @escaping () -> LazySetup) {
        self.node = node
        self.read = read
        super.init(node.graph)
    }

    private enum Role { case header, cell, footer }
    private struct Slot {
        let piece: Piece
        let role: Role
        let section: Int
        /// The elements that it is of, by their numbers in `elements`.
        var elements: [Int] = []
        var unmade: Piece.Unmade? { if case .unmade(let unmade) = piece { unmade } else { nil } }
        var item: LayoutItem? { if case .item(let item, _) = piece { item } else { nil } }
        var node: _ViewNode? { if case .item(_, let node) = piece { node } else { nil } }
    }
    private struct Cell {
        let item: LayoutItem
        let node: _ViewNode
        let role: Role
        let section: Int
        let frame: CGRect
        let offered: ProposedViewSize
    }
    private struct Arrangement {
        var length: CGFloat = 0, across: CGFloat = 0
        var cells: [Cell] = []
        /// Of all views that are made, also those that do not show.
        var nodes: [_ViewNode] = []
        /// Where each section begins and ends.
        var sections: [Int: (start: CGFloat, end: CGFloat)] = [:]
    }
    private struct Guess {
        let slot: Slot
        let start, length: CGFloat
        /// Whether a scroll view that looks for a view with this identity has to go here.
        @MainActor func has(identity: AnyHashable) -> Bool {
            slot.unmade?.id == identity || slot.item?.has(identity: identity) ?? false || slot.node?.contains(identity: identity) ?? false
        }
    }

    private var sectionCount = 0
    /// The elements that are made, with where their views begin and end.
    private var elements: [(family: ObjectIdentifier, section: Int, isWhole: Bool, start: CGFloat?, end: CGFloat)] = []
    private func slots(_ pieces: [Piece], _ role: Role, _ section: Int, _ of: [Int] = []) -> [Slot] {
        pieces.flatMap { piece -> [Slot] in
            switch piece {
            case .unmade(let unmade) where unmade.isMade: return slots(ofElement: unmade, role, section, of)
            case .item, .unmade: return [Slot(piece: piece, role: role, section: section, elements: of)]
            case .section(let inner):
                sectionCount += 1
                let own = sectionCount
                return slots(inner.header, .header, own, of) + slots(inner.content, .cell, own, of) + slots(inner.footer, .footer, own, of)
            }
        }
    }
    private func slots(ofElement unmade: Piece.Unmade, _ role: Role, _ section: Int, _ of: [Int]) -> [Slot] {
        elements.append((unmade.family, section, false, nil, 0))
        return slots(unmade.make(), role, section, of + [elements.count - 1])
    }

    /// Goes along all lines. With no `sight` it measures those that showed last.
    private func walk(_ setup: LazySetup, _ across: CGFloat?, _ sight: ClosedRange<CGFloat>?, guesses: inout [Guess]?) -> Arrangement {
        let axis = setup.axis
        func along(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.width : size.height }
        func sideways(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.height : size.width }
        func proposal(_ along: CGFloat?, _ across: CGFloat?) -> ProposedViewSize {
            axis == .horizontal ? ProposedViewSize(width: along, height: across) : ProposedViewSize(width: across, height: along)
        }
        func offset(_ item: LayoutItem, _ content: ViewDimensions, _ box: CGSize, _ alignment: Alignment) -> CGPoint {
            let box = ViewDimensions(item: LayoutItem(graph), size: box, proposal: content.proposal)
            return CGPoint(x: box[alignment.horizontal] - content[alignment.horizontal], y: box[alignment.vertical] - content[alignment.vertical])
        }
        let lanes = setup.lanes.map { GridItem.columns($0, in: across ?? 0) } ?? []
        let used = lanes.last.map { $0.x + $0.width } ?? 0
        let laneStart = across.map { across -> CGFloat in
            let place = offset(LayoutItem(graph), ViewDimensions(item: LayoutItem(graph), size: axis == .horizontal ? CGSize(width: 0, height: used) : CGSize(width: used, height: 0), proposal: .zero),
                               axis == .horizontal ? CGSize(width: 0, height: across) : CGSize(width: across, height: 0), setup.alignment)
            return axis == .horizontal ? place.y : place.x
        } ?? 0

        sectionCount = 0
        elements = []
        var slots = slots(setup.pieces, .cell, 0), result = Arrangement(), position: CGFloat = 0, index = 0, last: LayoutItem?
        var seen: Set<ObjectIdentifier> = [], alive: Set<ObjectIdentifier> = []
        while index < slots.count {
            let first = slots[index]
            var end = index + 1
            if first.role == .cell { while end < slots.count, end - index < lanes.count, slots[end].role == .cell, slots[end].section == first.section, !isWhole(slots[end]), !isWhole(first) { end += 1 } }
            let line = slots[index..<end]
            var gap = setup.spacing ?? 8
            if setup.spacing == nil, let last, let next = first.item { gap = last.spacing.distance(to: next.spacing, along: axis) }
            let start = index == 0 ? 0 : position + gap
            let guess = line.map { $0.item.flatMap { lengths[ObjectIdentifier($0)] } ?? $0.unmade.flatMap { families[$0.family]?.length } ?? mean ?? 44 }.max()!
            let isPinned = isPinned(first.role, setup)
            let shows = sight.map { start <= $0.upperBound && start + guess >= $0.lowerBound } ?? line.contains { $0.item.map { inSight.contains(ObjectIdentifier($0)) } ?? false }
            var length = guess
            // The first tells how long the others may be.
            if shows || isPinned || mean == nil {
                if let at = line.indices.first(where: { slots[$0].unmade != nil }) {
                    let slot = slots[at]
                    slots.replaceSubrange(at...at, with: graph.make { self.slots(ofElement: slot.unmade!, slot.role, slot.section, slot.elements) })
                    continue
                }
                let items = line.map { $0.item! }
                items.forEach { $0.join(stackAlong: axis) }
                let isRow = first.role == .cell && !lanes.isEmpty
                let widths = items.indices.map { isRow ? lanes[$0].width : across }
                length = zip(items, widths).map { along($0.measure(proposal(nil, $1))) }.max()!
                for (place, item) in items.enumerated() {
                    let key = ObjectIdentifier(item)
                    lengths[key] = length
                    mean = mean ?? length
                    if shows || isPinned { seen.insert(key) }
                    let offered = isRow ? proposal(length, widths[place]) : proposal(nil, across), content = item.dimensions(offered)
                    let lane = widths[place] ?? sideways(content.size), box = axis == .horizontal ? CGSize(width: length, height: lane) : CGSize(width: lane, height: length)
                    var origin = offset(item, content, box, isRow ? lanes[place].alignment : setup.alignment)
                    let before = isRow ? laneStart + lanes[place].x : 0
                    if axis == .horizontal { origin.x += start; origin.y += before } else { origin.x += before; origin.y += start }
                    result.across = max(result.across, before + lane)
                    result.cells.append(Cell(item: item, node: slots[index + place].node!, role: first.role, section: first.section, frame: CGRect(origin: origin, size: content.size), offered: offered))
                }
            } else if guesses != nil {
                for slot in line { guesses!.append(Guess(slot: slot, start: start, length: length)) }
            }
            position = start + length
            for slot in line {
                if let item = slot.item { alive.insert(ObjectIdentifier(item)) }
                for element in slot.elements {
                    if elements[element].start == nil { elements[element].start = start }
                    elements[element].end = position
                    if slot.section != elements[element].section { elements[element].isWhole = true }
                }
            }
            result.sections[first.section] = (result.sections[first.section]?.start ?? start, position)
            last = slots[end - 1].item
            index = end
        }
        result.length = position
        result.nodes = slots.compactMap(\.node)
        if sight != nil {
            inSight = seen
            lengths = lengths.filter { alive.contains($0.key) }
            mean = lengths.isEmpty ? nil : lengths.values.reduce(0, +) / CGFloat(lengths.count)
            families = Dictionary(grouping: elements, by: \.family).mapValues { made in
                (made.reduce(0) { $0 + $1.end - ($1.start ?? 0) } / CGFloat(made.count), made.contains(where: \.isWhole))
            }
        }
        return result
    }

    private func isPinned(_ role: Role, _ setup: LazySetup) -> Bool { role == .header && setup.pinned.contains(.sectionHeaders) || role == .footer && setup.pinned.contains(.sectionFooters) }
    private func isNear(_ section: (start: CGFloat, end: CGFloat), _ sight: ClosedRange<CGFloat>) -> Bool { section.start <= sight.upperBound && section.end >= sight.lowerBound }
    private var shown: [LayoutItem] = []
    /// Of those that showed last, the ones that are still there: this is asked before a layout too, when rows have gone or have something else in them.
    override var parts: [LayoutItem] {
        guard !shown.isEmpty else { return [] }
        let there = Set(shown.map(ObjectIdentifier.init))
        func made(_ pieces: [Piece]) -> [LayoutItem] {
            pieces.flatMap { piece -> [LayoutItem] in
                switch piece {
                case .item(let item, _): there.contains(ObjectIdentifier(item)) ? [item] : []
                case .unmade(let unmade): unmade.isMade ? made(unmade.make()) : []
                case .section(let section): made(section.header) + made(section.content) + made(section.footer)
                }
            }
        }
        return made(read().pieces)
    }
    private func isWhole(_ slot: Slot) -> Bool { slot.unmade.flatMap { families[$0.family]?.isWhole } ?? false }

    private func across(_ setup: LazySetup, _ proposal: ProposedViewSize) -> CGFloat? {
        let across = setup.axis == .horizontal ? proposal.height : proposal.width
        guard setup.lanes != nil else { return across }
        // A grid divides a width: without one it takes that of a phone.
        return across.flatMap { $0.isFinite ? $0 : nil } ?? 320
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let setup = read(), across = across(setup, proposal)
        var none: [Guess]?
        let result = walk(setup, across, nil, guesses: &none)
        // It takes all there is across, as it cannot know how wide the views will be that it has not made.
        return setup.axis == .horizontal ? CGSize(width: result.length, height: across ?? result.across) : CGSize(width: across ?? result.across, height: result.length)
    }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let setup = read(), isDown = setup.axis == .vertical
        var sight = -CGFloat.infinity...CGFloat.infinity, visible = sight
        if let (places, coordinates) = pass.scroll, places.axes.contains(isDown ? .vertical : .horizontal) {
            // As much again is ready on both sides, so that it is there when a finger brings it in.
            let seen = coordinates.inside(places.visible), room = isDown ? seen.height : seen.width
            let low = isDown ? seen.minY - frame.minY : seen.minX - frame.minX, spare = room / 2
            visible = low...low + room
            sight = low - spare...low + room + spare
        }
        var none: [Guess]?
        let result = walk(setup, isDown ? frame.width : frame.height, sight, guesses: &none)
        // What it was given room for, and what it would ask for now that it knows more.
        let assumed = measure(proposal), known = computeSize(proposal)
        if abs(assumed.width - known.width) + abs(assumed.height - known.height) > 0.01 { graph.layOutAgain() }
        if let (places, coordinates) = pass.scroll, sight.lowerBound.isFinite {
            let start = isDown ? frame.minY : frame.minX, reserve = (visible.upperBound - visible.lowerBound) / 8
            let low = sight.lowerBound <= 0 ? -1e6 : start + sight.lowerBound + reserve, high = sight.upperBound >= result.length ? 1e7 : start + sight.upperBound - reserve
            let comfort = coordinates.outside(isDown ? CGRect(x: -5e6, y: low, width: 1e7, height: high - low) : CGRect(x: low, y: -5e6, width: high - low, height: 1e7))
            places.comfort = places.comfort?.intersection(comfort) ?? comfort
            places.finders.append { [weak self] id in self?.find(id, frame.size, sight).map { coordinates.outside($0.offsetBy(dx: frame.minX, dy: frame.minY)) } }
        }

        // Rows come and go with what shows, though they stay made.
        shown = result.cells.filter { !isPinned($0.role, setup) || isNear(result.sections[$0.section]!, sight) }.map(\.item)
        let there = Set(shown.map(ObjectIdentifier.init))
        node.note(result.nodes, shown: result.cells.filter { there.contains(ObjectIdentifier($0.item)) }.map(\.node))

        let bySection = Dictionary(grouping: result.cells, by: \.section)
        for section in bySection.keys.sorted(by: { result.sections[$0]!.start < result.sections[$1]!.start }) {
            let cells = bySection[section]!, range = result.sections[section]!
            let header = setup.pinned.contains(.sectionHeaders) ? cells.first { $0.role == .header } : nil
            let footer = setup.pinned.contains(.sectionFooters) ? cells.first { $0.role == .footer } : nil
            guard header != nil || footer != nil else {
                for cell in backToFront(cells, \.item) { cell.item.render(cell.frame.offsetBy(dx: frame.minX, dy: frame.minY), cell.offered, &pass) }
                continue
            }
            guard isNear(range, sight) else { continue }
            // What is pinned stays within its section, which is an element of its own, and lies over the rows.
            let place = isDown ? CGRect(x: 0, y: range.start, width: frame.width, height: range.end - range.start) : CGRect(x: range.start, y: 0, width: range.end - range.start, height: frame.height)
            pass.add((header ?? footer)!.item.elementID("section"), "view", place.offsetBy(dx: frame.minX, dy: frame.minY)) { inside in
                for cell in backToFront(cells, \.item) where cell.item !== header?.item && cell.item !== footer?.item {
                    cell.item.render(cell.frame.offsetBy(dx: -place.minX, dy: -place.minY), cell.offered, &inside)
                }
                if let footer { pin(footer, place, visible, isDown, toEnd: true, after: header?.frame, &inside) }
                if let header { pin(header, place, visible, isDown, toEnd: false, after: nil, &inside) }
            }
        }
    }
    private func pin(_ cell: Cell, _ section: CGRect, _ visible: ClosedRange<CGFloat>, _ isDown: Bool, toEnd: Bool, after header: CGRect?, _ pass: inout RenderPass) {
        var place = cell.frame.offsetBy(dx: -section.minX, dy: -section.minY), attributes: [String: AttributeValue] = [:], isHeld = false
        if isDown, !toEnd {
            // The engine holds it in place as it scrolls.
            attributes["stickyPosition"] = .string("top")
            if let places = pass.scroll?.places {
                places.pinsHeaders = true
                // While it stays below the bar, its rows go on behind it.
                if let edge = places.edge, visible.lowerBound.isFinite {
                    let line = visible.lowerBound + edge, now = places.visible.minY
                    places.turns += [now + section.minY - line + EdgeBlur.start, now + section.maxY - line]
                    isHeld = section.minY + EdgeBlur.start <= line && line < section.maxY
                    if isHeld { places.holdsHeader = true }
                }
            }
        } else if visible.lowerBound.isFinite {
            pass.scroll?.places.isWatched = true
            if isDown { place.origin.y = max(min(place.minY, visible.upperBound - section.minY - place.height), header?.height ?? 0) } else if toEnd {
                place.origin.x = max(min(place.minX, visible.upperBound - section.minX - place.width), header?.width ?? 0)
            } else { place.origin.x = min(max(place.minX, visible.lowerBound - section.minX), section.width - place.width) }
        }
        pass.add(cell.item.elementID("pinned"), "view", place, attributes) {
            if isHeld { $0.add(cell.item.elementID("edge"), "ValdiVariableBlurView", CGRect(x: -place.minX, y: 0, width: section.width, height: place.height), EdgeBlur.attributes(.background, in: node.environment)) }
            cell.item.render(CGRect(origin: .zero, size: place.size), cell.offered, &$0)
        }
    }

    /// About where a view lies that is not in sight.
    private func find(_ id: AnyHashable, _ size: CGSize, _ sight: ClosedRange<CGFloat>) -> CGRect? {
        let setup = read(), isDown = setup.axis == .vertical
        var guesses: [Guess]? = []
        _ = walk(setup, isDown ? size.width : size.height, sight, guesses: &guesses)
        guard let guess = guesses!.first(where: { $0.has(identity: id) }) else { return nil }
        return isDown ? CGRect(x: 0, y: guess.start, width: size.width, height: guess.length) : CGRect(x: guess.start, y: 0, width: guess.length, height: size.height)
    }
}
