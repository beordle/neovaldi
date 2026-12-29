import Foundation

/// The forms of an alert and of a confirmation dialog: with a title of any kind, of a value or not, with a message or not.
extension View {
    nonisolated public func alert<A: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View {
        alertCard(Text(titleKey), isPresented, actions(), nil)
    }
    nonisolated public func alert<A: View, M: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        alertCard(Text(titleKey), isPresented, actions(), message())
    }
    nonisolated public func alert<A: View, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View {
        alertCard(Text(titleKey), isPresented.with(data), data.map(actions), nil, keeps: true)
    }
    nonisolated public func alert<A: View, M: View, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        alertCard(Text(titleKey), isPresented.with(data), data.map(actions), data.map(message), keeps: true)
    }
    nonisolated public func alert<A: View, T>(_ titleKey: LocalizedStringKey, item data: Binding<T?>, @ViewBuilder actions: (T) -> A) -> some View {
        alertCard(Text(titleKey), data.isThere, data.wrappedValue.map(actions), nil, keeps: true)
    }
    nonisolated public func alert<A: View, M: View, T>(_ titleKey: LocalizedStringKey, item data: Binding<T?>, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        alertCard(Text(titleKey), data.isThere, data.wrappedValue.map(actions), data.wrappedValue.map(message), keeps: true)
    }
    @_disfavoredOverload
    nonisolated public func alert<S: StringProtocol, A: View>(_ title: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View {
        alertCard(Text(title), isPresented, actions(), nil)
    }
    @_disfavoredOverload
    nonisolated public func alert<S: StringProtocol, A: View, M: View>(_ title: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        alertCard(Text(title), isPresented, actions(), message())
    }
    @_disfavoredOverload
    nonisolated public func alert<S: StringProtocol, A: View, T>(_ title: S, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View {
        alertCard(Text(title), isPresented.with(data), data.map(actions), nil, keeps: true)
    }
    @_disfavoredOverload
    nonisolated public func alert<S: StringProtocol, A: View, M: View, T>(_ title: S, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        alertCard(Text(title), isPresented.with(data), data.map(actions), data.map(message), keeps: true)
    }
    @_disfavoredOverload
    nonisolated public func alert<S: StringProtocol, A: View, T>(_ title: S, item data: Binding<T?>, @ViewBuilder actions: (T) -> A) -> some View {
        alertCard(Text(title), data.isThere, data.wrappedValue.map(actions), nil, keeps: true)
    }
    @_disfavoredOverload
    nonisolated public func alert<S: StringProtocol, A: View, M: View, T>(_ title: S, item data: Binding<T?>, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        alertCard(Text(title), data.isThere, data.wrappedValue.map(actions), data.wrappedValue.map(message), keeps: true)
    }
    nonisolated public func alert<A: View>(_ title: Text, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View {
        alertCard(title, isPresented, actions(), nil)
    }
    nonisolated public func alert<A: View, M: View>(_ title: Text, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        alertCard(title, isPresented, actions(), message())
    }
    nonisolated public func alert<A: View, T>(_ title: Text, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View {
        alertCard(title, isPresented.with(data), data.map(actions), nil, keeps: true)
    }
    nonisolated public func alert<A: View, M: View, T>(_ title: Text, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        alertCard(title, isPresented.with(data), data.map(actions), data.map(message), keeps: true)
    }
    nonisolated public func alert<A: View, T>(_ title: Text, item data: Binding<T?>, @ViewBuilder actions: (T) -> A) -> some View {
        alertCard(title, data.isThere, data.wrappedValue.map(actions), nil, keeps: true)
    }
    nonisolated public func alert<A: View, M: View, T>(_ title: Text, item data: Binding<T?>, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        alertCard(title, data.isThere, data.wrappedValue.map(actions), data.wrappedValue.map(message), keeps: true)
    }
    /// What the error says of itself: its title is what went wrong.
    nonisolated public func alert<E: LocalizedError, A: View>(isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: () -> A) -> some View {
        alertCard(Text(verbatim: error?.errorDescription ?? ""), isPresented.with(error), actions(), error?.recoverySuggestion.map { Text(verbatim: $0) })
    }
    nonisolated public func alert<E: LocalizedError, A: View, M: View>(isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: (E) -> A, @ViewBuilder message: (E) -> M) -> some View {
        alertCard(Text(verbatim: error?.errorDescription ?? ""), isPresented.with(error), error.map(actions), error.map(message))
    }
    nonisolated public func alert<E: LocalizedError, A: View>(error: Binding<E?>, @ViewBuilder actions: () -> A) -> some View {
        alertCard(Text(verbatim: error.wrappedValue?.errorDescription ?? ""), error.isThere, actions(), error.wrappedValue?.recoverySuggestion.map { Text(verbatim: $0) })
    }
    nonisolated public func alert<E: LocalizedError, A: View, M: View>(error: Binding<E?>, @ViewBuilder actions: (E) -> A, @ViewBuilder message: (E) -> M) -> some View {
        alertCard(Text(verbatim: error.wrappedValue?.errorDescription ?? ""), error.isThere, error.wrappedValue.map(actions), error.wrappedValue.map(message))
    }

    nonisolated public func confirmationDialog<A: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View {
        dialogCard(Text(titleKey), isPresented, titleVisibility, actions(), nil)
    }
    nonisolated public func confirmationDialog<A: View, M: View>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        dialogCard(Text(titleKey), isPresented, titleVisibility, actions(), message())
    }
    nonisolated public func confirmationDialog<A: View, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View {
        dialogCard(Text(titleKey), isPresented.with(data), titleVisibility, data.map(actions), nil, keeps: true)
    }
    nonisolated public func confirmationDialog<A: View, M: View, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        dialogCard(Text(titleKey), isPresented.with(data), titleVisibility, data.map(actions), data.map(message), keeps: true)
    }
    nonisolated public func confirmationDialog<A: View, T>(_ titleKey: LocalizedStringKey, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: (T) -> A) -> some View {
        dialogCard(Text(titleKey), data.isThere, titleVisibility, data.wrappedValue.map(actions), nil, keeps: true)
    }
    nonisolated public func confirmationDialog<A: View, M: View, T>(_ titleKey: LocalizedStringKey, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        dialogCard(Text(titleKey), data.isThere, titleVisibility, data.wrappedValue.map(actions), data.wrappedValue.map(message), keeps: true)
    }
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S: StringProtocol, A: View>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View {
        dialogCard(Text(title), isPresented, titleVisibility, actions(), nil)
    }
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S: StringProtocol, A: View, M: View>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        dialogCard(Text(title), isPresented, titleVisibility, actions(), message())
    }
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S: StringProtocol, A: View, T>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View {
        dialogCard(Text(title), isPresented.with(data), titleVisibility, data.map(actions), nil, keeps: true)
    }
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S: StringProtocol, A: View, M: View, T>(_ title: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        dialogCard(Text(title), isPresented.with(data), titleVisibility, data.map(actions), data.map(message), keeps: true)
    }
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S: StringProtocol, A: View, T>(_ title: S, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: (T) -> A) -> some View {
        dialogCard(Text(title), data.isThere, titleVisibility, data.wrappedValue.map(actions), nil, keeps: true)
    }
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S: StringProtocol, A: View, M: View, T>(_ title: S, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        dialogCard(Text(title), data.isThere, titleVisibility, data.wrappedValue.map(actions), data.wrappedValue.map(message), keeps: true)
    }
    nonisolated public func confirmationDialog<A: View>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View {
        dialogCard(title, isPresented, titleVisibility, actions(), nil)
    }
    nonisolated public func confirmationDialog<A: View, M: View>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        dialogCard(title, isPresented, titleVisibility, actions(), message())
    }
    nonisolated public func confirmationDialog<A: View, T>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View {
        dialogCard(title, isPresented.with(data), titleVisibility, data.map(actions), nil, keeps: true)
    }
    nonisolated public func confirmationDialog<A: View, M: View, T>(_ title: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        dialogCard(title, isPresented.with(data), titleVisibility, data.map(actions), data.map(message), keeps: true)
    }
    nonisolated public func confirmationDialog<A: View, T>(_ title: Text, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: (T) -> A) -> some View {
        dialogCard(title, data.isThere, titleVisibility, data.wrappedValue.map(actions), nil, keeps: true)
    }
    nonisolated public func confirmationDialog<A: View, M: View, T>(_ title: Text, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View {
        dialogCard(title, data.isThere, titleVisibility, data.wrappedValue.map(actions), data.wrappedValue.map(message), keeps: true)
    }

    nonisolated fileprivate func alertCard(_ title: Text, _ isPresented: Binding<Bool>, _ actions: (any View)?, _ message: (any View)?, keeps: Bool = false) -> some View {
        modifier(DialogModifier(isPresented: isPresented, isAnchored: false, title: title, message: message.map { AnyView(anyView: $0) }, actions: actions.map { AnyView(anyView: $0) }, keeps: keeps))
    }
    nonisolated fileprivate func dialogCard(_ title: Text, _ isPresented: Binding<Bool>, _ titleVisibility: Visibility, _ actions: (any View)?, _ message: (any View)?, keeps: Bool = false) -> some View {
        modifier(DialogModifier(isPresented: isPresented, isAnchored: true, title: titleVisibility == .visible ? title : nil, message: message.map { AnyView(anyView: $0) }, actions: actions.map { AnyView(anyView: $0) }, keeps: keeps))
    }
}
extension Binding where Value == Bool {
    /// Only true while there is something to present.
    nonisolated fileprivate func with<T>(_ data: T?) -> Binding<Bool> {
        let hasData = data != nil
        return Binding(get: { wrappedValue && hasData }, set: { wrappedValue = $0 })
    }
}
extension Binding where Value: OptionalValue {
    /// Whether it holds a value; nothing else can be put in than that it does not.
    nonisolated var isThere: Binding<Bool> { Binding<Bool>(get: { !wrappedValue.isNothing }, set: { if !$0 { wrappedValue = .nothing } }) }
}
protocol OptionalValue { nonisolated static var nothing: Self { get }; nonisolated var isNothing: Bool { get } }
extension Optional: OptionalValue { nonisolated static var nothing: Self { nil }; nonisolated var isNothing: Bool { self == nil } }

/// What a touch beside a dialog does.
@MainActor final class CancelBox { var action: Element.Handler?; var isCancelling = false; nonisolated init() {} }

/// An alert in the middle of the window, or a dialog that comes out of the view.
private struct DialogModifier: ViewModifier {
    let isPresented: Binding<Bool>
    let isAnchored: Bool
    let title: Text?
    nonisolated(unsafe) let message: AnyView?, actions: AnyView?
    /// What follows on any of its buttons but the one that cancels.
    nonisolated(unsafe) var after: (() -> Void)?
    /// Whether it says what it said when it came for as long as it shows: one about a value does, whatever becomes of that.
    let keeps: Bool
    @State private var cancel = CancelBox()
    @State private var said = Said()
    private final class Said { var words: (title: Text?, message: AnyView?, actions: AnyView?)?; nonisolated init() {} }
    nonisolated init(isPresented: Binding<Bool>, isAnchored: Bool, title: Text?, message: AnyView?, actions: AnyView?, after: (() -> Void)? = nil, keeps: Bool = false) {
        (self.after, self.keeps) = (after, keeps)
        (self.isPresented, self.isAnchored, self.title, self.message, self.actions) = (isPresented, isAnchored, title, message, actions)
    }
    func body(content: Content) -> some View {
        let isPresented = isPresented, cancel = cancel, after = after, close = { isPresented.wrappedValue = false; if !cancel.isCancelling { after?() } }
        if !isPresented.wrappedValue { said.words = nil } else if said.words == nil || !keeps { said.words = (title, message, actions) }
        let (title, message, actions) = said.words ?? (title, message, actions)
        return PresentingView(content: content, presentation: isPresented.wrappedValue ? Presentation(kind: isAnchored ? .dialog : .alert, view: AlertCard(title: title, message: message, actions: actions, cancel: isAnchored ? cancel : nil, closes: after != nil), dismiss: close, cancel: {
            // The action that cancels closes by itself.
            cancel.isCancelling = true
            defer { cancel.isCancelling = false }
            if let action = cancel.action { action(ElementEvent(json: "[]")) } else { close() }
        }) : nil)
    }
}

/// When the user wants to close what the view is presented in, a dialog asks; all of its buttons but the one that cancels then close it.
extension View {
    @_disfavoredOverload
    nonisolated public func dismissalConfirmationDialog<S: StringProtocol, A: View>(_ title: S, shouldPresent: Bool, @ViewBuilder actions: () -> A) -> some View { modifier(DismissalModifier(title: Text(title), asks: shouldPresent, message: nil, actions: AnyView(actions()))) }
    @_disfavoredOverload
    nonisolated public func dismissalConfirmationDialog<S: StringProtocol, A: View, M: View>(_ title: S, shouldPresent: Bool, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        modifier(DismissalModifier(title: Text(title), asks: shouldPresent, message: AnyView(message()), actions: AnyView(actions())))
    }
    nonisolated public func dismissalConfirmationDialog<A: View>(_ titleKey: LocalizedStringKey, shouldPresent: Bool, @ViewBuilder actions: () -> A) -> some View { modifier(DismissalModifier(title: Text(titleKey), asks: shouldPresent, message: nil, actions: AnyView(actions()))) }
    nonisolated public func dismissalConfirmationDialog<A: View, M: View>(_ titleKey: LocalizedStringKey, shouldPresent: Bool, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        modifier(DismissalModifier(title: Text(titleKey), asks: shouldPresent, message: AnyView(message()), actions: AnyView(actions())))
    }
    nonisolated public func dismissalConfirmationDialog<A: View>(_ title: Text, shouldPresent: Bool, @ViewBuilder actions: () -> A) -> some View { modifier(DismissalModifier(title: title, asks: shouldPresent, message: nil, actions: AnyView(actions()))) }
    nonisolated public func dismissalConfirmationDialog<A: View, M: View>(_ title: Text, shouldPresent: Bool, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        modifier(DismissalModifier(title: title, asks: shouldPresent, message: AnyView(message()), actions: AnyView(actions())))
    }
}
private struct DismissalModifier: ViewModifier {
    let title: Text
    let asks: Bool
    nonisolated(unsafe) let message: AnyView?, actions: AnyView
    @State private var isAsking = false
    @Environment(\.dismiss) private var dismiss
    nonisolated init(title: Text, asks: Bool, message: AnyView?, actions: AnyView) { (self.title, self.asks, self.message, self.actions) = (title, asks, message, actions) }
    func body(content: Content) -> some View {
        content.modifier(DialogModifier(isPresented: $isAsking, isAnchored: true, title: title, message: message, actions: actions, after: { dismiss() }))
            .modifier(PresentationTraitsModifier(traits: PresentationTraits(asks: asks ? { withAnimation(.snappy(duration: 0.35)) { isAsking = true } } : nil)))
    }
}

// MARK: Values of alerts, in older code

extension View {
    nonisolated public func alert(isPresented: Binding<Bool>, content: () -> Alert) -> some View {
        let alert = isPresented.wrappedValue ? content() : nil
        return alertCard(alert?.title ?? Text(verbatim: ""), isPresented, alert.map { DialogButtons(buttons: $0.buttons) }, alert?.message)
    }
    nonisolated public func alert<Item: Identifiable>(item: Binding<Item?>, content: (Item) -> Alert) -> some View {
        let shown = item.wrappedValue.map { ($0.id, content($0)) }
        return alertCard(shown?.1.title ?? Text(verbatim: ""), item.isThere, shown.map { DialogButtons(buttons: $0.1.buttons).id($0.0) }, shown?.1.message)
    }
    nonisolated public func actionSheet(isPresented: Binding<Bool>, content: () -> ActionSheet) -> some View {
        let sheet = isPresented.wrappedValue ? content() : nil
        return dialogCard(sheet?.title ?? Text(verbatim: ""), isPresented, .visible, sheet.map { DialogButtons(buttons: $0.buttons) }, sheet?.message)
    }
    nonisolated public func actionSheet<T: Identifiable>(item: Binding<T?>, content: (T) -> ActionSheet) -> some View {
        let shown = item.wrappedValue.map { ($0.id, content($0)) }
        return dialogCard(shown?.1.title ?? Text(verbatim: ""), item.isThere, .visible, shown.map { DialogButtons(buttons: $0.1.buttons).id($0.0) }, shown?.1.message)
    }
}
public struct Alert {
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
}
public struct ActionSheet {
    public typealias Button = Alert.Button
    let title: Text
    let message: Text?
    nonisolated(unsafe) let buttons: [Button]
    nonisolated public init(title: Text, message: Text? = nil, buttons: [Button] = [.cancel()]) { (self.title, self.message, self.buttons) = (title, message, buttons) }
}
private struct DialogButtons: View {
    nonisolated(unsafe) let buttons: [Alert.Button]
    nonisolated init(buttons: [Alert.Button]) { self.buttons = buttons }
    @Environment(\.locale) private var locale
    var body: some View {
        ForEach(buttons.indices, id: \.self) { index in
            Button(role: buttons[index].role, action: buttons[index].action ?? {}) { buttons[index].label ?? Text(locale.identifier.hasPrefix("zh") ? "取消" : "Cancel") }
        }
    }
}

// MARK: Their looks

struct AlertCard<Message: View, Actions: View>: View {
    let title: Text?
    let message: Message
    let actions: Actions
    var cancel: CancelBox?
    /// Whether it asks about closing: then a button that does stands there, unless one is given.
    var closes = false
    @Environment(\.locale) private var locale
    private var hasMessage: Bool { (message as? AnyView?).map { $0 != nil } ?? true }
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if title != nil || hasMessage {
                VStack(alignment: .leading, spacing: 8) {
                    title?.font(.headline)
                    message.font(.subheadline).foregroundStyle(Color.secondary)
                }
                .padding(.horizontal, 10)
            }
            let rest = Button(closes ? (locale.identifier.hasPrefix("zh") ? "关闭" : "Close") : locale.identifier.hasPrefix("zh") ? "好" : "OK", role: closes ? .destructive : nil) {}.tag(PlaceholderTag())
            AlertActions(content: TupleView((actions, rest), [actions, rest]), cancel: cancel, closes: closes).buttonStyle(AlertButtonStyle())
        }
        .padding(EdgeInsets(top: title != nil || hasMessage ? 22 : 14, leading: 14, bottom: 14, trailing: 14))
        .frame(maxWidth: .infinity, alignment: .leading).environment(\.afterButton, dismiss.action)
    }
}
private struct AlertButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium).lineLimit(1).foregroundStyle(configuration.role == .destructive ? Color.red : .primary)
            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: AlertActionsItem.height)
            .background(Color.fill.opacity(configuration.isPressed ? 1.6 : 1), in: Capsule())
            .tag(AlertButtonTag(isCancel: configuration.role == .cancel, isDestructive: configuration.role == .destructive))
    }
}
private struct PlaceholderTag: Hashable {}
private struct AlertButtonTag: Hashable { let isCancel, isDestructive: Bool }

/// The fields of an alert below each other, and under them its buttons: two beside each other where
/// both fit, the one that cancels first; else below each other, that one last.
private struct AlertActions<Content: View>: ContainerView {
    let content: Content
    /// What cancels is not shown, but told to whoever hears a touch beside the pane.
    var cancel: CancelBox?
    var closes = false
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { AlertActionsItem(node.graph, node.view.cancel, node.view.closes) { [unowned node] in (node.content.items, node.environment) } }
}
@MainActor private final class AlertActionsItem: LayoutItem {
    static let height: CGFloat = 48
    private static let gap: CGFloat = 8, fieldInset: CGFloat = 16
    private let read: () -> ([LayoutItem], EnvironmentValues)
    private let cancel: CancelBox?, closes: Bool
    init(_ graph: ViewGraph, _ cancel: CancelBox?, _ closes: Bool, _ read: @escaping () -> ([LayoutItem], EnvironmentValues)) {
        (self.read, self.cancel, self.closes) = (read, cancel, closes)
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
        if closes ? !buttons.contains(where: { ($0.tag()?.base as? AlertButtonTag)?.isDestructive == true }) : buttons.isEmpty && cancels.isEmpty { buttons += placeholder }
        if let cancel {
            var aside = RenderPass()
            cancels.first?.render(.zero, ProposedViewSize(width: width, height: Self.height), &aside)
            cancel.action = aside.elements.lazy.compactMap(\.firstTap).first
            cancels = []
        }
        var y: CGFloat = 0
        func below(_ item: LayoutItem) -> (LayoutItem, CGRect) {
            defer { y += Self.height + Self.gap }
            return (item, CGRect(x: 0, y: y, width: width, height: Self.height))
        }
        let placedFields = fields.map(below), all = cancels + buttons, half = (width - Self.gap) / 2
        let ideal = ProposedViewSize(width: nil, height: Self.height)
        if cancel == nil, all.count == 2, all.allSatisfy({ $0.measure(ideal).width <= half }) {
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
