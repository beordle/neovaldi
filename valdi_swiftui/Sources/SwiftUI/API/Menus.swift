import Foundation

extension View {
    /// A long touch opens the items beside the view.
    nonisolated public func contextMenu<M: View>(@ViewBuilder menuItems: @escaping () -> M) -> some View { modifier(ContextMenuModifier(items: menuItems, preview: nil)) }
    /// The preview stands over the window with the items below it.
    nonisolated public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: @escaping () -> M, @ViewBuilder preview: @escaping () -> P) -> some View { modifier(ContextMenuModifier(items: menuItems) { AnyView(preview()) }) }
    nonisolated public func contextMenu<MenuItems: View>(_ contextMenu: ContextMenu<MenuItems>?) -> some View { modifier(ContextMenuModifier(items: { contextMenu?.items() }, preview: nil, isThere: contextMenu != nil)) }
    /// A long touch on a row of the list in it opens a menu for the row, or for all that is chosen if the row is; what a tap on a row does is `primaryAction`.
    nonisolated public func contextMenu<I: Hashable, M: View>(forSelectionType itemType: I.Type = I.self, @ViewBuilder menu: @escaping (Set<I>) -> M, primaryAction: ((Set<I>) -> Void)? = nil) -> some View {
        modifier(SelectionMenuModifier(menu: menu, primaryAction: primaryAction))
    }
}
/// What a list does with its rows for a menu around it.
struct SelectionMenu {
    /// Opens the menu of these values out of a row.
    let open: ([AnyHashable], CGRect) -> Void
    let act: (([AnyHashable]) -> Void)?
}
private enum SelectionMenuKey: EnvironmentKey { static var defaultValue: SelectionMenu? { nil } }
extension EnvironmentValues { var selectionMenu: SelectionMenu? { get { self[SelectionMenuKey.self] } set { self[SelectionMenuKey.self] = newValue } } }

private struct SelectionMenuModifier<Item: Hashable, Items: View>: ViewModifier {
    nonisolated(unsafe) let menu: (Set<Item>) -> Items
    nonisolated(unsafe) let primaryAction: ((Set<Item>) -> Void)?
    @State private var values: Set<Item> = []
    @State private var place: CGRect?
    nonisolated init(@ViewBuilder menu: @escaping (Set<Item>) -> Items, primaryAction: ((Set<Item>) -> Void)?) { (self.menu, self.primaryAction) = (menu, primaryAction) }
    func body(content: Content) -> some View {
        func set(_ values: [AnyHashable]) -> Set<Item> { Set(values.compactMap { $0.base as? Item }) }
        let link = SelectionMenu(open: { values, place in withAnimation(.bouncy(duration: 0.35)) { (self.values, self.place) = (set(values), place) } }, act: primaryAction.map { act in { act(set($0)) } })
        return content.modifier(EnvironmentModifier(value: link) { $0.selectionMenu = $1 }).modifier(MenuPresenter(place: $place, kind: .besideContent) { menu(values) })
    }
}
/// Shows rows out of a place in the window, as long as there is one.
struct MenuPresenter<Rows: View>: ViewModifier {
    let place: Binding<CGRect?>
    let kind: Presentation.MenuPlace
    let preview: (() -> AnyView)?
    let rows: () -> Rows
    /// In a menu, what closes that menu: a choice in a menu inside it closes both.
    @Environment(\.afterButton) private var closeOuter
    init(place: Binding<CGRect?>, kind: Presentation.MenuPlace, preview: (() -> AnyView)? = nil, @ViewBuilder rows: @escaping () -> Rows) { (self.place, self.kind, self.preview, self.rows) = (place, kind, preview, rows) }
    func body(content: Content) -> some View {
        let close = { withAnimation(.snappy(duration: 0.2)) { place.wrappedValue = nil } }
        PresentingView(content: content, presentation: place.wrappedValue.map { place in
            Presentation(kind: .menu(place, kind), view: ScrollView { MenuStack(content: rows()) }.buttonStyle(MenuRowStyle())
                .environment(\.afterButton, { close(); closeOuter() }).environment(\.isInMenu, true), dismiss: close, preview: preview?())
        })
    }
}
private struct ContextMenuModifier<Items: View>: ViewModifier {
    nonisolated(unsafe) let items: () -> Items
    nonisolated(unsafe) let preview: (() -> AnyView)?
    let isThere: Bool
    nonisolated init(@ViewBuilder items: @escaping () -> Items, preview: (() -> AnyView)?, isThere: Bool = true) { (self.items, self.preview, self.isThere) = (items, preview, isThere) }
    func body(content: Content) -> some View { MenuAnchor(label: content, event: .longTouch, preview: preview, isThere: isThere, rows: items) }
}
/// The items of a menu as a value, in older code.
public struct ContextMenu<MenuItems: View> {
    nonisolated(unsafe) fileprivate let items: () -> MenuItems
    nonisolated public init(@ViewBuilder menuItems: @escaping () -> MenuItems) { items = menuItems }
}

// MARK: The rows of a menu

/// Where things stand in a menu, and how it groups them, whether they are buttons or the choices of a picker.
@MainActor enum MenuRows {
    static let row: CGFloat = 42, inset: CGFloat = 28, icon: CGFloat = 24, iconGap: CGFloat = 12
    static let margin: CGFloat = 10, line: CGFloat = 21, lineInset: CGFloat = 24
    enum Part { case row(LayoutItem), title(LayoutItem), line(below: LayoutItem) }

    /// A section and the choices of a picker are groups, a divider starts one; between two there is a line.
    static func parts(_ items: [LayoutItem]) -> [Part] {
        var parts: [Part] = [], last: LayoutItem?, isApart = false
        func add(_ item: LayoutItem, _ part: Part) {
            if isApart, let last { parts.append(.line(below: last)) }
            isApart = false
            parts.append(part)
            last = item
        }
        func walk(_ items: [LayoutItem]) {
            for item in items {
                if item is DividerItem { isApart = true } else if let section = item as? SectionItem {
                    let (title, rows, note) = section.read()
                    isApart = true
                    title.forEach { add($0, .title($0)) }
                    walk(rows)
                    note.forEach { add($0, .title($0)) }
                    isApart = true
                } else {
                    let isGroup = item is any MenuGroup
                    if isGroup { isApart = true }
                    add(item, .row(item))
                    if isGroup { isApart = true }
                }
            }
        }
        walk(items)
        return parts
    }
    static func drawLine(below item: LayoutItem, _ frame: CGRect, _ environment: EnvironmentValues, _ pass: inout RenderPass) {
        pass.add(item.elementID("group line"), "view", CGRect(x: frame.minX + lineInset, y: frame.midY - 0.5, width: max(frame.width - 2 * lineInset, 0), height: 1),
                 ["background": .string(Color.separator.resolved(in: environment).css)])
    }
}
/// Rows that belong together in a menu.
@MainActor protocol MenuGroup {}

private struct MenuStack<Content: View>: ContainerView {
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { MenuStackItem(node.graph) { [unowned node] in (node.content.items, node.environment) } }
}
@MainActor private final class MenuStackItem: LayoutItem {
    private let read: () -> ([LayoutItem], EnvironmentValues)
    init(_ graph: ViewGraph, _ read: @escaping () -> ([LayoutItem], EnvironmentValues)) {
        self.read = read
        super.init(graph)
    }
    private func title(_ width: CGFloat?) -> ProposedViewSize { ProposedViewSize(width: width.map { max($0 - 2 * MenuRows.inset, 0) }, height: nil) }
    private func size(_ part: MenuRows.Part, _ width: CGFloat?) -> CGSize {
        switch part {
        case .row(let item): return item.measure(ProposedViewSize(width: width, height: nil))
        case .title(let item):
            let size = item.measure(title(width))
            return CGSize(width: size.width + 2 * MenuRows.inset, height: size.height + 12)
        case .line: return CGSize(width: 0, height: MenuRows.line)
        }
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let sizes = MenuRows.parts(read().0).map { size($0, proposal.width) }
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0, height: sizes.reduce(2 * MenuRows.margin) { $0 + $1.height })
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let (items, environment) = read()
        var y = frame.minY + MenuRows.margin
        for part in MenuRows.parts(items) {
            let size = size(part, frame.width), place = CGRect(x: frame.minX, y: y, width: frame.width, height: size.height)
            switch part {
            case .row(let item): item.render(CGRect(origin: place.origin, size: size), ProposedViewSize(width: frame.width, height: nil), &pass)
            case .title(let item): item.render(CGRect(x: place.minX + MenuRows.inset, y: y + 6, width: size.width - 2 * MenuRows.inset, height: size.height - 12), title(frame.width), &pass)
            case .line(let above): MenuRows.drawLine(below: above, place, environment, &pass)
            }
            y += size.height
        }
    }
}
private struct MenuRowStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(MenuLabelStyle())
            .foregroundStyle(!isEnabled ? Color.tertiary : configuration.role == .destructive ? .red : .primary)
            .padding(.horizontal, MenuRows.inset).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: MenuRows.row, alignment: .leading)
            .background(Capsule().fill(Color.fill.opacity(configuration.isPressed ? 1 : 0)).padding(.horizontal, MenuRows.margin))
    }
}
/// The symbols of a menu stand in a column of their own.
private struct MenuLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: MenuRows.iconGap) { configuration.icon.frame(width: MenuRows.icon); configuration.title }
    }
}

/// Its label opens rows: over the label after a tap, beside it after a long touch.
struct MenuAnchor<Label: View, Rows: View>: View {
    enum Event { case tap, longTouch }
    let label: Label
    var event = Event.tap
    var primaryAction: (() -> Void)?
    /// What a menu in a menu is called; it stands above its rows, and a tap on it goes back.
    var title: AnyView?
    /// What stands over the rows of a long touch, and whether there are any.
    var preview: (() -> AnyView)?, isThere = true
    @ViewBuilder let rows: () -> Rows
    @State private var place: CGRect?
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        let close = { withAnimation(.snappy(duration: 0.2)) { place = nil } }
        let open: Element.Handler = { event in withAnimation(.bouncy(duration: 0.35)) { place = event.place } }
        let kind: Presentation.MenuPlace = title != nil ? .inMenu : event == .tap ? .overControl : .besideContent
        anchor(open).modifier(MenuPresenter(place: $place, kind: kind, preview: preview) { titled(close) }).modifier(OpenMenuModifier(isOpen: place != nil && kind == .overControl))
    }
    @ViewBuilder private func titled(_ close: @escaping () -> Void) -> some View {
        if let title {
            Section { Button(action: {}) { title.modifier(MenuArrow(name: "chevron.down")).fontWeight(.semibold) }.environment(\.afterButton, close) }
            Section { rows() }
        } else { rows() }
    }
}

extension MenuAnchor {
    @ViewBuilder private func anchor(_ open: @escaping Element.Handler) -> some View {
        let openLong: Element.Handler = { event in if event.state == 0 { open(event) } }
        if event == .longTouch { label.modifier(GestureModifier { isThere ? ["onLongPress": openLong] : [:] }) } else {
            label.opacity(isEnabled ? 1 : 0.4).modifier(GestureModifier { primaryAction.map { action in ["onTap": { _ in action() }, "onLongPress": openLong] } ?? ["onTap": open] })
                .accessibility(["accessibilityCategory": .string("button")])
        }
    }
}

private struct MenuArrow: ViewModifier {
    let name: String
    func body(content: Content) -> some View { HStack(spacing: 8) { content; Spacer(minLength: 0); Image(systemName: name).font(.system(size: 14, weight: .semibold)) } }
}
/// Says to the glass that a control stands on that the control is a menu now.
private struct OpenMenuModifier: PrimitiveModifier {
    let isOpen: Bool
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { OpenMenuItem(self, inner, node) }
}
@MainActor private final class OpenMenuItem: ModifierItem<OpenMenuModifier> {
    override var isOpenMenu: Bool { modifier.isOpen }
}

public struct Menu<Label: View, Content: View>: View {
    nonisolated(unsafe) let primaryAction: (() -> Void)?
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let content: () -> Content
    nonisolated public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content
        primaryAction = nil
    }
    /// A tap does what it is mostly for, a long touch opens the choices.
    nonisolated public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label, primaryAction: @escaping () -> Void) {
        self.label = label()
        self.content = content
        self.primaryAction = primaryAction
    }
    @Environment(\.buttonStyle) private var style
    @Environment(\.isInMenu) private var isInMenu
    /// Its label looks as that of a button does; in another menu an arrow says that there is more.
    public var body: some View { MenuAnchor(label: styled(style), primaryAction: primaryAction, title: isInMenu ? AnyView(label) : nil, rows: content) }
    private func styled<S: ButtonStyle>(_ style: S) -> AnyView {
        AnyView(style.makeBody(configuration: ButtonStyleConfiguration(role: nil, label: .init(view: isInMenu ? AnyView(label.modifier(MenuArrow(name: "chevron.right"))) : AnyView(label)), isPressed: false)))
    }
}
extension Menu where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) { self.init(content: content) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: @escaping () -> Content) { self.init(content: content) { Text(title) } }
}
extension Menu {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: @escaping () -> Content) where Label == SwiftUI.Label<Text, Image> {
        self.init(content: content) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }
}
