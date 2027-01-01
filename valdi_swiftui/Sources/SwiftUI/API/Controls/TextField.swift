import Foundation

public struct TextField<Label: View>: View {
    /// Where the text comes from, and where what is typed goes.
    enum Source {
        case text(Binding<String>)
        /// What is typed becomes the value when the field is left or its return key is used, if it says one. Both in the reader's language.
        case formatted(show: (Locale) -> String, take: (String, Locale) -> Void)
    }
    private let source: Source
    private nonisolated(unsafe) let label: Label
    private let prompt: Text?
    private let axis: Axis
    private nonisolated(unsafe) let selection: Binding<TextSelection?>?
    private nonisolated(unsafe) let onEditingChanged: ((Bool) -> Void)?
    private nonisolated(unsafe) let onCommit: (() -> Void)?

    nonisolated private init(_ source: Source, _ label: Label, _ prompt: Text?, axis: Axis = .horizontal, selection: Binding<TextSelection?>? = nil, _ onEditingChanged: ((Bool) -> Void)? = nil, _ onCommit: (() -> Void)? = nil) {
        (self.source, self.label, self.prompt, self.axis, self.selection, self.onEditingChanged, self.onCommit) = (source, label, prompt, axis, selection, onEditingChanged, onCommit)
    }
    @MainActor @preconcurrency public var body: some View {
        Named(label) { name in
            FieldParts(kind: axis == .vertical ? .lines : .line, placeholder: prompt?.text ?? name ?? "", name: name ?? "", source: source, selection: selection, onEditingChanged: onEditingChanged, onCommit: onCommit)
        }
    }
    nonisolated private static func formatted<F: ParseableFormatStyle>(_ value: Binding<F.FormatInput>, _ format: F) -> Source where F.FormatOutput == String {
        .formatted(show: { format.read(in: $0).format(value.wrappedValue) }, take: { if let new = try? format.read(in: $1).parseStrategy.parse($0) { value.wrappedValue = new } })
    }
    /// An empty text is no value.
    nonisolated private static func formatted<F: ParseableFormatStyle>(_ value: Binding<F.FormatInput?>, _ format: F) -> Source where F.FormatOutput == String {
        .formatted(show: { value.wrappedValue.map(format.read(in: $0).format) ?? "" }, take: { if $0.isEmpty { value.wrappedValue = nil } else if let new = try? format.read(in: $1).parseStrategy.parse($0) { value.wrappedValue = new } })
    }
    nonisolated private static func formatted<V>(_ value: Binding<V>, _ formatter: Formatter) -> Source {
        .formatted(show: { _ in formatter.string(for: value.wrappedValue) ?? "" }, take: { text, _ in
            // Foundation has no way here to ask any formatter for a value, only these two.
            let new: Any? = (formatter as? NumberFormatter)?.number(from: text) ?? (formatter as? DateFormatter)?.date(from: text)
            if let new = new as? V { value.wrappedValue = new }
        })
    }
}
extension TextField {
    nonisolated public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(.text(text), label(), prompt)
    }
    nonisolated public init(text: Binding<String>, prompt: Text? = nil, axis: Axis, @ViewBuilder label: () -> Label) {
        self.init(.text(text), label(), prompt, axis: axis)
    }
    nonisolated public init(text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil, axis: Axis? = nil, @ViewBuilder label: () -> Label) {
        self.init(.text(text), label(), prompt, axis: axis ?? .horizontal, selection: selection)
    }
    nonisolated public init<F: ParseableFormatStyle>(value: Binding<F.FormatInput>, format: F, prompt: Text? = nil, @ViewBuilder label: () -> Label) where F.FormatOutput == String {
        self.init(Self.formatted(value, format), label(), prompt)
    }
    nonisolated public init<F: ParseableFormatStyle>(value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil, @ViewBuilder label: () -> Label) where F.FormatOutput == String {
        self.init(Self.formatted(value, format), label(), prompt)
    }
    nonisolated public init<V>(value: Binding<V>, formatter: Formatter, prompt: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(Self.formatted(value, formatter), label(), prompt)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>) where Label == Text {
        self.init(.text(text), Text(titleKey), nil)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?) where Label == Text {
        self.init(.text(text), Text(titleKey), prompt)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, axis: Axis) where Label == Text {
        self.init(.text(text), Text(titleKey), nil, axis: axis)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?, axis: Axis) where Label == Text {
        self.init(.text(text), Text(titleKey), prompt, axis: axis)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil, axis: Axis? = nil) where Label == Text {
        self.init(.text(text), Text(titleKey), prompt, axis: axis ?? .horizontal, selection: selection)
    }
    nonisolated public init<F: ParseableFormatStyle>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where Label == Text, F.FormatOutput == String {
        self.init(Self.formatted(value, format), Text(titleKey), prompt)
    }
    nonisolated public init<F: ParseableFormatStyle>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil) where Label == Text, F.FormatOutput == String {
        self.init(Self.formatted(value, format), Text(titleKey), prompt)
    }
    nonisolated public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, formatter: Formatter) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(titleKey), nil)
    }
    nonisolated public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, formatter: Formatter, prompt: Text?) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(titleKey), prompt)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void, onCommit: @escaping () -> Void) where Label == Text {
        self.init(.text(text), Text(titleKey), nil, onEditingChanged, onCommit)
    }
    nonisolated public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, formatter: Formatter, onEditingChanged: @escaping (Bool) -> Void, onCommit: @escaping () -> Void) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(titleKey), nil, onEditingChanged, onCommit)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void) where Label == Text {
        self.init(.text(text), Text(titleKey), nil, onEditingChanged)
    }
    nonisolated public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, formatter: Formatter, onEditingChanged: @escaping (Bool) -> Void) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(titleKey), nil, onEditingChanged)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onCommit: @escaping () -> Void) where Label == Text {
        self.init(.text(text), Text(titleKey), nil, nil, onCommit)
    }
    nonisolated public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, formatter: Formatter, onCommit: @escaping () -> Void) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(titleKey), nil, nil, onCommit)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>) where Label == Text {
        self.init(.text(text), Text(title), nil)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text?) where Label == Text {
        self.init(.text(text), Text(title), prompt)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, axis: Axis) where Label == Text {
        self.init(.text(text), Text(title), nil, axis: axis)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text?, axis: Axis) where Label == Text {
        self.init(.text(text), Text(title), prompt, axis: axis)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil, axis: Axis? = nil) where Label == Text {
        self.init(.text(text), Text(title), prompt, axis: axis ?? .horizontal, selection: selection)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, F: ParseableFormatStyle>(_ title: S, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where Label == Text, F.FormatOutput == String {
        self.init(Self.formatted(value, format), Text(title), prompt)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, F: ParseableFormatStyle>(_ title: S, value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil) where Label == Text, F.FormatOutput == String {
        self.init(Self.formatted(value, format), Text(title), prompt)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V>(_ title: S, value: Binding<V>, formatter: Formatter) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(title), nil)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V>(_ title: S, value: Binding<V>, formatter: Formatter, prompt: Text?) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(title), prompt)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void, onCommit: @escaping () -> Void) where Label == Text {
        self.init(.text(text), Text(title), nil, onEditingChanged, onCommit)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V>(_ title: S, value: Binding<V>, formatter: Formatter, onEditingChanged: @escaping (Bool) -> Void, onCommit: @escaping () -> Void) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(title), nil, onEditingChanged, onCommit)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void) where Label == Text {
        self.init(.text(text), Text(title), nil, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V>(_ title: S, value: Binding<V>, formatter: Formatter, onEditingChanged: @escaping (Bool) -> Void) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(title), nil, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, onCommit: @escaping () -> Void) where Label == Text {
        self.init(.text(text), Text(title), nil, nil, onCommit)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V>(_ title: S, value: Binding<V>, formatter: Formatter, onCommit: @escaping () -> Void) where Label == Text {
        self.init(Self.formatted(value, formatter), Text(title), nil, nil, onCommit)
    }
}

/// A text field that shows dots.
public struct SecureField<Label: View>: View {
    private nonisolated(unsafe) let label: Label
    private let text: Binding<String>
    private let prompt: Text?
    private nonisolated(unsafe) let onCommit: (() -> Void)?
    nonisolated private init(_ text: Binding<String>, _ label: Label, _ prompt: Text?, _ onCommit: (() -> Void)? = nil) { (self.text, self.label, self.prompt, self.onCommit) = (text, label, prompt, onCommit) }
    @MainActor @preconcurrency public var body: some View {
        Named(label) { name in
            FieldParts<Text>(kind: .secret, placeholder: prompt?.text ?? name ?? "", name: name ?? "", source: .text(text), selection: nil, onEditingChanged: nil, onCommit: onCommit)
        }
    }
}
extension SecureField {
    nonisolated public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> Label) { self.init(text, label(), prompt) }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>) where Label == Text { self.init(text, Text(titleKey), nil) }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?) where Label == Text { self.init(text, Text(titleKey), prompt) }
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onCommit: @escaping () -> Void) where Label == Text { self.init(text, Text(titleKey), nil, onCommit) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>) where Label == Text { self.init(text, Text(title), nil) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text?) where Label == Text { self.init(text, Text(title), prompt) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>, onCommit: @escaping () -> Void) where Label == Text { self.init(text, Text(title), nil, onCommit) }
}

private struct FieldParts<Label: View>: View {
    let kind: TypedText.Kind
    let placeholder, name: String
    let source: TextField<Label>.Source
    let selection: Binding<TextSelection?>?
    let onEditingChanged: ((Bool) -> Void)?
    let onCommit: (() -> Void)?
    /// What was typed and is no value yet.
    @State private var draft: String?
    @Environment(\.submit) private var submit
    @Environment(\.locale) private var locale
    @Environment(\.textFieldBorder) private var border
    @Environment(\.textInputBorderShape) private var shape
    @Environment(\.textCapitalization) private var capitalization
    @Environment(\.isSearchField) private var isSearchField
    var body: some View {
        switch border {
        case .none: field
        case .line:
            field.padding(.horizontal, 8).padding(.vertical, 7).background(Color.background, in: RoundedRectangle(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.separator, lineWidth: 0.5).allowsHitTesting(false) }
        case .filled: field.padding(.horizontal, 14).padding(.vertical, 10).background(Color.faintFill, in: AnyButtonShape(radius: shape == .capsule ? nil : 12))
        }
    }
    private var field: some View {
        let value = switch source { case .text(let text): text.wrappedValue; case .formatted(let show, _): draft ?? show(locale) }
        return TypedText(kind: kind, placeholder: placeholder, name: name, value: value, type: { new in
            let new = capitalization == .characters ? new.uppercased() : new
            if case .text(let text) = source { text.wrappedValue = new } else { draft = new }
        }, selected: selection?.wrappedValue, select: selection.map { selection in { selection.wrappedValue = $0 } }, isEditing: { isEditing in
            if !isEditing { take() }
            onEditingChanged?(isEditing)
        }, submit: {
            take()
            onCommit?()
            submit(isSearchField ? .search : .text)
        })
    }
    private func take() {
        if case .formatted(_, let take) = source, let text = draft { take(text, locale) }
        if draft != nil { draft = nil }
    }
}

// MARK: Styles

public enum _FieldBorder: Sendable { case none, line, filled }
public protocol TextFieldStyle { var _border: _FieldBorder { get } }
public struct DefaultTextFieldStyle: TextFieldStyle { nonisolated public init() {}; public var _border: _FieldBorder { .none } }
public struct PlainTextFieldStyle: TextFieldStyle { nonisolated public init() {}; public var _border: _FieldBorder { .none } }
public struct RoundedBorderTextFieldStyle: TextFieldStyle { nonisolated public init() {}; public var _border: _FieldBorder { .line } }
/// On a ground of its own, in the shape set by `textInputBorderShape`.
public struct BorderedTextFieldStyle: TextFieldStyle { nonisolated public init() {}; public var _border: _FieldBorder { .filled } }
extension TextFieldStyle where Self == DefaultTextFieldStyle { nonisolated public static var automatic: DefaultTextFieldStyle { DefaultTextFieldStyle() } }
extension TextFieldStyle where Self == PlainTextFieldStyle { nonisolated public static var plain: PlainTextFieldStyle { PlainTextFieldStyle() } }
extension TextFieldStyle where Self == RoundedBorderTextFieldStyle { nonisolated public static var roundedBorder: RoundedBorderTextFieldStyle { RoundedBorderTextFieldStyle() } }
extension TextFieldStyle where Self == BorderedTextFieldStyle { nonisolated public static var bordered: BorderedTextFieldStyle { BorderedTextFieldStyle() } }
public struct TextInputBorderShape: Hashable, Sendable {
    private let number: Int
    public static var automatic: TextInputBorderShape { TextInputBorderShape(number: 0) }
    public static var capsule: TextInputBorderShape { TextInputBorderShape(number: 1) }
    public static var roundedRectangle: TextInputBorderShape { TextInputBorderShape(number: 2) }
}
private enum FieldBorderKey: EnvironmentKey { static let defaultValue = _FieldBorder.none }
private enum FieldShapeKey: EnvironmentKey { static let defaultValue = TextInputBorderShape.automatic }
extension EnvironmentValues {
    fileprivate var textFieldBorder: _FieldBorder { get { self[FieldBorderKey.self] } set { self[FieldBorderKey.self] = newValue } }
    fileprivate var textInputBorderShape: TextInputBorderShape { get { self[FieldShapeKey.self] } set { self[FieldShapeKey.self] = newValue } }
}
extension View {
    nonisolated public func textFieldStyle<S: TextFieldStyle>(_ style: S) -> some View { environment(\.textFieldBorder, style._border) }
    nonisolated public func textInputBorderShape(_ shape: TextInputBorderShape) -> some View { environment(\.textInputBorderShape, shape) }
}
