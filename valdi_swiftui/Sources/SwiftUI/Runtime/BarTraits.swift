import Foundation

/// What is behind one of the bars, and its colors, where a page says something about them.
struct BarLook {
    var background: Paint?
    var showsBackground: Bool?
    var colorScheme: ColorScheme?
    /// What two that look alike have in common.
    var known: [AnyHashable] { [background == nil, showsBackground, colorScheme] }
    func over(_ other: BarLook) -> BarLook { BarLook(background: background ?? other.background, showsBackground: showsBackground ?? other.showsBackground, colorScheme: colorScheme ?? other.colorScheme) }
    /// Nothing where what goes on under the bar is to be seen.
    @MainActor func paint(in environment: EnvironmentValues, isNeeded: Bool = false) -> Paint? {
        if showsBackground == false { return nil }
        return background ?? (showsBackground == true || isNeeded ? AnyShapeStyle(Material.bar)._resolve(in: environment).paint : nil)
    }
}

/// What a view says about the bar of the navigation stack that it is in.
@MainActor struct BarTraits {
    var title, subtitle: String?
    var renames: Binding<String>?
    var titleMenu: (view: any View, owner: _ViewNode)?
    var mode: ToolbarTitleDisplayMode?
    var items: [BarEntry] = []
    var hidesBar, hidesBottomBar, hidesTabBar, hidesBack: Bool?
    var looks: [ToolbarPlacement.Bar: BarLook] = [:]
    var role: ToolbarRole?
    var removed: Set<ToolbarDefaultItemKind> = []
    /// The page that is shown over this one, and how to go back from it.
    var next: (page: LayoutItem, back: () -> Void)?
    /// How the pages of values are made.
    var destinations: [Destination] = []
    /// A stack of its own, with a bar of its own.
    var isStack = false
    var search: SearchTraits?
    var columnWidth: ColumnWidth?
    /// What the page stands on, and whose view that is.
    var ground: (view: any View, owner: _ViewNode)?
    /// Whether the page is filled with something dark, or with something light: the buttons over it show on either.
    var isOnDark: Bool?

    struct Destination {
        let owner: _ViewNode
        let make: (Any) -> (any View)?
    }
    /// Takes over what the other says and this one does not.
    mutating func fill(from other: BarTraits) {
        title = title ?? other.title
        subtitle = subtitle ?? other.subtitle
        renames = renames ?? other.renames
        titleMenu = titleMenu ?? other.titleMenu
        mode = mode ?? other.mode
        items += other.items
        hidesBar = hidesBar ?? other.hidesBar
        hidesBottomBar = hidesBottomBar ?? other.hidesBottomBar
        hidesTabBar = hidesTabBar ?? other.hidesTabBar
        hidesBack = hidesBack ?? other.hidesBack
        looks.merge(other.looks) { $0.over($1) }
        role = role ?? other.role
        removed.formUnion(other.removed)
        next = next ?? other.next
        destinations += other.destinations
        isStack = isStack || other.isStack
        search = search ?? other.search
        columnWidth = columnWidth ?? other.columnWidth
        ground = ground ?? other.ground
        isOnDark = isOnDark ?? other.isOnDark
    }
}
extension BarTraits {
    /// What views beside each other say together: the first one that says something counts, and all of their items.
    init(of items: [LayoutItem]) {
        for item in items { fill(from: item.barTraits) }
        // What fills a part of a page is not its ground.
        isOnDark = nil
    }

    /// Whether a page that says the one has the same bar as with the other.
    func hasSameBar(as other: BarTraits) -> Bool {
        func words(_ traits: BarTraits) -> [String?] { [traits.title, traits.subtitle] }
        func flags(_ traits: BarTraits) -> [Bool?] {
            [traits.hidesBar, traits.hidesBottomBar, traits.hidesTabBar, traits.hidesBack, traits.isStack, traits.renames == nil, traits.titleMenu == nil, traits.search?.isSearching, traits.search?.isMinimized, traits.ground == nil, traits.isOnDark]
        }
        func parts(_ traits: BarTraits) -> [[ObjectIdentifier]] { traits.items.map { $0.known.map { ObjectIdentifier($0) } } }
        return words(self) == words(other) && flags(self) == flags(other) && parts(self) == parts(other) && mode == other.mode && removed == other.removed && next?.page === other.next?.page
            && looks.mapValues(\.known) == other.looks.mapValues(\.known) && search?.height == other.search?.height && destinations.count == other.destinations.count && columnWidth?.ideal == other.columnWidth?.ideal
    }
}

/// One item of a toolbar.
@MainActor struct BarEntry {
    let placement: ToolbarItemPlacement
    let kind: _ToolbarEntry.Kind
    let hasPane: Bool
    var isSidebarToggle = false
    /// The colors that its bar is to have.
    var colorScheme: ColorScheme?
    /// Its views as they were when it was asked for, whatever colors they had.
    var known: [LayoutItem] = []
    let make: (ColorScheme?) -> [LayoutItem]
    /// The views in it: a group has several.
    var parts: [LayoutItem] { make(colorScheme) }
}

struct BarModifier: PrimitiveModifier {
    var title: String?
    var subtitle: String?
    var renames: Binding<String>?
    nonisolated(unsafe) var titleMenu: (any View)?
    var mode: ToolbarTitleDisplayMode?
    nonisolated(unsafe) var entries: [_ToolbarEntry] = []
    var hidesBar, hidesBottomBar, hidesTabBar, hidesBack: Bool?
    /// The bars that the next three are about.
    var bars: Set<ToolbarPlacement.Bar> = []
    var background: AnyShapeStyle?
    var showsBackground: Bool?
    var colorScheme: ColorScheme?
    var role: ToolbarRole?
    var removed: Set<ToolbarDefaultItemKind> = []
    nonisolated(unsafe) var ground: (any View)?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { BarModifierItem(self, inner, node) }
}
@MainActor private final class BarModifierItem: ModifierItem<BarModifier> {
    /// Which item it is, of those with the same path.
    private struct EntryPlace: Hashable { let path: [AnyHashable]; let index: Int }
    private var sides: [EntryPlace: SideView] = [:]
    /// The colors that a bar gave them last.
    private var schemes: [EntryPlace: ColorScheme] = [:]
    override var barTraits: BarTraits {
        var traits = inner.barTraits, own = BarTraits()
        own.title = modifier.title
        own.subtitle = modifier.subtitle
        own.renames = modifier.renames
        own.titleMenu = modifier.titleMenu.map { ($0, node) }
        own.ground = modifier.ground.map { ($0, node) }
        own.mode = modifier.mode
        (own.hidesBar, own.hidesBottomBar, own.hidesTabBar, own.hidesBack) = (modifier.hidesBar, modifier.hidesBottomBar, modifier.hidesTabBar, modifier.hidesBack)
        for bar in modifier.bars { own.looks[bar] = BarLook(background: modifier.background?._resolve(in: node.environment).paint, showsBackground: modifier.showsBackground, colorScheme: modifier.colorScheme) }
        (own.role, own.removed) = (modifier.role, modifier.removed)
        var counts: [[AnyHashable]: Int] = [:], used: Set<EntryPlace> = []
        for entry in modifier.entries {
            if case .standard(.title) = entry.kind, entry.placement.side == .title {
                own.titleMenu = own.titleMenu ?? (entry.view, node)
                continue
            }
            guard entry.kind == .view else {
                own.items.append(BarEntry(placement: entry.placement, kind: entry.kind, hasPane: false, make: { _ in [] }))
                continue
            }
            // Buttons as wide as they look best in a bar; what is said of a title is written as one.
            let place = EntryPlace(path: entry.path, index: counts[entry.path, default: 0]), side = sides[place] ?? SideView()
            counts[entry.path, default: 0] += 1
            sides[place] = side
            used.insert(place)
            let make = { [unowned self] (scheme: ColorScheme?) in
                let outside = OutsideBar(labelStyle: node.environment.labelStyle, colorScheme: node.environment.colorScheme, dynamicTypeSize: node.environment.dynamicTypeSize), scheme = scheme ?? outside.colorScheme
                schemes[place] = scheme
                // A bar is as high in every size of the text, and so is what stands in it.
                _ = side.item(AnyView(anyView: dressed(entry)).environment(\.colorScheme, scheme).environment(\.dynamicTypeSize, .large).environment(\.outsideBar, outside), .center, node, token: scheme)
                return side.parts
            }
            own.items.append(BarEntry(placement: entry.placement, kind: .view, hasPane: entry.hasPane, isSidebarToggle: entry.isSidebarToggle, known: make(schemes[place]), make: make))
        }
        for (place, side) in sides where !used.contains(place) {
            side.unmount()
            (sides[place], schemes[place]) = (nil, nil)
        }
        // What is said around a view stands before what is said in it.
        let within = traits.items, atEnd = own.items.filter { $0.isSidebarToggle && $0.placement.side == .trailing }
        traits.fill(from: own)
        traits.items = own.items.filter { !($0.isSidebarToggle && $0.placement.side == .trailing) } + within + atEnd
        return traits
    }
    private func dressed(_ entry: _ToolbarEntry) -> any View {
        func dress<V: View>(_ view: V) -> any View {
            switch entry.placement.side {
            case .title, .largeTitle, .subtitle, .largeSubtitle: view
            case .middle: view.environment(\.isInMiddleOfBar, true)
            case .overflow: Menu { view } label: { Image(systemName: "ellipsis") }.buttonStyle(BarButtonStyle()).toolbarContext()
            default: view.buttonStyle(BarButtonStyle(isStrong: entry.placement.isStrong, isOfSystem: entry.isSidebarToggle)).toolbarContext()
            }
        }
        return dress(entry.view)
    }
    override func unmount() { sides.values.forEach { $0.unmount() } }
}
extension View {
    /// Labels in a bar are symbols, where they have one.
    fileprivate func toolbarContext() -> some View { labelStyle(BarLabelStyle()).environment(\.isInBar, true) }
}
/// What a bar changes for its items, as it is on the page: what they present is no part of the bar.
struct OutsideBar {
    let labelStyle: any LabelStyle
    let colorScheme: ColorScheme
    let dynamicTypeSize: DynamicTypeSize
}
private enum OutsideBarKey: EnvironmentKey { static var defaultValue: OutsideBar? { nil } }
extension EnvironmentValues { var outsideBar: OutsideBar? { get { self[OutsideBarKey.self] } set { self[OutsideBarKey.self] = newValue } } }
private struct BarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { IconOnlyLabelStyle().makeBody(configuration: configuration) }
}

struct BarButtonStyle: ButtonStyle {
    var isStrong = false
    /// One that the app has not put there.
    var isOfSystem = false
    func makeBody(configuration: Configuration) -> some View { BarButtonLabel(configuration: configuration, isStrong: isStrong, isOfSystem: isOfSystem) }
}
/// Written in the color of the text, or in a tint that the app asks for: it stands on glass, and the most important one on glass in the tint.
private struct BarButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let isStrong, isOfSystem: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.self) private var environment
    /// Glass in it is as dense as writing on it needs.
    private var tint: Color {
        guard case .color(let color) = TintShapeStyle()._resolve(in: environment).paint else { return .accentColor }
        return Color(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: color.opacity)
    }
    var body: some View {
        let kind = barLabelKind(configuration.label.view) ?? .words, isWritten = kind == .words, room: CGFloat = isWritten ? 0 : 12
        // A picture that the app has drawn keeps its colors.
        let color = !isEnabled ? Color.tertiary : isStrong ? .white : configuration.role == .destructive ? .red : environment.tint == nil || isOfSystem || kind == .drawing ? .primary : tint
        let label = configuration.label.foregroundStyle(color)
            .opacity(configuration.isPressed ? 0.5 : 1).fontWeight(isStrong ? .semibold : .medium).imageScale(.large)
            .padding(.horizontal, isWritten ? 16 : 0)
            // A symbol alone stands in a circle. Beside others it has the same room at either side, however wide it is.
            .alignmentGuide(HorizontalAlignment(BarButtonsStartID.self)) { _ in -room }.alignmentGuide(HorizontalAlignment(BarButtonsEndID.self)) { $0.width + room }
            .frame(minWidth: 44, minHeight: 44)
        if isStrong {
            label.glassEffect(isEnabled ? .regular.tint(tint).dense : .regular, in: Capsule())
        } else { label }
    }
}
/// What stands on a button in a bar: words, a symbol, or what the app has drawn as large as it is to be, whatever is in it.
enum BarLabelKind { case symbol, drawing, words }
/// Nil where the label does not say before it is made. Words beside anything else make it one of words.
@MainActor func barLabelKind(_ label: Any, depth: Int = 0) -> BarLabelKind? {
    if label is Text { return .words }
    if label is Image || label is any IconLabel { return .symbol }
    if (label as? any SizedLabel)?.isOfOneSize == true { return .drawing }
    guard depth < 8 else { return nil }
    let parts: [Any] = (label as? any ManyViews)?.views ?? Mirror(reflecting: label).children.map(\.value), kinds = parts.lazy.compactMap { barLabelKind($0, depth: depth + 1) }
    var found: BarLabelKind?
    for kind in kinds { if kind == .words { return kind }; found = found == .drawing ? found : kind }
    return found
}
/// A label of a title and a symbol, of which a bar shows the symbol.
protocol IconLabel {}
extension Label: IconLabel {}
protocol SizedLabel { var isOfOneSize: Bool { get } }
extension ModifiedContent: SizedLabel {
    var isOfOneSize: Bool {
        guard let frame = modifier as? FrameModifier, let width = frame.maxWidth, let height = frame.maxHeight else { return false }
        return frame.minWidth == width && frame.minHeight == height
    }
}
