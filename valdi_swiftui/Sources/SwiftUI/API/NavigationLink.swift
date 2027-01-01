import Foundation

/// Puts a page on the stack that it is in: one that it brings, or that of a value.
public struct NavigationLink<Label: View, Destination: View>: View {
    enum Target {
        case value((any Hashable)?), page(Destination)
        /// Older code says by itself which link is open.
        case bound(Destination, Binding<Bool>)
    }
    let target: Target
    nonisolated(unsafe) let label: Label
    /// Whether its page belongs into the next column, where there is one; else it comes over the page that the link is on.
    private var leadsToDetail = true
    nonisolated init(target: Target, label: Label) { (self.target, self.label) = (target, label) }

    @Environment(\.stack) private var ownStack
    @Environment(\.columnLink) private var column
    @Environment(\.isInForm) private var isInForm
    @Environment(\.isInBar) private var isInBar
    @Environment(\.navigationLinkIndicatorVisibility) private var indicator
    @Environment(\.isEnabled) private var isEnabled
    @State private var place = LinkPlace()

    public var body: some View {
        let _ = follow()
        if isInForm, !isInBar {
            label.frame(maxWidth: .infinity, alignment: .leading).opacity(isLive ? 1 : 0.4)
            .modifier(RowModifier(part: .arrow(Group {
                if indicator != .hidden, !isInColumn { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.tertiary).padding(.trailing, 1.3).opacity(isLive ? 1 : 0.4).accessibilityHidden(true) }
            })))
            .modifier(RowModifier(part: .tap(isLive ? open : nil, value: value.map { AnyHashable($0) }, isOpen: isInColumn && column?.opened == identity)))
        } else { Button(action: open) { label }.disabled(!isLive) }
    }
    private var stack: StackModel? { ownStack ?? (leadsToDetail ? nil : column?.source) }
    private var value: (any Hashable)? { if case .value(let value) = target { value } else { nil } }
    /// In a column that stays beside what it opens, a link is a choice, and the one that is open looks chosen.
    private var isInColumn: Bool { stack == nil && column?.isCompact == false }
    private var identity: AnyHashable { value.map { AnyHashable($0) } ?? AnyHashable(place) }
    private var isLive: Bool {
        guard isEnabled, stack != nil || column != nil else { return false }
        if case .value(nil) = target { return false }
        return true
    }
    private func open() {
        switch target {
        case .value(let value?): if let stack { stack.push(value) } else { column?.select(value) }
        case .value: break
        case .page(let page):
            if let stack { return stack.push(place, page) {} }
            column?.open(identity)
            column?.show(AnyView(page))
        case .bound(_, let isActive): withAnimation(.push) { isActive.wrappedValue = true }
        }
    }
    /// A page that is open is that of the link as it is now.
    private func follow() {
        guard let stack else { return }
        switch target {
        case .value: break
        case .page(let page): stack.update(place, page) {}
        case .bound(let page, let isActive):
            let gone = { isActive.wrappedValue = false }
            if !isActive.wrappedValue { stack.pop(place) } else if stack.isPushed(place) { stack.update(place, page, gone: gone) } else { stack.push(place, page, gone: gone) }
        }
    }
}
extension NavigationLink {
    nonisolated public func isDetailLink(_ isDetailLink: Bool) -> some View {
        var link = self
        link.leadsToDetail = isDetailLink
        return link
    }
    nonisolated public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) { self.init(target: .page(destination()), label: label()) }
    nonisolated public init(destination: Destination, @ViewBuilder label: () -> Label) { self.init(target: .page(destination), label: label()) }

    nonisolated public init(isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) { self.init(target: .bound(destination(), isActive), label: label()) }
    nonisolated public init(destination: Destination, isActive: Binding<Bool>, @ViewBuilder label: () -> Label) { self.init(target: .bound(destination, isActive), label: label()) }
    nonisolated public init<V: Hashable>(tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {
        self.init(target: .bound(destination(), isSelected(tag, selection)), label: label())
    }
    nonisolated public init<V: Hashable>(destination: Destination, tag: V, selection: Binding<V?>, @ViewBuilder label: () -> Label) {
        self.init(target: .bound(destination, isSelected(tag, selection)), label: label())
    }
}
private nonisolated func isSelected<V: Hashable>(_ tag: V, _ selection: Binding<V?>) -> Binding<Bool> {
    Binding(get: { selection.wrappedValue == tag }, set: { if $0 { selection.wrappedValue = tag } else if selection.wrappedValue == tag { selection.wrappedValue = nil } })
}
extension NavigationLink where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder destination: () -> Destination) { self.init(target: .page(destination()), label: Text(titleKey)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder destination: () -> Destination) { self.init(target: .page(destination()), label: Text(title)) }
    nonisolated public init(_ titleKey: LocalizedStringKey, destination: Destination) { self.init(target: .page(destination), label: Text(titleKey)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, destination: Destination) { self.init(target: .page(destination), label: Text(title)) }

    nonisolated public init(_ titleKey: LocalizedStringKey, isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination) { self.init(target: .bound(destination(), isActive), label: Text(titleKey)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination) { self.init(target: .bound(destination(), isActive), label: Text(title)) }
    nonisolated public init(_ titleKey: LocalizedStringKey, destination: Destination, isActive: Binding<Bool>) { self.init(target: .bound(destination, isActive), label: Text(titleKey)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, destination: Destination, isActive: Binding<Bool>) { self.init(target: .bound(destination, isActive), label: Text(title)) }
    nonisolated public init<V: Hashable>(_ titleKey: LocalizedStringKey, tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination) {
        self.init(target: .bound(destination(), isSelected(tag, selection)), label: Text(titleKey))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: Hashable>(_ title: S, tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination) {
        self.init(target: .bound(destination(), isSelected(tag, selection)), label: Text(title))
    }
    nonisolated public init<V: Hashable>(_ titleKey: LocalizedStringKey, destination: Destination, tag: V, selection: Binding<V?>) {
        self.init(target: .bound(destination, isSelected(tag, selection)), label: Text(titleKey))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: Hashable>(_ title: S, destination: Destination, tag: V, selection: Binding<V?>) {
        self.init(target: .bound(destination, isSelected(tag, selection)), label: Text(title))
    }
}
extension NavigationLink where Destination == Never {
    nonisolated public init<P: Hashable>(value: P?, @ViewBuilder label: () -> Label) { self.init(target: .value(value), label: label()) }
    nonisolated public init<P: Hashable & Codable>(value: P?, @ViewBuilder label: () -> Label) { self.init(target: .value(value), label: label()) }
    nonisolated public init<P: Hashable>(_ titleKey: LocalizedStringKey, value: P?) where Label == Text { self.init(target: .value(value), label: Text(titleKey)) }
    nonisolated public init<P: Hashable & Codable>(_ titleKey: LocalizedStringKey, value: P?) where Label == Text { self.init(target: .value(value), label: Text(titleKey)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, P: Hashable>(_ title: S, value: P?) where Label == Text { self.init(target: .value(value), label: Text(title)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, P: Hashable & Codable>(_ title: S, value: P?) where Label == Text { self.init(target: .value(value), label: Text(title)) }
}

private enum LinkIndicatorKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
extension EnvironmentValues { public internal(set) var navigationLinkIndicatorVisibility: Visibility { get { self[LinkIndicatorKey.self] } set { self[LinkIndicatorKey.self] = newValue } } }
extension View {
    /// Whether the links in a list have an arrow at their end.
    public func navigationLinkIndicatorVisibility(_ visibility: Visibility) -> some View { environment(\.navigationLinkIndicatorVisibility, visibility) }
}
