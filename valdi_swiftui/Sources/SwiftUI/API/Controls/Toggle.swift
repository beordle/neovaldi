import Foundation

public struct Toggle<Label: View>: View {
    private nonisolated(unsafe) let configuration: ToggleStyleConfiguration
    @Environment(\.toggleStyle) private var style
    @Environment(\.isInMenu) private var isInMenu
    nonisolated private init(_ isOn: [Binding<Bool>], _ label: Label) {
        // On while all of them are; a tap makes them the same.
        let isMixed = isOn.contains { $0.wrappedValue } && isOn.contains { !$0.wrappedValue }
        let all = Binding(get: { isOn.allSatisfy(\.wrappedValue) }, set: { new in isOn.forEach { $0.wrappedValue = new } })
        configuration = ToggleStyleConfiguration(label: .init(view: AnyView(label)), isMixed: isMixed, isOn: isOn.count == 1 ? isOn[0] : all)
    }
    @MainActor @preconcurrency public var body: some View {
        // In a menu it is a row of the menu, whatever the style around it.
        let style: any ToggleStyle = isInMenu ? DefaultToggleStyle() : style
        Named(configuration.label) { name in styled(style, name) }
    }
    private func styled<S: ToggleStyle>(_ style: S, _ name: String?) -> AnyView {
        var configuration = configuration
        configuration.name = name
        return AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(ToggleStyleKey.self)
            .environment(\.keyboardShortcut, nil).focusableControl().modifier(ShortcutTarget { configuration.isOn.toggle() }))
    }
}
extension Toggle {
    nonisolated public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) { self.init([isOn], label()) }
    nonisolated public init<C: RandomAccessCollection>(sources: C, isOn: KeyPath<C.Element, Binding<Bool>>, @ViewBuilder label: () -> Label) { self.init(sources.map { $0[keyPath: isOn] }, label()) }
}
extension Toggle where Label == ToggleStyleConfiguration.Label {
    nonisolated public init(_ configuration: ToggleStyleConfiguration) { self.configuration = configuration }
}
extension Toggle where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, isOn: Binding<Bool>) { self.init([isOn], Text(titleKey)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, isOn: Binding<Bool>) { self.init([isOn], Text(title)) }
    nonisolated public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, sources: C, isOn: KeyPath<C.Element, Binding<Bool>>) { self.init(sources.map { $0[keyPath: isOn] }, Text(titleKey)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, sources: C, isOn: KeyPath<C.Element, Binding<Bool>>) { self.init(sources.map { $0[keyPath: isOn] }, Text(title)) }
}
extension Toggle where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>) { self.init([isOn], SwiftUI.Label(titleKey, systemImage: systemImage)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, isOn: Binding<Bool>) { self.init([isOn], SwiftUI.Label(title, systemImage: systemImage)) }
    nonisolated public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, systemImage: String, sources: C, isOn: KeyPath<C.Element, Binding<Bool>>) {
        self.init(sources.map { $0[keyPath: isOn] }, SwiftUI.Label(titleKey, systemImage: systemImage))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, systemImage: String, sources: C, isOn: KeyPath<C.Element, Binding<Bool>>) {
        self.init(sources.map { $0[keyPath: isOn] }, SwiftUI.Label(title, systemImage: systemImage))
    }
}

@MainActor @preconcurrency public protocol ToggleStyle {
    associatedtype Body: View
    typealias Configuration = ToggleStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct ToggleStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    public let label: Label
    @Binding public var isOn: Bool
    /// Whether it stands for several values that are not the same.
    public var isMixed: Bool
    var name: String?
    init(label: Label, isMixed: Bool, isOn: Binding<Bool>) { (self.label, self.isMixed, _isOn) = (label, isMixed, isOn) }
}
private enum ToggleStyleKey: StyleKey { typealias Style = any ToggleStyle; static var defaultValue: StyleChain<any ToggleStyle> { StyleChain(DefaultToggleStyle()) } }
extension EnvironmentValues { fileprivate var toggleStyle: any ToggleStyle { self[ToggleStyleKey.self].style } }
extension View { nonisolated public func toggleStyle<S: ToggleStyle>(_ style: S) -> some View { styled(ToggleStyleKey.self, style) } }

/// A switch, and in a menu a row that is marked while it is on.
public struct DefaultToggleStyle: ToggleStyle {
    @Environment(\.isInMenu) private var isInMenu
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        if isInMenu {
            Button { configuration.isOn.toggle() } label: { MenuCheckRow(isOn: configuration.isOn, label: configuration.label) }
                .accessibility(["accessibilityStateSelected": .bool(configuration.isOn), "accessibilityLabel": .string(configuration.name ?? "")])
        } else { Switch(configuration: configuration, color: nil) }
    }
}
public struct SwitchToggleStyle: ToggleStyle {
    private let color: Color?
    nonisolated public init() { color = nil }
    nonisolated public init(tint: Color) { color = tint }
    public func makeBody(configuration: Configuration) -> some View { Switch(configuration: configuration, color: color) }
}
/// A button that is filled while it is on.
public struct ButtonToggleStyle: ToggleStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { ToggledButton(configuration: configuration) }
    private struct ToggledButton: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            let isOn = configuration.isOn
            Button { configuration.isOn.toggle() } label: {
                configuration.label.foregroundStyle(!isEnabled ? AnyShapeStyle(Color.tertiary) : isOn ? AnyShapeStyle(Color.white) : AnyShapeStyle(TintShapeStyle()))
                    .modifier(ButtonFace(back: !isOn ? AnyShapeStyle(Color.clear) : isEnabled ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.faintFill)))
            }.buttonStyle(ToggledButtonStyle()).accessibility(["accessibilityStateSelected": .bool(isOn)])
        }
    }
    private struct ToggledButtonStyle: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.6 : 1) } }
}
extension ToggleStyle where Self == DefaultToggleStyle { @MainActor @preconcurrency public static var automatic: DefaultToggleStyle { DefaultToggleStyle() } }
extension ToggleStyle where Self == SwitchToggleStyle { nonisolated public static var `switch`: SwitchToggleStyle { SwitchToggleStyle() } }
extension ToggleStyle where Self == ButtonToggleStyle { nonisolated public static var button: ButtonToggleStyle { ButtonToggleStyle() } }

private struct Switch: View {
    let configuration: ToggleStyleConfiguration
    let color: Color?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.tint) private var tint
    @Environment(\.isInForm) private var isInForm
    @State private var isPressed = false
    /// In a row it goes a little into the room around what the row shows.
    var body: some View { LabeledControl(label: configuration.label) { knob.padding(.vertical, isInForm ? -4 : 0).padding(.trailing, isInForm ? -2 : 0) } }
    private var knob: some View {
        let isOn = configuration.isOn
        return ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule().fill(isOn ? color.map { AnyShapeStyle($0) } ?? tint ?? AnyShapeStyle(Color.green) : AnyShapeStyle(Color.tertiary))
            // Under the finger it grows past the track.
            Capsule().fill(Color.white).shadow(color: Color(white: 0, opacity: isPressed ? 0.18 : 0), radius: 6, y: 2).frame(width: 37, height: 24).padding(2).scaleEffect(isPressed ? 1.25 : 1)
        }
        .frame(width: 63, height: 28)
        .opacity(isEnabled ? 1 : 0.5)
        .modifier(GestureModifier { [
            "onTap": { _ in withAnimation(.snappy(duration: 0.3)) { configuration.isOn.toggle() } },
            "onTouch": { event in
                let pressed = event.state != 2
                if pressed != isPressed { withAnimation(.snappy(duration: 0.2)) { isPressed = pressed } }
            },
        ] })
        .accessibility(["accessibilityCategory": .string("checkbox"), "accessibilityStateSelected": .bool(isOn), "accessibilityLabel": .string(configuration.name ?? "")]
            .merging(configuration.isMixed ? ["accessibilityValue": .string("mixed")] : [:]) { $1 })
    }
}
