import Foundation

// MARK: Toggle, Slider, Stepper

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
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text? = nil) { self.init(title: prompt?.text ?? titleKey.text, text: text) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text? = nil) { self.init(title: prompt?.text ?? String(title), text: text) }
    /// What is typed becomes the value when the field is left or its return key is used, if it says one.
    public init<F: ParseableFormatStyle>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where F.FormatOutput == String {
        self.init(formatted: prompt?.text ?? titleKey.text, value, format)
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
        title = prompt?.text ?? titleKey.text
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
            "placeholderColor": .string((environment.isSearchField ? Color.secondary : .tertiary).resolved(in: environment).css),
            "enabled": .bool(environment.isEnabled), "accessibilityStateDisabled": .bool(!environment.isEnabled), "returnKeyText": .string(environment.submitLabel.rawValue),
        ]
        if let type = view.isSecure ? "password" : environment.fieldContentType ?? (environment.autocorrectionDisabled ? "noSuggestions" : nil) { attributes["contentType"] = .string(type) }
        if let focus = environment.focus { attributes["focused"] = .bool(focus.isFocused) }
        pass.add(elementID("textfield"), "textfield", frame, attributes, handlers: [
            "onEditBegin": { [unowned node] _ in
                node.graph.setEditingText(true)
                node.environment.focus?.report(true)
            },
            "onEditEnd": { [unowned node] _ in
                node.graph.setEditingText(false)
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

