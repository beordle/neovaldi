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

    nonisolated private func alert<A: View, M: View>(title: Text, _ isPresented: Binding<Bool>, _ actions: @escaping () -> A, _ message: @escaping () -> M) -> some View {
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

private struct AlertCard<Message: View, Actions: View>: View {
    let title: Text
    let message: Message
    let actions: Actions
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                title.font(.headline)
                message.font(.footnote)
            }
            .multilineTextAlignment(.center).padding(20)
            Divider()
            ButtonRows(placeholder: { Button("OK") {} }, content: actions).buttonStyle(RowButtonStyle(alignment: .center))
        }
        .frame(maxWidth: .infinity).environment(\.afterButton, dismiss.action)
    }
}

/// A button as wide as the card it is in.
private struct RowButtonStyle: ButtonStyle {
    let alignment: Alignment
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.role == .destructive ? Color.red : alignment == .center ? Color.accentColor : .primary)
            .fontWeight(configuration.role == .cancel ? .semibold : nil)
            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 44, alignment: alignment)
            .background(Color.fill.opacity(configuration.isPressed ? 1 : 0))
    }
}

/// Views below each other with a line between them; the placeholder where there are none.
private struct ButtonRows<Content: View, Placeholder: View>: View {
    @ViewBuilder let placeholder: () -> Placeholder
    let content: Content
    var body: some View { RowStack(content: TupleView((content, placeholder().tag(PlaceholderTag())), [content, placeholder().tag(PlaceholderTag())])) }
}
private struct PlaceholderTag: Hashable {}
private struct RowStack<Content: View>: ContainerView {
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { RowStackItem(node.graph) { [unowned node] in (node.content.items, node.environment) } }
}
@MainActor private final class RowStackItem: LayoutItem {
    private let read: () -> ([LayoutItem], EnvironmentValues)
    init(_ graph: ViewGraph, _ read: @escaping () -> ([LayoutItem], EnvironmentValues)) {
        self.read = read
        super.init(graph)
    }
    private var rows: [LayoutItem] {
        let items = read().0
        return items.count > 1 ? items.filter { $0.tag() != AnyHashable(PlaceholderTag()) } : items
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let sizes = rows.map { $0.measure(ProposedViewSize(width: proposal.width, height: nil)) }
        return CGSize(width: sizes.map(\.width).max() ?? 0, height: sizes.reduce(0) { $0 + $1.height })
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let offered = ProposedViewSize(width: proposal.width, height: nil)
        var y = frame.minY
        for (index, row) in rows.enumerated() {
            let size = row.measure(offered)
            row.render(CGRect(x: frame.minX, y: y, width: size.width, height: size.height), offered, &pass)
            if index > 0 {
                pass.add(row.elementID("row separator"), "view", CGRect(x: frame.minX, y: y, width: frame.width, height: 0.5),
                         ["background": .string(Color.separator.resolved(in: read().1).css)])
            }
            y += size.height
        }
    }
}

/// Its label opens rows beside it.
struct MenuAnchor<Label: View, Rows: View>: View {
    let label: Label
    @ViewBuilder let rows: () -> Rows
    @State private var place: CGRect?
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        let close = { withAnimation(.snappy(duration: 0.2)) { place = nil } }
        PresentingView(content: label.opacity(isEnabled ? 1 : 0.4).modifier(GestureModifier { ["onTap": { place = $0.place }] }).accessibility(["accessibilityCategory": .string("button")]),
                       presentation: place.map { place in
            Presentation(kind: .menu(place), view: ScrollView { RowStack(content: rows()) }.buttonStyle(RowButtonStyle(alignment: .leading))
                .environment(\.afterButton, close).environment(\.isInMenu, true), dismiss: close)
        })
    }
}

public struct Menu<Label: View, Content: View>: View {
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let content: () -> Content
    nonisolated public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content
    }
    public var body: some View { MenuAnchor(label: label.foregroundStyle(.tint), rows: content) }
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
