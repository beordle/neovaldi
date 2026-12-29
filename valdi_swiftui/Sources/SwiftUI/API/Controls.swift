import Foundation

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
