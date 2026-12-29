import Foundation

public enum Visibility: Hashable, CaseIterable, Sendable { case automatic, visible, hidden }

/// Closes what the view is presented in.
@MainActor @preconcurrency public struct DismissAction {
    let action: () -> Void
    public func callAsFunction() { action() }
}
private enum DismissKey: EnvironmentKey { static var defaultValue: DismissAction { MainActor.assumeIsolated { UncheckedBox(DismissAction {}) }.value } }
private enum AfterButtonKey: EnvironmentKey { static var defaultValue: () -> Void { {} } }
private enum IsInMenuKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    public internal(set) var dismiss: DismissAction { get { self[DismissKey.self] } set { self[DismissKey.self] = newValue } }
    /// Called when a button has done its action: a menu and an alert close then.
    var afterButton: () -> Void { get { self[AfterButtonKey.self] } set { self[AfterButtonKey.self] = newValue } }
    var isInMenu: Bool { get { self[IsInMenuKey.self] } set { self[IsInMenuKey.self] = newValue } }
}

extension View {
    nonisolated public func sheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(PresentationModifier(isPresented: isPresented, onDismiss: onDismiss, kind: .sheet, view: content))
    }
    nonisolated public func sheet<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                                     @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        let isPresented = Binding<Bool>(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return modifier(PresentationModifier(isPresented: isPresented, onDismiss: onDismiss, kind: .sheet) {
            // Another item is another sheet.
            if let item = item.wrappedValue { content(item).id(item.id) }
        })
    }
    nonisolated public func presentationDetents(_ detents: Set<PresentationDetent>) -> some View {
        modifier(PresentationTraitsModifier(traits: PresentationTraits(detents: detents)))
    }
    nonisolated public func presentationDragIndicator(_ visibility: Visibility) -> some View {
        modifier(PresentationTraitsModifier(traits: PresentationTraits(showsIndicator: visibility == .automatic ? nil : visibility == .visible)))
    }

    nonisolated public func interactiveDismissDisabled(_ isDisabled: Bool = true) -> some View {
        modifier(PresentationTraitsModifier(traits: PresentationTraits(stays: isDisabled)))
    }
    nonisolated public func fullScreenCover<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(PresentationModifier(isPresented: isPresented, onDismiss: onDismiss, kind: .cover, view: content))
    }

    nonisolated public func alert(isPresented: Binding<Bool>, content: () -> Alert) -> some View {
        let alert = isPresented.wrappedValue ? content() : nil
        return modifier(PresentationModifier(isPresented: isPresented, onDismiss: nil, kind: .alert) { alert })
    }
    nonisolated public func alert<Item: Identifiable>(item: Binding<Item?>, content: (Item) -> Alert) -> some View {
        let isPresented = Binding<Bool>(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        let shown = item.wrappedValue.map { ($0.id, content($0)) }
        return modifier(PresentationModifier(isPresented: isPresented, onDismiss: nil, kind: .alert) { if let shown { shown.1.id(shown.0) } })
    }
    /// Its actions and its message are of what `data` was when it came.
    nonisolated public func alert<S: StringProtocol, A: View, M: View, T>(_ title: S, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A,
                                                                          @ViewBuilder message: @escaping (T) -> M) -> some View {
        alert(title: Text(title), isPresented, { if let data { actions(data) } }, { if let data { message(data) } })
    }
    nonisolated public func alert<S: StringProtocol, A: View, T>(_ title: S, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A) -> some View {
        alert(title: Text(title), isPresented, { if let data { actions(data) } }, { EmptyView() })
    }
    /// A long touch opens the items beside the view.
    nonisolated public func contextMenu<M: View>(@ViewBuilder menuItems: @escaping () -> M) -> some View { modifier(ContextMenuModifier(items: menuItems)) }

    nonisolated private func alert<A: View, M: View>(title: Text, _ isPresented: Binding<Bool>, @ViewBuilder _ actions: @escaping () -> A, @ViewBuilder _ message: @escaping () -> M) -> some View {
        modifier(PresentationModifier(isPresented: isPresented, onDismiss: nil, kind: .alert) { AlertCard(title: title, message: message(), actions: actions()) })
    }
    nonisolated public func alert<A: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View {
        let actions = actions()
        return alert(title: Text(titleKey), isPresented, { actions }, { EmptyView() })
    }
    @_disfavoredOverload
    nonisolated public func alert<S: StringProtocol, A: View>(_ title: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View {
        let actions = actions()
        return alert(title: Text(title), isPresented, { actions }, { EmptyView() })
    }
    nonisolated public func alert<A: View, M: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A,
                                                    @ViewBuilder message: () -> M) -> some View {
        let actions = actions(), message = message()
        return alert(title: Text(titleKey), isPresented, { actions }, { message })
    }
    @_disfavoredOverload
    nonisolated public func alert<S: StringProtocol, A: View, M: View>(_ title: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A,
                                                                       @ViewBuilder message: () -> M) -> some View {
        let actions = actions(), message = message()
        return alert(title: Text(title), isPresented, { actions }, { message })
    }
}
private struct PresentationModifier<Presented: View>: ViewModifier {
    let isPresented: Binding<Bool>
    nonisolated(unsafe) let onDismiss: (() -> Void)?
    let kind: Presentation.Kind
    nonisolated(unsafe) let view: () -> Presented
    nonisolated init(isPresented: Binding<Bool>, onDismiss: (() -> Void)?, kind: Presentation.Kind, @ViewBuilder view: @escaping () -> Presented) {
        self.isPresented = isPresented
        self.onDismiss = onDismiss
        self.kind = kind
        self.view = view
    }
    func body(content: Content) -> some View {
        let shows = isPresented.wrappedValue
        PresentingView(content: content, presentation: shows ? Presentation(kind: kind, view: view()) { isPresented.wrappedValue = false } : nil)
            .onChange(of: shows) { _, shows in if !shows { onDismiss?() } }
    }
}

// MARK: Alert and menu

public struct Alert: View {
    public struct Button {
        let role: ButtonRole?
        let label: Text?
        let action: (() -> Void)?
        public static func `default`(_ label: Text, action: (() -> Void)? = {}) -> Button { Button(role: nil, label: label, action: action) }
        public static func cancel(_ label: Text, action: (() -> Void)? = {}) -> Button { Button(role: .cancel, label: label, action: action) }
        public static func cancel(_ action: (() -> Void)? = {}) -> Button { Button(role: .cancel, label: nil, action: action) }
        public static func destructive(_ label: Text, action: (() -> Void)? = {}) -> Button { Button(role: .destructive, label: label, action: action) }
    }
    let title: Text
    let message: Text?
    nonisolated(unsafe) let buttons: [Button]
    nonisolated public init(title: Text, message: Text? = nil, dismissButton: Button? = nil) {
        self.title = title
        self.message = message
        buttons = dismissButton.map { [$0] } ?? []
    }
    nonisolated public init(title: Text, message: Text? = nil, primaryButton: Button, secondaryButton: Button) {
        self.title = title
        self.message = message
        buttons = [primaryButton, secondaryButton]
    }
    @Environment(\.locale) private var locale
    public var body: some View {
        AlertCard(title: title, message: message, actions: ForEach(buttons.indices, id: \.self) { index in
            SwiftUI.Button(role: buttons[index].role, action: buttons[index].action ?? {}) { buttons[index].label ?? Text(locale.identifier.hasPrefix("zh") ? "取消" : "Cancel") }
        })
    }
}
private struct ContextMenuModifier<Items: View>: ViewModifier {
    nonisolated(unsafe) let items: () -> Items
    nonisolated init(@ViewBuilder items: @escaping () -> Items) { self.items = items }
    func body(content: Content) -> some View { MenuAnchor(label: content, event: .longTouch, rows: items) }
}

private struct AlertCard<Message: View, Actions: View>: View {
    let title: Text
    let message: Message
    let actions: Actions
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                title.font(.headline)
                message.font(.subheadline).foregroundStyle(Color.secondary)
            }
            .padding(.horizontal, 10)
            AlertActions(content: TupleView((actions, Button("OK") {}.tag(PlaceholderTag())), [actions, Button("OK") {}.tag(PlaceholderTag())])).buttonStyle(AlertButtonStyle())
        }
        .padding(EdgeInsets(top: 22, leading: 14, bottom: 14, trailing: 14))
        .frame(maxWidth: .infinity, alignment: .leading).environment(\.afterButton, dismiss.action)
    }
}
private struct AlertButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium).lineLimit(1).foregroundStyle(configuration.role == .destructive ? Color.red : .primary)
            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: AlertActionsItem.height)
            .background(Color.fill.opacity(configuration.isPressed ? 1.6 : 1), in: Capsule())
            .tag(AlertButtonTag(isCancel: configuration.role == .cancel))
    }
}
private struct PlaceholderTag: Hashable {}
private struct AlertButtonTag: Hashable { let isCancel: Bool }

/// The fields of an alert below each other, and under them its buttons: two beside each other where
/// both fit, the one that cancels first; else below each other, that one last.
private struct AlertActions<Content: View>: ContainerView {
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { AlertActionsItem(node.graph) { [unowned node] in (node.content.items, node.environment) } }
}
@MainActor private final class AlertActionsItem: LayoutItem {
    static let height: CGFloat = 48
    private static let gap: CGFloat = 8, fieldInset: CGFloat = 16
    private let read: () -> ([LayoutItem], EnvironmentValues)
    init(_ graph: ViewGraph, _ read: @escaping () -> ([LayoutItem], EnvironmentValues)) {
        self.read = read
        super.init(graph)
    }
    private func arrange(_ width: CGFloat) -> (fields: [(LayoutItem, CGRect)], buttons: [(LayoutItem, CGRect)], height: CGFloat) {
        var fields: [LayoutItem] = [], buttons: [LayoutItem] = [], cancels: [LayoutItem] = [], placeholder: [LayoutItem] = []
        for item in read().0 {
            switch item.tag()?.base {
            case is PlaceholderTag: placeholder.append(item)
            case let button as AlertButtonTag: if button.isCancel { cancels.append(item) } else { buttons.append(item) }
            default: fields.append(item)
            }
        }
        if buttons.isEmpty, cancels.isEmpty { buttons = placeholder }
        var y: CGFloat = 0
        func below(_ item: LayoutItem) -> (LayoutItem, CGRect) {
            defer { y += Self.height + Self.gap }
            return (item, CGRect(x: 0, y: y, width: width, height: Self.height))
        }
        let placedFields = fields.map(below), all = cancels + buttons, half = (width - Self.gap) / 2
        let ideal = ProposedViewSize(width: nil, height: Self.height)
        if all.count == 2, all.allSatisfy({ $0.measure(ideal).width <= half }) {
            let pair = all.enumerated().map { ($1, CGRect(x: CGFloat($0) * (half + Self.gap), y: y, width: half, height: Self.height)) }
            return (placedFields, pair, y + Self.height)
        }
        let placed = (buttons + cancels).map(below)
        return (placedFields, placed, max(y - Self.gap, 0))
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width ?? 260
        return CGSize(width: width, height: arrange(width).height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let (fields, buttons, _) = arrange(frame.width), environment = read().1
        for (item, place) in fields {
            let place = place.offsetBy(dx: frame.minX, dy: frame.minY), offered = ProposedViewSize(width: max(place.width - 2 * Self.fieldInset, 0), height: nil), size = item.measure(offered)
            pass.add(item.elementID("field"), "view", place, ["background": .string(Color.fill.resolved(in: environment).css), "borderRadius": .number(Double(place.height / 2))])
            item.render(CGRect(x: place.minX + Self.fieldInset, y: place.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
        }
        for (item, place) in buttons { item.render(place.offsetBy(dx: frame.minX, dy: frame.minY), ProposedViewSize(place.size), &pass) }
    }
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
                if item.bare is DividerItem { isApart = true } else if let section = item.bare as? SectionItem {
                    let (title, rows, note) = section.read()
                    isApart = true
                    title.forEach { add($0, .title($0)) }
                    walk(rows)
                    note.forEach { add($0, .title($0)) }
                    isApart = true
                } else {
                    let isGroup = item.bare is any MenuGroup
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
    @ViewBuilder let rows: () -> Rows
    @State private var place: CGRect?
    @Environment(\.isEnabled) private var isEnabled
    /// In a menu, what closes that menu: a choice in a menu inside it closes both.
    @Environment(\.afterButton) private var closeOuter
    var body: some View {
        let close = { withAnimation(.snappy(duration: 0.2)) { place = nil } }
        let open: Element.Handler = { event in withAnimation(.bouncy(duration: 0.35)) { place = event.place } }
        let kind: Presentation.MenuPlace = title != nil ? .inMenu : event == .tap ? .overControl : .besideContent
        PresentingView(content: anchor(open),
                       presentation: place.map { place in
            Presentation(kind: .menu(place, kind), view: ScrollView { MenuStack(content: titled(close)) }.buttonStyle(MenuRowStyle())
                .environment(\.afterButton, { close(); closeOuter() }).environment(\.isInMenu, true), dismiss: close)
        }).modifier(OpenMenuModifier(isOpen: place != nil && kind == .overControl))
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
        if event == .longTouch { label.modifier(GestureModifier { ["onLongPress": openLong] }) } else {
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
