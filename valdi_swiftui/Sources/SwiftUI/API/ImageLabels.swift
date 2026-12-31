import UIKit

// Titles beside a picture of the app's own. The title alone is read.

extension Label where Title == Text, Icon == Image {
    nonisolated public init(_ titleKey: LocalizedStringKey, image name: String) { self.init { Text(titleKey) } icon: { Image(decorative: name) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image name: String) { self.init { Text(title) } icon: { Image(decorative: name) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, image resource: ImageResource) { self.init { Text(titleKey) } icon: { Image(decorative: resource._name, bundle: resource._bundle) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image resource: ImageResource) { self.init { Text(title) } icon: { Image(decorative: resource._name, bundle: resource._bundle) } }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image name: String) { self.init { Text(titleResource) } icon: { Image(decorative: name) } }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image resource: ImageResource) { self.init { Text(titleResource) } icon: { Image(decorative: resource._name, bundle: resource._bundle) } }
}
extension Button where Label == SwiftUI.Label<Text, Image> {
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, action: @escaping @MainActor () -> Void) {
        self.init(role: nil, action: action) { SwiftUI.Label(titleKey, image: image) }
    }
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, action: @escaping @MainActor () -> Void) {
        self.init(role: nil, action: action) { SwiftUI.Label(title, image: image) }
    }
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(titleKey, image: image) }
    }
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, image: image) }
    }
}
extension Toggle where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, isOn: Binding<Bool>) { self.init(isOn: isOn) { SwiftUI.Label(titleKey, image: image) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, isOn: Binding<Bool>) { self.init(isOn: isOn) { SwiftUI.Label(title, image: image) } }
    nonisolated public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, image: ImageResource, sources: C, isOn: KeyPath<C.Element, Binding<Bool>>) {
        self.init(sources: sources, isOn: isOn) { SwiftUI.Label(titleKey, image: image) }
    }
    @_disfavoredOverload
    nonisolated public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, image: ImageResource, sources: C, isOn: KeyPath<C.Element, Binding<Bool>>) {
        self.init(sources: sources, isOn: isOn) { SwiftUI.Label(title, image: image) }
    }
}
extension Menu where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, @ViewBuilder content: () -> Content) { self.init(content: content) { SwiftUI.Label(titleKey, image: image) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, @ViewBuilder content: () -> Content) { self.init(content: content) { SwiftUI.Label(title, image: image) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { SwiftUI.Label(titleKey, image: image) }, primaryAction: primaryAction)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { SwiftUI.Label(title, image: image) }, primaryAction: primaryAction)
    }
}
extension Picker where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(titleKey, image: image) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUI.Label(title, image: image) }
    }
}
extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    nonisolated public init(_ titleKey: LocalizedStringKey, image name: String, description: Text? = nil) { self.init { SwiftUI.Label(titleKey, image: name) } description: { description } actions: { EmptyView() } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image name: String, description: Text? = nil) { self.init { SwiftUI.Label(title, image: name) } description: { description } actions: { EmptyView() } }
}
extension Tab where Value: Hashable, Content: View, Label == DefaultTabLabel {
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, value: Value, @ViewBuilder content: () -> Content) {
        self.init(value, nil, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value, role, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
}
extension Tab where Value == Never, Content: View, Label == DefaultTabLabel {
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(String(title), Image(decorative: image)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, @ViewBuilder content: () -> Content) {
        self.init(nil, nil, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: ImageResource, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(Text(titleKey).text, Image(decorative: image._name, bundle: image._bundle)), content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: ImageResource, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(nil, role, DefaultTabLabel(String(title), Image(decorative: image._name, bundle: image._bundle)), content())
    }
}
