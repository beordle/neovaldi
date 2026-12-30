import Foundation

/// Whether a view is a part of a form or a list, whose rows its content are.
private enum IsInFormKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var isInForm: Bool { get { self[IsInFormKey.self] } set { self[IsInFormKey.self] = newValue } } }

public struct Form<Content: View>: View {
    nonisolated(unsafe) let content: Content
    @Environment(\.formStyle) private var styles
    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { styled(styles.style) }
    private func styled<S: FormStyle>(_ style: S) -> AnyView {
        let configuration = FormStyleConfiguration(content: .init(view: AnyView(content.inside(FormStyleKey.self, styles))))
        return AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(FormStyleKey.self))
    }
}
extension Form where Content == FormStyleConfiguration.Content {
    nonisolated public init(_ configuration: FormStyleConfiguration) { self.init { configuration.content } }
}

@MainActor @preconcurrency public protocol FormStyle {
    associatedtype Body: View
    typealias Configuration = FormStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct FormStyleConfiguration {
    @MainActor @preconcurrency public struct Content: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    public let content: Content
}
private enum FormStyleKey: StyleKey { typealias Style = any FormStyle; static var defaultValue: StyleChain<any FormStyle> { StyleChain(AutomaticFormStyle()) } }
extension EnvironmentValues { fileprivate var formStyle: StyleChain<any FormStyle> { self[FormStyleKey.self] } }
extension View { nonisolated public func formStyle<S: FormStyle>(_ style: S) -> some View { styled(FormStyleKey.self, style) } }
/// Rows in groups, as everywhere on iOS.
public struct GroupedFormStyle: FormStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { GroupedRows(content: configuration.content) }
}
public struct AutomaticFormStyle: FormStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { GroupedRows(content: configuration.content) }
}
extension FormStyle where Self == GroupedFormStyle { nonisolated public static var grouped: GroupedFormStyle { GroupedFormStyle() } }
extension FormStyle where Self == AutomaticFormStyle { @MainActor @preconcurrency public static var automatic: AutomaticFormStyle { AutomaticFormStyle() } }

struct GroupedRows<Content: View>: View {
    let content: Content
    @Environment(\.listLook) private var look
    @Environment(\.scroll) private var scroll
    var body: some View { rows.background(scroll.background == .hidden ? .clear : look.background) }
    private var rows: some View {
        var scroll = ScrollView { SectionStack(content: content).environment(\.isInForm, true) }
        scroll.isList = true
        return scroll
    }
}

public struct Section<Parent, Content, Footer> {
    nonisolated(unsafe) let header: Parent
    nonisolated(unsafe) let content: Content
    nonisolated(unsafe) let footer: Footer
    var isExpanded: Binding<Bool>?
    nonisolated init(parts header: Parent, _ content: Content, _ footer: Footer) { (self.header, self.content, self.footer) = (header, content, footer) }
}
extension Section: View where Parent: View, Content: View, Footer: View {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) {
        self.header = header()
        self.content = content()
        self.footer = footer()
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { SectionNode(view, context) }
}
extension Section where Parent: View, Content: View, Footer == EmptyView {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent) { self.init(content: content, header: header, footer: { EmptyView() }) }
}
extension Section where Parent: View, Content: View, Footer == EmptyView {
    /// The header of one that can be folded has an arrow, in a list that looks like a sidebar.
    nonisolated public init(isExpanded: Binding<Bool>, @ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent) {
        self.init(content: content, header: header, footer: { EmptyView() })
        self.isExpanded = isExpanded
    }
    nonisolated public init(header: Parent, @ViewBuilder content: () -> Content) { self.init(content: content, header: { header }, footer: { EmptyView() }) }
}
extension Section where Parent: View, Content: View, Footer: View { nonisolated public init(header: Parent, footer: Footer, @ViewBuilder content: () -> Content) { self.init(content: content, header: { header }, footer: { footer }) } }
extension Section where Parent == EmptyView, Content: View, Footer: View {
    nonisolated public init(footer: Footer, @ViewBuilder content: () -> Content) { self.init(content: content, header: { EmptyView() }, footer: { footer }) }
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) { self.init(content: content, header: { EmptyView() }, footer: footer) }
}
extension Section where Parent == EmptyView, Content: View, Footer == EmptyView {
    nonisolated public init(@ViewBuilder content: () -> Content) { self.init(content: content, header: { EmptyView() }, footer: { EmptyView() }) }
}
extension Section where Parent == Text, Content: View, Footer == EmptyView {
    nonisolated public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: () -> Content) { self.init(isExpanded: isExpanded, content: content) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, isExpanded: Binding<Bool>, @ViewBuilder content: () -> Content) { self.init(isExpanded: isExpanded, content: content) { Text(title) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
}

@MainActor private final class SectionNode<Parent: View, Content: View, Footer: View>: _TypedNode<Section<Parent, Content, Footer>> {
    private var header, footer: _ViewNode!
    private var folds: Bool { isWhole && view.isExpanded != nil && environment.listLook.foldsSections }
    private var isFolded = false
    private var rows: _TypedNode<Content>!
    private lazy var item = SectionItem(graph, { [unowned self] in environment }) { [unowned self] in (header.items, isFolded ? [] : rows.items, footer.items) }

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
    override var isWhole: Bool { environment.isInForm || environment.isInMenu }
    override var children: [_ViewNode] { [header, rows, footer].compactMap { $0 } }

    override func evaluate() {
        var note = environment
        if environment.isInForm || environment.isInMenu {
            note.font = .footnote
            note.foreground = AnyShapeStyle(Color.secondary)
            note.foregroundLevels.isAsked = false
        }
        var title = note
        if environment.isInForm, environment.headerProminence == .increased {
            title.font = .title3.weight(.semibold)
            title.foreground = nil
        } else if environment.isInForm, environment.listLook.hasCards || environment.isInListColumn { title.font = .headline } else if environment.isInForm, environment.listLook.isOpenRows {
            // In a sidebar it is written as large as the rows, and in the color that the list was given.
            title.font = .body.weight(.medium)
            title.foreground = environment.foreground ?? note.foreground
        }
        let top: any View = if folds, let isExpanded = view.isExpanded { FoldingHeader(title: view.header, isExpanded: isExpanded) } else { view.header }
        if let rows {
            if !header.update(any: top, title) { header.unmount(); header = makeNode(top, _NodeContext(graph: graph, parent: self, environment: title)) }
            _ = footer.update(any: view.footer, note)
            rows.update(view.content, environment)
        } else {
            let context = _NodeContext(graph: graph, parent: self, environment: environment)
            header = makeNode(top, context.child(of: self, title))
            footer = makeNode(view.footer, context.child(of: self, note))
            rows = Content._makeNode(view.content, context)
        }
        // The rows of a folded section keep their state, and are not there.
        isFolded = folds && reading { view.isExpanded?.wrappedValue == false }
        if isWhole { rows.isLeftOut = isFolded }
    }
}

private struct FoldingHeader<Title: View>: View {
    let title: Title
    let isExpanded: Binding<Bool>
    var body: some View {
        Button { withAnimation(.snappy) { isExpanded.wrappedValue.toggle() } } label: {
            HStack { title; Spacer(); Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).rotationEffect(.degrees(isExpanded.wrappedValue ? 90 : 0)) }
        }.buttonStyle(.plain).accessibility(["accessibilityStateSelected": .bool(isExpanded.wrappedValue)])
    }
}
