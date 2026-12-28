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
        AnyView(style.makeBody(configuration: ButtonStyleConfiguration(role: role, label: .init(view: AnyView(label)), isPressed: isPressed)))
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
        case .regular: CGSize(width: 14, height: 7)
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
        configuration.label.foregroundStyle(Color.white).modifier(ControlPadding())
            .background(RoleStyle(role: configuration.role), in: Capsule()).opacity(configuration.isPressed ? 0.7 : 1)
    }
}
extension ButtonStyle where Self == DefaultButtonStyle { nonisolated public static var automatic: DefaultButtonStyle { DefaultButtonStyle() } }
extension ButtonStyle where Self == PlainButtonStyle { nonisolated public static var plain: PlainButtonStyle { PlainButtonStyle() } }
extension ButtonStyle where Self == BorderedButtonStyle { nonisolated public static var bordered: BorderedButtonStyle { BorderedButtonStyle() } }
extension ButtonStyle where Self == BorderedProminentButtonStyle { nonisolated public static var borderedProminent: BorderedProminentButtonStyle { BorderedProminentButtonStyle() } }

// MARK: Toggle, Slider, Stepper

/// The text of a control's label, for the part of the control that is touched, beside it.
func spokenText(of label: Any, depth: Int = 0) -> String? {
    if let text = label as? Text { return text.text }
    guard depth < 8 else { return nil }
    let parts: [Any] = (label as? any ManyViews)?.views ?? Mirror(reflecting: label).children.map(\.value)
    let inside = parts.compactMap { spokenText(of: $0, depth: depth + 1) }
    return inside.isEmpty ? nil : inside.joined(separator: ", ")
}

public struct Toggle<Label: View>: View {
    @Binding var isOn: Bool
    nonisolated(unsafe) let label: Label
    @Environment(\.isEnabled) private var isEnabled
    nonisolated public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {
        _isOn = isOn
        self.label = label()
    }
    public var body: some View {
        HStack {
            label
            Spacer()
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? AnyShapeStyle(Color.green) : AnyShapeStyle(Color.fill))
                Circle().fill(Color.white).frame(width: 27, height: 27).padding(2)
            }
            .frame(width: 51, height: 31)
            .opacity(isEnabled ? 1 : 0.5)
            .onTapGesture { withAnimation(.snappy(duration: 0.3)) { isOn.toggle() } }
            .accessibility(["accessibilityCategory": .string("checkbox"), "accessibilityStateSelected": .bool(isOn),
                            "accessibilityLabel": .string(spokenText(of: label) ?? "")])
        }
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
    public var body: some View {
        HStack {
            label
            Spacer()
            HStack(spacing: 0) {
                Button { decrement?() } label: { Text(verbatim: "−").frame(width: 46, height: 32) }.disabled(decrement == nil)
                Rectangle().fill(Color.separator).frame(width: 1, height: 18)
                Button { increment?() } label: { Text(verbatim: "+").frame(width: 46, height: 32) }.disabled(increment == nil)
            }
            .buttonStyle(.plain)
            .background(Color.fill, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
extension Stepper where Label == Text {
    nonisolated public init<V: Strideable>(_ titleKey: LocalizedStringKey, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1) {
        self.init(value: value, in: bounds, step: step) { Text(titleKey) }
    }
}

// MARK: Text input

public struct TextField: View {
    let title: String
    let text: Binding<String>
    private var submit: () -> Void = {}
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>) {
        title = titleKey.text
        self.text = text
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>) {
        self.title = String(title)
        self.text = text
    }
    @Environment(\.submit) private var onSubmit
    public var body: some View { _TextFieldCore(title: title, text: text, value: text.wrappedValue, submit: onSubmit) }
}
private enum SubmitKey: EnvironmentKey { static var defaultValue: () -> Void { {} } }
extension EnvironmentValues { var submit: () -> Void { get { self[SubmitKey.self] } set { self[SubmitKey.self] = newValue } } }
extension View {
    nonisolated public func onSubmit(_ action: @escaping () -> Void) -> some View { environment(\.submit, action) }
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
    let submit: () -> Void
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { TextFieldItem($0) } }
}
@MainActor private final class TextFieldItem: LayoutItem {
    private unowned let node: LeafNode<_TextFieldCore>
    init(_ node: LeafNode<_TextFieldCore>) {
        self.node = node
        super.init(node.graph)
    }
    private var font: String { (node.environment.font ?? .body).attribute }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let line = graph.backend.measureText(node.view.title.isEmpty ? " " : node.view.title, font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size
        return CGSize(width: proposal.width.map { max($0, 0) } ?? line.width, height: line.height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let environment = node.environment, view = node.view
        var attributes: [String: AttributeValue] = [
            "value": .string(view.value), "placeholder": .string(view.title), "accessibilityLabel": .string(view.title), "font": .string(font),
            "color": .string(ForegroundStyle()._resolve(in: environment).paint.color.css),
            "placeholderColor": .string(Color.tertiary.resolved(in: environment).css),
            "enabled": .bool(environment.isEnabled), "returnKeyText": .string(environment.submitLabel.rawValue),
        ]
        if let focus = environment.focus { attributes["focused"] = .bool(focus.isFocused) }
        pass.add(elementID("textfield"), "textfield", frame, attributes, handlers: [
            "onEditBegin": { [unowned node] _ in node.environment.focus?.report(true) },
            "onEditEnd": { [unowned node] _ in node.environment.focus?.report(false) },
            "onChange": { [unowned node] event in if let text = event.string("text") { node.view.text.wrappedValue = text } },
            "onReturn": { [unowned node] _ in node.view.submit() },
        ])
    }
}

// MARK: Others

public struct Divider: View {
    nonisolated public init() {}
    public var body: some View { Rectangle().fill(Color.separator).frame(height: 0.5) }
}

public struct ProgressView: View {
    let fraction: Double?
    nonisolated public init() { fraction = nil }
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0) { fraction = value.map { min(max(Double($0 / total), 0), 1) } }
    public var body: some View {
        if let fraction {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.fill)
                    Capsule().fill(.tint).frame(width: proxy.size.width * CGFloat(fraction))
                }
            }
            .frame(height: 4)
        } else {
            _Spinner().frame(width: 20, height: 20)
        }
    }
}
struct _Spinner: View {
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { SpinnerItem($0.graph) } }
}
@MainActor private final class SpinnerItem: LayoutItem {
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions(by: CGSize(width: 20, height: 20)) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { pass.add(elementID("spinner"), "spinner", frame) }
}

public struct ScrollView<Content: View>: ContainerView {
    let axes: Axis.Set
    let showsIndicators: Bool
    let content: VStack<Content>
    nonisolated public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = VStack(spacing: nil, content: content)
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { ScrollItem(node) }
}
@MainActor private final class ScrollItem<Content: View>: LayoutItem {
    private unowned let node: ContainerNode<ScrollView<Content>>
    init(_ node: ContainerNode<ScrollView<Content>>) {
        self.node = node
        super.init(node.graph)
    }
    private var content: LayoutItem { node.content.items[0] }
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: node.view.axes.contains(.horizontal) ? nil : proposal.width, height: node.view.axes.contains(.vertical) ? nil : proposal.height)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let size = content.measure(inside(proposal))
        // Along its axis it takes what it is offered; across it, what its content does.
        return CGSize(width: node.view.axes.contains(.horizontal) ? proposal.width ?? size.width : size.width,
                      height: node.view.axes.contains(.vertical) ? proposal.height ?? size.height : size.height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let offered = inside(ProposedViewSize(frame.size)), size = content.measure(offered)
        pass.add(elementID("scroll"), "scroll", frame, [
            "horizontal": .bool(!node.view.axes.contains(.vertical)),
            "showsVerticalScrollIndicator": .bool(node.view.showsIndicators), "showsHorizontalScrollIndicator": .bool(node.view.showsIndicators),
        ]) { inside in
            // In the flow, not absolute: the engine takes the size of what scrolls from it.
            var document = RenderPass()
            document.add(elementID("document"), "view", CGRect(origin: .zero, size: CGSize(width: max(size.width, node.view.axes.contains(.horizontal) ? 0 : frame.width), height: size.height))) {
                content.render(CGRect(origin: .zero, size: size), offered, &$0)
            }
            document.elements[0].attributes["position"] = .string("relative")
            inside.elements.append(contentsOf: document.elements)
        }
    }
}
