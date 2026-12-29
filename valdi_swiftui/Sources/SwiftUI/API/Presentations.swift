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
    func body(content: Content) -> some View {
        MenuAnchor(place: .besideContent, rows: items) { open in content.modifier(GestureModifier { ["onLongPress": { if $0.state == 0 { open($0) } }] }) }
    }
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
