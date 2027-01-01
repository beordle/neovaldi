import Foundation

@MainActor @preconcurrency public protocol TabContent<TabValue> {
    associatedtype TabValue: Hashable
    associatedtype Body: TabContent where Body.TabValue == TabValue
    @TabContentBuilder<TabValue> var body: Body { get }
    var _tabs: [_TabEntry] { get }
}
extension TabContent { public var _tabs: [_TabEntry] { PartStorage.installed(self).body._tabs } }
extension TabContent where Body == Self { public var body: Self { self } }

public struct _TabEntry {
    /// Its value, or where it stands among the others when it has none.
    var value: AnyHashable?
    var path: [AnyHashable] = []
    let label: any View
    var content: any View = EmptyView()
    var role: TabRole?
    var badge, identifier: String?
    /// What a screen reader says of it instead of its label, beside that, and about what it does.
    var name, said, hint: String?
    /// One that is hidden stands nowhere, and keeps the state of its page.
    var isDisabled = false, isHidden = false
    var settings = TabSettings()
    var dressings: [TabDressing] = []
    /// The section that it is in, of which it may only tell that there is one, without any tab.
    var section: _TabSection?
    var isOnlySection = false
    /// How the section around it is to stand at first, which is not known here.
    var expansionAround: TabSectionExpansion?
    var id: AnyHashable { value ?? AnyHashable(path) }
    var isThere: Bool { !isHidden && !isOnlySection }
    func under(_ index: AnyHashable) -> _TabEntry {
        var tab = self
        tab.path.insert(index, at: 0)
        tab.section?.path.insert(index, at: 0)
        return tab
    }
}
public struct TabRole: Hashable, Sendable {
    let isSearch: Bool
    /// Stands apart at the end of the bar, and its search field takes the place of the bar.
    public static var search: TabRole { TabRole(isSearch: true) }
    /// The one that stands apart instead of that.
    public static var prominent: TabRole { TabRole(isSearch: false) }
}
public struct Tab<Value, Content, Label> {
    nonisolated(unsafe) let entry: _TabEntry
    nonisolated init(_ value: AnyHashable?, _ role: TabRole?, _ label: any View, _ content: any View) { entry = _TabEntry(value: value, label: label, content: content, role: role) }
}
extension Tab: TabContent where Value: Hashable, Content: View, Label: View {
    public typealias TabValue = Value
    public typealias Body = Self
    public var _tabs: [_TabEntry] { [entry] }
}
/// A title below a symbol.
public struct DefaultTabLabel: View {
    /// None is what searches.
    private let title: String?
    private let image: Image?
    @Environment(\.locale) private var locale
    nonisolated init(_ title: String?, _ image: Image?) { (self.title, self.image) = (title, image) }
    nonisolated init(_ title: String?, _ systemImage: String) { self.init(title, Image(systemName: systemImage)) }
    nonisolated init(role: TabRole?) { self.init(role?.isSearch == true ? nil : "", role?.isSearch == true ? Image(systemName: "magnifyingglass") : nil) }
    func name(_ environment: EnvironmentValues) -> String { title ?? (environment.locale.identifier.hasPrefix("zh") ? "搜索" : "Search") }
    public var body: some View {
        let title = title ?? (locale.identifier.hasPrefix("zh") ? "搜索" : "Search")
        if let image { Label { Text(title) } icon: { image } } else { Text(verbatim: title) }
    }
}

/// Tabs that belong together. A bar has no room for the title of a section: its tabs stand among the others there.
public struct TabSection<Header, Content, Footer, SelectionValue> {
    nonisolated(unsafe) let header: any View
    nonisolated(unsafe) let content: Content
    nonisolated init(_ header: any View, _ content: Content) { (self.header, self.content) = (header, content) }
}
extension TabSection: TabContent where Header: View, Content: TabContent, Footer: View, SelectionValue: Hashable, Content.TabValue == SelectionValue {
    public typealias TabValue = SelectionValue
    public typealias Body = Self
    public var _tabs: [_TabEntry] {
        var section = _TabSection(header: header is EmptyView ? nil : header), tabs = content._tabs
        // Any of its tabs may say it, or what is around some of them.
        section.expansion = tabs.lazy.compactMap(\.expansionAround).first ?? .automatic
        // Without a tab there is still what can be done with it.
        guard !tabs.isEmpty else { return [_TabEntry(label: EmptyView(), section: section, isOnlySection: true)] }
        for index in tabs.indices { (tabs[index].section, tabs[index].expansionAround) = (section, nil) }
        return tabs
    }
}

public struct _TabContents<Value: Hashable>: TabContent {
    public typealias TabValue = Value
    public typealias Body = Self
    /// Asked for them only by the `TabView` itself: what has a body needs the state and the environment of that place.
    nonisolated(unsafe) let make: @MainActor () -> [_TabEntry]
    public var _tabs: [_TabEntry] { make() }
}
extension ForEach: TabContent where Content: TabContent {
    public typealias TabValue = Content.TabValue
    public typealias Body = Self
    nonisolated public init<V: Hashable>(_ data: Data, @TabContentBuilder<V> content: @escaping (Data.Element) -> Content) where Data.Element: Identifiable, ID == Data.Element.ID, Content.TabValue == V { self.init(data: data, content: content) { $0.id } }
    nonisolated public init<V: Hashable>(_ data: Data, id: KeyPath<Data.Element, ID>, @TabContentBuilder<V> content: @escaping (Data.Element) -> Content) where Content.TabValue == V { self.init(data: data, content: content) { $0[keyPath: id] } }
    nonisolated public init<V: Hashable>(_ data: Range<Int>, @TabContentBuilder<V> content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int, Content.TabValue == V { self.init(data: data, content: content) { $0 } }
    public var _tabs: [_TabEntry] {
        // Known by what they stand for: others may come in before them.
        data.flatMap { element in
            let id = AnyHashable(id(element))
            return PartStorage.within(id) { content(element)._tabs }.map { $0.under(id) }
        }
    }
}
extension Optional: TabContent where Wrapped: TabContent {
    public typealias TabValue = Wrapped.TabValue
    public typealias Body = Self
    public var _tabs: [_TabEntry] { self?._tabs ?? [] }
}
public struct AnyTabContent<TabValue: Hashable>: TabContent {
    public typealias Body = Self
    nonisolated(unsafe) let content: any TabContent<TabValue>
    public var _tabs: [_TabEntry] { content._tabs }
    nonisolated public init<T: TabContent>(_ tabContent: T) where TabValue == T.TabValue { content = tabContent }
}
extension TabContent {
    nonisolated public func badge(_ count: Int) -> some TabContent<TabValue> { changed { $0.badge = count == 0 ? nil : "\(count)" } }
    nonisolated public func badge(_ label: Text?) -> some TabContent<TabValue> { changed { $0.badge = label?.text } }
    nonisolated public func badge(_ key: LocalizedStringKey) -> some TabContent<TabValue> { badge(Text(key)) }
    @_disfavoredOverload
    nonisolated public func badge(_ resource: LocalizedStringResource) -> some TabContent<TabValue> { badge(Text(resource)) }
    @_disfavoredOverload
    nonisolated public func badge<S: StringProtocol>(_ label: S) -> some TabContent<TabValue> { badge(Text(label)) }
    nonisolated public func disabled(_ disabled: Bool) -> some TabContent<TabValue> { changed { $0.isDisabled = $0.isDisabled || disabled } }
    nonisolated public func hidden(_ hidden: Bool = true) -> some TabContent<TabValue> {
        changed { $0.isHidden = $0.isHidden || hidden }
    }
    nonisolated public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool = true) -> some TabContent<TabValue> { changed { if isEnabled { $0.identifier = identifier } } }
    nonisolated func changed(_ change: @escaping (inout _TabEntry) -> Void) -> _TabContents<TabValue> {
        let content = UncheckedBox((self, change))
        return _TabContents { content.value.0._tabs.map { var tab = $0; content.value.1(&tab); return tab } }
    }
}
@resultBuilder @MainActor public struct TabContentBuilder<TabValue: Hashable> {
    /// What the content of a `TabView` is made of.
    public struct Content<C: TabContent>: View, PageParts {
        nonisolated(unsafe) let tabs: C
        public var body: Never { fatalError() }
        public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { SlotsNode(view, context, read: { $0.pageParts ?? [] }) }
        var pageParts: Parts? {
            tabs._tabs.map { entry in
                (entry.id, AnyView(LazyPage(isSearch: entry.role?.isSearch == true, content: AnyView(anyView: entry.content))
                    .modifier(TabItemModifier(entry: entry)).tag(entry.id)))
            }
        }
    }
    public static func buildExpression<Content: TabContent>(_ content: Content) -> Content where Content.TabValue == TabValue { content }
    public static func buildBlock<Content: TabContent>(_ content: Content) -> Content where Content.TabValue == TabValue { content }
    @_disfavoredOverload
    public static func buildBlock<each Content: TabContent>(_ content: repeat each Content) -> _TabContents<TabValue> {
        _TabContents {
            var tabs: [_TabEntry] = [], index = 0
            for part in repeat each content {
                tabs += PartStorage.within(index) { part._tabs }.map { $0.under(index) }
                index += 1
            }
            return tabs
        }
    }
    public static func buildIf<Content: TabContent>(_ content: Content?) -> Content? where Content.TabValue == TabValue { content }
    public static func buildEither<Content: TabContent>(first: Content) -> _TabContents<TabValue> { _TabContents { PartStorage.within(true) { first._tabs } } }
    public static func buildEither<Content: TabContent>(second: Content) -> _TabContents<TabValue> { _TabContents { PartStorage.within(false) { second._tabs }.map { $0.under(-1) } } }
    public static func buildLimitedAvailability<T: TabContent>(_ content: T) -> AnyTabContent<T.TabValue> { AnyTabContent(content) }
}

/// Pages one behind the other, chosen by a bar, or beside each other to be turned by a finger.
public struct TabView<SelectionValue: Hashable, Content: View>: View {
    nonisolated(unsafe) let selection: Binding<SelectionValue>?
    nonisolated(unsafe) let pages: Content
    nonisolated init(_ selection: Binding<SelectionValue>?, _ pages: Content) { (self.selection, self.pages) = (selection, pages) }
    /// What is chosen when no one outside wants to know.
    @State private var own: AnyHashable?
    @State private var bar = TabBarHolder()
    /// Whether the tabs stand in the sidebar, once the user has said so, and whether the user is about to change them.
    @State private var showsSidebar: Bool?
    @State private var isEditing = false
    @Environment(\.tabViewIsPaged) private var paging
    @Environment(\.tabViewIsAdaptable) private var isAdaptable
    @Environment(\.tabSidebar) private var sidebar
    @Environment(\.tabBarMinimizeBehavior) private var minimizes
    @Environment(\.horizontalSizeClass) private var width
    public var body: some View {
        let chosen: AnyHashable? = if let selection { AnyHashable(selection.wrappedValue) } else { own }
        let select: (AnyHashable) -> Void = { [selection] in if let selection { if let value = $0.base as? SelectionValue { selection.wrappedValue = value } } else { own = $0 } }
        if let paging {
            PageStack(selected: chosen, select: select, paging: paging, content: PagesView(content: pages, selected: chosen).environment(\.isInPages, true).environment(\.isInTabs, true).environment(\.tabViewIsPaged, nil).environment(\.tabBarPlacement, .pageIndicator))
        } else {
            let isAdaptable = isAdaptable && width == .regular, showsSidebar = isAdaptable && (showsSidebar ?? (sidebar.placement == .sidebar))
            let edge = TabSidebarEdge(isShown: showsSidebar, isEditing: isEditing && showsSidebar && sidebar.customization != nil, settings: sidebar, customization: sidebar.customization?.wrappedValue, show: { [shown = $showsSidebar, editing = $isEditing] shows in
                withAnimation(.snappy(duration: 0.35)) { (shown.wrappedValue, editing.wrappedValue) = (shows, false) }
            }, edit: { [editing = $isEditing] edits in withAnimation(.snappy(duration: 0.3)) { editing.wrappedValue = edits } })
            TabStack(selected: chosen, select: select, bar: bar.bar, more: bar.more, sidebar: isAdaptable ? edge : nil, content: PagesView(content: pages, selected: chosen).modifier(EnvironmentModifier(value: chosen) { values, _ in
                (values.isInTabs, values.isInPages) = (true, false)
                (values.isTabViewSidebarAvailable, values.isTabBarShowingSections, values.tabSidebar) = (isAdaptable, showsSidebar, TabSidebarSettings())
                values.tabBarPlacement = showsSidebar ? .sidebar : width == .regular ? .topBar : .bottomBar
                values.leaveTab = { withAnimation(.snappy(duration: 0.3)) { if let before = bar.before { select(before) } else { own = nil } } }
                values.tabBar = width == .compact && minimizes.direction != 0 ? bar.bar : nil
                bar.bar.direction = minimizes.direction
                values.moreLink = bar.more
            })).onChange(of: chosen) { old, _ in bar.before = old }
        }
    }
}
extension TabView {
    /// Each view is a page, with a `tabItem` and a `tag`.
    nonisolated public init(selection: Binding<SelectionValue>?, @ViewBuilder content: () -> Content) { self.init(selection, content()) }
    nonisolated public init<C: TabContent>(selection: Binding<SelectionValue>, @TabContentBuilder<SelectionValue> content: () -> C) where Content == TabContentBuilder<SelectionValue>.Content<C>, C.TabValue == SelectionValue {
        self.init(selection, tabPages(content))
    }
}
extension TabView where SelectionValue == Int { nonisolated public init(@ViewBuilder content: () -> Content) { self.init(nil, content()) } }
extension TabView where SelectionValue == Never {
    nonisolated public init<C: TabContent>(@TabContentBuilder<Never> content: () -> C) where Content == TabContentBuilder<Never>.Content<C>, C.TabValue == Never { self.init(nil, tabPages(content)) }
}
nonisolated private func tabPages<Value: Hashable, C: TabContent>(_ content: () -> C) -> TabContentBuilder<Value>.Content<C> { TabContentBuilder<Value>.Content(tabs: content()) }
private enum IsInPagesKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    fileprivate var isInPages: Bool { get { self[IsInPagesKey.self] } set { self[IsInPagesKey.self] = newValue } }
}

/// Made when it is chosen for the first time, and kept from then on.
private struct LazyPage: View {
    let isSearch: Bool
    let content: AnyView
    @Environment(\.isChosenPage) private var isShown
    @Environment(\.isInPages) private var isInPages
    @Environment(\.horizontalSizeClass) private var width
    @State private var wasShown = Shown()
    private final class Shown { var value = false }
    var body: some View {
        // The pages beside the one that shows can be seen while a finger turns them.
        if isShown || isInPages { wasShown.value = true }
        let hasBar = !(isSearch && width == .compact && !isInPages)
        return ZStack { if wasShown.value { content } }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(EnvironmentModifier(value: true) { ($0.isInPages, $0.isChosenPage) = (false, $1) })
            // The field of a tab that searches stands where the bar was, beside the way back.
            .modifier(EnvironmentModifier(value: isShown) { values, isShown in
                values.searchTab = isSearch && values.tabSearchActivates ? SearchTabLink(isChosen: isShown, leave: values.leaveTab) : nil
                values.tabSearchActivates = false
            })
            .modifier(EnvironmentModifier(value: hasBar) { ($0.isInTabs, $0.searchLead) = ($1, $1 ? 0 : 52) })
    }
}

extension View {
    nonisolated public func tabItem<V: View>(@ViewBuilder _ label: () -> V) -> some View { modifier(TabItemModifier(entry: _TabEntry(label: label()))) }
    nonisolated public func tabViewStyle<S: TabViewStyle>(_ style: S) -> some View { environment(\.tabViewIsPaged, style._paging).environment(\.tabViewIsAdaptable, style._isAdaptable) }
    nonisolated public func indexViewStyle<S: IndexViewStyle>(_ style: S) -> some View { environment(\.indexHasBackground, style._hasBackground) }
    nonisolated public func tabBarMinimizeBehavior(_ behavior: TabBarMinimizeBehavior) -> some View { environment(\.tabBarMinimizeBehavior, behavior) }
    /// A pane of its own over the tab bar, and in line with it once that is small.
    nonisolated public func tabViewBottomAccessory<Content: View>(@ViewBuilder content: () -> Content) -> some View { tabViewBottomAccessory(isEnabled: true, content: content) }
    nonisolated public func tabViewBottomAccessory<Content: View>(isEnabled: Bool, @ViewBuilder content: () -> Content) -> some View { environment(\.tabAccessory, isEnabled ? AnyView(content()) : nil) }
    nonisolated public func tabViewSearchActivation(_ activation: TabSearchActivation) -> some View { environment(\.tabSearchActivates, activation.activates) }
}
@MainActor @preconcurrency public protocol TabViewStyle { nonisolated var _paging: _TabPaging? { get }; nonisolated var _isAdaptable: Bool { get } }
extension TabViewStyle { nonisolated public var _paging: _TabPaging? { nil }; nonisolated public var _isAdaptable: Bool { false } }
public struct _TabPaging: Equatable, Sendable { let index: PageTabViewStyle.IndexDisplayMode }
/// The bar is where the window has room for it, which is what all of these say.
public struct DefaultTabViewStyle: TabViewStyle { nonisolated public init() {} }
/// In a wide window the user can have the tabs in a sidebar instead.
public struct SidebarAdaptableTabViewStyle: TabViewStyle { nonisolated public init() {}; nonisolated public var _isAdaptable: Bool { true } }
public struct TabBarOnlyTabViewStyle: TabViewStyle { nonisolated public init() {} }
/// Pages beside each other, with a dot for each.
public struct PageTabViewStyle: TabViewStyle {
    public struct IndexDisplayMode: Sendable, Equatable {
        enum Mode { case automatic, always, never }
        let mode: Mode
        public static let automatic = Self(mode: .automatic), always = Self(mode: .always), never = Self(mode: .never)
    }
    nonisolated public let _paging: _TabPaging?
    nonisolated public init(indexDisplayMode: IndexDisplayMode = .automatic) { _paging = _TabPaging(index: indexDisplayMode) }
}
extension TabViewStyle where Self == DefaultTabViewStyle { nonisolated public static var automatic: DefaultTabViewStyle { DefaultTabViewStyle() } }
extension TabViewStyle where Self == SidebarAdaptableTabViewStyle { nonisolated public static var sidebarAdaptable: SidebarAdaptableTabViewStyle { SidebarAdaptableTabViewStyle() } }
extension TabViewStyle where Self == TabBarOnlyTabViewStyle { nonisolated public static var tabBarOnly: TabBarOnlyTabViewStyle { TabBarOnlyTabViewStyle() } }
extension TabViewStyle where Self == PageTabViewStyle {
    nonisolated public static var page: PageTabViewStyle { PageTabViewStyle() }
    nonisolated public static func page(indexDisplayMode: PageTabViewStyle.IndexDisplayMode) -> PageTabViewStyle { PageTabViewStyle(indexDisplayMode: indexDisplayMode) }
}
public protocol IndexViewStyle { var _hasBackground: Bool { get } }
public struct PageIndexViewStyle: IndexViewStyle {
    public struct BackgroundDisplayMode: Sendable, Equatable {
        let isShown: Bool
        /// Only while a finger is on the dots.
        public static let interactive = Self(isShown: false)
        public static let automatic = Self(isShown: false), always = Self(isShown: true), never = Self(isShown: false)
    }
    nonisolated public let _hasBackground: Bool
    nonisolated public init(backgroundDisplayMode: BackgroundDisplayMode = .automatic) { _hasBackground = backgroundDisplayMode.isShown }
}
extension IndexViewStyle where Self == PageIndexViewStyle {
    nonisolated public static var page: PageIndexViewStyle { PageIndexViewStyle() }
    nonisolated public static func page(backgroundDisplayMode: PageIndexViewStyle.BackgroundDisplayMode) -> PageIndexViewStyle { PageIndexViewStyle(backgroundDisplayMode: backgroundDisplayMode) }
}
public struct TabBarMinimizeBehavior: Hashable, Sendable {
    /// The way to scroll that makes it small, 1 for down.
    let direction: Int
    public static let automatic = Self(direction: 0), never = Self(direction: 0), onScrollDown = Self(direction: 1), onScrollUp = Self(direction: -1)
}
public struct TabSearchActivation: Sendable {
    let activates: Bool
    public static var automatic: TabSearchActivation { TabSearchActivation(activates: false) }
    /// The field of a tab that searches takes the keyboard when the tab is chosen.
    public static var searchTabSelection: TabSearchActivation { TabSearchActivation(activates: true) }
}
public enum TabViewBottomAccessoryPlacement: Hashable, Sendable { case inline, expanded }

private enum AdaptableKey: EnvironmentKey { static let defaultValue = false }
private enum PagingKey: EnvironmentKey { static let defaultValue: _TabPaging? = nil }
private enum IndexBackgroundKey: EnvironmentKey { static let defaultValue = false }
private enum MinimizeKey: EnvironmentKey { static let defaultValue = TabBarMinimizeBehavior.automatic }
private enum AccessoryKey: EnvironmentKey { static var defaultValue: AnyView? { nil } }
private enum AccessoryPlacementKey: EnvironmentKey { static let defaultValue: TabViewBottomAccessoryPlacement? = nil }
private enum SearchActivatesKey: EnvironmentKey { static let defaultValue = false }
struct SearchTabLink { let isChosen: Bool; let leave: () -> Void }
private enum LeaveTabKey: EnvironmentKey { static var defaultValue: () -> Void { {} } }
private enum SearchTabKey: EnvironmentKey { static var defaultValue: SearchTabLink? { nil } }
private enum SearchLeadKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private enum TabBarKey: EnvironmentKey { static var defaultValue: TabBarState? { nil } }
extension EnvironmentValues {
    fileprivate var tabViewIsAdaptable: Bool { get { self[AdaptableKey.self] } set { self[AdaptableKey.self] = newValue } }
    fileprivate var tabViewIsPaged: _TabPaging? { get { self[PagingKey.self] } set { self[PagingKey.self] = newValue } }
    var indexHasBackground: Bool { get { self[IndexBackgroundKey.self] } set { self[IndexBackgroundKey.self] = newValue } }
    fileprivate var tabBarMinimizeBehavior: TabBarMinimizeBehavior { get { self[MinimizeKey.self] } set { self[MinimizeKey.self] = newValue } }
    var tabAccessory: AnyView? { get { self[AccessoryKey.self] } set { self[AccessoryKey.self] = newValue } }
    public internal(set) var tabViewBottomAccessoryPlacement: TabViewBottomAccessoryPlacement? { get { self[AccessoryPlacementKey.self] } set { self[AccessoryPlacementKey.self] = newValue } }
    fileprivate var tabSearchActivates: Bool { get { self[SearchActivatesKey.self] } set { self[SearchActivatesKey.self] = newValue } }
    fileprivate var leaveTab: () -> Void { get { self[LeaveTabKey.self] } set { self[LeaveTabKey.self] = newValue } }
    /// In a tab whose choice is to search: whether it is chosen, and the way back to the tab before it.
    var searchTab: SearchTabLink? { get { self[SearchTabKey.self] } set { self[SearchTabKey.self] = newValue } }
    /// What stands before the search field at the end of the window.
    var searchLead: CGFloat { get { self[SearchLeadKey.self] } set { self[SearchLeadKey.self] = newValue } }
    /// The bar that becomes small while its page scrolls.
    var tabBar: TabBarState? { get { self[TabBarKey.self] } set { self[TabBarKey.self] = newValue } }
}
