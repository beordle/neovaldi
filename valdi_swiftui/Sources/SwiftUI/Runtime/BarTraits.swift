import Foundation

/// What is behind one of the bars, and its colors, where a page says something about them.
struct BarLook {
    var background: Paint?
    var showsBackground: Bool?
    var colorScheme: ColorScheme?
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
    }
}
extension BarTraits {
    /// What views beside each other say together: the first one that says something counts, and all of their items.
    init(of items: [LayoutItem]) { for item in items { fill(from: item.barTraits) } }
}

/// One item of a toolbar.
@MainActor struct BarEntry {
    let placement: ToolbarItemPlacement
    let kind: _ToolbarEntry.Kind
    let hasPane: Bool
    var isSidebarToggle = false
    /// The colors that its bar is to have.
    var colorScheme: ColorScheme?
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
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { BarModifierItem(self, inner, node) }
}
@MainActor private final class BarModifierItem: ModifierItem<BarModifier> {
    private var sides: [SideView] = []
    override var barTraits: BarTraits {
        var traits = inner.barTraits, own = BarTraits()
        own.title = modifier.title
        own.subtitle = modifier.subtitle
        own.renames = modifier.renames
        own.titleMenu = modifier.titleMenu.map { ($0, node) }
        own.mode = modifier.mode
        (own.hidesBar, own.hidesBottomBar, own.hidesTabBar, own.hidesBack) = (modifier.hidesBar, modifier.hidesBottomBar, modifier.hidesTabBar, modifier.hidesBack)
        for bar in modifier.bars { own.looks[bar] = BarLook(background: modifier.background?._resolve(in: node.environment).paint, showsBackground: modifier.showsBackground, colorScheme: modifier.colorScheme) }
        (own.role, own.removed) = (modifier.role, modifier.removed)
        while sides.count > modifier.entries.count { sides.removeLast().unmount() }
        while sides.count < modifier.entries.count { sides.append(SideView()) }
        for (side, entry) in zip(sides, modifier.entries) {
            if case .standard(.title) = entry.kind, entry.placement.side == .title {
                own.titleMenu = own.titleMenu ?? (entry.view, node)
                continue
            }
            guard entry.kind == .view else {
                own.items.append(BarEntry(placement: entry.placement, kind: entry.kind, hasPane: false, make: { _ in [] }))
                continue
            }
            // Buttons as wide as they look best in a bar; what is said of a title is written as one.
            own.items.append(BarEntry(placement: entry.placement, kind: .view, hasPane: entry.hasPane, isSidebarToggle: entry.isSidebarToggle) { [unowned self] scheme in
                let scheme = scheme ?? node.environment.colorScheme
                _ = side.item(AnyView(anyView: dressed(entry)).environment(\.colorScheme, scheme), .center, node, token: scheme)
                return side.parts
            })
        }
        traits.fill(from: own)
        return traits
    }
    private func dressed(_ entry: _ToolbarEntry) -> any View {
        func dress<V: View>(_ view: V) -> any View {
            switch entry.placement.side {
            case .title, .largeTitle, .subtitle, .largeSubtitle, .middle: view
            case .overflow: Menu { view } label: { Image(systemName: "ellipsis") }.buttonStyle(BarButtonStyle()).toolbarContext()
            default: view.buttonStyle(BarButtonStyle(isStrong: entry.placement.isStrong)).toolbarContext()
            }
        }
        return dress(entry.view)
    }
    override func unmount() { sides.forEach { $0.unmount() } }
}
extension View {
    /// Labels in a bar are symbols, where they have one.
    fileprivate func toolbarContext() -> some View { labelStyle(BarLabelStyle()).environment(\.isInToolbar, true) }
}
private enum IsInToolbarKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var isInToolbar: Bool { get { self[IsInToolbarKey.self] } set { self[IsInToolbarKey.self] = newValue } } }
private struct BarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { IconOnlyLabelStyle().makeBody(configuration: configuration) }
}

struct BarButtonStyle: ButtonStyle {
    var isStrong = false
    func makeBody(configuration: Configuration) -> some View { BarButtonLabel(configuration: configuration, isStrong: isStrong) }
}
/// Written in the color of the text: it stands on glass, and the most important one on glass in the tint.
private struct BarButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let isStrong: Bool
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        let isWritten = showsText(configuration.label.view) ?? true
        let label = configuration.label.foregroundStyle(!isEnabled ? Color.tertiary : isStrong ? .white : configuration.role == .destructive ? .red : .primary)
            .opacity(configuration.isPressed ? 0.5 : 1).fontWeight(isStrong ? .semibold : .medium).imageScale(.large)
            // A symbol alone stands in a circle.
            .padding(.horizontal, isWritten ? 16 : 0).frame(minWidth: 44, minHeight: 44)
        if isStrong {
            label.modifier(SideViewModifier(view: Capsule().fill(StrongGlass(isTinted: isEnabled)), alignment: .center, isBehind: true, isGlass: true))
        } else { label }
    }
}
/// Glass in the tint, as dense as writing on it needs.
private struct StrongGlass: ShapeStyle {
    let isTinted: Bool
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        let plain = GlassStyle(glass: .regular)._resolve(in: environment)
        guard isTinted, case .glass(var glass) = plain.paint, case .color(let tint) = TintShapeStyle()._resolve(in: environment).paint else { return plain }
        glass.tint = Color.RGBA(red: tint.red, green: tint.green, blue: tint.blue, opacity: 0.88 * tint.opacity)
        return _ResolvedStyle(paint: .glass(glass))
    }
}
/// Whether a label has words, or only a symbol; nil where it does not say before it is made.
@MainActor func showsText(_ label: Any, depth: Int = 0) -> Bool? {
    if label is Text { return true }
    if label is Image || label is any IconLabel { return false }
    guard depth < 8 else { return nil }
    let parts: [Any] = (label as? any ManyViews)?.views ?? Mirror(reflecting: label).children.map(\.value)
    var found: Bool?
    for part in parts { if let shows = showsText(part, depth: depth + 1) { if shows { return true }; found = false } }
    return found
}
/// A label of a title and a symbol, of which a bar shows the symbol.
protocol IconLabel {}
extension Label: IconLabel {}
