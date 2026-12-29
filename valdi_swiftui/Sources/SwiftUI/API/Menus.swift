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
        return content.modifier(EnvironmentModifier(value: link) { $0.selectionMenu = $1 }).modifier(MenuPresenter(place: $place, kind: .besideContent, isFixed: true) { menu(values) })
    }
}
private struct ContextMenuModifier<Items: View>: ViewModifier {
    nonisolated(unsafe) let items: () -> Items
    nonisolated(unsafe) let preview: (() -> AnyView)?
    let isThere: Bool
    nonisolated init(@ViewBuilder items: @escaping () -> Items, preview: (() -> AnyView)?, isThere: Bool = true) { (self.items, self.preview, self.isThere) = (items, preview, isThere) }
    func body(content: Content) -> some View {
        MenuAnchor(place: .besideContent, preview: preview, rows: items) { [isThere] open in content.modifier(GestureModifier { isThere ? ["onLongPress": { if $0.state == 0 { open($0) } }] : [:] }) }
    }
}
/// The items of a menu as a value, in older code.
public struct ContextMenu<MenuItems: View> {
    nonisolated(unsafe) fileprivate let items: () -> MenuItems
    nonisolated public init(@ViewBuilder menuItems: @escaping () -> MenuItems) { items = menuItems }
}
