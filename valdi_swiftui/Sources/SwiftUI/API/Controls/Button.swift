import Foundation

public struct ButtonRole: Equatable, Sendable {
    let name: String
    public static let destructive = ButtonRole(name: "destructive"), cancel = ButtonRole(name: "cancel")
    /// Ends something without losing it, and ends it by keeping what was done.
    public static let close = ButtonRole(name: "close"), confirm = ButtonRole(name: "confirm")
}

public struct Button<Label: View>: View {
    private let role: ButtonRole?
    private nonisolated(unsafe) let action: @MainActor () -> Void
    private nonisolated(unsafe) let label: Label
    /// Of a button that a style makes out of the one that it is given.
    private nonisolated(unsafe) var given: PrimitiveButtonStyleConfiguration?
    @Environment(\.afterButton) private var afterButton
    @Environment(\.menuActionDismissBehavior) private var dismissBehavior

    @preconcurrency nonisolated public init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {
        self.role = role
        self.action = action
        self.label = label()
    }
    @preconcurrency nonisolated public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) { self.init(role: nil, action: action, label: label) }

    @MainActor @preconcurrency public var body: some View {
        ButtonBody(configuration: given ?? PrimitiveButtonStyleConfiguration(role: role, label: .init(view: AnyView(label))) { _ in
            action()
            if dismissBehavior != .disabled { afterButton() }
        })
    }
}
extension Button where Label == PrimitiveButtonStyleConfiguration.Label {
    nonisolated public init(_ configuration: PrimitiveButtonStyleConfiguration) {
        self.init(role: configuration.role, action: {}) { configuration.label }
        given = configuration
    }
}
extension Button where Label == Text {
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, action: @escaping @MainActor () -> Void) { self.init(titleKey, role: nil, action: action) }
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { Text(titleKey) }
    }
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, action: @escaping @MainActor () -> Void) { self.init(title, role: nil, action: action) }
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { Text(title) }
    }
}
extension Button where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, action: @escaping @MainActor () -> Void) { self.init(titleKey, systemImage: systemImage, role: nil, action: action) }
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, action: @escaping @MainActor () -> Void) { self.init(title, systemImage: systemImage, role: nil, action: action) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, systemImage: systemImage) }
    }
}
extension Button where Label == DefaultButtonLabel {
    @preconcurrency nonisolated public init(role: ButtonRole, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { DefaultButtonLabel(role: role) } }
}
/// What a button that has only a role says: a symbol in a bar, a word anywhere else.
public struct DefaultButtonLabel: View {
    let role: ButtonRole
    @Environment(\.locale) private var locale
    @Environment(\.isInBar) private var isInBar
    nonisolated init(role: ButtonRole) { self.role = role }
    @MainActor @preconcurrency public var body: some View {
        let (chinese, english, symbol) = switch role {
        case .destructive: ("删除", "Delete", "trash")
        case .close: ("关闭", "Close", "xmark")
        case .confirm: ("完成", "Done", "checkmark")
        default: ("取消", "Cancel", "xmark")
        }
        let label = Label(locale.identifier.hasPrefix("zh") ? chinese : english, systemImage: symbol)
        if isInBar { label.labelStyle(.iconOnly) } else { label.labelStyle(.titleOnly) }
    }
}
private enum IsInBarKey: EnvironmentKey { static let defaultValue = false }
private enum IsInMiddleOfBarKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Whether a view is in the bar of a page.
    var isInBar: Bool { get { self[IsInBarKey.self] } set { self[IsInBarKey.self] = newValue } }
    /// Whether it stands there in place of the title, where nothing gives it a pane of glass.
    var isInMiddleOfBar: Bool { get { self[IsInMiddleOfBarKey.self] } set { self[IsInMiddleOfBarKey.self] = newValue } }
}

/// A button in the style around it.
struct ButtonBody: View {
    let configuration: PrimitiveButtonStyleConfiguration
    @Environment(\.buttonStyle) private var style
    var body: some View { styled(style) }
    private func styled<S: PrimitiveButtonStyle>(_ style: S) -> AnyView {
        AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(ButtonStyleKey.self).modifier(EnsureButton(label: configuration.label.view)).focusableControl().modifier(ShortcutTarget(press: configuration.trigger)))
    }
}
/// A style that hears the touch by itself makes a button all the same, to a screen reader and a test.
private struct EnsureButton: PrimitiveModifier {
    let label: AnyView
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { EnsureButtonItem(self, inner, node) }
}
@MainActor private final class EnsureButtonItem: ModifierItem<EnsureButton> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let first = pass.elements.count
        inner.render(frame, proposal, &pass)
        func hasButton(_ elements: some Sequence<Element>) -> Bool {
            elements.contains { $0.attributes["accessibilityCategory"].map { $0 != .string("view") && $0 != .string("image") } ?? false || hasButton($0.children) }
        }
        guard !hasButton(pass.elements[first...]) else { return }
        let inside = Array(pass.elements[first...])
        pass.elements.removeSubrange(first...)
        let name = plainText(of: modifier.label, in: node.environment)?.text ?? inside.lazy.compactMap(\.controlName).first
        pass.add(elementID("button"), "view", frame, ["accessibilityCategory": .string("button"), "accessibilityLabel": name.map { .string($0) } ?? .string(""), "accessibilityStateDisabled": .bool(!node.environment.isEnabled)]) { button in
            button.elements = inside.map { element in
                var element = element
                if case .number(let x)? = element.attributes["left"] { element.attributes["left"] = .number(x - Double(frame.minX)) }
                if case .number(let y)? = element.attributes["top"] { element.attributes["top"] = .number(y - Double(frame.minY)) }
                return element
            }
        }
    }
}

// MARK: Styles of an app

/// Draws a button; the button itself hears the touch.
@MainActor @preconcurrency public protocol ButtonStyle {
    associatedtype Body: View
    typealias Configuration = ButtonStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct ButtonStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    public let role: ButtonRole?
    public let label: Label
    public let isPressed: Bool
}
/// Draws a button and says when it does what it is for.
@MainActor @preconcurrency public protocol PrimitiveButtonStyle {
    associatedtype Body: View
    typealias Configuration = PrimitiveButtonStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct PrimitiveButtonStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    public let role: ButtonRole?
    public let label: Label
    /// What a tap does; a menu opens where it was. A menu that does something else after a tap opens after a long touch.
    let tapped: Element.Handler
    var held: Element.Handler?
    init(role: ButtonRole?, label: Label, held: Element.Handler? = nil, tapped: @escaping Element.Handler) {
        (self.role, self.label, self.held, self.tapped) = (role, label, held, tapped)
    }
    public func trigger() { MainActor.assumeIsolated { tapped(ElementEvent.handled ?? ElementEvent(json: "[{}]")) } }
}

enum ButtonStyleKey: StyleKey { typealias Style = any PrimitiveButtonStyle; static var defaultValue: StyleChain<any PrimitiveButtonStyle> { StyleChain(DefaultButtonStyle()) } }
extension EnvironmentValues { var buttonStyle: any PrimitiveButtonStyle { get { self[ButtonStyleKey.self].style } set { self[ButtonStyleKey.self] = StyleChain(newValue) } } }
extension View {
    nonisolated public func buttonStyle<S: ButtonStyle>(_ style: S) -> some View { styled(ButtonStyleKey.self, PressedButtonStyle(style: UncheckedBox(style))) }
    nonisolated public func buttonStyle<S: PrimitiveButtonStyle>(_ style: S) -> some View { styled(ButtonStyleKey.self, style) }
}
private struct PressedButtonStyle<S: ButtonStyle>: PrimitiveButtonStyle {
    let style: UncheckedBox<S>
    nonisolated init(style: UncheckedBox<S>) { self.style = style }
    func makeBody(configuration: Configuration) -> some View { PressedButton(configuration: configuration, style: style.value) }
}

/// Hears the touch, and shows the button pressed while it lasts.
struct PressedButton<S: ButtonStyle>: View {
    let configuration: PrimitiveButtonStyleConfiguration
    let style: S
    @State private var isPressed = false
    @State private var repeating = Repeating()
    @Environment(\.buttonRepeatBehavior) private var repeatBehavior
    @Environment(\.repeatingChanged) private var repeatingChanged
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        let _ = repeating.take(isEnabled && repeatBehavior == .enabled, configuration.trigger, repeatingChanged)
        let label = ButtonStyleConfiguration.Label(view: AnyView(configuration.label))
        StyledControl.erased(style) { $0.makeBody(configuration: ButtonStyleConfiguration(role: configuration.role, label: label, isPressed: isPressed)) }.environment(\.isPressed, isPressed)
            .modifier(GestureModifier {
                var handlers: [String: Element.Handler] = [
                    "onTap": { event in if !repeating.takeTap() { configuration.tapped(event) } },
                    "onTouch": { event in
                        let pressed = event.state != 2
                        if pressed != isPressed { withAnimation(.easeOut(duration: pressed ? 0.05 : 0.2)) { isPressed = pressed } }
                        if event.state == 0 { repeating.begin() } else if event.state == 2 { repeating.end() }
                    },
                ]
                if let held = configuration.held { handlers["onLongPress"] = { if $0.state == 0 { held($0) } } }
                return handlers
            }).accessibility(["accessibilityCategory": .string("button")]).onDisappear { repeating.end() }
    }
}
/// Does what a held button is for again and again: what that is now, not what it was when the touch began, and no longer than
/// the button can be used.
@MainActor private final class Repeating {
    private var action: () -> Void = {}, changed: (Bool) -> Void = { _ in }
    private var mayRepeat = false, isOn = false, hasRepeated = false
    private var task: Task<Void, Never>?
    nonisolated init() {}

    func take(_ mayRepeat: Bool, _ action: @escaping () -> Void, _ changed: @escaping (Bool) -> Void) {
        (self.mayRepeat, self.action, self.changed) = (mayRepeat, action, changed)
        if !mayRepeat { stop() }
    }
    func begin() {
        end()
        hasRepeated = false
        guard mayRepeat else { return }
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            while !Task.isCancelled, let self {
                self.step()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
    private func step() {
        if !isOn {
            (isOn, hasRepeated) = (true, true)
            changed(true)
        }
        action()
    }
    private func stop() {
        task?.cancel()
        // The tap that ends a touch does not come to a button that is out of use.
        (task, hasRepeated) = (nil, false)
    }
    func end() {
        let repeated = hasRepeated
        stop()
        hasRepeated = repeated
        guard isOn else { return }
        isOn = false
        changed(false)
    }
    /// Whether a tap is only the end of a touch that has done something already.
    func takeTap() -> Bool {
        defer { hasRepeated = false }
        return hasRepeated
    }
}
private enum RepeatingChangedKey: EnvironmentKey { static var defaultValue: (Bool) -> Void { { _ in } } }
extension EnvironmentValues {
    /// Told when a button that is held begins to repeat, and when it is let go.
    var repeatingChanged: (Bool) -> Void { get { self[RepeatingChangedKey.self] } set { self[RepeatingChangedKey.self] = newValue } }
}

// MARK: Behavior

/// Whether a button that is held goes on doing what it is for.
public struct ButtonRepeatBehavior: Hashable, Sendable {
    private let number: Int
    public static let automatic = ButtonRepeatBehavior(number: 0), enabled = ButtonRepeatBehavior(number: 1), disabled = ButtonRepeatBehavior(number: 2)
}
private enum RepeatKey: EnvironmentKey { static let defaultValue = ButtonRepeatBehavior.automatic }
extension EnvironmentValues { public internal(set) var buttonRepeatBehavior: ButtonRepeatBehavior { get { self[RepeatKey.self] } set { self[RepeatKey.self] = newValue } } }
extension View { nonisolated public func buttonRepeatBehavior(_ behavior: ButtonRepeatBehavior) -> some View { environment(\.buttonRepeatBehavior, behavior) } }
