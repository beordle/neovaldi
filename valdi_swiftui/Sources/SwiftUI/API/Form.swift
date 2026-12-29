import Foundation

/// Whether a view is a part of a form or a list, whose rows its content are.
private enum IsInFormKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var isInForm: Bool { get { self[IsInFormKey.self] } set { self[IsInFormKey.self] = newValue } } }

public struct Form<Content: View>: View {
    nonisolated(unsafe) let content: Content
    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { GroupedRows(content: content) }
}

public struct List<Content: View>: View {
    nonisolated(unsafe) let content: Content
    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public init<Data: RandomAccessCollection, Row: View>(_ data: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Data.Element: Identifiable, Content == ForEach<Data, Data.Element.ID, Row> { content = ForEach(data, content: rowContent) }
    public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == ForEach<Data, ID, Row> { content = ForEach(data, id: id, content: rowContent) }
    public var body: some View { GroupedRows(content: content) }
}

private struct GroupedRows<Content: View>: View {
    let content: Content
    @Environment(\.listIsGrouped) private var isGrouped
    var body: some View {
        rows.background(isGrouped ? Color.groupedBackground : Color.background)
    }
    private var rows: some View {
        var scroll = ScrollView { SectionStack(content: content).environment(\.isInForm, true) }
        scroll.isList = true
        return scroll
    }
}

public struct Section<Parent: View, Content: View, Footer: View>: View {
    nonisolated(unsafe) let header: Parent
    nonisolated(unsafe) let content: Content
    nonisolated(unsafe) let footer: Footer
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) {
        self.header = header()
        self.content = content()
        self.footer = footer()
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { SectionNode(view, context) }
}
extension Section where Footer == EmptyView {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent) { self.init(content: content, header: header, footer: { EmptyView() }) }
}
extension Section where Parent == EmptyView {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) { self.init(content: content, header: { EmptyView() }, footer: footer) }
}
extension Section where Parent == EmptyView, Footer == EmptyView {
    nonisolated public init(@ViewBuilder content: () -> Content) { self.init(content: content, header: { EmptyView() }, footer: { EmptyView() }) }
}
extension Section where Parent == Text, Footer == EmptyView {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
}

@MainActor private final class SectionNode<Parent: View, Content: View, Footer: View>: _TypedNode<Section<Parent, Content, Footer>> {
    private var header, footer: _ViewNode!
    private var rows: _TypedNode<Content>!
    private lazy var item = SectionItem(graph, { [unowned self] in environment }) { [unowned self] in (header.items, rows.items, footer.items) }

    override init(_ view: Section<Parent, Content, Footer>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    /// One group in a form or a menu; anywhere else, what is in it one after the other.
    override var items: [LayoutItem] { environment.isInForm || environment.isInMenu ? [item] : header.items + rows.items + footer.items }
    override var pieces: [Piece] {
        environment.isInForm || environment.isInMenu ? super.pieces
            : [.section(SectionPiece(node: self, header: header.pieces, content: rows.pieces, footer: footer.pieces))]
    }
    override var children: [_ViewNode] { [header, rows, footer] }

    override func evaluate() {
        var note = environment
        if environment.isInForm || environment.isInMenu {
            note.font = .footnote
            note.foreground = AnyShapeStyle(Color.secondary)
        }
        if let rows {
            _ = header.update(any: view.header, note)
            _ = footer.update(any: view.footer, note)
            rows.update(view.content, environment)
        } else {
            let context = _NodeContext(graph: graph, parent: self, environment: environment)
            header = makeNode(view.header, context.child(of: self, note))
            footer = makeNode(view.footer, context.child(of: self, note))
            rows = Content._makeNode(view.content, context)
        }
    }
}

/// The sections of a form below each other. Rows that stand in no section make one of their own.
private struct SectionStack<Content: View>: ContainerView {
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { SectionStackItem(node.graph, { [unowned node] in node.environment }) { [unowned node] in node.content.items } }
}
@MainActor private final class SectionStackItem: LayoutItem {
    private static let gap: CGFloat = 20
    private let environment: () -> EnvironmentValues
    private let read: () -> [LayoutItem]
    private var loose: [ObjectIdentifier: SectionItem] = [:]
    init(_ graph: ViewGraph, _ environment: @escaping () -> EnvironmentValues, _ read: @escaping () -> [LayoutItem]) {
        self.environment = environment
        self.read = read
        super.init(graph)
    }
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
            if let section = item as? SectionItem { close(); sections.append(section) } else { rows.append(item) }
        }
        close()
        loose = used
        return sections
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width ?? 320, heights = sections.map { $0.measure(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(Self.gap) { $0 + $1 + Self.gap })
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let offered = ProposedViewSize(width: frame.width, height: nil)
        var y = frame.minY + Self.gap
        for section in sections {
            let height = section.measure(offered).height
            section.render(CGRect(x: frame.minX, y: y, width: frame.width, height: height), offered, &pass)
            y += height + Self.gap
        }
    }
}

/// A header, rows on one card with lines between them, and a footer.
@MainActor final class SectionItem: LayoutItem {
    private static let inset = EdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16), leastRow: CGFloat = 44, noteGap: CGFloat = 7
    private let environment: () -> EnvironmentValues
    var read: () -> (header: [LayoutItem], rows: [LayoutItem], footer: [LayoutItem])
    private lazy var header = OverlapItem(graph, .leading) { [unowned self] in read().header }
    private lazy var footer = OverlapItem(graph, .leading) { [unowned self] in read().footer }

    /// Where a row that was swiped goes, by its element: shut, or as far as its actions are wide.
    private var swiped: [UInt32: CGFloat] = [:]
    private func letGo(_ element: UInt32, _ event: ElementEvent, _ actions: CGFloat) {
        let x = event.number("x")
        // Past either end it comes back by itself.
        guard x > 0, x < actions else { return }
        // As far as it would get in a tenth of a second. The hundredth makes it another value for the engine
        // than the last one, since when a finger has moved the row.
        let rest = x + event.number("velocityX") * 0.1 > actions / 2 ? actions : 0
        swiped[element] = swiped[element] == rest ? abs(rest - 0.01) : rest
        graph.invalidateLayout()
        graph.backend.requestUpdate()
    }

    init(_ graph: ViewGraph, _ environment: @escaping () -> EnvironmentValues, _ read: @escaping () -> (header: [LayoutItem], rows: [LayoutItem], footer: [LayoutItem])) {
        self.environment = environment
        self.read = read
        super.init(graph)
    }
    private struct Arrangement {
        var header, footer: CGRect?
        var card = CGRect.zero
        /// The place of a row's content is counted from the row's corner.
        var rows: [(item: LayoutItem, traits: RowTraits, frame: CGRect, place: CGRect)] = []
        var height: CGFloat = 0
    }
    private var margin: CGFloat { environment().listIsGrouped ? 16 : 0 }
    private func offer(_ width: CGFloat, _ insets: EdgeInsets) -> ProposedViewSize {
        ProposedViewSize(width: max(width - 2 * margin - insets.leading - insets.trailing, 0), height: nil)
    }
    private func arrange(_ width: CGFloat) -> Arrangement {
        let (above, rows, below) = read()
        let inner = offer(width, Self.inset), margin = margin, left = margin + Self.inset.leading
        var result = Arrangement(), y: CGFloat = 0
        if !above.isEmpty {
            let size = header.measure(inner)
            result.header = CGRect(origin: CGPoint(x: left, y: y), size: size)
            y += size.height + Self.noteGap
        }
        let top = y
        for row in rows {
            let traits = row.rowTraits, insets = traits.insets ?? Self.inset
            let size = row.measure(offer(width, insets)), height = max(size.height + insets.top + insets.bottom, Self.leastRow)
            result.rows.append((row, traits, CGRect(x: margin, y: y, width: width - 2 * margin, height: height),
                                CGRect(x: insets.leading, y: insets.top + (height - insets.top - insets.bottom - size.height) / 2, width: size.width, height: size.height)))
            y += height
        }
        result.card = CGRect(x: margin, y: top, width: max(width - 2 * margin, 0), height: y - top)
        if !below.isEmpty {
            y += Self.noteGap
            let size = footer.measure(inner)
            result.footer = CGRect(origin: CGPoint(x: left, y: y), size: size)
            y += size.height
        }
        result.height = y
        return result
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: arrange(width).height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let places = arrange(frame.width), inner = offer(frame.width, Self.inset)
        if !swiped.isEmpty {
            let there = Set(places.rows.map { $0.item.elementID("swipe") })
            swiped = swiped.filter { there.contains($0.key) }
        }
        if let place = places.header { header.render(place.offsetBy(dx: frame.minX, dy: frame.minY), inner, &pass) }
        if !places.rows.isEmpty {
            let environment = environment()
            pass.add(elementID("card"), "view", places.card.offsetBy(dx: frame.minX, dy: frame.minY), [
                "background": .string(Color.card.resolved(in: environment).css), "borderRadius": .number(environment.listIsGrouped ? 12 : 0), "slowClipping": .bool(true),
            ]) { card in
                for (index, row) in places.rows.enumerated() {
                    show(row.item, row.traits, row.frame.offsetBy(dx: -places.card.minX, dy: -places.card.minY), row.place, offer(frame.width, row.traits.insets ?? Self.inset), &card)
                    if index > 0 {
                        card.add(row.item.elementID("separator"), "view", CGRect(x: Self.inset.leading, y: row.frame.minY - places.card.minY, width: row.frame.width - Self.inset.leading, height: environment.pixelLength),
                                 ["background": .string(Color.separator.resolved(in: environment).css)])
                    }
                }
            }
        }
        if let place = places.footer { footer.render(place.offsetBy(dx: frame.minX, dy: frame.minY), inner, &pass) }
    }
}

extension SectionItem {
    private func show(_ item: LayoutItem, _ traits: RowTraits, _ row: CGRect, _ place: CGRect, _ offered: ProposedViewSize, _ card: inout RenderPass) {
        if let background = traits.background {
            let inside = ProposedViewSize(row.size), size = background.measure(inside)
            background.render(CGRect(x: row.midX - size.width / 2, y: row.midY - size.height / 2, width: size.width, height: size.height), inside, &card)
        }
        let actions = traits.actions?.measure(ProposedViewSize(width: nil, height: row.height)) ?? .zero
        guard let buttons = traits.actions, actions.width > 0 else { return item.render(place.offsetBy(dx: row.minX, dy: row.minY), offered, &card) }
        // A row that scrolls sideways within the list: the engine tells the two directions apart.
        let element = item.elementID("swipe")
        var attributes: [String: AttributeValue] = ["horizontal": .bool(true), "showsHorizontalScrollIndicator": .bool(false), "bouncesFromDragAtStart": .bool(false)]
        if let place = swiped[element] {
            attributes["contentOffsetX"] = .number(place)
            attributes["contentOffsetAnimated"] = .bool(true)
        }
        card.add(element, "scroll", row, attributes, handlers: ["onDragEnd": { [weak self] in self?.letGo(element, $0, actions.width) }]) { swipe in
            var wide = swipe.within(.zero)
            wide.add(item.elementID("swiped"), "view", CGRect(x: 0, y: 0, width: row.width + actions.width, height: row.height)) { inside in
                item.render(place, offered, &inside)
                buttons.render(CGRect(x: row.width, y: 0, width: actions.width, height: row.height), ProposedViewSize(width: nil, height: row.height), &inside)
            }
            wide.elements[0].attributes["position"] = .string("relative")
            swipe.elements = wide.elements
        }
    }
}

public struct LabeledContent<Label: View, Content: View>: View {
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let content: Content
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
    }
    public var body: some View { HStack { label; Spacer(); content.foregroundStyle(Color.secondary) } }
}
extension LabeledContent where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
}
extension LabeledContent where Label == Text, Content == Text {
    nonisolated public init<S: StringProtocol>(_ titleKey: LocalizedStringKey, value: S) { self.init { Text(value) } label: { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: StringProtocol>(_ title: S, value: T) { self.init { Text(value) } label: { Text(title) } }
}

public struct DisclosureGroup<Label: View, Content: View>: View {
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let content: () -> Content
    private let given: Binding<Bool>?
    @State private var own = false
    @Environment(\.isInForm) private var isInForm
    nonisolated public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content
        given = nil
    }
    nonisolated public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content
        given = isExpanded
    }
    public var body: some View {
        // Its content are rows of the form that it is in.
        if isInForm { parts } else { VStack(alignment: .leading) { parts } }
    }
    @ViewBuilder private var parts: some View {
        let isExpanded = given ?? $own
        Button { withAnimation(.snappy) { isExpanded.wrappedValue.toggle() } } label: {
            HStack {
                label
                Spacer()
                Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(.tint).rotationEffect(.degrees(isExpanded.wrappedValue ? 90 : 0))
            }
        }.buttonStyle(.plain)
        if isExpanded.wrappedValue { content() }
    }
}
extension DisclosureGroup where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) { self.init(content: content) { Text(titleKey) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: @escaping () -> Content) { self.init(content: content) { Text(title) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(title) }
    }
}
