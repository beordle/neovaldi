import Foundation

// Every way to say what a tab is called and what it is chosen by. A value stands for one that may be missing where the selection may be.

extension Tab where Value: Hashable, Content: View, Label == DefaultTabLabel {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(Text(titleKey).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(Text(titleResource).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(String(title), Image(systemName: systemImage)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(Text(titleKey).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(Text(titleResource).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(String(title), Image(systemName: systemImage)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(Text(titleResource).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(Text(titleResource).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: ImageResource, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(Text(titleResource).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: ImageResource, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(Text(titleResource).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
}
extension Tab where Value: Hashable, Content: View, Label == DefaultTabLabel {
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, systemImage: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(Text(titleKey).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, systemImage: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(Text(titleResource).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, systemImage: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(String(title), Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, systemImage: String, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(Text(titleKey).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, systemImage: String, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(Text(titleResource).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, systemImage: String, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(String(title), Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, image: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, image: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(Text(titleResource).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, image: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, image: String, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, image: String, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(Text(titleResource).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, image: String, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, image: ImageResource, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, image: ImageResource, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(Text(titleResource).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, image: ImageResource, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), nil, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleKey: LocalizedStringKey, image: ImageResource, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, image: ImageResource, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(Text(titleResource).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, image: ImageResource, value: T, role: TabRole?, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(Value(value), role, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
}
extension Tab where Value == Never, Content: View, Label == DefaultTabLabel {
    public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(Text(titleKey).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(Text(titleResource).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(String(title), Image(systemName: systemImage)), content())
    }
    public init(_ titleKey: LocalizedStringKey, systemImage: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(Text(titleKey).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, systemImage: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(Text(titleResource).text, Image(systemName: systemImage)), content())
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(String(title), Image(systemName: systemImage)), content())
    }
    public init(_ titleKey: LocalizedStringKey, image: String, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: String, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(Text(titleResource).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: String, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    public init(_ titleKey: LocalizedStringKey, image: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(Text(titleResource).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    public init(_ titleKey: LocalizedStringKey, image: ImageResource, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: ImageResource, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(Text(titleResource).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
    public init(_ titleKey: LocalizedStringKey, image: ImageResource, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: ImageResource, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(Text(titleResource).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
}
extension Tab where Value: Hashable, Content: View, Label: View {
    nonisolated public init(value: Value, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.init(value, nil, label(), content()) }
    nonisolated public init(value: Value, role: TabRole?, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.init(value, role, label(), content()) }
    @_disfavoredOverload
    nonisolated public init<V: Hashable>(value: V, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) where Value == V? { self.init(Value(value), nil, label(), content()) }
    @_disfavoredOverload
    nonisolated public init<V: Hashable>(value: V, role: TabRole?, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) where Value == V? { self.init(Value(value), role, label(), content()) }
}
extension Tab where Value: Hashable, Content: View, Label == EmptyView {
    nonisolated public init(value: Value, @ViewBuilder content: () -> Content) { self.init(value, nil, EmptyView(), content()) }
    @_disfavoredOverload
    nonisolated public init<V: Hashable>(value: V, @ViewBuilder content: () -> Content) where Value == V? { self.init(Value(value), nil, EmptyView(), content()) }
}
extension Tab where Value: Hashable, Content: View, Label == DefaultTabLabel {
    /// What a tab with this role does names it.
    nonisolated public init(value: Value, role: TabRole?, @ViewBuilder content: () -> Content) { self.init(value, role, DefaultTabLabel(role: role), content()) }
    @_disfavoredOverload
    nonisolated public init<V: Hashable>(value: V, role: TabRole?, @ViewBuilder content: () -> Content) where Value == V? { self.init(Value(value), role, DefaultTabLabel(role: role), content()) }
}
extension Tab where Value == Never, Content: View, Label: View {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.init(nil, nil, label(), content()) }
    public init(role: TabRole?, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.init(nil, role, label(), content()) }
}
extension Tab where Value == Never, Content: View, Label == EmptyView {
    public init(@ViewBuilder content: () -> Content) { self.init(nil, nil, EmptyView(), content()) }
}
extension Tab where Value == Never, Content: View, Label == DefaultTabLabel {
    public init(role: TabRole?, @ViewBuilder content: () -> Content) { self.init(nil, role, DefaultTabLabel(role: role), content()) }
}

extension TabSection where Header == Text, Content: TabContent, Footer == EmptyView, SelectionValue == Content.TabValue {
    @MainActor public init(_ titleKey: LocalizedStringKey, @TabContentBuilder<SelectionValue> content: () -> Content) { self.init(Text(titleKey), content()) }
    @_disfavoredOverload
    @MainActor public init<V: Hashable>(_ titleKey: LocalizedStringKey, @TabContentBuilder<V?> content: () -> Content) where SelectionValue == V? { self.init(Text(titleKey), content()) }
    @_disfavoredOverload
    @MainActor public init(_ titleResource: LocalizedStringResource, @TabContentBuilder<SelectionValue> content: () -> Content) { self.init(Text(titleResource), content()) }
    @_disfavoredOverload
    @MainActor public init<V: Hashable>(_ titleResource: LocalizedStringResource, @TabContentBuilder<V?> content: () -> Content) where SelectionValue == V? { self.init(Text(titleResource), content()) }
    @_disfavoredOverload
    @MainActor public init<S: StringProtocol>(_ title: S, @TabContentBuilder<SelectionValue> content: () -> Content) { self.init(Text(title), content()) }
    @_disfavoredOverload
    @MainActor public init<V: Hashable, S: StringProtocol>(_ title: S, @TabContentBuilder<V?> content: () -> Content) where SelectionValue == V? { self.init(Text(title), content()) }
}
extension TabSection where Header: View, Content: TabContent, Footer == EmptyView, SelectionValue == Content.TabValue {
    @MainActor public init(@TabContentBuilder<SelectionValue> content: () -> Content, @ViewBuilder header: () -> Header) { self.init(header(), content()) }
    @_disfavoredOverload
    @MainActor public init<V: Hashable>(@TabContentBuilder<V?> content: () -> Content, @ViewBuilder header: () -> Header) where SelectionValue == V? { self.init(header(), content()) }
}
extension TabSection where Header == EmptyView, Content: TabContent, Footer == EmptyView, SelectionValue == Content.TabValue {
    @MainActor public init(@TabContentBuilder<SelectionValue> content: () -> Content) { self.init(EmptyView(), content()) }
    @_disfavoredOverload
    @MainActor public init<V: Hashable>(@TabContentBuilder<V?> content: () -> Content) where SelectionValue == V? { self.init(EmptyView(), content()) }
}
