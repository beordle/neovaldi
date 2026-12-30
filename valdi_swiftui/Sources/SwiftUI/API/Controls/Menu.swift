import Foundation

public struct Menu<Label: View, Content: View>: View {
    private nonisolated(unsafe) let configuration: MenuStyleConfiguration
    @Environment(\.menuStyle) private var style

    nonisolated private init(_ label: Label, _ content: Content, _ primaryAction: (() -> Void)?) {
        configuration = MenuStyleConfiguration(label: .init(view: AnyView(label)), content: .init(view: AnyView(content)), primaryAction: primaryAction)
    }
    @MainActor @preconcurrency public var body: some View { styled(style) }
    private func styled<S: MenuStyle>(_ style: S) -> AnyView {
        AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(MenuStyleKey.self))
    }
}
extension Menu {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.init(label(), content(), nil) }
    /// A tap does what it is mostly for, a long touch opens the choices.
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label, primaryAction: @escaping () -> Void) { self.init(label(), content(), primaryAction) }
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) where Label == Text { self.init(Text(titleKey), content(), nil) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) where Label == Text { self.init(Text(title), content(), nil) }
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) where Label == Text {
        self.init(Text(titleKey), content(), primaryAction)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) where Label == Text { self.init(Text(title), content(), primaryAction) }
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) where Label == SwiftUI.Label<Text, Image> {
        self.init(SwiftUI.Label(titleKey, systemImage: systemImage), content(), nil)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content) where Label == SwiftUI.Label<Text, Image> {
        self.init(SwiftUI.Label(title, systemImage: systemImage), content(), nil)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) where Label == SwiftUI.Label<Text, Image> {
        self.init(SwiftUI.Label(titleKey, systemImage: systemImage), content(), primaryAction)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void)
    where Label == SwiftUI.Label<Text, Image> { self.init(SwiftUI.Label(title, systemImage: systemImage), content(), primaryAction) }
}
extension Menu where Label == MenuStyleConfiguration.Label, Content == MenuStyleConfiguration.Content {
    nonisolated public init(_ configuration: MenuStyleConfiguration) { self.configuration = configuration }
}

// MARK: Styles

@MainActor @preconcurrency public protocol MenuStyle {
    associatedtype Body: View
    typealias Configuration = MenuStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct MenuStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct Content: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    let label: Label
    let content: Content
    let primaryAction: (() -> Void)?
}
private enum MenuStyleKey: StyleKey { typealias Style = any MenuStyle; static var defaultValue: StyleChain<any MenuStyle> { StyleChain(DefaultMenuStyle()) } }
extension EnvironmentValues { fileprivate var menuStyle: any MenuStyle { self[MenuStyleKey.self].style } }
extension View { nonisolated public func menuStyle<S: MenuStyle>(_ style: S) -> some View { styled(MenuStyleKey.self, style) } }

/// Looks as a button in the style around it does.
public struct DefaultMenuStyle: MenuStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { MenuButton(configuration: configuration) }
}
public struct ButtonMenuStyle: MenuStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { MenuButton(configuration: configuration) }
}
/// As a button without a border, whatever style buttons have around it.
public struct BorderlessButtonMenuStyle: MenuStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { MenuButton(configuration: configuration).buttonStyle(.borderless) }
}
extension MenuStyle where Self == DefaultMenuStyle { @MainActor @preconcurrency public static var automatic: DefaultMenuStyle { DefaultMenuStyle() } }
extension MenuStyle where Self == ButtonMenuStyle { nonisolated public static var button: ButtonMenuStyle { ButtonMenuStyle() } }
extension MenuStyle where Self == BorderlessButtonMenuStyle { nonisolated public static var borderlessButton: BorderlessButtonMenuStyle { BorderlessButtonMenuStyle() } }

private struct MenuButton: View {
    let configuration: MenuStyleConfiguration
    @Environment(\.isInMenu) private var isInMenu
    @Environment(\.isInBar) private var isInBar
    @Environment(\.menuIndicatorVisibility) private var indicator
    var body: some View {
        let label = isInMenu ? AnyView(configuration.label.modifier(MenuArrow(name: "chevron.right"))) : indicator == .visible
            ? AnyView(HStack(spacing: 5) { configuration.label; Image(systemName: "chevron.down").imageScale(.small) }) : AnyView(configuration.label)
        // In another menu an arrow says that there is more, and its name stands above its rows.
        MenuAnchor(place: isInMenu ? .inMenu : isInBar ? .overBarItem : .overControl, title: isInMenu ? AnyView(configuration.label) : nil, rows: { configuration.content }) { open in
            let primaryAction = isInMenu ? nil : configuration.primaryAction
            ButtonBody(configuration: PrimitiveButtonStyleConfiguration(role: nil, label: .init(view: label), held: primaryAction == nil ? nil : open) { event in
                if let primaryAction { primaryAction() } else { open(event) }
            })
        }
    }
}

// MARK: Behavior

/// Which end of a menu its first item stands at.
public struct MenuOrder: Hashable, Sendable {
    private let number: Int
    public static let automatic = MenuOrder(number: 0), priority = MenuOrder(number: 1), fixed = MenuOrder(number: 2)
}
/// Whether a menu closes after a choice.
public struct MenuActionDismissBehavior: Hashable, Sendable {
    private let number: Int
    public static let automatic = MenuActionDismissBehavior(number: 0), enabled = MenuActionDismissBehavior(number: 1), disabled = MenuActionDismissBehavior(number: 2)
}
private enum MenuOrderKey: EnvironmentKey { static let defaultValue = MenuOrder.automatic }
private enum MenuIndicatorKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
private enum MenuDismissKey: EnvironmentKey { static let defaultValue = MenuActionDismissBehavior.automatic }
extension EnvironmentValues {
    public var menuOrder: MenuOrder { get { self[MenuOrderKey.self] } set { self[MenuOrderKey.self] = newValue } }
    public var menuIndicatorVisibility: Visibility { get { self[MenuIndicatorKey.self] } set { self[MenuIndicatorKey.self] = newValue } }
    var menuActionDismissBehavior: MenuActionDismissBehavior { get { self[MenuDismissKey.self] } set { self[MenuDismissKey.self] = newValue } }
}
extension View {
    nonisolated public func menuOrder(_ order: MenuOrder) -> some View { environment(\.menuOrder, order) }
    nonisolated public func menuIndicator(_ visibility: Visibility) -> some View { environment(\.menuIndicatorVisibility, visibility) }
    nonisolated public func menuActionDismissBehavior(_ behavior: MenuActionDismissBehavior) -> some View { environment(\.menuActionDismissBehavior, behavior) }
}

// MARK: Opening

/// A control that opens rows: over itself after a tap, beside it after a long touch.
struct MenuAnchor<Control: View, Rows: View>: View {
    var place = Presentation.MenuPlace.overControl
    /// What a menu in a menu is called; it stands above its rows, and a tap on it goes back.
    var title: AnyView?
    /// Whether its first row is the uppermost, whichever way it opens.
    var isFixed = false
    /// What stands over the rows of a long touch.
    var preview: (() -> AnyView)?
    @ViewBuilder let rows: () -> Rows
    @ViewBuilder let control: (_ open: @escaping Element.Handler) -> Control
    @State private var anchor: CGRect?
    var body: some View {
        control { event in withAnimation(.bouncy(duration: 0.35)) { anchor = event.place } }.modifier(MenuPresenter(place: $anchor, kind: place, title: title, isFixed: isFixed, preview: preview, rows: rows))
    }
}
/// Shows rows out of a place in the window, as long as there is one.
struct MenuPresenter<Rows: View>: ViewModifier {
    let place: Binding<CGRect?>
    let kind: Presentation.MenuPlace
    let title: AnyView?
    let isFixed: Bool
    let preview: (() -> AnyView)?
    let rows: () -> Rows
    @State private var direction = MenuDirection()
    @Environment(\.menuOrder) private var order
    /// In a menu, what closes that menu: a choice in a menu inside it closes both.
    @Environment(\.afterButton) private var closeOuter
    init(place: Binding<CGRect?>, kind: Presentation.MenuPlace, title: AnyView? = nil, isFixed: Bool = false, preview: (() -> AnyView)? = nil, @ViewBuilder rows: @escaping () -> Rows) {
        (self.place, self.kind, self.title, self.isFixed, self.preview, self.rows) = (place, kind, title, isFixed, preview, rows)
    }
    func body(content: Content) -> some View {
        let close = { withAnimation(.snappy(duration: 0.2)) { place.wrappedValue = nil } }
        let stack = MenuStack(content: titled(close)) { [direction, order, isFixed, kind] in
            guard direction.isAbove, kind != .inMenu else { return false }
            return order == .priority || order == .automatic && !isFixed && !direction.isInScroll
        }
        PresentingView(content: content, presentation: place.wrappedValue.map { place in
            Presentation(kind: .menu(place, kind), view: ScrollView { stack }.buttonStyle(MenuRowStyle())
                .environment(\.afterButton, { close(); closeOuter() }).environment(\.isInMenu, true), direction: direction, dismiss: close, preview: preview?())
        }).modifier(OpenMenuModifier(isOpen: place.wrappedValue != nil && kind.coversControl, direction: direction))
    }
    @ViewBuilder private func titled(_ close: @escaping () -> Void) -> some View {
        if let title {
            Section { Button(action: {}) { title.modifier(MenuArrow(name: "chevron.down")).fontWeight(.semibold) }.environment(\.afterButton, close) }
            Section { rows() }
        } else { rows() }
    }
}
private struct MenuArrow: ViewModifier {
    let name: String
    func body(content: Content) -> some View { HStack(spacing: 8) { content; Spacer(minLength: 0); Image(systemName: name).font(.system(size: 14, weight: .semibold)) } }
}
/// Says to the glass that a control stands on that the control is a menu now, and to the menu whether the control can be scrolled.
private struct OpenMenuModifier: PrimitiveModifier {
    let isOpen: Bool
    let direction: MenuDirection
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { OpenMenuItem(self, inner, node) }
}
@MainActor private final class OpenMenuItem: ModifierItem<OpenMenuModifier> {
    override var isOpenMenu: Bool { modifier.isOpen }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        modifier.direction.isInScroll = pass.scroll != nil
        inner.render(frame, proposal, &pass)
    }
}

private struct MenuRowStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        MenuRowLabel(label: configuration.label.view)
            .labelStyle(MenuLabelStyle())
            .foregroundStyle(!isEnabled ? Color.tertiary : configuration.role == .destructive ? .red : .primary)
            .padding(.horizontal, MenuRows.inset).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: MenuRows.row, alignment: .leading)
            .background(Capsule().fill(Color.fill.opacity(configuration.isPressed ? 1 : 0)).padding(.horizontal, MenuRows.margin))
    }
}
/// Several views as a label are a title, what it says below that, and a symbol.
private struct MenuRowLabel: View {
    let label: AnyView
    var body: some View {
        if let views = (innermost(label) as? any ManyViews)?.views, views.count > 1 {
            let texts = views.filter { !($0 is Image) }, images = views.filter { $0 is Image }
            HStack(spacing: MenuRows.iconGap) {
                if let image = images.first { AnyView(image).frame(width: MenuRows.icon) }
                if let title = texts.first {
                    VStack(alignment: .leading, spacing: 1) {
                        AnyView(title)
                        ForEach(1..<max(texts.count, 1), id: \.self) { AnyView(texts[$0]) }.font(.footnote).foregroundStyle(Color.secondary)
                    }
                }
            }
        } else { label }
    }
}
/// The symbols of a menu stand in a column of their own.
private struct MenuLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: MenuRows.iconGap) { configuration.icon.frame(width: MenuRows.icon); configuration.title }
    }
}
/// Something in a menu that is on: it is marked where the symbols of a menu stand.
struct MenuCheckRow<Label: View>: View {
    let isOn: Bool
    let label: Label
    var body: some View {
        HStack(spacing: MenuRows.iconGap) { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).opacity(isOn ? 1 : 0).frame(width: MenuRows.icon); label }
    }
}
/// Several things of a menu that stand in one row, apart from the others.
struct MenuGroupModifier: PrimitiveModifier { func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { MenuGroupItem(self, inner, node) } }
@MainActor private final class MenuGroupItem: ModifierItem<MenuGroupModifier>, MenuGroup {}
