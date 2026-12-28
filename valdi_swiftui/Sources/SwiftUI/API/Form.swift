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
    var body: some View {
        ScrollView { SectionStack(content: content).environment(\.isInForm, true) }.background(Color.groupedBackground)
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
    /// One group in a form; anywhere else, what is in it one after the other.
    override var items: [LayoutItem] { environment.isInForm ? [item] : header.items + rows.items + footer.items }
    override var children: [_ViewNode] { [header, rows, footer] }

    override func evaluate() {
        var note = environment
        if environment.isInForm {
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
@MainActor private final class SectionItem: LayoutItem {
    private static let margin: CGFloat = 16, inset = CGSize(width: 16, height: 11), leastRow: CGFloat = 44, noteGap: CGFloat = 7
    private let environment: () -> EnvironmentValues
    var read: () -> (header: [LayoutItem], rows: [LayoutItem], footer: [LayoutItem])
    private lazy var header = OverlapItem(graph, .leading) { [unowned self] in read().header }
    private lazy var footer = OverlapItem(graph, .leading) { [unowned self] in read().footer }

    init(_ graph: ViewGraph, _ environment: @escaping () -> EnvironmentValues, _ read: @escaping () -> (header: [LayoutItem], rows: [LayoutItem], footer: [LayoutItem])) {
        self.environment = environment
        self.read = read
        super.init(graph)
    }
    private struct Arrangement {
        var header, footer: CGRect?
        var card = CGRect.zero
        var rows: [(item: LayoutItem, frame: CGRect, place: CGRect)] = []
        var height: CGFloat = 0
    }
    private func offer(_ width: CGFloat) -> ProposedViewSize { ProposedViewSize(width: max(width - 2 * (Self.margin + Self.inset.width), 0), height: nil) }
    private func arrange(_ width: CGFloat) -> Arrangement {
        let (above, rows, below) = read()
        let inner = offer(width), left = Self.margin + Self.inset.width
        var result = Arrangement(), y: CGFloat = 0
        if !above.isEmpty {
            let size = header.measure(inner)
            result.header = CGRect(origin: CGPoint(x: left, y: y), size: size)
            y += size.height + Self.noteGap
        }
        let top = y
        for row in rows {
            let size = row.measure(inner), height = max(size.height + 2 * Self.inset.height, Self.leastRow)
            result.rows.append((row, CGRect(x: Self.margin, y: y, width: width - 2 * Self.margin, height: height),
                                CGRect(x: left, y: y + (height - size.height) / 2, width: size.width, height: size.height)))
            y += height
        }
        result.card = CGRect(x: Self.margin, y: top, width: max(width - 2 * Self.margin, 0), height: y - top)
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
        let places = arrange(frame.width), inner = offer(frame.width)
        if let place = places.header { header.render(place.offsetBy(dx: frame.minX, dy: frame.minY), inner, &pass) }
        if !places.rows.isEmpty {
            let environment = environment()
            pass.add(elementID("card"), "view", places.card.offsetBy(dx: frame.minX, dy: frame.minY), [
                "background": .string(Color.card.resolved(in: environment).css), "borderRadius": .number(12), "slowClipping": .bool(true),
            ]) { card in
                for (index, row) in places.rows.enumerated() {
                    if index > 0 {
                        card.add(row.item.elementID("separator"), "view", CGRect(x: Self.inset.width, y: row.frame.minY - places.card.minY, width: row.frame.width - Self.inset.width, height: 0.5),
                                 ["background": .string(Color.separator.resolved(in: environment).css)])
                    }
                    row.item.render(row.place.offsetBy(dx: -places.card.minX, dy: -places.card.minY), inner, &card)
                }
            }
        }
        if let place = places.footer { footer.render(place.offsetBy(dx: frame.minX, dy: frame.minY), inner, &pass) }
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
