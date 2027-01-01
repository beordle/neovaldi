import Foundation
import UIKit

// MARK: The keyboard

/// What a keyboard writes in capitals. The engine's keyboards begin without any.
public struct TextInputAutocapitalization: Equatable, Sendable {
    let isAll: Bool
    public static var never: TextInputAutocapitalization { TextInputAutocapitalization(isAll: false) }
    public static var characters: TextInputAutocapitalization { TextInputAutocapitalization(isAll: true) }
}
/// What the return key of a keyboard on the screen says.
public struct SubmitLabel: Sendable {
    let rawValue: String
    public static var done: SubmitLabel { SubmitLabel(rawValue: "done") }
    public static var go: SubmitLabel { SubmitLabel(rawValue: "go") }
    public static var send: SubmitLabel { SubmitLabel(rawValue: "send") }
    /// The way to a place. Keyboards of the web have no such word, and say that it goes there.
    public static var route: SubmitLabel { go }
    public static var join: SubmitLabel { SubmitLabel(rawValue: "join") }
    public static var search: SubmitLabel { SubmitLabel(rawValue: "search") }
    public static var next: SubmitLabel { SubmitLabel(rawValue: "next") }
    public static var `continue`: SubmitLabel { SubmitLabel(rawValue: "continue") }
    public static var `return`: SubmitLabel { SubmitLabel(rawValue: "return") }
}
private enum CapitalizationKey: EnvironmentKey { static let defaultValue: TextInputAutocapitalization? = nil }
private enum CorrectionKey: EnvironmentKey { static let defaultValue = false }
private enum KeyboardKey: EnvironmentKey { static let defaultValue = UIKeyboardType.default }
private enum ContentTypeKey: EnvironmentKey { static let defaultValue: UITextContentType? = nil }
private enum SubmitLabelKey: EnvironmentKey { static let defaultValue = SubmitLabel.return }
extension EnvironmentValues {
    var textCapitalization: TextInputAutocapitalization? { get { self[CapitalizationKey.self] } set { self[CapitalizationKey.self] = newValue } }
    public var autocorrectionDisabled: Bool { get { self[CorrectionKey.self] } set { self[CorrectionKey.self] = newValue } }
    fileprivate var keyboardType: UIKeyboardType { get { self[KeyboardKey.self] } set { self[KeyboardKey.self] = newValue } }
    fileprivate var textContentType: UITextContentType? { get { self[ContentTypeKey.self] } set { self[ContentTypeKey.self] = newValue } }
    var submitLabel: SubmitLabel { get { self[SubmitLabelKey.self] } set { self[SubmitLabelKey.self] = newValue } }
    /// The engine's name for what is typed, which chooses the keyboard. A keyboard that was asked for wins over what the text is.
    var typedContent: String? {
        let byKeyboard: String? = switch keyboardType {
        case .numberPad, .asciiCapableNumberPad: "number"
        case .decimalPad: "numberDecimal"
        case .numbersAndPunctuation: "numberDecimalSigned"
        case .phonePad, .namePhonePad: "phoneNumber"
        case .emailAddress: "email"
        case .URL, .webSearch: "url"
        case .asciiCapable: "noSuggestions"
        case .default, .twitter: nil
        }
        let byContent: String? = switch textContentType {
        case .telephoneNumber?: "phoneNumber"
        case .emailAddress?: "email"
        case .URL?: "url"
        case .oneTimeCode?, .creditCardNumber?: "number"
        case .username?: "noSuggestions"
        case .password?, .newPassword?: "passwordVisible"
        default: nil
        }
        return byKeyboard ?? byContent ?? (autocorrectionDisabled ? "noSuggestions" : nil)
    }
}
extension View {
    nonisolated public func keyboardType(_ type: UIKeyboardType) -> some View { environment(\.keyboardType, type) }
    nonisolated public func textContentType(_ textContentType: UITextContentType?) -> some View { environment(\.textContentType, textContentType) }
    nonisolated public func textInputAutocapitalization(_ autocapitalization: TextInputAutocapitalization?) -> some View { environment(\.textCapitalization, autocapitalization) }
    /// As older code asks for it.
    nonisolated public func autocapitalization(_ style: UITextAutocapitalizationType) -> some View {
        let letters: TextInputAutocapitalization? = switch style {
        case .none: .never
        case .allCharacters: .characters
        // The keyboard's own way.
        case .words, .sentences: nil
        }
        return textInputAutocapitalization(letters)
    }
    nonisolated public func autocorrectionDisabled(_ disable: Bool = true) -> some View { environment(\.autocorrectionDisabled, disable) }
    nonisolated public func disableAutocorrection(_ disable: Bool?) -> some View { environment(\.autocorrectionDisabled, disable ?? false) }
    nonisolated public func submitLabel(_ submitLabel: SubmitLabel) -> some View { environment(\.submitLabel, submitLabel) }
}

// MARK: Submitting

public struct SubmitTriggers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let text = SubmitTriggers(rawValue: 1), search = SubmitTriggers(rawValue: 2)
}
/// What is done with a text that the user has finished: the action set nearest to the field, and then those around it.
struct SubmitActions {
    var actions: [(triggers: SubmitTriggers, action: () -> Void)] = []
    func callAsFunction(_ trigger: SubmitTriggers) { for one in actions where one.triggers.contains(trigger) { one.action() } }
}
private enum SubmitKey: EnvironmentKey { static var defaultValue: SubmitActions { SubmitActions() } }
extension EnvironmentValues { var submit: SubmitActions { get { self[SubmitKey.self] } set { self[SubmitKey.self] = newValue } } }
extension View {
    nonisolated public func onSubmit(of triggers: SubmitTriggers = .text, _ action: @escaping () -> Void) -> some View {
        modifier(EnvironmentModifier(value: action) { $0.submit.actions.insert((triggers, $1), at: 0) })
    }
    /// Keeps what is submitted in the view from the actions around it.
    nonisolated public func submitScope(_ isBlocking: Bool = true) -> some View { modifier(EnvironmentModifier(value: isBlocking) { if $1 { $0.submit = SubmitActions() } }) }
}

// MARK: Selection

/// Where the caret is in a text, or what of it is selected.
public struct TextSelection: Equatable, Hashable {
    public enum Indices: Equatable, Hashable { case selection(Range<String.Index>), multiSelection(RangeSet<String.Index>) }
    public var indices: Indices
    public var isInsertion: Bool {
        switch indices {
        case .selection(let range): range.isEmpty
        case .multiSelection(let ranges): ranges.isEmpty
        }
    }
    public init(range: Range<String.Index>) { indices = .selection(range) }
    public init(ranges: RangeSet<String.Index>) { indices = .multiSelection(ranges) }
    public init(insertionPoint: String.Index) { indices = .selection(insertionPoint..<insertionPoint) }
    /// The engine selects one range, counted in UTF-16: of several it is all from the first to the last.
    func range(in text: String) -> [Double] {
        let range: Range<String.Index> = switch indices {
        case .selection(let range): range
        case .multiSelection(let ranges): ranges.ranges.first.map { $0.lowerBound..<ranges.ranges.last!.upperBound } ?? text.endIndex..<text.endIndex
        }
        func place(_ index: String.Index) -> Double { Double(text.utf16.distance(from: text.startIndex, to: min(max(index, text.startIndex), text.endIndex))) }
        return [place(range.lowerBound), place(range.upperBound)]
    }
    init(_ start: Int, _ end: Int, in text: String) {
        func index(_ place: Int) -> String.Index { text.utf16.index(text.startIndex, offsetBy: max(place, 0), limitedBy: text.endIndex) ?? text.endIndex }
        self.init(range: index(min(start, end))..<index(max(start, end)))
    }
}

// MARK: The field itself

/// A text that is typed, without anything around it.
struct TypedText: View {
    enum Kind { case line, secret, lines, page }
    let kind: Kind
    /// Shown while nothing is typed.
    let placeholder: String
    let name: String
    let value: String
    let type: (String) -> Void
    /// What is selected, read by the view that makes this one, which so follows it; and where to put what the user selects.
    var selected: TextSelection?
    var select: ((TextSelection?) -> Void)?
    var isEditing: (Bool) -> Void = { _ in }
    var submit: () -> Void = {}
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { TypedTextItem($0) } }
}
@MainActor private final class TypedTextItem: LayoutItem {
    private unowned let node: LeafNode<TypedText>
    init(_ node: LeafNode<TypedText>) {
        self.node = node
        super.init(node.graph)
    }
    private var font: String { (node.environment.font ?? .body).settled(in: node.environment).attribute }
    private func height(_ text: String, _ width: CGFloat?, _ lines: Int) -> CGFloat {
        // A line that is begun and still empty is one too.
        graph.backend.measureText(text.isEmpty || text.hasSuffix("\n") ? text + " " : text, font: font, maxWidth: width.flatMap { $0.isFinite ? $0 : nil }, maxLines: lines, letterSpacing: 0).size.height
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let view = node.view, environment = node.environment, shown = view.value.isEmpty ? view.placeholder : view.value
        let ideal = { [self] (text: String) in graph.backend.measureText(text.isEmpty ? " " : text, font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size }
        switch view.kind {
        case .line, .secret:
            let line = ideal(view.placeholder)
            return CGSize(width: proposal.width.map { max($0, 0) } ?? line.width, height: line.height)
        case .lines:
            let width = proposal.width.map { max($0, 0) }, line = height(" ", nil, 1), least = CGFloat(max(environment.leastLines, 1)) * line
            return CGSize(width: width ?? ideal(shown).width, height: max(height(shown, width, environment.lineLimit ?? 0), least))
        case .page:
            // Takes the room there is; where that has no end, as much as its text needs.
            let width = max(proposal.width ?? 200, 0)
            return CGSize(width: width, height: proposal.height.flatMap { $0.isFinite ? max($0, 0) : nil } ?? height(view.value, width, 0))
        }
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let environment = node.environment, view = node.view, isWrapped = view.kind == .lines || view.kind == .page
        var attributes: [String: AttributeValue] = [
            "value": .string(view.value), "placeholder": .string(view.placeholder), "accessibilityLabel": .string(view.name), "font": .string(font),
            "color": .string((environment.isEnabled ? ForegroundStyle()._resolve(in: environment).paint.color : Color.tertiary.resolved(in: environment)).css),
            "placeholderColor": .string((environment.isSearchField ? Color.secondary : .tertiary).resolved(in: environment).css),
            "tintColor": .string(TintShapeStyle()._resolve(in: environment).paint.color.css),
            "enabled": .bool(environment.isEnabled), "accessibilityStateDisabled": .bool(!environment.isEnabled),
        ]
        switch environment.multilineTextAlignment {
        case .leading: break
        case .center: attributes["textAlign"] = .string("center")
        case .trailing: attributes["textAlign"] = .string("right")
        }
        if isWrapped {
            attributes["numberOfLines"] = .number(Double(view.kind == .page ? 0 : environment.lineLimit ?? 0))
            // The return key begins a line.
            attributes["returnType"] = .string("linereturn")
        } else { attributes["returnKeyText"] = .string(environment.submitLabel.rawValue) }
        if let type = view.kind == .secret ? environment.typedContent == "number" ? "passwordNumber" : "password" : environment.typedContent { attributes["contentType"] = .string(type) }
        if let focus = environment.focus { attributes["focused"] = .bool(focus.isFocused) }
        if let selection = view.selected { attributes["selection"] = .numbers(selection.range(in: view.value)) }
        var handlers: [String: Element.Handler] = [
            "onEditBegin": { [unowned node] _ in
                node.graph.setEditingText(true, in: node)
                if let type = node.environment.textContentType { node.graph.backend.describeField(type.rawValue) }
                node.environment.focus?.report(true)
                node.view.isEditing(true)
            },
            "onEditEnd": { [unowned node] _ in
                node.graph.setEditingText(false, in: node)
                node.environment.focus?.report(false)
                node.view.isEditing(false)
                node.graph.invalidate(node)
            },
            "onChange": { [unowned node] event in
                guard let text = event.string("text") else { return }
                node.view.type(text)
                // What the app did not take goes out of the field again.
                node.graph.invalidate(node)
            },
        ]
        if !isWrapped {
            handlers["onReturn"] = { [unowned node] _ in
                node.view.submit()
                node.graph.invalidate(node)
            }
        }
        if view.select != nil {
            handlers["onSelectionChange"] = { [unowned node] event in
                guard let text = event.string("text") else { return }
                let new = TextSelection(Int(event.number("selectionStart")), Int(event.number("selectionEnd")), in: text)
                if node.view.selected != new { node.view.select?(new) }
            }
        }
        pass.add(elementID("textfield"), isWrapped ? "textview" : "textfield", frame, attributes, handlers: handlers)
    }
}
