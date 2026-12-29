import Foundation

// MARK: Button

public struct ButtonRole: Equatable, Sendable {
    let name: String
    public static let destructive = ButtonRole(name: "destructive"), cancel = ButtonRole(name: "cancel")
}

@MainActor @preconcurrency public protocol ButtonStyle {
    associatedtype Body: View
    typealias Configuration = ButtonStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct ButtonStyleConfiguration {
    public struct Label: View {
        let view: AnyView
        public var body: some View { view }
    }
    public let role: ButtonRole?
    public let label: Label
    public let isPressed: Bool
}

private enum ButtonStyleKey: EnvironmentKey { static var defaultValue: any ButtonStyle { MainActor.assumeIsolated { UncheckedBox(DefaultButtonStyle()) }.value } }
extension EnvironmentValues { var buttonStyle: any ButtonStyle { get { self[ButtonStyleKey.self] } set { self[ButtonStyleKey.self] = newValue } } }

public struct Button<Label: View>: View {
    let role: ButtonRole?
    nonisolated(unsafe) let action: () -> Void
    nonisolated(unsafe) let label: Label
    @Environment(\.buttonStyle) private var style
    @Environment(\.afterButton) private var afterButton
    @State private var isPressed = false

    nonisolated public init(role: ButtonRole? = nil, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.role = role
        self.action = action
        self.label = label()
    }
    public var body: some View {
        styled(style).modifier(GestureModifier { [
            "onTap": { _ in action(); afterButton() },
            "onTouch": { event in
                let pressed = event.state != 2
                if pressed != isPressed { withAnimation(.easeOut(duration: pressed ? 0.05 : 0.2)) { isPressed = pressed } }
            },
        ] }).accessibility(["accessibilityCategory": .string("button")])
    }
    private func styled<S: ButtonStyle>(_ style: S) -> AnyView {
        AnyView(style.makeBody(configuration: ButtonStyleConfiguration(role: role, label: .init(view: AnyView(label)), isPressed: isPressed)).environment(\.isPressed, isPressed))
    }
}
extension Button where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(title) }
    }
}
extension View {
    nonisolated public func buttonStyle<S: ButtonStyle>(_ style: S) -> some View { environment(\.buttonStyle, style) }
}

/// The accent, the color of danger, or grey, for what a button writes or is filled with.
private struct RoleStyle: ShapeStyle {
    let role: ButtonRole?
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        if !environment.isEnabled { return Color.tertiary._resolve(in: environment) }
        return role == .destructive ? Color.red._resolve(in: environment) : TintShapeStyle()._resolve(in: environment)
    }
}
public struct DefaultButtonStyle: ButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(RoleStyle(role: configuration.role)).opacity(configuration.isPressed ? 0.4 : 1)
    }
}
public struct PlainButtonStyle: ButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.5 : 1) }
}
public enum ControlSize: CaseIterable, Sendable {
    case mini, small, regular, large, extraLarge
    /// The room around the label of a button.
    var padding: CGSize {
        switch self {
        case .mini, .small: CGSize(width: 10, height: 4)
        case .regular: CGSize(width: 12, height: 7)
        case .large, .extraLarge: CGSize(width: 20, height: 14)
        }
    }
}
private enum ControlSizeKey: EnvironmentKey { static let defaultValue = ControlSize.regular }
extension EnvironmentValues { public var controlSize: ControlSize { get { self[ControlSizeKey.self] } set { self[ControlSizeKey.self] = newValue } } }
extension View { nonisolated public func controlSize(_ controlSize: ControlSize) -> some View { environment(\.controlSize, controlSize) } }
private struct ControlPadding: ViewModifier {
    @Environment(\.controlSize) private var size
    nonisolated init() {}
    func body(content: Content) -> some View {
        content.font(size == .mini || size == .small ? .subheadline : .body).padding(.horizontal, size.padding.width).padding(.vertical, size.padding.height)
    }
}

public struct BorderedButtonStyle: ButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(RoleStyle(role: configuration.role)).modifier(ControlPadding())
            .background(Color.fill, in: Capsule()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}
public struct BorderedProminentButtonStyle: ButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        Prominent(configuration: configuration)
    }
    /// White on the color of its role; what cannot be pressed is only a trace of a button.
    private struct Prominent: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            configuration.label.foregroundStyle(isEnabled ? Color.white : Color.tertiary).modifier(ControlPadding())
                .background(isEnabled ? AnyShapeStyle(RoleStyle(role: configuration.role)) : AnyShapeStyle(Color.faintFill), in: Capsule())
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}
public typealias BorderlessButtonStyle = DefaultButtonStyle
extension ButtonStyle where Self == DefaultButtonStyle { nonisolated public static var borderless: BorderlessButtonStyle { DefaultButtonStyle() } }
extension ButtonStyle where Self == DefaultButtonStyle { nonisolated public static var automatic: DefaultButtonStyle { DefaultButtonStyle() } }
extension ButtonStyle where Self == PlainButtonStyle { nonisolated public static var plain: PlainButtonStyle { PlainButtonStyle() } }
extension ButtonStyle where Self == BorderedButtonStyle { nonisolated public static var bordered: BorderedButtonStyle { BorderedButtonStyle() } }
extension ButtonStyle where Self == BorderedProminentButtonStyle { nonisolated public static var borderedProminent: BorderedProminentButtonStyle { BorderedProminentButtonStyle() } }

// MARK: Toggle, Slider, Stepper

/// The text of a control's label, for the part of the control that is touched, beside it.
func spokenText(of label: Any, depth: Int = 0) -> String? {
    if let text = label as? Text { return text.spoken(in: EnvironmentValues()) }
    guard depth < 8 else { return nil }
    let parts: [Any] = (label as? any ManyViews)?.views ?? Mirror(reflecting: label).children.map(\.value)
    let inside = parts.compactMap { spokenText(of: $0, depth: depth + 1) }
    return inside.isEmpty ? nil : inside.joined(separator: ", ")
}

private enum LabelsAreHiddenKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var labelsAreHidden: Bool { get { self[LabelsAreHiddenKey.self] } set { self[LabelsAreHiddenKey.self] = newValue } } }
extension View {
    /// Controls take only their own room; a screen reader still reads what they are called.
    nonisolated public func labelsHidden() -> some View { environment(\.labelsAreHidden, true) }
}

@MainActor @preconcurrency public protocol ToggleStyle {
    associatedtype Body: View
    typealias Configuration = ToggleStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct ToggleStyleConfiguration {
    public struct Label: View { let view: AnyView; public var body: some View { view } }
    public let label: Label
    @Binding public var isOn: Bool
    let name: String?
}
public struct SwitchToggleStyle: ToggleStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Switch(configuration: configuration) }
}
/// A button that is filled while it is on.
public struct ButtonToggleStyle: ToggleStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            configuration.label.foregroundStyle(configuration.isOn ? AnyShapeStyle(Color.white) : AnyShapeStyle(TintShapeStyle())).modifier(ControlPadding())
                .background(configuration.isOn ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.clear), in: Capsule())
        }.buttonStyle(.plain).accessibility(["accessibilityStateSelected": .bool(configuration.isOn)])
    }
}
extension ToggleStyle where Self == SwitchToggleStyle { nonisolated public static var `switch`: SwitchToggleStyle { SwitchToggleStyle() } }
extension ToggleStyle where Self == SwitchToggleStyle { nonisolated public static var automatic: SwitchToggleStyle { SwitchToggleStyle() } }
extension ToggleStyle where Self == ButtonToggleStyle { nonisolated public static var button: ButtonToggleStyle { ButtonToggleStyle() } }
private enum ToggleStyleKey: EnvironmentKey { static var defaultValue: any ToggleStyle { MainActor.assumeIsolated { UncheckedBox(SwitchToggleStyle()) }.value } }
extension EnvironmentValues { var toggleStyle: any ToggleStyle { get { self[ToggleStyleKey.self] } set { self[ToggleStyleKey.self] = newValue } } }
extension View { nonisolated public func toggleStyle<S: ToggleStyle>(_ style: S) -> some View { environment(\.toggleStyle, style) } }

private struct Switch: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.labelsAreHidden) private var labelsAreHidden
    @Environment(\.tint) private var tint
    var body: some View { if labelsAreHidden { knob } else { HStack { configuration.label; Spacer(); knob } } }
    private var knob: some View {
        let isOn = configuration.isOn
        return ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule().fill(isOn ? tint ?? AnyShapeStyle(Color.green) : AnyShapeStyle(Color.fill))
            Circle().fill(Color.white).frame(width: 27, height: 27).padding(2)
        }
        .frame(width: 51, height: 31)
        .opacity(isEnabled ? 1 : 0.5)
        .onTapGesture { withAnimation(.snappy(duration: 0.3)) { configuration.isOn.toggle() } }
        .accessibility(["accessibilityCategory": .string("checkbox"), "accessibilityStateSelected": .bool(isOn), "accessibilityLabel": .string(configuration.name ?? "")])
    }
}

public struct Toggle<Label: View>: View {
    @Binding var isOn: Bool
    nonisolated(unsafe) let label: Label
    @Environment(\.toggleStyle) private var style
    nonisolated public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {
        _isOn = isOn
        self.label = label()
    }
    public var body: some View { styled(style) }
    private func styled<S: ToggleStyle>(_ style: S) -> AnyView {
        AnyView(style.makeBody(configuration: ToggleStyleConfiguration(label: .init(view: AnyView(label)), isOn: $isOn, name: spokenText(of: label))))
    }
}
extension Toggle where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, isOn: Binding<Bool>) { self.init(isOn: isOn) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, isOn: Binding<Bool>) { self.init(isOn: isOn) { Text(title) } }
}

public struct Slider: View {
    private let fraction: Binding<Double>
    private nonisolated(unsafe) let onEditingChanged: (Bool) -> Void
    private nonisolated(unsafe) let label: (any View)?
    @State private var isEditing = false
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, step: V.Stride? = nil,
                                                    onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, step, nil, onEditingChanged)
    }
    /// The label does not show, as on iOS: it is what a screen reader calls the slider.
    nonisolated public init<V: BinaryFloatingPoint, Label: View>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, step: V.Stride? = nil, @ViewBuilder label: () -> Label,
                                                                 onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, step, label(), onEditingChanged)
    }
    nonisolated private init<V: BinaryFloatingPoint>(_ value: Binding<V>, _ bounds: ClosedRange<V>, _ step: V.Stride?, _ label: (any View)?,
                                                     _ onEditingChanged: @escaping (Bool) -> Void) where V.Stride: BinaryFloatingPoint {
        self.label = label
        let low = Double(bounds.lowerBound), span = Double(bounds.upperBound) - low
        self.onEditingChanged = onEditingChanged
        fraction = Binding(get: { span > 0 ? min(max((Double(value.wrappedValue) - low) / span, 0), 1) : 0 }, set: { new in
            var result = low + min(max(new, 0), 1) * span
            if let step = step.map({ Double($0) }), step > 0 { result = min(low + ((result - low) / step).rounded() * step, low + span) }
            value.wrappedValue = V(result)
        })
    }
    public var body: some View {
        GeometryReader { proxy in
            let knob: CGFloat = 28, room = max(proxy.size.width - knob, 1)
            let x = room * CGFloat(fraction.wrappedValue)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.fill).frame(height: 4)
                Capsule().fill(.tint).frame(width: x + knob / 2, height: 4)
                Circle().fill(Color.white).frame(width: knob, height: knob).shadow(color: Color(white: 0, opacity: 0.25), radius: 6, y: 2).offset(x: x)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                if !isEditing { isEditing = true; onEditingChanged(true) }
                fraction.wrappedValue = Double((value.location.x - knob / 2) / room)
            }.onEnded { _ in
                isEditing = false
                onEditingChanged(false)
            })
            // To the engine an input that edits no text is a slider.
            .accessibility(["accessibilityCategory": .string("input"), "accessibilityLabel": .string(label.flatMap { spokenText(of: $0) } ?? ""),
                            "accessibilityValue": .string("\(Int((fraction.wrappedValue * 100).rounded()))%")])
        }
        .frame(height: 28)
    }
}

public struct Stepper<Label: View>: View {
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let increment: (() -> Void)?
    nonisolated(unsafe) let decrement: (() -> Void)?
    nonisolated public init(@ViewBuilder label: () -> Label, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?) {
        self.label = label()
        increment = onIncrement
        decrement = onDecrement
    }
    nonisolated public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label) {
        self.init(label: label, onIncrement: { value.wrappedValue = min(value.wrappedValue.advanced(by: step), bounds.upperBound) },
                  onDecrement: { value.wrappedValue = max(value.wrappedValue.advanced(by: -step), bounds.lowerBound) })
    }
    @Environment(\.labelsAreHidden) private var labelsAreHidden
    public var body: some View { if labelsAreHidden { buttons } else { HStack { label; Spacer(); buttons } } }
    private var buttons: some View {
            HStack(spacing: 0) {
                Button { decrement?() } label: { Text(verbatim: "−").frame(width: 46, height: 32) }.disabled(decrement == nil)
                Rectangle().fill(Color.separator).frame(width: 1, height: 18)
                Button { increment?() } label: { Text(verbatim: "+").frame(width: 46, height: 32) }.disabled(increment == nil)
            }
            .buttonStyle(.plain)
            .background(Color.fill, in: RoundedRectangle(cornerRadius: 8))
    }
}
extension Stepper where Label == Text {
    nonisolated public init<V: Strideable>(_ titleKey: LocalizedStringKey, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1) {
        self.init(value: value, in: bounds, step: step) { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: Strideable>(_ title: S, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1) {
        self.init(value: value, in: bounds, step: step) { Text(title) }
    }
}

// MARK: Text input

public struct TextField<Label: View>: View {
    private let title: String
    private let text: Binding<String>
    private nonisolated(unsafe) let ended: (() -> Void)?
    nonisolated init(title: String, text: Binding<String>, ended: (() -> Void)? = nil) {
        self.title = title
        self.text = text
        self.ended = ended
    }
    public var body: some View { StyledField(title: title, text: text, ended: ended) }
}
extension TextField where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text? = nil) { self.init(title: prompt?.text ?? Text(titleKey).text, text: text) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text? = nil) { self.init(title: prompt?.text ?? String(title), text: text) }
    /// What is typed becomes the value when the field is left or its return key is used, if it says one.
    public init<F: ParseableFormatStyle>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where F.FormatOutput == String {
        self.init(formatted: prompt?.text ?? Text(titleKey).text, value, format)
    }
    @_disfavoredOverload
    public init<S: StringProtocol, F: ParseableFormatStyle>(_ title: S, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where F.FormatOutput == String {
        self.init(formatted: prompt?.text ?? String(title), value, format)
    }
    private init<F: ParseableFormatStyle>(formatted title: String, _ value: Binding<F.FormatInput>, _ format: F) where F.FormatOutput == String {
        let draft = Draft()
        self.init(title: title, text: Binding(get: { draft.text ?? format.format(value.wrappedValue) }, set: { draft.text = $0 }), ended: {
            if let text = draft.text, let new = try? format.parseStrategy.parse(text) { value.wrappedValue = new }
            draft.text = nil
        })
    }
}
/// What was typed and is no value yet.
private final class Draft { var text: String? }

/// A text field that shows dots.
public struct SecureField<Label: View>: View {
    private let title: String
    private let text: Binding<String>
    public var body: some View { StyledField(title: title, text: text, isSecure: true) }
}
extension SecureField where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text? = nil) {
        title = prompt?.text ?? Text(titleKey).text
        self.text = text
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text? = nil) {
        self.title = prompt?.text ?? String(title)
        self.text = text
    }
}

private struct StyledField: View {
    let title: String
    let text: Binding<String>
    var ended: (() -> Void)?
    var isSecure = false
    @Environment(\.submit) private var submit
    @Environment(\.fieldHasBorder) private var hasBorder
    @Environment(\.textCapitalization) private var capitalization
    var body: some View {
        let text = capitalization == .characters ? Binding(get: { text.wrappedValue }, set: { text.wrappedValue = $0.uppercased() }) : text
        let field = _TextFieldCore(title: title, text: text, value: text.wrappedValue, isSecure: isSecure, submit: submit, ended: ended)
        if hasBorder {
            field.padding(.horizontal, 8).padding(.vertical, 7).background(Color.background, in: RoundedRectangle(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.separator, lineWidth: 0.5).allowsHitTesting(false) }
        } else { field }
    }
}
public protocol TextFieldStyle { var _hasBorder: Bool { get } }
public struct PlainTextFieldStyle: TextFieldStyle { nonisolated public init() {}; public var _hasBorder: Bool { false } }
public struct RoundedBorderTextFieldStyle: TextFieldStyle { nonisolated public init() {}; public var _hasBorder: Bool { true } }
extension TextFieldStyle where Self == PlainTextFieldStyle { nonisolated public static var plain: PlainTextFieldStyle { PlainTextFieldStyle() } }
extension TextFieldStyle where Self == PlainTextFieldStyle { nonisolated public static var automatic: PlainTextFieldStyle { PlainTextFieldStyle() } }
extension TextFieldStyle where Self == RoundedBorderTextFieldStyle { nonisolated public static var roundedBorder: RoundedBorderTextFieldStyle { RoundedBorderTextFieldStyle() } }

/// What a keyboard writes in capitals. The engine's keyboards begin without any.
public struct TextInputAutocapitalization: Equatable, Sendable {
    let isAll: Bool
    public static var never: TextInputAutocapitalization { TextInputAutocapitalization(isAll: false) }
    public static var characters: TextInputAutocapitalization { TextInputAutocapitalization(isAll: true) }
}
private enum FieldHasBorderKey: EnvironmentKey { static let defaultValue = false }
private enum CapitalizationKey: EnvironmentKey { static let defaultValue: TextInputAutocapitalization? = nil }
private enum CorrectionKey: EnvironmentKey { static let defaultValue = false }
private enum ContentTypeKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
    fileprivate var fieldHasBorder: Bool { get { self[FieldHasBorderKey.self] } set { self[FieldHasBorderKey.self] = newValue } }
    fileprivate var textCapitalization: TextInputAutocapitalization? { get { self[CapitalizationKey.self] } set { self[CapitalizationKey.self] = newValue } }
    public var autocorrectionDisabled: Bool { get { self[CorrectionKey.self] } set { self[CorrectionKey.self] = newValue } }
    /// The engine's name for what is typed, which chooses the keyboard.
    var fieldContentType: String? { get { self[ContentTypeKey.self] } set { self[ContentTypeKey.self] = newValue } }
}
extension View {
    nonisolated public func textFieldStyle<S: TextFieldStyle>(_ style: S) -> some View { environment(\.fieldHasBorder, style._hasBorder) }
    nonisolated public func textInputAutocapitalization(_ autocapitalization: TextInputAutocapitalization?) -> some View { environment(\.textCapitalization, autocapitalization) }
    nonisolated public func autocorrectionDisabled(_ disable: Bool = true) -> some View { environment(\.autocorrectionDisabled, disable) }
    /// For the module that has the names of keyboards.
    nonisolated public func _keyboard(_ contentType: String?) -> some View { environment(\.fieldContentType, contentType) }
}
private enum SubmitKey: EnvironmentKey { static var defaultValue: () -> Void { {} } }
extension EnvironmentValues { var submit: () -> Void { get { self[SubmitKey.self] } set { self[SubmitKey.self] = newValue } } }
public struct SubmitTriggers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let text = SubmitTriggers(rawValue: 1), search = SubmitTriggers(rawValue: 2)
}
extension View {
    nonisolated public func onSubmit(of triggers: SubmitTriggers = .text, _ action: @escaping () -> Void) -> some View { environment(\.submit, action) }
}

/// What the return key of a keyboard on the screen says.
public struct SubmitLabel: Sendable {
    let rawValue: String
    public static let done = SubmitLabel(rawValue: "done"), go = SubmitLabel(rawValue: "go"), send = SubmitLabel(rawValue: "send"), join = SubmitLabel(rawValue: "join")
    public static let search = SubmitLabel(rawValue: "search"), next = SubmitLabel(rawValue: "next"), `continue` = SubmitLabel(rawValue: "continue"), `return` = SubmitLabel(rawValue: "return")
}
private enum SubmitLabelKey: EnvironmentKey { static let defaultValue = SubmitLabel.return }
extension EnvironmentValues { var submitLabel: SubmitLabel { get { self[SubmitLabelKey.self] } set { self[SubmitLabelKey.self] = newValue } } }
extension View { nonisolated public func submitLabel(_ submitLabel: SubmitLabel) -> some View { environment(\.submitLabel, submitLabel) } }

struct _TextFieldCore: View {
    let title: String
    let text: Binding<String>
    let value: String
    let isSecure: Bool
    let submit: () -> Void
    let ended: (() -> Void)?
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { TextFieldItem($0) } }
}
@MainActor private final class TextFieldItem: LayoutItem {
    private unowned let node: LeafNode<_TextFieldCore>
    init(_ node: LeafNode<_TextFieldCore>) {
        self.node = node
        super.init(node.graph)
    }
    private var font: String { (node.environment.font ?? .body).settled(in: node.environment).attribute }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let line = graph.backend.measureText(node.view.title.isEmpty ? " " : node.view.title, font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size
        return CGSize(width: proposal.width.map { max($0, 0) } ?? line.width, height: line.height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let environment = node.environment, view = node.view
        var attributes: [String: AttributeValue] = [
            "value": .string(view.value), "placeholder": .string(view.title), "accessibilityLabel": .string(view.title), "font": .string(font),
            "color": .string(ForegroundStyle()._resolve(in: environment).paint.color.css),
            "placeholderColor": .string((environment.isSearchField ? Color.secondary : .tertiary).resolved(in: environment).css),
            "enabled": .bool(environment.isEnabled), "accessibilityStateDisabled": .bool(!environment.isEnabled), "returnKeyText": .string(environment.submitLabel.rawValue),
        ]
        if let type = view.isSecure ? "password" : environment.fieldContentType ?? (environment.autocorrectionDisabled ? "noSuggestions" : nil) { attributes["contentType"] = .string(type) }
        if let focus = environment.focus { attributes["focused"] = .bool(focus.isFocused) }
        pass.add(elementID("textfield"), "textfield", frame, attributes, handlers: [
            "onEditBegin": { [unowned node] _ in
                node.graph.setEditingText(true, node)
                node.environment.focus?.report(true)
            },
            "onEditEnd": { [unowned node] _ in
                node.graph.setEditingText(false, node)
                node.environment.focus?.report(false)
                node.view.ended?()
                node.graph.invalidate(node)
            },
            "onChange": { [unowned node] event in if let text = event.string("text") { node.view.text.wrappedValue = text } },
            "onReturn": { [unowned node] _ in
                node.view.ended?()
                node.view.submit()
                node.graph.invalidate(node)
            },
        ])
    }
}

// MARK: Others

public struct Divider: View {
    nonisolated public init() {}
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { DividerItem($0) } }
}
/// A thin line across the stack it is in: upright between things side by side. Level anywhere else.
@MainActor final class DividerItem: LayoutItem {
    private var isUpright = false
    private unowned let node: LeafNode<Divider>
    init(_ node: LeafNode<Divider>) {
        self.node = node
        super.init(node.graph)
    }
    override func join(stackAlong axis: Axis) { isUpright = axis == .horizontal }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let line = node.environment.pixelLength
        return isUpright ? CGSize(width: line, height: proposal.height ?? 10) : CGSize(width: proposal.width ?? 10, height: line)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        pass.add(elementID("line"), "view", frame, ["background": .string(Color.separator.resolved(in: node.environment).css)])
    }
}

public struct ProgressView<Label: View, CurrentValueLabel: View>: View {
    private let fraction: Double?
    private nonisolated(unsafe) let label: Label
    private nonisolated(unsafe) let current: CurrentValueLabel
    @Environment(\.progressIsCircular) private var isCircular
    @Environment(\.labelsAreHidden) private var labelsAreHidden
    public var body: some View {
        let shape = shape.accessibility(["accessibilityCategory": .string("view"), "accessibilityLabel": .string(spokenText(of: label) ?? ""),
                                         "accessibilityValue": .string(fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "")])
        // A line has its label above it and the value below; a wheel or a ring has the label below.
        if labelsAreHidden || Label.self == EmptyView.self && CurrentValueLabel.self == EmptyView.self { shape } else if fraction != nil, isCircular != true {
            VStack(alignment: .leading, spacing: 4) { label; shape; current.font(.caption).foregroundStyle(Color.secondary) }
        } else {
            VStack(spacing: 6) { shape; label.foregroundStyle(Color.secondary); current.font(.caption).foregroundStyle(Color.secondary) }
        }
    }
    @ViewBuilder private var shape: some View {
        if let fraction {
            if isCircular == true { Ring(fraction: fraction) } else {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.fill)
                        Capsule().fill(.tint).frame(width: proxy.size.width * CGFloat(fraction))
                    }
                }
                .frame(height: 4)
            }
        } else { Wheel() }
    }
}
private struct Ring: View {
    let fraction: Double
    var body: some View {
        ZStack {
            Circle().inset(by: 2).stroke(Color.fill, lineWidth: 4)
            Circle().inset(by: 2).trim(from: 0, to: CGFloat(fraction)).stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
        }.frame(width: 28, height: 28)
    }
}
private struct Wheel: View {
    @Environment(\.controlSize) private var size
    var body: some View {
        let side: CGFloat = switch size { case .mini: 14; case .small: 16; case .regular: 20; case .large, .extraLarge: 36 }
        _Spinner().frame(width: side, height: side)
    }
}
extension ProgressView where Label == EmptyView, CurrentValueLabel == EmptyView {
    nonisolated public init() { (fraction, label, current) = (nil, EmptyView(), EmptyView()) }
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0) { (fraction, label, current) = (Self.fraction(value, total), EmptyView(), EmptyView()) }
}
extension ProgressView {
    nonisolated private static func fraction<V: BinaryFloatingPoint>(_ value: V?, _ total: V) -> Double? { value.map { min(max(Double($0 / total), 0), 1) } }
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0, @ViewBuilder label: () -> Label) where CurrentValueLabel == EmptyView {
        (fraction, self.label, current) = (Self.fraction(value, total), label(), EmptyView())
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> CurrentValueLabel) {
        (fraction, self.label, current) = (Self.fraction(value, total), label(), currentValueLabel())
    }
    nonisolated public init(@ViewBuilder label: () -> Label) where CurrentValueLabel == EmptyView { (fraction, self.label, current) = (nil, label(), EmptyView()) }
    nonisolated public init(_ titleKey: LocalizedStringKey) where Label == Text, CurrentValueLabel == EmptyView { self.init { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S) where Label == Text, CurrentValueLabel == EmptyView { self.init { Text(title) } }
    nonisolated public init<V: BinaryFloatingPoint>(_ titleKey: LocalizedStringKey, value: V?, total: V = 1.0) where Label == Text, CurrentValueLabel == EmptyView {
        self.init(value: value, total: total) { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: BinaryFloatingPoint>(_ title: S, value: V?, total: V = 1.0) where Label == Text, CurrentValueLabel == EmptyView {
        self.init(value: value, total: total) { Text(title) }
    }
}
public protocol ProgressViewStyle { var _isCircular: Bool? { get } }
public struct LinearProgressViewStyle: ProgressViewStyle { nonisolated public init() {}; public var _isCircular: Bool? { false } }
public struct CircularProgressViewStyle: ProgressViewStyle { nonisolated public init() {}; public var _isCircular: Bool? { true } }
extension ProgressViewStyle where Self == LinearProgressViewStyle { nonisolated public static var linear: LinearProgressViewStyle { LinearProgressViewStyle() } }
extension ProgressViewStyle where Self == CircularProgressViewStyle { nonisolated public static var circular: CircularProgressViewStyle { CircularProgressViewStyle() } }
private enum ProgressIsCircularKey: EnvironmentKey { static let defaultValue: Bool? = nil }
extension EnvironmentValues { fileprivate var progressIsCircular: Bool? { get { self[ProgressIsCircularKey.self] } set { self[ProgressIsCircularKey.self] = newValue } } }
extension View { nonisolated public func progressViewStyle<S: ProgressViewStyle>(_ style: S) -> some View { environment(\.progressIsCircular, style._isCircular) } }
struct _Spinner: View {
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { SpinnerItem($0.graph) } }
}
@MainActor private final class SpinnerItem: LayoutItem {
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions(by: CGSize(width: 20, height: 20)) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { pass.add(elementID("spinner"), "spinner", frame) }
}

