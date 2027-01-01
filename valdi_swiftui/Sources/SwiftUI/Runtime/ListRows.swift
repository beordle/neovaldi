import Foundation

/// The sections of a form below each other. Rows that stand in no section make one of their own.
struct SectionStack<Content: View>: ContainerView {
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { SectionStackItem(node.graph, { [unowned node] in node.environment }) { [unowned node] in node.content.items } }
}
@MainActor final class SectionStackItem: LayoutItem {
    private let environment: () -> EnvironmentValues
    private let read: () -> [LayoutItem]
    private var loose: [ObjectIdentifier: SectionItem] = [:]
    init(_ graph: ViewGraph, _ environment: @escaping () -> EnvironmentValues, _ read: @escaping () -> [LayoutItem]) {
        self.environment = environment
        self.read = read
        super.init(graph)
    }
    override var parts: [LayoutItem] { read() }
    private var sections: [SectionItem] {
        var sections: [SectionItem] = [], rows: [LayoutItem] = [], used: [ObjectIdentifier: SectionItem] = [:]
        func close() {
            guard let first = rows.first else { return }
            // Known by its first row, so its elements stay when rows come after it.
            let id = ObjectIdentifier(first), items = rows
            let section = loose[id] ?? SectionItem(graph, environment) { ([], [], []) }
            section.read = { ([], items, []) }
            used[id] = section
            sections.append(section)
            rows = []
        }
        for item in read() {
            if let section = item.bare as? SectionItem { close(); sections.append(section) } else { rows.append(item) }
        }
        close()
        loose = used
        return sections
    }
    /// The room above the first section that a large title over it leaves out: a card begins where the title ends, and a header 8 points below that.
    var roomBelowTitle: CGFloat {
        environment().listLook.hasCards && !sections.isEmpty ? environment().listLook.gap : 0
    }
    /// The room above each section, and below the last.
    private func gaps(_ sections: [SectionItem]) -> [CGFloat] {
        let around = environment(), usual = around.listLook
        guard let last = sections.last else { return [usual.gap] }
        var gaps: [CGFloat] = []
        for (index, section) in sections.enumerated() {
            let own = section.settings.listSectionSpacing, before = index > 0 ? sections[index - 1].settings.listSectionSpacing : nil
            let around = !section.read().header.isEmpty ? index == 0 ? usual.firstHeaderGap ?? usual.headerGap : usual.headerGap : index == 0 ? usual.gap : sections[index - 1].read().footer.isEmpty ? usual.headlessGap : usual.footerGap
            gaps.append(index == 0 ? around : own ?? before ?? around)
        }
        return gaps + [last.settings.listSectionSpacing.map { min($0, usual.gap) } ?? usual.gap]
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width ?? 320, sections = sections, heights = sections.map { $0.measure(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(0, +) + gaps(sections).reduce(0, +))
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let offered = ProposedViewSize(width: frame.width, height: nil), sections = sections
        var y = frame.minY
        for (section, gap) in zip(sections, gaps(sections)) {
            y += gap
            let height = section.measure(offered).height
            section.render(CGRect(x: frame.minX, y: y, width: frame.width, height: height), offered, &pass)
            y += height
        }
    }
}

/// A section with a modifier around it: in a form or a menu it stays a section, and the modifier is one of each view in it.
@MainActor final class ModifiedSectionItem: SectionItem, ModifierUpdatable {
    private var wrappers: [ObjectIdentifier: LayoutItem] = [:]
    private let section: SectionItem
    private let wrap: (LayoutItem) -> LayoutItem
    init(_ section: SectionItem, _ wrap: @escaping (LayoutItem) -> LayoutItem) {
        (self.section, self.wrap) = (section, wrap)
        super.init(section.graph, { section.settings }) { ([], [], []) }
        read = { [unowned self] in modified() }
    }
    private func modified() -> (header: [LayoutItem], rows: [LayoutItem], footer: [LayoutItem]) {
        let (header, rows, footer) = section.read()
        var used: [ObjectIdentifier: LayoutItem] = [:]
        for item in header + rows + footer { used[ObjectIdentifier(item)] = wrappers[ObjectIdentifier(item)] ?? wrap(item) }
        for (key, wrapper) in wrappers where used[key] == nil { wrapper.unmount() }
        wrappers = used
        return (header.map { used[ObjectIdentifier($0)]! }, rows.map { used[ObjectIdentifier($0)]! }, footer.map { used[ObjectIdentifier($0)]! })
    }
    func take(_ modifier: Any) { for case let wrapper as any ModifierUpdatable in wrappers.values { wrapper.take(modifier) } }
    func bring() { for case let wrapper as any ModifierUpdatable in wrappers.values { wrapper.bring() } }
    override func unmount() {
        super.unmount()
        wrappers.values.forEach { $0.unmount() }
    }
}

/// A section that the index of its list leads to.
struct SectionID: Hashable { let element: UInt32 }

/// A header, rows on one card with lines between them, and a footer.
@MainActor class SectionItem: LayoutItem {
    /// Above and below what a row shows.
    private static let footerGap: CGFloat = 8
    /// What stands before and after the rows while they are edited.
    private static let markRoom: CGFloat = 38, gripRoom: CGFloat = 36, endGap: CGFloat = 12
    private let environment: () -> EnvironmentValues
    var settings: EnvironmentValues { environment() }
    private var side: CGFloat { environment().listLook.inset }
    private var room: CGFloat { environment().listLook.rowInset }
    var read: () -> (header: [LayoutItem], rows: [LayoutItem], footer: [LayoutItem])
    private lazy var header = OverlapItem(graph, .leading) { [unowned self] in read().header }
    private lazy var footer = OverlapItem(graph, .leading) { [unowned self] in read().footer }

    /// Where a row that was swiped goes, by its element: shut, or as far as its actions are wide.
    private var swiped: [UInt32: CGFloat] = [:]
    private weak var scrollPlaces: ScrollPlaces?
    private var pressed: UInt32?
    /// The row that a finger moves, how far, and in front of which row it would land.
    private var moved: (row: UInt32, by: CGFloat, to: Int)?

    init(_ graph: ViewGraph, _ environment: @escaping () -> EnvironmentValues, _ read: @escaping () -> (header: [LayoutItem], rows: [LayoutItem], footer: [LayoutItem])) {
        self.environment = environment
        self.read = read
        super.init(graph)
    }
    override var parts: [LayoutItem] { read().rows }
    private struct Row {
        let item: LayoutItem
        let traits: RowTraits
        /// The place of the content is counted from the row's corner.
        var frame: CGRect, place: CGRect
        let offered: ProposedViewSize
        let lead: CGFloat
        /// From the end inwards.
        var ends: [(item: LayoutItem, place: CGRect, offered: ProposedViewSize)] = []
        var selects = false, deletes = false, moves = false
    }
    private struct Arrangement {
        var header, footer: CGRect?
        var card = CGRect.zero
        var rows: [Row] = []
        var height: CGFloat = 0
    }
    private func insets(_ traits: RowTraits) -> EdgeInsets {
        EdgeInsets(top: traits.insets.top ?? room, leading: (traits.insets.leading ?? side) + traits.indent, bottom: traits.insets.bottom ?? room, trailing: traits.insets.trailing ?? side)
    }
    private func arrange(_ width: CGFloat) -> Arrangement {
        let (above, rows, below) = read(), environment = environment(), margins = environment.listSectionMargins, margin = environment.listLook.margin(width)
        let left = margins.leading ?? margin, right = margins.trailing ?? margin, inside = max(width - left - right, 0)
        let isEditing = environment.editMode?.wrappedValue.isEditing == true, selection = environment.listSelection
        let note = ProposedViewSize(width: max(inside - 2 * side, 0), height: nil)
        var result = Arrangement(), y = margins.top ?? 0
        if !above.isEmpty {
            let size = header.measure(note), height = max(size.height, environment.defaultMinListHeaderHeight ?? 0)
            result.header = CGRect(x: left + side, y: y + height - size.height, width: size.width, height: size.height)
            y += height + environment.listLook.headerEnd
        }
        let top = y
        for (index, item) in rows.enumerated() {
            var traits = item.rowTraits
            // Only now is known all that is said of the row, also from around its collection.
            if traits.trailing == nil, !traits.isDeleteDisabled { traits.trailing = traits.deletion?() }
            let insets = insets(traits)
            var row = Row(item: item, traits: traits, frame: .zero, place: .zero, offered: note, lead: 0)
            row.selects = isEditing && selection?.isMultiple == true && !traits.isSelectionDisabled && value(row) != nil
            row.deletes = isEditing && !row.selects && traits.edit?.delete != nil && !traits.isDeleteDisabled
            row.moves = isEditing && traits.edit?.move != nil && !traits.isMoveDisabled
            let lead = insets.leading + (row.selects || row.deletes ? Self.markRoom : 0)
            var trail = insets.trailing + (row.moves ? Self.gripRoom : 0), endHeight: CGFloat = 0
            for end in [traits.arrow, traits.badge] {
                guard let end else { continue }
                let offered = ProposedViewSize(width: max(inside - lead - trail, 0), height: nil), size = end.measure(offered)
                guard size.width > 0 else { continue }
                row.ends.append((end, CGRect(x: inside - trail - size.width, y: 0, width: size.width, height: size.height), offered))
                trail += size.width + Self.endGap
                endHeight = max(endHeight, size.height)
            }
            let offered = ProposedViewSize(width: max(inside - lead - trail, 0), height: nil), size = item.measure(offered)
            let height = max(max(size.height, endHeight) + insets.top + insets.bottom, environment.defaultMinListRowHeight)
            for index in row.ends.indices { row.ends[index].place.origin.y = insets.top + (height - insets.top - insets.bottom - row.ends[index].place.height) / 2 }
            if index > 0 { y += environment.listRowSpacing ?? 0 }
            let place = CGRect(x: lead, y: insets.top + (height - insets.top - insets.bottom - size.height) / 2, width: size.width, height: size.height)
            result.rows.append(Row(item: item, traits: traits, frame: CGRect(x: 0, y: y - top, width: inside, height: height), place: place, offered: offered, lead: lead, ends: row.ends, selects: row.selects, deletes: row.deletes, moves: row.moves))
            y += height
        }
        result.card = CGRect(x: left, y: top, width: inside, height: y - top)
        if !below.isEmpty {
            y += Self.footerGap
            let size = footer.measure(note)
            result.footer = CGRect(origin: CGPoint(x: left + side, y: y), size: size)
            y += size.height
        }
        result.height = y + (margins.bottom ?? 0)
        return result
    }
    private func value(_ row: Row) -> AnyHashable? { row.traits.value ?? row.item.tag() }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: arrange(width).height)
    }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let places = arrange(frame.width), environment = environment(), look = environment.listLook
        let note = ProposedViewSize(width: max(places.card.width - 2 * side, 0), height: nil)
        if !swiped.isEmpty {
            let there = Set(places.rows.map { $0.item.elementID("swipe") })
            swiped = swiped.filter { there.contains($0.key) }
        }
        scrollPlaces = pass.scroll?.places
        if let label = environment.sectionIndexLabel, let scroll = pass.scroll {
            let id = AnyHashable(SectionID(element: elementID("section")))
            scroll.places.places[id] = scroll.coordinates.outside(frame)
            scroll.places.index.append((label, id))
        }
        if let place = places.header { header.render(place.offsetBy(dx: frame.minX, dy: frame.minY), note, &pass) }
        if !places.rows.isEmpty {
            // Rows with room between them each stand on a card.
            let areApart = (environment.listRowSpacing ?? 0) > 0
            var box: [String: AttributeValue] = [:]
            if look.hasCards {
                box = ["background": .string(Color.card.resolved(in: environment).css), "borderRadius": .number(Double(min(look.corner, places.rows[0].frame.height / 2 + (places.rows.count > 1 && !areApart ? look.corner : 0)))), "slowClipping": .bool(true)]
            }
            // What an app puts behind a row stands in place of the card there, so that nothing at all lets the page show through.
            var whole = areApart ? [:] : box, own = areApart ? box : nil
            if !areApart, places.rows.contains(where: { $0.traits.background != nil }), let ground = whole.removeValue(forKey: "background") { own = ["background": ground] }
            pass.add(elementID("card"), "view", places.card.offsetBy(dx: frame.minX, dy: frame.minY), whole) { card in
                for (index, row) in places.rows.enumerated() where moved?.row != row.item.elementID("row") { place(row, index, places.rows, environment, own, &card) }
                // Above the others, while it is moved.
                if let index = places.rows.firstIndex(where: { $0.item.elementID("row") == moved?.row }) { place(places.rows[index], index, places.rows, environment, box, &card) }
                if !areApart { drawLines(places, environment, &card) }
            }
        }
        if let place = places.footer { footer.render(place.offsetBy(dx: frame.minX, dy: frame.minY), note, &pass) }
    }
    private func drawLines(_ places: Arrangement, _ environment: EnvironmentValues, _ card: inout RenderPass) {
        let look = environment.listLook, thin: CGFloat = 1
        /// Below a row, the line goes as far as that one says.
        func line(_ row: Row, _ purpose: String, _ y: CGFloat, _ x: CGFloat, below above: Row? = nil, _ tint: Color?) {
            let content = above.map { $0.item.dimensions($0.offered) }, origin = above?.place.minX ?? 0
            let start = (content?[explicit: .listRowSeparatorLeading] ?? content?[explicit: HorizontalAlignment(LeadingTextID.self)]).map { origin + $0 } ?? x, end = content?[explicit: .listRowSeparatorTrailing].map { origin + $0 } ?? row.frame.width - side
            card.add(row.item.elementID(purpose), "view", CGRect(x: start, y: y, width: max(end - start, 0), height: thin), ["background": .string((tint ?? Color.rowSeparator).resolved(in: environment).css), "touchEnabled": .bool(false)])
        }
        guard !look.isOpenRows, moved == nil else { return }
        /// The box of the row that is chosen stands free.
        func stands(_ row: Row) -> Bool { look.chosenCorner > 0 && isChosen(row, environment) }
        for (above, row) in zip(places.rows, places.rows.dropFirst()) where above.traits.lines.bottom != .hidden && row.traits.lines.top != .hidden && !stands(above) && !stands(row) {
            line(row, "separator", row.frame.minY, side, below: above, row.traits.lines.topTint ?? above.traits.lines.bottomTint)
        }
        // Without cards, and at the edges of a window, a section has a line at either end.
        guard !look.hasCards || look.corner == 0, let first = places.rows.first, let last = places.rows.last else { return }
        let ends = environment.sectionLines
        if ends.top ?? first.traits.lines.top ?? (look.hasCards ? .visible : .automatic) == .visible { line(first, "first line", 0, 0, ends.topTint ?? first.traits.lines.topTint) }
        if ends.bottom ?? last.traits.lines.bottom ?? .visible == .visible, !stands(last) { line(last, "last line", last.frame.maxY - thin, look.hasCards ? 0 : side, below: last, ends.bottomTint ?? last.traits.lines.bottomTint) }
    }

    private func isChosen(_ row: Row, _ environment: EnvironmentValues) -> Bool { row.traits.isOpen || value(row).map { environment.listSelection?.contains($0) == true } == true }
    private func place(_ row: Row, _ index: Int, _ rows: [Row], _ environment: EnvironmentValues, _ box: [String: AttributeValue]?, _ card: inout RenderPass) {
        let traits = row.traits, id = row.item.elementID("row"), selection = environment.listSelection, isEditing = environment.editMode?.wrappedValue.isEditing == true
        let value = value(row), isChosen = isChosen(row, environment)
        // A tap opens a link, or else chooses the row; of several rows only while the list is edited.
        var tap = isEditing && selection?.isMultiple == true ? nil : traits.tap
        // The row fades to its new look as the finger leaves. How the rest of the app follows is for the app to say.
        if tap == nil, let value, let choose = selection?.choose, !traits.isSelectionDisabled, selection?.isMultiple != true || isEditing { tap = { choose(value) } }
        if isEditing, traits.isLink, selection == nil { tap = nil }
        // A menu around the list is for all that is chosen, if the row is.
        let menu = environment.selectionMenu, meant = value.map { isChosen ? selection?.all() ?? [$0] : [$0] }
        if !isEditing, let act = menu?.act, let meant { tap = { act(meant) } }
        var place = row.frame, attributes: [String: AttributeValue] = box ?? [:], handlers: [String: Element.Handler] = [:]
        if traits.background != nil { attributes["background"] = nil }
        if let moved {
            if moved.row == id {
                attributes["translationY"] = .number(Double(moved.by))
                attributes["boxShadow"] = .string("0 2 12 rgba(0, 0, 0, 0.2)")
            } else if let from = rows.firstIndex(where: { $0.item.elementID("row") == moved.row }) {
                // The others make room for it.
                let height = rows[from].frame.height
                if index > from, index < moved.to { place.origin.y -= height } else if index < from, index >= moved.to { place.origin.y += height }
            }
        }
        if let menu, let meant { handlers["onLongPress"] = { event in if event.state == 0 { menu.open(meant, event.place) } } }
        if let tap {
            handlers["onTap"] = { _ in tap() }
            handlers["onTouch"] = { [unowned self] event in
                let now = event.state != 2 ? id : nil
                guard now != pressed else { return }
                pressed = now
                graph.moveLayout(.easeOut(duration: now == nil ? 0.25 : 0.05))
            }
            attributes["accessibilityCategory"] = .string("button")
            if traits.value != nil || !traits.isLink || isChosen { attributes["accessibilityStateSelected"] = .bool(isChosen) }
        }
        card.add(id, "view", place, attributes, handlers: handlers) { inside in
            let whole = CGRect(origin: .zero, size: row.frame.size)
            if let background = traits.background {
                let offered = ProposedViewSize(whole.size), size = background.measure(offered)
                background.render(CGRect(x: whole.midX - size.width / 2, y: whole.midY - size.height / 2, width: size.width, height: size.height), offered, &inside)
            }
            if pressed == id || isChosen {
                inside.add(row.item.elementID("chosen"), "view", whole, ["background": .string(Color.fill.resolved(in: environment).css), "touchEnabled": .bool(false),
                                                                         "borderRadius": .number(min(environment.listLook.chosenCorner, row.frame.height / 2)), "squircleN": .number(2)])
            }
            let shown = CGRect(x: 0, y: 0, width: whole.width, height: whole.height)
            let name = show(row, shown, isChosen, environment, &inside)
            if row.moves { grip(row, index, rows, name, environment, &inside) }
        }
        if tap != nil, attributes["accessibilityLabel"] == nil, let index = card.elements.indices.last, let name = card.elements[index].controlName { card.elements[index].attributes["accessibilityLabel"] = .string(name) }
    }

    // MARK: Editing

    /// Every row has these buttons, so each says which row it is for.
    private static func title(_ chinese: String, _ english: String, _ name: String?, _ environment: EnvironmentValues) -> String {
        let isChinese = environment.locale.identifier.hasPrefix("zh")
        guard let name else { return isChinese ? chinese : english }
        return isChinese ? "\(chinese)“\(name)”" : "\(english) \(name)"
    }
    private func mark(_ row: Row, _ isChosen: Bool, _ environment: EnvironmentValues, _ pass: inout RenderPass) {
        let place = CGRect(x: side, y: row.frame.height / 2 - 11, width: 22, height: 22)
        let color = row.deletes ? Color.red.resolved(in: environment).css : isChosen ? TintShapeStyle().css(in: environment) : Color.clear.resolved(in: environment).css
        var attributes: [String: AttributeValue] = ["background": .string(color), "borderRadius": .number(11), "squircleN": .number(2)]
        if row.selects, !isChosen {
            attributes["borderWidth"] = .number(1.5)
            attributes["borderColor"] = .string(Color.tertiary.resolved(in: environment).css)
        }
        var handlers: [String: Element.Handler] = [:]
        if row.deletes {
            // It uncovers the button that deletes.
            attributes["accessibilityCategory"] = .string("button")
            handlers["onTap"] = { [unowned self] _ in send(row, to: .infinity) }
        } else { attributes["touchEnabled"] = .bool(false) }
        pass.add(row.item.elementID("mark"), "view", place, attributes, handlers: handlers, entering: ["opacity": .number(0)]) {
            guard row.deletes || isChosen else { return }
            let lines = iconOutlines[row.deletes ? "minus" : "check"]!
            $0.add(row.item.elementID(row.deletes ? "minus" : "check"), "shape", CGRect(x: 4, y: 4, width: 14, height: 14), [
                "path": .numbers(SymbolDrawing.path(lines, in: CGRect(x: 0, y: 0, width: 14, height: 14)).numbers(CGSize(width: 14, height: 14))), "strokeColor": .string("white"), "strokeWidth": .number(2),
                "strokeCap": .string("round"), "strokeJoin": .string("round"),
            ])
        }
    }
    /// Three lines to take hold of a row by.
    private func grip(_ row: Row, _ index: Int, _ rows: [Row], _ name: String?, _ environment: EnvironmentValues, _ pass: inout RenderPass) {
        let id = row.item.elementID("row"), place = CGRect(x: row.frame.width - Self.gripRoom - 12, y: 0, width: Self.gripRoom + 12, height: row.frame.height)
        pass.add(row.item.elementID("grip"), "view", place, ["accessibilityCategory": .string("button"), "accessibilityLabel": .string(Self.title("重新排序", "Reorder", name, environment))], handlers: ["onDrag": { [unowned self] event in
            let by = CGFloat(event.number("deltaY"))
            guard event.state == 2 else {
                moved = (id, by, target(index, by, rows))
                return graph.moveLayout(.snappy(duration: 0.2))
            }
            let to = target(index, by, rows), edit = row.traits.edit
            moved = nil
            graph.moveLayout(.snappy(duration: 0.25))
            // The rows of its collection are counted from the first of them that is here.
            if let edit, let move = edit.move, to != index, to != index + 1 { withAnimation(.snappy(duration: 0.25)) { move(IndexSet(integer: edit.index), edit.index + to - index) } }
        }]) {
            for line in 0..<3 {
                $0.add(row.item.elementID("grip \(line)"), "view", CGRect(x: 14, y: place.height / 2 - 6 + CGFloat(line) * 5.5, width: 20, height: 1.5), ["background": .string(Color.tertiary.resolved(in: environment).css), "borderRadius": .number(0.75)])
            }
        }
    }
    /// In front of which row one lands that is moved so far; only rows of the same collection make room.
    private func target(_ index: Int, _ by: CGFloat, _ rows: [Row]) -> Int {
        let middle = rows[index].frame.midY + by
        func follow(_ row: Int, _ next: Int) -> Bool { rows[row].traits.edit.map { $0.index + 1 } == rows[next].traits.edit?.index }
        var first = index, last = index
        while first > 0, follow(first - 1, first) { first -= 1 }
        while last + 1 < rows.count, follow(last, last + 1) { last += 1 }
        if by < 0 { return (first..<index).first { middle < rows[$0].frame.midY } ?? index }
        return ((index + 1)..<(last + 1)).last { middle > rows[$0].frame.midY }.map { $0 + 1 } ?? index + 1
    }

    // MARK: Swiping

    private func width(_ actions: RowTraits.Actions?, _ height: CGFloat) -> CGFloat { actions?.parts.reduce(0) { $0 + $1.measure(ProposedViewSize(width: nil, height: height)).width } ?? 0 }
    /// Returns what the row is called.
    private func show(_ row: Row, _ frame: CGRect, _ isChosen: Bool, _ environment: EnvironmentValues, _ pass: inout RenderPass) -> String? {
        let traits = row.traits, lead = width(traits.leading, frame.height), trail = width(traits.trailing, frame.height)
        var name: String?
        func content(_ pass: inout RenderPass) {
            if row.selects || row.deletes { mark(row, isChosen, environment, &pass) }
            let first = pass.elements.count
            row.item.render(row.place, row.offered, &pass)
            name = Element.nameOfRow(pass.elements[first...])
            if row.deletes { pass.elements[first - 1].attributes["accessibilityLabel"] = .string(Self.title("移除", "Remove", name, environment)) }
            for end in row.ends.reversed() { end.item.render(end.place, end.offered, &pass) }
        }
        guard lead + trail > 0 else {
            content(&pass)
            return name
        }
        // A row that scrolls sideways within the list: the engine tells the two directions apart.
        let element = row.item.elementID("swipe"), isEditing = environment.editMode?.wrappedValue.isEditing == true
        var attributes: [String: AttributeValue] = ["horizontal": .bool(true), "showsHorizontalScrollIndicator": .bool(false)]
        if lead == 0 { attributes["bouncesFromDragAtStart"] = .bool(false) }
        if trail == 0 { attributes["bouncesFromDragAtEnd"] = .bool(false) }
        if isEditing { attributes["scrollEnabled"] = .bool(false) }
        if let place = swiped[element] ?? (lead > 0 ? lead : nil) {
            attributes["contentOffsetX"] = .number(place)
            if swiped[element] != nil { attributes["contentOffsetAnimated"] = .bool(true) }
        }
        var first: (leading: Element.Handler?, trailing: Element.Handler?)
        var wide = pass.within(CGPoint(x: frame.minX - (swiped[element] ?? lead), y: frame.minY))
        wide.add(row.item.elementID("swiped"), "view", CGRect(x: 0, y: 0, width: lead + frame.width + trail, height: frame.height)) { inside in
            @MainActor func buttons(_ actions: RowTraits.Actions?, _ edge: CGFloat, _ sign: CGFloat) -> Element.Handler? {
                var x = edge, action: Element.Handler?
                for part in actions?.parts ?? [] {
                    let offered = ProposedViewSize(width: nil, height: frame.height), size = part.measure(offered), count = inside.elements.count
                    part.render(CGRect(x: sign > 0 ? x : x - size.width, y: (frame.height - size.height) / 2, width: size.width, height: size.height), offered, &inside)
                    // Whatever the action was, the row shuts after it.
                    for index in inside.elements.indices[count...] { inside.elements[index].follow { [weak self] in self?.send(row, to: 0) } }
                    if x == edge { action = inside.elements[count...].lazy.compactMap(\.firstTap).first }
                    x += sign * size.width
                }
                return actions?.allowsFullSwipe == true ? action : nil
            }
            first = (buttons(traits.leading, 0, 1), buttons(traits.trailing, lead + frame.width + trail, -1))
            inside.add(row.item.elementID("front"), "view", CGRect(x: lead, y: 0, width: frame.width, height: frame.height)) { content(&$0) }
        }
        wide.elements[0].attributes["position"] = .string("relative")
        pass.add(element, "scroll", frame, attributes, handlers: ["onDragEnd": { [weak self] in self?.letGo(row, $0, lead, trail, first) }]) { $0.elements = wide.elements }
        return name
    }
    /// Where a row comes to rest that a finger lets go of: shut, or with the actions of one side in sight. Far past its end, it does the first of them.
    private func letGo(_ row: Row, _ event: ElementEvent, _ lead: CGFloat, _ trail: CGFloat, _ first: (leading: Element.Handler?, trailing: Element.Handler?)) {
        let x = event.number("x") - Double(lead), full = 60.0
        if x > Double(trail) + full, let action = first.trailing { return action(ElementEvent(json: "[]")) }
        if x < -Double(lead) - full, let action = first.leading { return action(ElementEvent(json: "[]")) }
        // Where there are no actions, it comes back by itself.
        guard x > 0 ? trail > 0 : x < 0 && lead > 0 else { return }
        // As far as it would get in a tenth of a second. Past the end of its actions, the engine brings it back to that whatever its speed.
        let isPast = x >= Double(trail) || x <= -Double(lead), end = isPast ? x : x + event.number("velocityX") * 0.1
        send(row, to: x > 0 ? (end > Double(trail) / 2 ? .infinity : 0) : end < -Double(lead) / 2 ? -.infinity : 0)
    }
    private func send(_ row: Row, to side: CGFloat) {
        let element = row.item.elementID("swipe"), lead = width(row.traits.leading, row.frame.height), trail = width(row.traits.trailing, row.frame.height)
        // The hundredth makes it another value for the engine than the last one, since when a finger has moved the row.
        let rest = side == .infinity ? lead + trail : side == -.infinity ? 0 : lead
        swiped[element] = swiped[element] == rest ? abs(rest - 0.01) : rest
        if side == 0 { if scrollPlaces?.openRow?.element == element { scrollPlaces?.openRow = nil } } else if scrollPlaces?.openRow?.element != element {
            scrollPlaces?.openRow?.shut()
            scrollPlaces?.openRow = (element, { [weak self] in if self?.swiped[element] != nil { self?.send(row, to: 0) } })
        }
        graph.invalidatePlaces()
    }
}
extension Element {
    /// Does something after each tap in it.
    @MainActor mutating func follow(_ act: @escaping @MainActor () -> Void) {
        if let tap = handlers["onTap"] { handlers["onTap"] = { tap($0); act() } }
        for index in children.indices { children[index].follow(act) }
    }
    /// What a tap on the first button in it does.
    var firstTap: Handler? { handlers["onTap"] ?? children.lazy.compactMap(\.firstTap).first }
}
extension ShapeStyle {
    /// Its color, for an attribute that takes nothing else.
    fileprivate func css(in environment: EnvironmentValues) -> String {
        if case .color(let color) = _resolve(in: environment).paint { color.css } else { Color.accentColor.resolved(in: environment).css }
    }
}
