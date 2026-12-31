import Foundation

/// What a screen reader, a voice or a keyboard can have done to a view, and what else it is told of one.
public struct AccessibilityActionKind: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case `default`, escape, magicTap, named(Text) }
    let kind: Kind
    /// What a press does.
    public static let `default` = AccessibilityActionKind(kind: .default)
    /// Leaves what is shown, or calls off what is being done.
    public static let escape = AccessibilityActionKind(kind: .escape)
    /// The most important thing that can be done here. There are no two fingers to tap with on a page, so it is one more action by that name.
    public static let magicTap = AccessibilityActionKind(kind: .magicTap)
    init(kind: Kind) { self.kind = kind }
    /// One more that the view has, which goes by this name.
    public init(named name: Text) { kind = .named(name) }
}
public enum AccessibilityAdjustmentDirection: Hashable, Sendable { case increment, decrement }
public enum AccessibilityHeadingLevel: UInt, Hashable, Sendable {
    case unspecified, h1, h2, h3, h4, h5, h6
    var number: Int? { self == .unspecified ? nil : Int(rawValue) }
}
/// Something more that is known about a view, by which a later value takes the place of an earlier one.
public struct AccessibilityCustomContentKey: Equatable, Sendable {
    let label: Text
    let id: String
    public init(_ label: Text, id: String) { (self.label, self.id) = (label, id) }
    public init(_ labelKey: LocalizedStringKey, id: String) { self.init(Text(labelKey), id: id) }
    public init(_ labelKey: LocalizedStringKey) { self.init(Text(labelKey), id: labelKey.key) }
    @_disfavoredOverload
    public init(_ label: LocalizedStringResource, id: String) { self.init(Text(label), id: id) }
    @_disfavoredOverload
    public init(_ label: LocalizedStringResource) { self.init(Text(label), id: label.key) }
}

extension AccessibilityAttachmentModifier {
    /// Code of the app's: no two of them are known to be the same.
    struct Handler<Call>: Equatable {
        let call: Call
        static func == (a: Self, b: Self) -> Bool { false }
    }
    enum ActivationPoint: Equatable {
        case point(CGPoint), unit(UnitPoint)
        func place(in size: CGSize) -> CGPoint { switch self { case .point(let point): point; case .unit(let unit): CGPoint(x: unit.x * size.width, y: unit.y * size.height) } }
    }
}

/// What is said of an element that the engine's own tree has no words for. The page that shows the tree to a screen reader is given it
/// beside the tree, and hands back what the user has done.
struct SpokenDetails {
    struct Note { let id, label, value: String; let isImportant: Bool }
    var level: Int?
    /// What else a voice may call it, the best first.
    var inputLabels: [String] = []
    var notes: [Note] = []
    /// Whether the keys and a voice stop at it, if that is not as its kind says.
    var responds: Bool?
    /// Where it is pressed, from its corner.
    var point: CGPoint?
    var activate: (() -> Void)?, escape: (() -> Void)?
    var actions: [(name: String, perform: () -> Void)] = []
    var adjust: ((AccessibilityAdjustmentDirection) -> Void)?
    /// Told when the focus comes and goes, and whether it is wanted here.
    var focus: [FocusLink] = []
    /// Whether it takes the focus only to hear the keys.
    var isKeyTarget = false
    var shortcut: (keys: KeyboardShortcut, perform: () -> Void)?
    /// What it is on the page, where the engine does not know it for a control.
    var role: String?
    /// The values of the chart that it is.
    var chart: ChartTable?

    var isEmpty: Bool {
        level == nil && inputLabels.isEmpty && notes.isEmpty && responds == nil && point == nil && activate == nil && escape == nil && actions.isEmpty && adjust == nil && focus.isEmpty && !isKeyTarget && shortcut == nil && role == nil && chart == nil
    }
    /// What cannot be used can still be read.
    mutating func goOutOfUse() { (activate, escape, actions, adjust, shortcut) = (nil, nil, [], nil, nil) }
    /// Goes on to an element in the one that it was said of.
    mutating func goInside(_ element: Element) {
        guard let point, case .number(let left)? = element.attributes["left"], case .number(let top)? = element.attributes["top"] else { return }
        self.point = CGPoint(x: point.x - left, y: point.y - top)
    }
    /// More of the same view, said farther out.
    mutating func add(_ other: SpokenDetails) {
        level = other.level ?? level
        if !other.inputLabels.isEmpty { inputLabels = other.inputLabels }
        notes = notes.filter { note in !other.notes.contains { $0.id == note.id } } + other.notes
        (responds, point) = (other.responds ?? responds, other.point ?? point)
        (activate, escape, adjust) = (other.activate ?? activate, other.escape ?? escape, other.adjust ?? adjust)
        actions += other.actions
        focus += other.focus
        isKeyTarget = isKeyTarget || other.isKeyTarget
        (shortcut, role, chart) = (shortcut ?? other.shortcut, role ?? other.role, other.chart ?? chart)
    }
    /// As the page reads it (`valdi_glass/web/page_accessibility.mjs`); nil where there is nothing to say.
    var json: String? {
        guard !isEmpty else { return nil }
        var parts: [String: Any] = [:]
        if let level { parts["level"] = level }
        if !inputLabels.isEmpty { parts["inputLabels"] = inputLabels }
        for (name, isImportant) in [("notes", false), ("important", true)] {
            let notes = notes.filter { $0.isImportant == isImportant }
            if !notes.isEmpty { parts[name] = notes.map { [$0.label, $0.value] } }
        }
        if let responds { parts["responds"] = responds }
        if let point { parts["point"] = [Double(point.x), Double(point.y)] }
        if !actions.isEmpty { parts["actions"] = actions.map(\.name) }
        for (name, isThere) in [("activates", activate != nil), ("adjusts", adjust != nil), ("tellsFocus", focus.contains(where: \.isAskedFor)), ("focused", focus.contains(where: \.isFocused)), ("hearsKeys", isKeyTarget)] where isThere {
            parts[name] = true
        }
        if let role { parts["role"] = role }
        if let shortcut { parts["shortcut"] = shortcut.keys.ariaName }
        // The points of a chart are written once, and not each time that something else about it is.
        guard !parts.isEmpty, let rest = Self.json(parts) else { return chart.map { "{\"chart\":\($0.json)}" } }
        return chart.map { "{\"chart\":\($0.json),\(rest.dropFirst())" } ?? rest
    }
    static func json(_ parts: [String: Any]) -> String? {
        (try? JSONSerialization.data(withJSONObject: parts, options: [.sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) }
    }
}

/// What is done to an element by its name, and not by a touch.
public enum AccessibilityRequest: Int32, Sendable { case activate, escape, increment, decrement, named }

// Each of these is there twice: on any view, and on one of which something was said already.
extension View {
    nonisolated public func accessibilityAction(_ actionKind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.action(actionKind, .init(call: handler))) }
    nonisolated public func accessibilityAction(named name: Text, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityAction(AccessibilityActionKind(named: name), handler) }
    nonisolated public func accessibilityAction(named nameKey: LocalizedStringKey, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityAction(named: Text(nameKey), handler) }
    @_disfavoredOverload
    nonisolated public func accessibilityAction(named nameResource: LocalizedStringResource, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityAction(named: Text(nameResource), handler) }
    @_disfavoredOverload
    nonisolated public func accessibilityAction<S: StringProtocol>(named name: S, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityAction(named: Text(name), handler) }
    /// The view is a value that goes up and down.
    nonisolated public func accessibilityAdjustableAction(_ handler: @escaping (AccessibilityAdjustmentDirection) -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.adjusts(.init(call: handler))) }
    nonisolated public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.heading(level)) }
    nonisolated public func accessibilityInputLabels(_ inputLabels: [Text]) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.inputLabels(inputLabels)) }
    nonisolated public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey]) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityInputLabels(inputLabelKeys.map { Text($0) }) }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels(_ inputLabels: [LocalizedStringResource]) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityInputLabels(inputLabels.map { Text($0) }) }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S]) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityInputLabels(inputLabels.map { Text($0) }) }
    nonisolated public func accessibilityInputLabels(_ inputLabels: [Text], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.inputLabels(inputLabels), isEnabled) }
    nonisolated public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityInputLabels(inputLabelKeys.map { Text($0) }, isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels(_ inputLabels: [LocalizedStringResource], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityInputLabels(inputLabels.map { Text($0) }, isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityInputLabels(inputLabels.map { Text($0) }, isEnabled: isEnabled) }
    nonisolated public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.responds(respondsToUserInteraction)) }
    nonisolated public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.responds(respondsToUserInteraction), isEnabled) }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.activationPoint(.point(activationPoint))) }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.activationPoint(.point(activationPoint)), isEnabled) }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: UnitPoint) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.activationPoint(.unit(activationPoint))) }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: UnitPoint, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.activationPoint(.unit(activationPoint)), isEnabled) }
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ value: Text?, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.custom(key, value, isImportant: importance == .high)) }
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(key, Text(valueKey), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueResource: LocalizedStringResource, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(key, Text(valueResource), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ key: AccessibilityCustomContentKey, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(key, Text(value), importance: importance) }
    nonisolated public func accessibilityCustomContent(_ label: Text, _ value: Text, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.custom(AccessibilityCustomContentKey(label, id: label.spoken(in: EnvironmentValues())), value, isImportant: importance == .high)) }
    nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ value: Text, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(Text(labelKey), value, importance: importance) }
    nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(Text(labelKey), Text(valueKey), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ labelKey: LocalizedStringKey, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(Text(labelKey), Text(value), importance: importance) }

    /// Told when a screen reader or the keys come to the view, which take themselves to it when the value says so.
    nonisolated public func accessibilityFocused(_ condition: AccessibilityFocusState<Bool>.Binding) -> some View { accessibilityFocused(condition, equals: true) }
    nonisolated public func accessibilityFocused<Value: Hashable>(_ binding: AccessibilityFocusState<Value>.Binding, equals value: Value) -> some View { modifier(AccessibilityAttachmentModifier(.focus(.init(call: binding.value.link(equals: value))))) }

    /// An action called what the label says.
    nonisolated public func accessibilityAction<Label: View>(action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        let label = label()
        return accessibilityActions { Button(action: action) { label } }
    }
    /// The buttons are actions of the view, and nobody sees them.
    nonisolated public func accessibilityActions<Content: View>(@ViewBuilder _ content: () -> Content) -> some View { modifier(AccessibilityActionsModifier(content: content().buttonStyle(UnseenButtonStyle()))) }
}
/// A button that nobody sees has a name and does something, and spends nothing on its looks.
private struct UnseenButtonStyle: PrimitiveButtonStyle {
    nonisolated init() {}
    func makeBody(configuration: Configuration) -> some View { configuration.label.modifier(GestureModifier { ["onTap": configuration.tapped] }) }
}
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    nonisolated public func accessibilityAction(_ actionKind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> ModifiedContent<Content, Modifier> { saying(.action(actionKind, .init(call: handler))) }
    nonisolated public func accessibilityAction(named name: Text, _ handler: @escaping () -> Void) -> ModifiedContent<Content, Modifier> { accessibilityAction(AccessibilityActionKind(named: name), handler) }
    nonisolated public func accessibilityAction(named nameKey: LocalizedStringKey, _ handler: @escaping () -> Void) -> ModifiedContent<Content, Modifier> { accessibilityAction(named: Text(nameKey), handler) }
    @_disfavoredOverload
    nonisolated public func accessibilityAction(named nameResource: LocalizedStringResource, _ handler: @escaping () -> Void) -> ModifiedContent<Content, Modifier> { accessibilityAction(named: Text(nameResource), handler) }
    @_disfavoredOverload
    nonisolated public func accessibilityAction<S: StringProtocol>(named name: S, _ handler: @escaping () -> Void) -> ModifiedContent<Content, Modifier> { accessibilityAction(named: Text(name), handler) }
    /// The view is a value that goes up and down.
    nonisolated public func accessibilityAdjustableAction(_ handler: @escaping (AccessibilityAdjustmentDirection) -> Void) -> ModifiedContent<Content, Modifier> { saying(.adjusts(.init(call: handler))) }
    nonisolated public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> ModifiedContent<Content, Modifier> { saying(.heading(level)) }
    nonisolated public func accessibilityInputLabels(_ inputLabels: [Text]) -> ModifiedContent<Content, Modifier> { saying(.inputLabels(inputLabels)) }
    nonisolated public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey]) -> ModifiedContent<Content, Modifier> { accessibilityInputLabels(inputLabelKeys.map { Text($0) }) }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels(_ inputLabels: [LocalizedStringResource]) -> ModifiedContent<Content, Modifier> { accessibilityInputLabels(inputLabels.map { Text($0) }) }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S]) -> ModifiedContent<Content, Modifier> { accessibilityInputLabels(inputLabels.map { Text($0) }) }
    nonisolated public func accessibilityInputLabels(_ inputLabels: [Text], isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.inputLabels(inputLabels), isEnabled) }
    nonisolated public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey], isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityInputLabels(inputLabelKeys.map { Text($0) }, isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels(_ inputLabels: [LocalizedStringResource], isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityInputLabels(inputLabels.map { Text($0) }, isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S], isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityInputLabels(inputLabels.map { Text($0) }, isEnabled: isEnabled) }
    nonisolated public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool = true) -> ModifiedContent<Content, Modifier> { saying(.responds(respondsToUserInteraction)) }
    nonisolated public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.responds(respondsToUserInteraction), isEnabled) }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint) -> ModifiedContent<Content, Modifier> { saying(.activationPoint(.point(activationPoint))) }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.activationPoint(.point(activationPoint)), isEnabled) }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: UnitPoint) -> ModifiedContent<Content, Modifier> { saying(.activationPoint(.unit(activationPoint))) }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: UnitPoint, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.activationPoint(.unit(activationPoint)), isEnabled) }
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ value: Text?, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { saying(.custom(key, value, isImportant: importance == .high)) }
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(key, Text(valueKey), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueResource: LocalizedStringResource, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(key, Text(valueResource), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ key: AccessibilityCustomContentKey, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(key, Text(value), importance: importance) }
    nonisolated public func accessibilityCustomContent(_ label: Text, _ value: Text, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { saying(.custom(AccessibilityCustomContentKey(label, id: label.spoken(in: EnvironmentValues())), value, isImportant: importance == .high)) }
    nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ value: Text, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(Text(labelKey), value, importance: importance) }
    nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(Text(labelKey), Text(valueKey), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ labelKey: LocalizedStringKey, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(Text(labelKey), Text(value), importance: importance) }
}

/// The controls of a view that is never seen are what can be done to another.
private struct AccessibilityActionsModifier: PrimitiveModifier {
    let content: any View
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { AccessibilityActionsItem(self, inner, node) }
}
@MainActor private final class AccessibilityActionsItem: ModifierItem<AccessibilityActionsModifier> {
    private let side = SideView()
    override func bring() { _ = side.item(modifier.content, .center, node) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let last = pass.elements.count
        wrap(frame, proposal, &pass, [:])
        var details = SpokenDetails()
        details.actions = side.controls(modifier.content, node, pass).map { ($0.name, $0.press) }
        if node.environment.isEnabled { pass.elements[last].describe([:], details) }
    }
    override func unmount() {
        super.unmount()
        side.unmount()
    }
}
extension LayoutItem {
    /// The controls in it that can be used, by their names, as if it were laid out.
    func controls(_ pass: RenderPass) -> [Element.Control] {
        var unseen = pass.fresh()
        unseen.ghosts = nil
        let size = measure(.unspecified)
        render(CGRect(origin: .zero, size: size), .unspecified, &unseen)
        return unseen.elements.flatMap(\.controls)
    }
}

// MARK: Focus

/// Where a screen reader or the keys are, among the views that say so.
@propertyWrapper public struct AccessibilityFocusState<Value: Hashable>: DynamicProperty {
    @propertyWrapper public struct Binding {
        let value: FocusState<Value>.Binding
        public var wrappedValue: Value { get { value.wrappedValue } nonmutating set { value.wrappedValue = newValue } }
        public var projectedValue: AccessibilityFocusState<Value>.Binding { self }
    }
    private var state: FocusState<Value>
    public init() where Value == Bool { state = FocusState() }
    public init<T: Hashable>() where Value == T? { state = FocusState() }
    public var wrappedValue: Value { get { state.wrappedValue } nonmutating set { state.wrappedValue = newValue } }
    public var projectedValue: AccessibilityFocusState<Value>.Binding { Binding(value: state.projectedValue) }
}
extension AccessibilityFocusState: @unchecked Sendable where Value: Sendable {}
