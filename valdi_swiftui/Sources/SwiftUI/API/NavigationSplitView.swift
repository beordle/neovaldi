import Foundation

public struct NavigationSplitViewVisibility: Equatable, Hashable, Codable, Sendable {
    enum Columns: String, Codable { case automatic, all, doubleColumn, detailOnly }
    let columns: Columns
    public static var automatic: Self { Self(columns: .automatic) }
    public static var all: Self { Self(columns: .all) }
    public static var doubleColumn: Self { Self(columns: .doubleColumn) }
    public static var detailOnly: Self { Self(columns: .detailOnly) }
}
public struct NavigationSplitViewColumn: Hashable, Sendable {
    let order: Int
    public static var sidebar: Self { Self(order: 0) }
    public static var content: Self { Self(order: 1) }
    public static var detail: Self { Self(order: 2) }
}

/// Columns beside each other in a wide window; in a narrow one, a stack of pages.
public struct NavigationSplitView<Sidebar: View, Content: View, Detail: View>: View {
    nonisolated(unsafe) let sidebar: Sidebar
    nonisolated(unsafe) let content: Content
    nonisolated(unsafe) let detail: Detail
    let visibility: Binding<NavigationSplitViewVisibility>?
    let compact: Binding<NavigationSplitViewColumn>?
    @State private var ownVisibility = NavigationSplitViewVisibility.automatic
    @State private var ownColumn = NavigationSplitViewColumn.sidebar
    /// The columns that a narrow window has gone on from.
    @State private var left: Set<Int> = []
    /// What a link in a column brought into the one after it.
    @State private var shown: [Int: Shown] = [:]
    /// The link in a column that was opened last.
    @State private var opened: [Int: AnyHashable] = [:]
    struct Shown { let view: AnyView; let id = UUID() }
    @State private var stacks = [ColumnStack(), ColumnStack(), ColumnStack()]
    @State private var side = SidebarColumn()
    /// The columns are the same ones in a wide window and in a narrow one.
    @State private var places = [KeptPlace(), KeptPlace(), KeptPlace()]
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.splitStyleIsProminent) private var isProminent
    @Environment(\.isWindowTall) private var isTall
    @Environment(\.locale) private var locale

    private var hasContent: Bool { Content.self != EmptyView.self }
    public var body: some View {
        let column = compact ?? $ownColumn, visible = visibility ?? $ownVisibility
        if width == .compact {
            NavigationStack { pages(column) }
        } else {
            // In a window that is higher than wide the page stays as it is, and the columns before it come over it when they are asked for.
            let isOver = isProminent ?? isTall, columns = visible.wrappedValue.columns
            let shows = switch columns {
            case .automatic: isOver ? 0 : 2
            case .all: 2
            case .doubleColumn: hasContent ? 1 : 2
            case .detailOnly: 0
            }
            let showsSidebar = shows == 2, showsContent = hasContent && shows > 0
            let change = { (columns: NavigationSplitViewVisibility) in withAnimation(.snappy(duration: 0.35)) { visible.wrappedValue = columns } }
            let hide = { change(hasContent && !isOver ? .doubleColumn : .detailOnly) }, show = { change(hasContent && isOver && !showsContent ? .doubleColumn : .all) }
            SplitLayout(isOver: isOver) {
                SplitColumn(width: 320, isGlass: true, isShown: showsSidebar, side: side) { NavigationStack(link: link(0, column)) { kept(sidebar, 0) }.environment(\.sidebarToggle, SidebarToggle(isAtEnd: true, column: side, toggle: hide)) }.zIndex(2)
                if hasContent {
                    SplitColumn(width: 320, isGlass: false, isShown: showsContent, isBehindPane: showsSidebar) {
                        NavigationStack(link: link(1, column)) { replaced(content, 1) }.environment(\.sidebarToggle, showsSidebar ? nil : SidebarToggle(column: side, toggle: show)).environment(\.isInListColumn, true)
                    }.zIndex(1)
                }
                // Below the others, the page keeps its button, and with it its bar.
                SplitColumn(width: nil, isGlass: false, isBehindPane: showsSidebar && !hasContent && !isOver) {
                    NavigationStack { replaced(detail, 2) }.environment(\.sidebarToggle, shows == 0 || isOver ? SidebarToggle(column: side, toggle: show) : nil)
                        .overlay { if isOver, shows > 0 { Color.clear.contentShape(Rectangle()).ignoresSafeArea().onTapGesture { change(.detailOnly) }.accessibilityHidden(true) } }
                }
            }
        }
    }
    @ViewBuilder private func pages(_ column: Binding<NavigationSplitViewColumn>) -> some View {
        let first = hasContent ? NavigationSplitViewColumn.content : .detail
        let isPast = Binding(get: { column.wrappedValue != .sidebar }, set: { if !$0 { column.wrappedValue = .sidebar } })
        let isLast = Binding(get: { column.wrappedValue == .detail }, set: { if !$0 { column.wrappedValue = first == .detail ? .sidebar : .content } })
        linked(kept(sidebar, 0), 0, column).navigationDestination(isPresented: isPast) {
            if hasContent {
                linked(replaced(content, 1), 1, column).navigationDestination(isPresented: isLast) { replaced(detail, 2) }
            } else { replaced(detail, 2) }
        }
    }
    private func linked<V: View>(_ view: V, _ order: Int, _ column: Binding<NavigationSplitViewColumn>) -> some View {
        view.modifier(EnvironmentModifier(value: link(order, column)) { values, link in link.lead(values.stack, &values) })
    }
    /// A choice or a link in a column shows in the next one.
    private func link(_ order: Int, _ column: Binding<NavigationSplitViewColumn>) -> ColumnLink {
        let next = order == 0 && hasContent ? NavigationSplitViewColumn.content : .detail
        let open = { (page: Shown?) in
            // On a phone the page comes from the side. Beside the column it takes the place of the one before at once.
            withAnimation(width == .compact ? .push : nil) { shown[next.order] = page; column.wrappedValue = next }
            if width == .compact { left.insert(order) }
        }
        let go = { open(nil) }, show = { (view: AnyView) in open(Shown(view: view)) }
        return ColumnLink(isCompact: width == .compact, isOpen: column.wrappedValue.order > order, opensAtStart: compact == nil && !left.contains(order), go: go, show: show, push: { [stacks] value in
            stacks[next.order].push(value)
            go()
        }, isSidebar: order == 0, opened: opened[order], open: { opened[order] = $0 })
    }
    private func replaced<V: View>(_ view: V, _ order: Int) -> some View {
        kept(Group { if let page = shown[order] { page.view.id(page.id) } else { view.environment(\.columnStack, stacks[order]) } }, order)
    }
    private func kept<V: View>(_ view: V, _ order: Int) -> some View { KeptView(place: places[order], arrangement: width == .compact ? 0 : 1, content: view) }

    nonisolated init(_ sidebar: Sidebar, _ content: Content, _ detail: Detail, _ visibility: Binding<NavigationSplitViewVisibility>?, _ compact: Binding<NavigationSplitViewColumn>?) {
        (self.sidebar, self.content, self.detail, self.visibility, self.compact) = (sidebar, content, detail, visibility, compact)
    }
}
extension NavigationSplitView {
    nonisolated public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) { self.init(sidebar(), content(), detail(), nil, nil) }
    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.init(sidebar(), content(), detail(), columnVisibility, nil)
    }
    nonisolated public init(preferredCompactColumn: Binding<NavigationSplitViewColumn>, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.init(sidebar(), content(), detail(), nil, preferredCompactColumn)
    }
    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, preferredCompactColumn: Binding<NavigationSplitViewColumn>, @ViewBuilder sidebar: () -> Sidebar,
                            @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) { self.init(sidebar(), content(), detail(), columnVisibility, preferredCompactColumn) }
}
extension NavigationSplitView where Content == EmptyView {
    nonisolated public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) { self.init(sidebar(), EmptyView(), detail(), nil, nil) }
    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) { self.init(sidebar(), EmptyView(), detail(), columnVisibility, nil) }
    nonisolated public init(preferredCompactColumn: Binding<NavigationSplitViewColumn>, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) {
        self.init(sidebar(), EmptyView(), detail(), nil, preferredCompactColumn)
    }
    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, preferredCompactColumn: Binding<NavigationSplitViewColumn>, @ViewBuilder sidebar: () -> Sidebar,
                            @ViewBuilder detail: () -> Detail) { self.init(sidebar(), EmptyView(), detail(), columnVisibility, preferredCompactColumn) }
}

/// What a list or a link in a column tells the split view.
struct ColumnLink {
    let isCompact: Bool
    /// Whether the column after it shows.
    let isOpen: Bool
    /// Whether a choice that is there from the start leads to it: unless the app says where to begin.
    let opensAtStart: Bool
    let go: () -> Void
    let show: (AnyView) -> Void
    /// Puts the page of a value over the root of the stack in the next column.
    let push: (any Hashable) -> Void
    var isSidebar = false
    /// The link that shows in the next column, and that says so of itself. In a narrow window it leaves with its page.
    var opened: AnyHashable?
    var open: (AnyHashable) -> Void = { _ in }
    /// Puts a value into the selection of the list that the link is in.
    var choose: ((AnyHashable) -> Void)?
    /// The stack that the column itself is the root of, which knows the pages that are declared in it.
    weak var source: StackModel?
    /// What is on a stack in the column leads to the next one, and not onto that stack.
    func lead(_ stack: StackModel?, _ values: inout EnvironmentValues) {
        var link = self
        link.source = stack
        (values.columnLink, values.stack) = (link, nil)
    }
    /// What a link with a value does: it chooses its row, brings the page that its own column declares for it, or leaves that to the next one.
    @MainActor func select(_ value: any Hashable) {
        if let choose { return choose(AnyHashable(value)) }
        open(AnyHashable(value))
        if let page = source?.item?.page(of: value) { show(AnyView(anyView: page)) } else { push(value) }
    }
}
/// The navigation stack in a column, for the links of the column before it.
@MainActor final class ColumnStack {
    var path: PathAccess?
    /// What it shows as soon as it is there: on a phone, the column comes only now.
    private var waiting: (any Hashable)?
    nonisolated init() {}
    func push(_ value: any Hashable) { if let path { path.set(value) } else { waiting = value } }
    /// It shows, maybe again.
    func open(_ path: PathAccess) {
        self.path = path
        guard let value = waiting else { return }
        waiting = nil
        path.set(value)
    }
}
private enum ColumnLinkKey: EnvironmentKey { static var defaultValue: ColumnLink? { nil } }
private enum ColumnStackKey: EnvironmentKey { static var defaultValue: ColumnStack? { nil } }
private enum SplitStyleKey: EnvironmentKey { static let defaultValue: Bool? = nil }
private enum WindowTallKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var columnLink: ColumnLink? { get { self[ColumnLinkKey.self] } set { self[ColumnLinkKey.self] = newValue } }
    /// On a page of a stack, also where links open in the column beside it.
    var isOnPage: Bool { stack != nil || columnLink != nil }
    var columnStack: ColumnStack? { get { self[ColumnStackKey.self] } set { self[ColumnStackKey.self] = newValue } }
    /// Whether the window is higher than wide.
    var isWindowTall: Bool { get { self[WindowTallKey.self] } set { self[WindowTallKey.self] = newValue } }
    /// Nil where the window decides.
    fileprivate var splitStyleIsProminent: Bool? { get { self[SplitStyleKey.self] } set { self[SplitStyleKey.self] = newValue } }
}

/// Columns beside each other. The last one takes what the others leave, or lies below them in the whole window.
private struct SplitLayout: Layout {
    let isOver: Bool
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions(by: CGSize(width: 800, height: 600)) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let detail = subviews.last else { return }
        var x = bounds.minX
        for column in subviews.dropLast() {
            let offered = ProposedViewSize(width: nil, height: bounds.height)
            column.place(at: CGPoint(x: x, y: bounds.minY), proposal: offered)
            x += column.sizeThatFits(offered).width
        }
        if isOver { x = bounds.minX }
        detail.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: max(0, bounds.maxX - x), height: bounds.height))
    }
}

/// The button of a column that shows or hides the sidebar. It stands in the bar of whichever stack is there, on each of its pages.
struct SidebarToggle {
    var isAtEnd = false
    let column: SidebarColumn
    let toggle: () -> Void
}
/// The column that such a button is about. What the app shows there says whether there is to be one, for every column.
@MainActor final class SidebarColumn {
    fileprivate(set) weak var item: LayoutItem?
    var hasToggle: Bool { item?.barTraits.removed.contains(.sidebarToggle) != true }
    nonisolated init() {}
}
private enum SidebarToggleKey: EnvironmentKey { static var defaultValue: SidebarToggle? { nil } }
extension EnvironmentValues { var sidebarToggle: SidebarToggle? { get { self[SidebarToggleKey.self] } set { self[SidebarToggleKey.self] = newValue } } }
struct SidebarToggleModifier: ViewModifier {
    @Environment(\.sidebarToggle) private var toggle
    @Environment(\.locale) private var locale
    func body(content: Content) -> some View {
        content.modifier(BarModifier(entries: toggle.map { toggle in [_ToolbarEntry(placement: toggle.isAtEnd ? .topBarTrailing : .topBarLeading, view: Button(action: toggle.toggle) {
            Label(locale.identifier.hasPrefix("zh") ? "边栏" : "Sidebar", systemImage: "sidebar.left")
        }, kind: .view, isSidebarToggle: true)] } ?? []))
    }
}

/// One column, for which the window ends where the column does.
struct SplitColumn<Content: View>: View {
    var width: CGFloat?
    let isGlass: Bool
    /// One that is hidden keeps what is in it.
    var isShown = true
    /// It goes on behind the pane beside it, which takes room from it as the edges of the window do.
    var isBehindPane = false
    /// Which is told what is in it.
    var side: SidebarColumn?
    @ViewBuilder let content: Content
    var body: some View {
        if isGlass {
            // The sidebar is a pane that floats over what is beside it.
            content.environment(\.isInGlassColumn, true).modifier(ColumnModifier(width: width, isGlass: true, isShown: isShown, isBehindPane: false, side: side))
        } else { content.modifier(ColumnModifier(width: width, isGlass: false, isShown: isShown, isBehindPane: isBehindPane, side: side)) }
    }
}
private struct ColumnModifier: PrimitiveModifier {
    let width: CGFloat?
    let isGlass, isShown, isBehindPane: Bool
    let side: SidebarColumn?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ColumnItem(self, inner, node) }
}
@MainActor private final class ColumnItem: ModifierItem<ColumnModifier> {
    /// From the edges of the window to a pane.
    private let beside: CGFloat = 10
    /// The width that the content asks for, where it does. A pane is that wide without the room beside it.
    private var width: CGFloat? { modifier.width.map { ideal in inner.columnWidth.map { min(max($0.ideal, $0.min ?? 0), $0.max ?? .infinity) } ?? ideal } }
    private var wasHidden = false
    override func bring() { modifier.side?.item = inner }
    override var parts: [LayoutItem] { modifier.isShown ? [inner] : [] }
    override var barTraits: BarTraits { modifier.isShown ? inner.barTraits : BarTraits() }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let height = proposal.height ?? 400
        return CGSize(width: modifier.isShown ? width.map { $0 + (modifier.isGlass ? beside : 0) } ?? proposal.width ?? 400 : 0, height: height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        node.note(node.children, shown: modifier.isShown ? node.children : [])
        guard modifier.isShown else {
            wasHidden = true
            return
        }
        let around = pass.safeArea, outer = around?.outer ?? frame
        var column = CGRect(x: frame.minX, y: outer.minY, width: frame.width, height: outer.height), room = frame
        // What the pane holds keeps off its edges also where the system takes no room from the window, and the buttons beside it stand in one line with its own.
        let top = max(frame.minY, column.minY + beside)
        room = CGRect(x: frame.minX, y: top, width: frame.width, height: max(0, frame.maxY - top))
        if modifier.isGlass {
            column = CGRect(x: frame.minX + beside, y: top, width: frame.width - beside, height: max(0, column.maxY - beside - top))
            room = CGRect(x: column.minX, y: top, width: column.width, height: max(0, min(frame.maxY, column.maxY - beside) - top))
        }
        // To the edge of the window, where the column lies at it.
        if !modifier.isGlass, let around, frame.maxX >= around.inner.maxX - 0.5 { column.size.width = outer.maxX - column.minX }
        if modifier.isBehindPane { column = CGRect(x: outer.minX, y: column.minY, width: column.maxX - outer.minX, height: column.height) }
        let glass: GlassPaint? = if modifier.isGlass, case .glass(let glass) = GlassStyle(glass: .regular)._resolve(in: node.environment).paint { glass } else { nil }
        // It lies over the others, and is still the first to be read.
        let look = glass.map { $0.attributes.merging(["borderRadius": .number(24), "squircleN": .number(4), "accessibilityPriority": .number(1)]) { $1 } } ?? ["background": .string(Color.background.resolved(in: node.environment).css)]
        // It goes to the edge that it stands at, and comes back from there. The engine shifts to the right.
        let aside: [String: AttributeValue] = ["translationX": .number(Double(column.width + beside) * (pass.window.isMirrored ? 1 : -1))]
        pass.add(elementID(glass == nil ? "column" : "pane"), glass == nil ? "view" : "LiquidGlassView", column, look.merging(["slowClipping": .bool(true)]) { $1 }, entering: wasHidden ? aside : [:],
                 leaving: modifier.width == nil ? nil : Element.Leaving(attributes: aside, animation: .snappy(duration: 0.35), owner: node)) { inside in
            let room = room.offsetBy(dx: -column.minX, dy: -column.minY), offered = ProposedViewSize(room.size)
            inside.safeArea = SafeArea(inner: room, outer: CGRect(origin: .zero, size: column.size))
            inside.underBar = nil
            let size = inner.measure(offered)
            inner.render(CGRect(x: room.minX, y: room.minY, width: size.width, height: size.height), offered, &inside)
            guard glass == nil, modifier.width != nil else { return }
            inside.add(elementID("line"), "view", CGRect(x: column.width - 1, y: 0, width: 1, height: column.height), ["background": .string(Color.columnLine.resolved(in: node.environment).css), "touchEnabled": .bool(false)])
        }
    }
}

extension Color {
    /// Between two columns that lie in one plane.
    static let columnLine = Color.primary.opacity(0.09)
}

/// How wide a column is to be.
struct ColumnWidth { var min: CGFloat?; var ideal: CGFloat; var max: CGFloat? }
private struct ColumnWidthModifier: PrimitiveModifier {
    let width: ColumnWidth
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ColumnWidthItem(self, inner, node) }
}
@MainActor private final class ColumnWidthItem: ModifierItem<ColumnWidthModifier> {
    override var barTraits: BarTraits {
        var traits = inner.barTraits
        traits.columnWidth = traits.columnWidth ?? modifier.width
        return traits
    }
}
extension LayoutItem { fileprivate var columnWidth: ColumnWidth? { barTraits.columnWidth } }
extension View {
    nonisolated public func navigationSplitViewColumnWidth(_ width: CGFloat) -> some View { modifier(ColumnWidthModifier(width: ColumnWidth(min: width, ideal: width, max: width))) }
    nonisolated public func navigationSplitViewColumnWidth(min: CGFloat? = nil, ideal: CGFloat, max: CGFloat? = nil) -> some View { modifier(ColumnWidthModifier(width: ColumnWidth(min: min, ideal: ideal, max: max))) }
}

@MainActor @preconcurrency public protocol NavigationSplitViewStyle { nonisolated var _isProminent: Bool? { get } }
public struct AutomaticNavigationSplitViewStyle: NavigationSplitViewStyle { nonisolated public init() {}; nonisolated public var _isProminent: Bool? { nil } }
public struct BalancedNavigationSplitViewStyle: NavigationSplitViewStyle { nonisolated public init() {}; nonisolated public var _isProminent: Bool? { false } }
/// The detail has the window to itself until the sidebar is asked for.
public struct ProminentDetailNavigationSplitViewStyle: NavigationSplitViewStyle { nonisolated public init() {}; nonisolated public var _isProminent: Bool? { true } }
extension NavigationSplitViewStyle where Self == AutomaticNavigationSplitViewStyle { public static var automatic: AutomaticNavigationSplitViewStyle { AutomaticNavigationSplitViewStyle() } }
extension NavigationSplitViewStyle where Self == BalancedNavigationSplitViewStyle { public static var balanced: BalancedNavigationSplitViewStyle { BalancedNavigationSplitViewStyle() } }
extension NavigationSplitViewStyle where Self == ProminentDetailNavigationSplitViewStyle { public static var prominentDetail: ProminentDetailNavigationSplitViewStyle { ProminentDetailNavigationSplitViewStyle() } }
extension View { nonisolated public func navigationSplitViewStyle<S: NavigationSplitViewStyle>(_ style: S) -> some View { environment(\.splitStyleIsProminent, style._isProminent) } }
