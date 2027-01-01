import Foundation

public struct ToolbarItemPlacement: Sendable {
    enum Side: Sendable { case leading, middle, trailing, bottom, keyboard, status, overflow, title, subtitle, largeTitle, largeSubtitle }
    let side: Side
    /// What the page is mostly for: it stands on glass in the tint.
    var isStrong = false
    /// It always has a pane of glass of its own.
    var standsAlone = false
    /// It stays in the bar at its end, however little room there is.
    var isPinned = false
    public static let automatic = ToolbarItemPlacement(side: .trailing), principal = ToolbarItemPlacement(side: .middle)
    public static let navigation = ToolbarItemPlacement(side: .leading), topBarLeading = ToolbarItemPlacement(side: .leading)
    public static let primaryAction = ToolbarItemPlacement(side: .trailing), topBarTrailing = ToolbarItemPlacement(side: .trailing)
    public static let navigationBarLeading = ToolbarItemPlacement(side: .leading), navigationBarTrailing = ToolbarItemPlacement(side: .trailing)
    public static let topBarPinnedTrailing = ToolbarItemPlacement(side: .trailing, isPinned: true)
    /// In a menu at the end of the bar; in the middle of a wide one whose role is to edit or to browse.
    public static let secondaryAction = ToolbarItemPlacement(side: .overflow)
    public static let destructiveAction = ToolbarItemPlacement(side: .trailing, standsAlone: true)
    public static let confirmationAction = ToolbarItemPlacement(side: .trailing, isStrong: true, standsAlone: true)
    public static let cancellationAction = ToolbarItemPlacement(side: .leading, standsAlone: true)
    public static let bottomBar = ToolbarItemPlacement(side: .bottom), status = ToolbarItemPlacement(side: .status)
    /// At the bottom while a text is edited: above the keyboard, where there is one.
    public static let keyboard = ToolbarItemPlacement(side: .keyboard)
    /// In the place of the title or the line below it, in the row of the buttons and as a large title.
    public static let title = ToolbarItemPlacement(side: .title), subtitle = ToolbarItemPlacement(side: .subtitle)
    public static let largeTitle = ToolbarItemPlacement(side: .largeTitle), largeSubtitle = ToolbarItemPlacement(side: .largeSubtitle)
}

public struct SpacerSizing: Hashable, Sendable {
    let isFlexible: Bool
    public static let flexible = SpacerSizing(isFlexible: true), fixed = SpacerSizing(isFlexible: false)
}

public struct _ToolbarEntry {
    enum Kind: Equatable { case view, space(SpacerSizing), standard(ToolbarDefaultItemKind) }
    let placement: ToolbarItemPlacement
    let view: any View
    var kind = Kind.view
    var hasPane = true
    /// The button that a split view adds, which can be taken away.
    var isSidebarToggle = false
    /// In the menu at the end of the bar, wherever others stand.
    var isAlwaysInMenu = false
    var hasMargins = true
    var priority = ToolbarItemVisibilityPriority.automatic
    /// What it is called by what grows out of it.
    var zoomSource: MatchKey?
    /// What the user can do with it, where its toolbar has a name.
    var custom: ToolbarCustom?
    /// Which branches, elements and places it came through: by these it stays what it is while others come and go.
    var path: [AnyHashable] = []
}
extension [_ToolbarEntry] {
    func under(_ id: AnyHashable) -> [_ToolbarEntry] { map { var entry = $0; entry.path.insert(id, at: 0); return entry } }
}
@MainActor @preconcurrency public protocol ToolbarContent {
    associatedtype Body: ToolbarContent
    @ToolbarContentBuilder @MainActor @preconcurrency var body: Body { get }
    var _entries: [_ToolbarEntry] { get }
}
extension ToolbarContent { public var _entries: [_ToolbarEntry] { PartStorage.installed(self).body._entries } }
extension Never: ToolbarContent { public var _entries: [_ToolbarEntry] { [] } }
extension ToolbarContent where Body == Never { public var body: Never { fatalError("\(Self.self) has no body") } }

public struct ToolbarItem<ID, Content: View>: ToolbarContent {
    nonisolated(unsafe) let entry: _ToolbarEntry
    public typealias Body = Never
    public var _entries: [_ToolbarEntry] { [entry] }
}
extension ToolbarItem where ID == () {
    nonisolated public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) { entry = _ToolbarEntry(placement: placement, view: content()) }
}
extension ToolbarItem where ID == String {
    /// By its name it is known in a toolbar that the user can arrange.
    nonisolated public init(id: String, placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) { entry = _ToolbarEntry(placement: placement, view: content(), custom: ToolbarCustom(id: id)) }
    @available(*, deprecated, message: "Use the CustomizableToolbarContent/defaultCustomization(_:options) modifier with a value of .hidden")
    nonisolated public init(id: String, placement: ToolbarItemPlacement = .automatic, showsByDefault: Bool, @ViewBuilder content: () -> Content) {
        entry = _ToolbarEntry(placement: placement, view: content(), custom: ToolbarCustom(id: id, isHiddenAtFirst: !showsByDefault))
    }
}
public struct ToolbarItemGroup<Content: View>: ToolbarContent {
    nonisolated(unsafe) let entry: _ToolbarEntry
    nonisolated public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) { entry = _ToolbarEntry(placement: placement, view: content()) }
    /// Its items beside each other; where the bar has no room for them, its label stands for them in the menu at the end.
    nonisolated public init<C: View, L: View>(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C, @ViewBuilder label: () -> L) where Content == LabeledToolbarItemGroupContent<C, L> {
        entry = _ToolbarEntry(placement: placement, view: LabeledToolbarItemGroupContent(content: content(), label: label()))
    }
    public typealias Body = Never
    public var _entries: [_ToolbarEntry] { [entry] }
}
public struct LabeledToolbarItemGroupContent<Content: View, Label: View>: View {
    nonisolated(unsafe) let content: Content
    nonisolated(unsafe) let label: Label
    nonisolated init(content: Content, label: Label) { (self.content, self.label) = (content, label) }
    @Environment(\.isInMenu) private var isInMenu
    public var body: some View { if isInMenu { Menu { content } label: { label } } else { Named(label) { ControlGroupLike(content: content, name: $0) } } }
}
private struct ControlGroupLike<Content: View>: View {
    let content: Content
    let name: String?
    var body: some View { HStack(spacing: 0) { content }.accessibility(["accessibilityNavigation": .string("group"), "accessibilityLabel": .string(name ?? "")]) }
}

/// Parts the items before it from those after it; one that is flexible takes the room between them, where the bar gives any.
public struct ToolbarSpacer: ToolbarContent {
    let sizing: SpacerSizing
    let placement: ToolbarItemPlacement
    nonisolated public init(_ sizing: SpacerSizing = .flexible, placement: ToolbarItemPlacement = .automatic) { (self.sizing, self.placement) = (sizing, placement) }
    public typealias Body = Never
    public var _entries: [_ToolbarEntry] { [_ToolbarEntry(placement: placement, view: EmptyView(), kind: .space(sizing))] }
}

/// Something that the system puts into a bar by itself.
public struct ToolbarDefaultItemKind: Hashable, Sendable {
    let name: String
    public static let sidebarToggle = ToolbarDefaultItemKind(name: "sidebar"), title = ToolbarDefaultItemKind(name: "title"), search = ToolbarDefaultItemKind(name: "search")
}
/// Puts such an item at another place.
public struct DefaultToolbarItem: ToolbarContent {
    let kind: ToolbarDefaultItemKind
    let placement: ToolbarItemPlacement
    nonisolated public init(kind: ToolbarDefaultItemKind, placement: ToolbarItemPlacement = .automatic) { (self.kind, self.placement) = (kind, placement) }
    public typealias Body = Never
    public var _entries: [_ToolbarEntry] { [_ToolbarEntry(placement: placement, view: EmptyView(), kind: .standard(kind))] }
}
/// The menu of the title, given with the other contents of the bar.
public struct ToolbarTitleMenu<Content: View>: ToolbarContent {
    nonisolated(unsafe) let content: Content
    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }
    nonisolated public init() where Content == EmptyView { content = EmptyView() }
    public typealias Body = Never
    public var _entries: [_ToolbarEntry] { [_ToolbarEntry(placement: .title, view: content, kind: .standard(.title))] }
}

/// Asked for its items only where they are put into a bar: what has a body needs the state and the environment of that place.
public struct _ToolbarContents: ToolbarContent {
    nonisolated(unsafe) let make: @MainActor () -> [_ToolbarEntry]
    public typealias Body = Never
    public var _entries: [_ToolbarEntry] { make() }
}
extension ToolbarContent {
    /// Without the pane of glass that the items of a bar stand on.
    nonisolated public func sharedBackgroundVisibility(_ visibility: Visibility) -> some ToolbarContent { with { $0.hasPane = visibility != .hidden } }
    nonisolated public func hidden(_ hidden: Bool = true) -> some ToolbarContent {
        let content = UncheckedBox(self)
        return _ToolbarContents { hidden ? [] : content.value._entries }
    }
    /// Which of the items goes into the menu at the end of the bar first, where there is no room for all.
    @MainActor @preconcurrency public func visibilityPriority(_ priority: ToolbarItemVisibilityPriority) -> some ToolbarContent { with { $0.priority = priority } }
    /// Without the room that the bar leaves around it.
    nonisolated public func contentMarginsRemoved(_ removed: Bool = true) -> some ToolbarContent { with { $0.hasMargins = !removed } }
    nonisolated private func with(_ change: @escaping (inout _ToolbarEntry) -> Void) -> _ToolbarContents {
        let content = UncheckedBox((self, change))
        return _ToolbarContents { content.value.0._entries.map { var entry = $0; content.value.1(&entry); return entry } }
    }
}
extension Optional: ToolbarContent where Wrapped: ToolbarContent { public var _entries: [_ToolbarEntry] { self?._entries ?? [] } }
extension _ConditionalContent: ToolbarContent where TrueContent: ToolbarContent, FalseContent: ToolbarContent {
    public var _entries: [_ToolbarEntry] {
        switch storage {
        case .yes(let content): PartStorage.within(true) { content._entries }.under(true)
        case .no(let content): PartStorage.within(false) { content._entries }.under(false)
        }
    }
}
extension Group: ToolbarContent where Content: ToolbarContent {
    public init(@ToolbarContentBuilder content: () -> Content) { self.content = content() }
    public var _entries: [_ToolbarEntry] { content._entries }
}
extension ForEach: ToolbarContent where Content: ToolbarContent {
    nonisolated public init(_ data: Data, @ToolbarContentBuilder content: @escaping (Data.Element) -> Content) where Data.Element: Identifiable, ID == Data.Element.ID { self.init(data: data, content: content) { $0.id } }
    nonisolated public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ToolbarContentBuilder content: @escaping (Data.Element) -> Content) { self.init(data: data, content: content) { $0[keyPath: id] } }
    public var _entries: [_ToolbarEntry] { data.flatMap { element in PartStorage.within(id(element)) { content(element)._entries }.under(id(element)) } }
}
@resultBuilder @MainActor public struct ToolbarContentBuilder {
    public static func buildExpression<Content: ToolbarContent>(_ content: Content) -> Content { content }
    public static func buildBlock<Content: ToolbarContent>(_ content: Content) -> Content { content }
    @_disfavoredOverload
    public static func buildBlock<each Content: ToolbarContent>(_ content: repeat each Content) -> _ToolbarContents {
        _ToolbarContents {
            var entries: [_ToolbarEntry] = [], index = 0
            for part in repeat each content {
                entries += PartStorage.within(index) { part._entries }.under(index)
                index += 1
            }
            return entries
        }
    }
    public static func buildIf<Content: ToolbarContent>(_ content: Content?) -> Content? { content }
    public static func buildEither<T: ToolbarContent, F: ToolbarContent>(first: T) -> _ConditionalContent<T, F> { _ConditionalContent(.yes(first)) }
    public static func buildEither<T: ToolbarContent, F: ToolbarContent>(second: F) -> _ConditionalContent<T, F> { _ConditionalContent(.no(second)) }
    public static func buildLimitedAvailability(_ content: some ToolbarContent) -> _ToolbarContents { _ToolbarContents { content._entries } }
}

public struct ToolbarPlacement: Sendable, Equatable {
    enum Bar { case automatic, navigation, bottom, tab }
    let bar: Bar
    public static let automatic = ToolbarPlacement(bar: .automatic), navigationBar = ToolbarPlacement(bar: .navigation)
    public static let bottomBar = ToolbarPlacement(bar: .bottom), tabBar = ToolbarPlacement(bar: .tab)
}
/// Which edge the title in the bar keeps to.
public struct ToolbarTitleAlignment: Hashable, Sendable {
    private let number: Int
    public static let automatic = ToolbarTitleAlignment(number: 0), center = ToolbarTitleAlignment(number: 1), leading = ToolbarTitleAlignment(number: 2)
}
private enum TitleAlignmentKey: EnvironmentKey { static let defaultValue = ToolbarTitleAlignment.automatic }
extension EnvironmentValues {
    /// In a title that the app draws, which edge the bar keeps it to.
    public var toolbarTitleAlignment: ToolbarTitleAlignment { get { self[TitleAlignmentKey.self] } set { self[TitleAlignmentKey.self] = newValue } }
}
public struct ToolbarRole: Sendable, Equatable {
    let isEditor: Bool
    public static let automatic = ToolbarRole(isEditor: false), navigationStack = ToolbarRole(isEditor: false), browser = ToolbarRole(isEditor: true), editor = ToolbarRole(isEditor: true)
}
public struct ToolbarTitleDisplayMode: Sendable, Equatable {
    enum Mode { case automatic, large, inline, inlineLarge }
    let mode: Mode
    public static let automatic = ToolbarTitleDisplayMode(mode: .automatic), large = ToolbarTitleDisplayMode(mode: .large)
    public static let inline = ToolbarTitleDisplayMode(mode: .inline), inlineLarge = ToolbarTitleDisplayMode(mode: .inlineLarge)
}
public struct NavigationBarItem {
    public enum TitleDisplayMode: Sendable {
        case automatic, inline, large
        /// Nothing where it is to be as on the page before.
        var toolbar: ToolbarTitleDisplayMode? { self == .inline ? .inline : self == .large ? .large : nil }
    }
}

private struct ToolbarModifier<Contents: ToolbarContent>: ViewModifier {
    let contents: Contents
    func body(content: Content) -> some View { content.modifier(BarModifier(entries: contents._entries)) }
}
extension View {
    nonisolated public func toolbar<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        modifier(BarModifier(entries: [_ToolbarEntry(placement: .automatic, view: content())]))
    }
    public func toolbar<Content: ToolbarContent>(@ToolbarContentBuilder content: () -> Content) -> some View { modifier(ToolbarModifier(contents: content())) }
    nonisolated public func toolbarTitleMenu<C: View>(@ViewBuilder content: () -> C) -> some View { modifier(BarModifier(titleMenu: content())) }
    nonisolated public func toolbarTitleDisplayMode(_ mode: ToolbarTitleDisplayMode) -> some View { modifier(BarModifier(mode: mode == .automatic ? nil : mode)) }
    nonisolated public func toolbarTitleAlignment(_ alignment: ToolbarTitleAlignment) -> some View { modifier(BarModifier(titleAlignment: alignment == .automatic ? nil : alignment)) }
    nonisolated public func toolbarRole(_ role: ToolbarRole) -> some View { modifier(BarModifier(role: role)) }
    /// Without something that the system puts into the bar by itself.
    nonisolated public func toolbar(removing defaultItemKind: ToolbarDefaultItemKind?) -> some View { modifier(BarModifier(removed: defaultItemKind.map { [$0] } ?? [])) }

    nonisolated public func toolbar(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View { toolbar(visibility, bars) }
    nonisolated public func toolbarVisibility(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View { toolbar(visibility, bars) }
    nonisolated private func toolbar(_ visibility: Visibility, _ bars: [ToolbarPlacement]) -> some View {
        let hides = visibility == .automatic ? nil : visibility == .hidden, bars = bars.isEmpty ? [.automatic] : bars
        return modifier(BarModifier(hidesBar: bars.contains(.navigationBar) || bars.contains(.automatic) ? hides : nil,
                                    hidesBottomBar: bars.contains(.bottomBar) ? hides : nil, hidesTabBar: bars.contains(.tabBar) ? hides : nil))
    }
    nonisolated public func toolbarBackground<S: ShapeStyle>(_ style: S, for bars: ToolbarPlacement...) -> some View { modifier(BarModifier(bars: looked(bars), background: AnyShapeStyle(style))) }
    nonisolated public func toolbarBackground(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View { toolbarBackground(visibility, bars) }
    nonisolated public func toolbarBackgroundVisibility(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View { toolbarBackground(visibility, bars) }
    nonisolated private func toolbarBackground(_ visibility: Visibility, _ bars: [ToolbarPlacement]) -> some View {
        modifier(BarModifier(bars: looked(bars), showsBackground: visibility == .automatic ? nil : visibility == .visible))
    }
    nonisolated public func toolbarColorScheme(_ colorScheme: ColorScheme?, for bars: ToolbarPlacement...) -> some View { modifier(BarModifier(bars: looked(bars), colorScheme: colorScheme)) }
    /// The bar over the page, unless others are named.
    nonisolated private func looked(_ bars: [ToolbarPlacement]) -> Set<ToolbarPlacement.Bar> { bars.isEmpty ? [.navigation] : Set(bars.map { $0.bar == .automatic ? .navigation : $0.bar }) }

    // MARK: Titles
    nonisolated public func navigationTitle(_ title: Text) -> some View { modifier(BarModifier(title: title.text)) }
    nonisolated public func navigationTitle(_ titleKey: LocalizedStringKey) -> some View { modifier(BarModifier(title: Text(titleKey).text)) }
    @_disfavoredOverload
    nonisolated public func navigationTitle<S: StringProtocol>(_ title: S) -> some View { modifier(BarModifier(title: String(title))) }
    /// A title that the user can change, from its menu.
    nonisolated public func navigationTitle(_ title: Binding<String>) -> some View { modifier(BarModifier(title: title.wrappedValue, renames: title)) }
    nonisolated public func navigationSubtitle(_ subtitle: Text) -> some View { modifier(BarModifier(subtitle: subtitle.text)) }
    nonisolated public func navigationSubtitle(_ subtitleKey: LocalizedStringKey) -> some View { modifier(BarModifier(subtitle: Text(subtitleKey).text)) }
    @_disfavoredOverload
    nonisolated public func navigationSubtitle<S: StringProtocol>(_ subtitle: S) -> some View { modifier(BarModifier(subtitle: String(subtitle))) }
    nonisolated public func navigationBarTitleDisplayMode(_ displayMode: NavigationBarItem.TitleDisplayMode) -> some View { modifier(BarModifier(mode: displayMode.toolbar)) }
    nonisolated public func navigationBarBackButtonHidden(_ hidesBackButton: Bool = true) -> some View { modifier(BarModifier(hidesBack: hidesBackButton)) }

    // MARK: As older code says it
    nonisolated public func navigationBarTitle(_ title: Text) -> some View { modifier(BarModifier(title: title.text)) }
    nonisolated public func navigationBarTitle(_ titleKey: LocalizedStringKey) -> some View { modifier(BarModifier(title: Text(titleKey).text)) }
    @_disfavoredOverload
    nonisolated public func navigationBarTitle<S: StringProtocol>(_ title: S) -> some View { modifier(BarModifier(title: String(title))) }
    nonisolated public func navigationBarTitle(_ title: Text, displayMode: NavigationBarItem.TitleDisplayMode) -> some View { modifier(BarModifier(title: title.text, mode: displayMode.toolbar)) }
    nonisolated public func navigationBarTitle(_ titleKey: LocalizedStringKey, displayMode: NavigationBarItem.TitleDisplayMode) -> some View {
        modifier(BarModifier(title: Text(titleKey).text, mode: displayMode.toolbar))
    }
    @_disfavoredOverload
    nonisolated public func navigationBarTitle<S: StringProtocol>(_ title: S, displayMode: NavigationBarItem.TitleDisplayMode) -> some View {
        modifier(BarModifier(title: String(title), mode: displayMode.toolbar))
    }
    nonisolated public func navigationBarHidden(_ hidden: Bool) -> some View { modifier(BarModifier(hidesBar: hidden)) }
    nonisolated public func navigationBarItems<L: View>(leading: L) -> some View { modifier(BarModifier(entries: [_ToolbarEntry(placement: .topBarLeading, view: leading)])) }
    nonisolated public func navigationBarItems<T: View>(trailing: T) -> some View { modifier(BarModifier(entries: [_ToolbarEntry(placement: .topBarTrailing, view: trailing)])) }
    nonisolated public func navigationBarItems<L: View, T: View>(leading: L, trailing: T) -> some View {
        modifier(BarModifier(entries: [_ToolbarEntry(placement: .topBarLeading, view: leading), _ToolbarEntry(placement: .topBarTrailing, view: trailing)]))
    }
}
