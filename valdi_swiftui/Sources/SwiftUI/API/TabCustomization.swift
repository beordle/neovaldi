import Foundation

/// Where a tab view that adapts can show its tabs.
public struct AdaptableTabBarPlacement: Hashable {
    enum Place { case automatic, tabBar, sidebar }
    let place: Place
    nonisolated(unsafe) public static let automatic = Self(place: .automatic), tabBar = Self(place: .tabBar), sidebar = Self(place: .sidebar)
}
/// Where the tabs are now.
public struct TabBarPlacement: Hashable {
    private let name: String
    nonisolated(unsafe) public static let bottomBar = Self(name: "bottomBar"), ornament = Self(name: "ornament"), pageIndicator = Self(name: "pageIndicator"), sidebar = Self(name: "sidebar"), topBar = Self(name: "topBar")
}
public struct TabPlacement: Hashable {
    enum Place { case automatic, pinned, sidebarOnly }
    let place: Place
    /// One that is pinned stands at the end of the bar.
    nonisolated(unsafe) public static let automatic = Self(place: .automatic), pinned = Self(place: .pinned), sidebarOnly = Self(place: .sidebarOnly)
}
/// What the user can do with a tab.
public struct TabCustomizationBehavior: Equatable {
    let canMove, canHide: Bool
    public static var automatic: TabCustomizationBehavior { Self(canMove: true, canHide: true) }
    public static var reorderable: TabCustomizationBehavior { Self(canMove: true, canHide: false) }
    public static var disabled: TabCustomizationBehavior { Self(canMove: false, canHide: false) }
}
/// Whether a section of the sidebar is folded, until the user says otherwise.
public struct TabSectionExpansion: Hashable, Sendable {
    let isExpanded: Bool?
    public static let automatic = Self(isExpanded: nil), collapsed = Self(isExpanded: false), expanded = Self(isExpanded: true)
}

/// What the user has changed about the tabs of a sidebar, by the names that the app gave them.
public struct TabViewCustomization: Codable, Equatable, Sendable {
    var sectionOrder: [String] = []
    var tabOrders: [String: [String]] = [:]
    /// Those that the user has put into the bar, moved in there or taken out of it.
    var barOrder: [String] = []
    var isInSidebar: [String: Bool] = [:], isInBar: [String: Bool] = [:]
    public init() {}

    public struct SectionCustomization {
        /// All tabs of the section from the first to the last, where the user has moved one.
        public private(set) var tabOrder: [String]?
        public mutating func resetTabOrder() { tabOrder = nil }
        fileprivate init(tabOrder: [String]?) { self.tabOrder = tabOrder }
    }
    public struct TabCustomization {
        public var sidebarVisibility: Visibility
        public let tabBarVisibility: Visibility
    }
    public subscript(section id: String) -> SectionCustomization {
        get { SectionCustomization(tabOrder: tabOrders[id]) }
        set { tabOrders[id] = newValue.tabOrder }
    }
    public subscript(tab id: String) -> TabCustomization {
        get { TabCustomization(sidebarVisibility: Self.visibility(isInSidebar[id]), tabBarVisibility: Self.visibility(isInBar[id])) }
        set { isInSidebar[id] = newValue.sidebarVisibility == .automatic ? nil : newValue.sidebarVisibility == .visible }
    }
    private static func visibility(_ isShown: Bool?) -> Visibility { isShown.map { $0 ? .visible : .hidden } ?? .automatic }
    public mutating func resetSectionOrder() { sectionOrder = [] }
    public mutating func resetVisibility() { (isInSidebar, isInBar) = ([:], [:]) }

    @available(*, deprecated, message: "Use subscript(section:) and its resetTabOrder()") public mutating func resetSectionOrder(for sectionID: String) { tabOrders[sectionID] = nil }
    @available(*, deprecated, message: "Use subscript(section:)") public subscript(sectionID id: String) -> [String]? { tabOrders[id] }
    @available(*, deprecated, message: "Use subscript(tab:)") public subscript(sidebarVisibility id: String) -> Visibility {
        get { self[tab: id].sidebarVisibility }
        set { self[tab: id].sidebarVisibility = newValue }
    }
}
extension AppStorage {
    public init(wrappedValue: Value = TabViewCustomization(), _ key: String, store: UserDefaults? = nil) where Value == TabViewCustomization { self.init(coded: key, store, wrappedValue) }
}
extension SceneStorage {
    public init(wrappedValue: Value = TabViewCustomization(), _ key: String) where Value == TabViewCustomization { self.init(coded: key, wrappedValue) }
}

/// Puts those of a list that an order names into that order, each into the place of one of them. What it does not know stays where it is.
func arranged<Thing>(_ things: [Thing], by order: [String], _ name: (Thing) -> String?) -> [Thing] {
    guard !order.isEmpty else { return things }
    let ranks = Dictionary(order.enumerated().map { ($1, $0) }) { first, _ in first }
    func rank(_ thing: Thing) -> Int? { name(thing).flatMap { ranks[$0] } }
    var known = things.filter { rank($0) != nil }.sorted { rank($0)! < rank($1)! }[...]
    return things.map { rank($0) == nil ? $0 : known.removeFirst() }
}

// MARK: What tabs and sections say about it

/// What is said of a tab or of a section for where both the user and the app decide.
struct TabSettings {
    var id: String?
    var inSidebar: Visibility?, inBar: Visibility?
    var sidebarBehavior: TabCustomizationBehavior?, barBehavior: TabCustomizationBehavior?
    var placement: TabPlacement?
    /// Says the same of a tab in a section, as far as that says nothing itself.
    func over(_ outer: TabSettings) -> TabSettings {
        var settings = self
        settings.inSidebar = inSidebar ?? outer.inSidebar
        settings.inBar = inBar ?? outer.inBar
        settings.sidebarBehavior = sidebarBehavior ?? outer.sidebarBehavior
        settings.barBehavior = barBehavior ?? outer.barBehavior
        settings.placement = placement ?? outer.placement
        return settings
    }
    func behavior(inSidebar: Bool) -> TabCustomizationBehavior { id == nil ? .disabled : (inSidebar ? sidebarBehavior : barBehavior) ?? .automatic }
}
/// What is done to the view that a tab has in a bar or in a sidebar.
typealias TabDressing = @MainActor (_ view: AnyView, _ isInSidebar: Bool) -> AnyView
/// The section that a tab is in.
struct _TabSection {
    var path: [AnyHashable] = []
    nonisolated(unsafe) let header: (any View)?
    nonisolated(unsafe) var actions: AnyView?
    var settings = TabSettings()
    var expansion = TabSectionExpansion.automatic
    var dressings: [TabDressing] = []
    var id: AnyHashable { settings.id.map { AnyHashable($0) } ?? AnyHashable(path) }
}
extension TabContent {
    /// Says something of each tab, and of a section as one.
    nonisolated private func set(_ change: @escaping (inout TabSettings) -> Void) -> _TabContents<TabValue> {
        changed { if $0.section != nil { change(&$0.section!.settings) } else { change(&$0.settings) } }
    }
    nonisolated private func dressed(_ dress: @escaping TabDressing) -> _TabContents<TabValue> {
        changed { if $0.section != nil { $0.section!.dressings.append(dress) } else { $0.dressings.append(dress) } }
    }
    nonisolated public func customizationID(_ id: String) -> some TabContent<TabValue> { set { $0.id = id } }
    nonisolated public func customizationBehavior(_ behavior: TabCustomizationBehavior, for placements: AdaptableTabBarPlacement...) -> some TabContent<TabValue> {
        set {
            if placements.contains(where: { $0 != .tabBar }) { $0.sidebarBehavior = $0.sidebarBehavior ?? behavior }
            if placements.contains(where: { $0 != .sidebar }) { $0.barBehavior = $0.barBehavior ?? behavior }
        }
    }
    nonisolated public func defaultVisibility(_ visibility: Visibility, for placements: AdaptableTabBarPlacement...) -> some TabContent<TabValue> {
        set {
            if placements.contains(where: { $0 != .tabBar }) { $0.inSidebar = $0.inSidebar ?? visibility }
            if placements.contains(where: { $0 != .sidebar }) { $0.inBar = $0.inBar ?? visibility }
        }
    }
    nonisolated public func tabPlacement(_ placement: TabPlacement) -> some TabContent<TabValue> { set { $0.placement = $0.placement ?? placement } }
    nonisolated public func defaultSectionExpansion(_ expansion: TabSectionExpansion) -> some TabContent<TabValue> { changed { if $0.section != nil { $0.section!.expansion = expansion } else { $0.expansionAround = expansion } } }
    /// Below the tabs of a section in the sidebar.
    nonisolated public func sectionActions<Content: View>(@ViewBuilder content: () -> Content) -> some TabContent<TabValue> {
        let actions = AnyView(content())
        return changed { $0.section?.actions = actions }
    }

    // MARK: What is done to a tab in the sidebar
    nonisolated public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some TabContent<TabValue> {
        let items = UncheckedBox(menuItems())
        return dressed { view, isInSidebar in isInSidebar ? AnyView(view.contextMenu { items.value }) : view }
    }
    nonisolated public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some TabContent<TabValue> {
        let actions = UncheckedBox(content())
        return dressed { view, isInSidebar in isInSidebar ? AnyView(view.swipeActions(edge: edge, allowsFullSwipe: allowsFullSwipe) { actions.value }) : view }
    }
    @MainActor @preconcurrency public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some TabContent<TabValue> {
        dressed { view, isInSidebar in isInSidebar ? AnyView(view.draggable(payload())) : view }
    }
    @MainActor @preconcurrency public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T]) -> Void) -> some TabContent<TabValue> {
        dressed { view, _ in AnyView(view.dropDestination(for: T.self) { (items: [T], _: DropSession) in action(items) }) }
    }

    // MARK: And wherever it is
    nonisolated public func popover<Content: View>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil, @ViewBuilder content: @escaping () -> Content) -> some TabContent<TabValue> {
        dressed { view, _ in AnyView(view.popover(isPresented: isPresented, attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge, content: content)) }
    }
    nonisolated public func popover<Item: Identifiable, Content: View>(item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil,
                                                                       @ViewBuilder content: @escaping (Item) -> Content) -> some TabContent<TabValue> {
        dressed { view, _ in AnyView(view.popover(item: item, attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge, content: content)) }
    }
    nonisolated private func said(_ part: WritableKeyPath<_TabEntry, String?>, _ text: Text, _ isEnabled: Bool = true) -> _TabContents<TabValue> { changed { if isEnabled { $0[keyPath: part] = $0[keyPath: part] ?? text.text } } }
    nonisolated public func help(_ text: Text) -> some TabContent<TabValue> { said(\.hint, text) }
    nonisolated public func help(_ textKey: LocalizedStringKey) -> some TabContent<TabValue> { said(\.hint, Text(textKey)) }
    @_disfavoredOverload nonisolated public func help(_ textResource: LocalizedStringResource) -> some TabContent<TabValue> { said(\.hint, Text(textResource)) }
    @_disfavoredOverload nonisolated public func help<S: StringProtocol>(_ text: S) -> some TabContent<TabValue> { said(\.hint, Text(text)) }
    nonisolated public func accessibilityHint(_ hint: Text, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.hint, hint, isEnabled) }
    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.hint, Text(hintKey), isEnabled) }
    @_disfavoredOverload nonisolated public func accessibilityHint(_ hintResource: LocalizedStringResource, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.hint, Text(hintResource), isEnabled) }
    @_disfavoredOverload nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.hint, Text(hint), isEnabled) }
    nonisolated public func accessibilityLabel(_ label: Text, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.name, label, isEnabled) }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.name, Text(labelKey), isEnabled) }
    @_disfavoredOverload nonisolated public func accessibilityLabel(_ labelResource: LocalizedStringResource, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.name, Text(labelResource), isEnabled) }
    @_disfavoredOverload nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.name, Text(label), isEnabled) }
    nonisolated public func accessibilityValue(_ valueDescription: Text, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.said, valueDescription, isEnabled) }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.said, Text(valueKey), isEnabled) }
    @_disfavoredOverload nonisolated public func accessibilityValue(_ valueResource: LocalizedStringResource, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.said, Text(valueResource), isEnabled) }
    @_disfavoredOverload nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool = true) -> some TabContent<TabValue> { said(\.said, Text(value), isEnabled) }
}

// MARK: What is around a tab view

/// A part of the window that has a bar of its own beside that of the page.
public struct ContentToolbarPlacement: Hashable, Sendable {
    private let name: String
    public static let tabViewSidebar = ContentToolbarPlacement(name: "tabViewSidebar")
}
/// What stands around a tab view about its sidebar.
struct TabSidebarSettings {
    var header: AnyView?, footer: AnyView?, bottomBar: AnyView?
    var toolbars: [@MainActor (AnyView) -> AnyView] = []
    var customization: Binding<TabViewCustomization>?
    var placement = AdaptableTabBarPlacement.automatic
}
private enum TabSidebarKey: EnvironmentKey { static var defaultValue: TabSidebarSettings { TabSidebarSettings() } }
private enum TabBarPlacementKey: EnvironmentKey { static var defaultValue: TabBarPlacement? { nil } }
private enum ShowsSectionsKey: EnvironmentKey { static let defaultValue = false }
private enum HasSidebarKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var tabSidebar: TabSidebarSettings { get { self[TabSidebarKey.self] } set { self[TabSidebarKey.self] = newValue } }
    public internal(set) var tabBarPlacement: TabBarPlacement? { get { self[TabBarPlacementKey.self] } set { self[TabBarPlacementKey.self] = newValue } }
    /// A bar shows the tabs of a section beside the others; the sidebar shows the sections.
    public internal(set) var isTabBarShowingSections: Bool { get { self[ShowsSectionsKey.self] } set { self[ShowsSectionsKey.self] = newValue } }
    public internal(set) var isTabViewSidebarAvailable: Bool { get { self[HasSidebarKey.self] } set { self[HasSidebarKey.self] = newValue } }
}
extension View {
    nonisolated private func sidebar(_ change: @escaping (inout TabSidebarSettings) -> Void) -> some View { modifier(EnvironmentModifier(value: change) { $1(&$0.tabSidebar) }) }
    /// Lets the user show, hide and move the tabs that have a name for that.
    nonisolated public func tabViewCustomization(_ customization: Binding<TabViewCustomization>?) -> some View { sidebar { $0.customization = customization } }
    nonisolated public func tabViewSidebarHeader<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let view = AnyView(content())
        return sidebar { $0.header = view }
    }
    nonisolated public func tabViewSidebarFooter<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let view = AnyView(content())
        return sidebar { $0.footer = view }
    }
    /// Stays at the bottom of the sidebar, while the tabs scroll behind it.
    nonisolated public func tabViewSidebarBottomBar<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let view = AnyView(content())
        return sidebar { $0.bottomBar = view }
    }
    /// Whether the tabs stand in a bar or in the sidebar at first, where they can do both.
    nonisolated public func defaultAdaptableTabBarPlacement(_ defaultPlacement: AdaptableTabBarPlacement = .automatic) -> some View { sidebar { $0.placement = defaultPlacement } }
    nonisolated public func contentToolbar<Content: View>(for placement: ContentToolbarPlacement, @ViewBuilder content: () -> Content) -> some View {
        let items = UncheckedBox(content())
        return sidebar { $0.toolbars.append { AnyView($0.toolbar { items.value }) } }
    }
    @_disfavoredOverload
    nonisolated public func contentToolbar<Content: ToolbarContent>(for placement: ContentToolbarPlacement, @ToolbarContentBuilder content: () -> Content) -> some View {
        let items = UncheckedBox(content())
        return sidebar { $0.toolbars.append { AnyView($0.toolbar { items.value }) } }
    }
}
