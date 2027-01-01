import Foundation

/// A page under a bar, and those that were put on it.
public struct NavigationStack<Data, Root: View>: View {
    nonisolated(unsafe) let root: Root
    nonisolated(unsafe) let path: (@MainActor () -> PathAccess)?
    /// The way to the next column, where each page of the stack is one of a column.
    nonisolated(unsafe) var link: ColumnLink?
    @State private var own = NavigationPath()
    @State private var model = StackModel()
    @Environment(\.outerBack) private var outerBack
    @Environment(\.moreLink) private var moreLink
    @Environment(\.searchSlot) private var searchSlot
    @Environment(\.columnStack) private var column
    public var body: some View {
        let path = path?() ?? PathAccess($own)
        if let column { column.path = path }
        return BarredView(content: StackPage(view: root.modifier(SidebarToggleModifier())), path: path, model: model, outerBack: outerBack, more: moreLink, search: searchSlot).modifier(PageScope())
            .modifier(EnvironmentModifier(value: (model, link)) { values, column in
                (values.stack, values.columnLink, values.columnStack, values.outerBack, values.moreLink, values.searchSlot) = (column.0, nil, nil, nil, nil, nil)
                column.1?.lead(column.0, &values)
            })
            .onAppear { column?.open(path) }
            .onDisappear { column?.path = nil }
    }
}
extension NavigationStack where Data == NavigationPath {
    nonisolated public init(@ViewBuilder root: () -> Root) { (self.root, path) = (root(), nil) }
    nonisolated init(link: ColumnLink, @ViewBuilder root: () -> Root) { (self.root, path, self.link) = (root(), nil, link) }
    nonisolated public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) {
        nonisolated(unsafe) let path = path
        (self.root, self.path) = (root(), { PathAccess(path) })
    }
}
extension NavigationStack where Data: MutableCollection & RandomAccessCollection & RangeReplaceableCollection, Data.Element: Hashable {
    nonisolated public init(path: Binding<Data>, @ViewBuilder root: () -> Root) {
        nonisolated(unsafe) let path = path
        (self.root, self.path) = (root(), { PathAccess(path) })
    }
}

/// Where a link is. Its page is known by it as long as that is open, also when the link itself has gone.
final class LinkPlace: Hashable {
    static func == (a: LinkPlace, b: LinkPlace) -> Bool { a === b }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
/// The pages of a stack, which know its path and how the page of a value is made.
@MainActor protocol StackPages: LayoutItem {
    var path: PathAccess { get }
    func page(of value: Any) -> (any View)?
}
/// What links tell the stack that they are in.
@MainActor final class StackModel {
    /// A page that a link brings itself, on top of the page of the `depth`th value of the path.
    struct Pushed {
        let place: LinkPlace
        let depth: Int
        var view: any View
        var version = 0
        var gone: () -> Void
    }
    var pushed: [Pushed] = []
    weak var item: (any StackPages)?
    nonisolated init() {}
    private var path: PathAccess? { item?.path }

    func push(_ value: any Hashable) { withAnimation(.push) { _ = path?.append(value) } }
    func push(_ place: LinkPlace, _ view: any View, gone: @escaping () -> Void) {
        guard !isPushed(place) else { return }
        pushed.append(Pushed(place: place, depth: path?.values.count ?? 0, view: view, gone: gone))
        changed()
    }
    func isPushed(_ place: LinkPlace) -> Bool { pushed.contains { $0.place === place } }
    /// The link was made anew: so is its page.
    func update(_ place: LinkPlace, _ view: any View, gone: @escaping () -> Void) {
        guard let index = pushed.firstIndex(where: { $0.place === place }) else { return }
        pushed[index].view = view
        pushed[index].version += 1
        pushed[index].gone = gone
    }
    /// The link takes its page away.
    func pop(_ place: LinkPlace) {
        guard isPushed(place) else { return }
        pushed.removeAll { $0.place === place }
        changed()
    }
    /// The user or the page itself does, and the link is told.
    func leave(_ place: LinkPlace) {
        guard let index = pushed.firstIndex(where: { $0.place === place }) else { return }
        pushed.remove(at: index).gone()
    }
    func changed() {
        guard let graph = item?.graph else { return }
        // In the middle of a change it goes along with that; by itself, it brings its own.
        if graph.isShowing { graph.animateUnlessSet(.push); graph.invalidateLayout() } else { graph.moveLayout(.push) }
    }
}
extension Animation { static let push = Animation.snappy(duration: 0.35) }

private enum StackKey: EnvironmentKey { static var defaultValue: StackModel? { nil } }
private enum OuterBackKey: EnvironmentKey { static var defaultValue: (() -> Void)? { nil } }
private enum IsPresentedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The stack that a link puts its page on.
    var stack: StackModel? { get { self[StackKey.self] } set { self[StackKey.self] = newValue } }
    /// How to leave the page that a whole stack stands on.
    var outerBack: (() -> Void)? { get { self[OuterBackKey.self] } set { self[OuterBackKey.self] = newValue } }
    /// Whether the view is in something that was put over other views, and can be dismissed.
    public internal(set) var isPresented: Bool { get { self[IsPresentedKey.self] } set { self[IsPresentedKey.self] = newValue } }
}

/// As older code asks for what `isPresented` and `dismiss` give.
public struct PresentationMode {
    public private(set) var isPresented: Bool
    fileprivate let leave: DismissAction
    public mutating func dismiss() {
        MainActor.assumeIsolated { leave() }
        isPresented = false
    }
}
extension EnvironmentValues {
    public var presentationMode: Binding<PresentationMode> {
        let mode = PresentationMode(isPresented: isPresented, leave: dismiss)
        return Binding(get: { mode }, set: { _ in })
    }
}

extension View {
    /// How the page of a value looks, for the stack that this view is in.
    nonisolated public func navigationDestination<D: Hashable, C: View>(for data: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View {
        modifier(DestinationMaker { value in (value as? D).map { value in MadePage { destination(value) } } })
    }
    /// A page over this one in the navigation stack that it is in.
    nonisolated public func navigationDestination<V: View>(isPresented: Binding<Bool>, @ViewBuilder destination: () -> V) -> some View {
        modifier(DestinationModifier(isPresented: isPresented, page: isPresented.wrappedValue ? destination() : nil))
    }
    nonisolated public func navigationDestination<D: Hashable, C: View>(item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C) -> some View {
        let isPresented = Binding<Bool>(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return modifier(DestinationModifier(isPresented: isPresented, page: item.wrappedValue.map { destination($0).id($0) }))
    }
}
/// The page of a value is made in a view of its own: what it reads on the way changes it, whoever has declared it.
private struct MadePage<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: Content { content() }
}
private struct DestinationMaker: PrimitiveModifier {
    nonisolated(unsafe) let make: (Any) -> (any View)?
    nonisolated init(_ make: @escaping (Any) -> (any View)?) { self.make = make }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { DestinationMakerItem(self, inner, node) }
}
@MainActor private final class DestinationMakerItem: ModifierItem<DestinationMaker> {
    override var barTraits: BarTraits {
        var traits = inner.barTraits
        traits.destinations.append(.init(owner: node, make: modifier.make))
        return traits
    }
}
struct DestinationModifier: PrimitiveModifier {
    let isPresented: Binding<Bool>
    nonisolated(unsafe) let page: (any View)?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { DestinationItem(self, inner, node) }
}
@MainActor private final class DestinationItem: ModifierItem<DestinationModifier> {
    private var side: SideView?
    override var barTraits: BarTraits {
        var traits = inner.barTraits
        guard let page = modifier.page else {
            side?.unmount()
            side = nil
            return traits
        }
        if side == nil { side = SideView() }
        let back = { [isPresented = modifier.isPresented] in withAnimation(.push) { isPresented.wrappedValue = false } }
        traits.next = traits.next ?? (side!.item(StackPage(view: AnyView(page).modifier(SidebarToggleModifier()).modifier(PageScope()).modifier(PageEnvironment(back: back))), .center, node), back)
        return traits
    }
    override func unmount() { side?.unmount() }
}
/// What a page knows about how it came.
struct PageEnvironment: PrimitiveModifier {
    let back: () -> Void
    var hasItem: Bool { false }
    func environment(_ outer: EnvironmentValues) -> EnvironmentValues {
        var values = outer
        values.dismiss = DismissAction(action: back)
        (values.isPresented, values.outerBack, values.isInForm) = (true, back, false)
        return values
    }
}

/// As older code calls it.
public struct NavigationView<Content: View>: View {
    nonisolated(unsafe) let content: Content
    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }
    @Environment(\.stacksNavigation) private var stacks
    @Environment(\.horizontalSizeClass) private var width
    public var body: some View {
        // Two views are the columns of a wide window; a narrow one shows the first.
        let columns = (content as? any ManyViews)?.views ?? []
        if columns.count > 1, !stacks, width == .regular {
            NavigationSplitView { AnyView(anyView: columns[0]) } detail: { AnyView(anyView: columns[1]) }
        } else if columns.count > 1 { NavigationStack { AnyView(anyView: columns[0]) } } else { NavigationStack { content } }
    }
}
extension AnyView { nonisolated init(anyView: any View) { view = anyView } }

public protocol NavigationViewStyle { var _stacks: Bool { get } }
public struct DefaultNavigationViewStyle: NavigationViewStyle { nonisolated public init() {}; public var _stacks: Bool { false } }
public struct StackNavigationViewStyle: NavigationViewStyle { nonisolated public init() {}; public var _stacks: Bool { true } }
public struct ColumnNavigationViewStyle: NavigationViewStyle { nonisolated init() {}; public var _stacks: Bool { false } }
extension NavigationViewStyle where Self == DefaultNavigationViewStyle { nonisolated public static var automatic: DefaultNavigationViewStyle { DefaultNavigationViewStyle() } }
extension NavigationViewStyle where Self == StackNavigationViewStyle { nonisolated public static var stack: StackNavigationViewStyle { StackNavigationViewStyle() } }
extension NavigationViewStyle where Self == ColumnNavigationViewStyle { nonisolated public static var columns: ColumnNavigationViewStyle { ColumnNavigationViewStyle() } }
private enum StacksNavigationKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { fileprivate var stacksNavigation: Bool { get { self[StacksNavigationKey.self] } set { self[StacksNavigationKey.self] = newValue } } }
extension View { nonisolated public func navigationViewStyle<S: NavigationViewStyle>(_ style: S) -> some View { environment(\.stacksNavigation, style._stacks) } }
