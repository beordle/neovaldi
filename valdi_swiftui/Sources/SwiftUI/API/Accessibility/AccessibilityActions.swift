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
/// Under which name actions are found together.
public struct AccessibilityActionCategory: Equatable, Sendable {
    private enum Kind: Equatable, Sendable { case `default`, edit, named(Text) }
    private let kind: Kind
    /// Beside the view's other actions, under no name of their own.
    public static let `default` = AccessibilityActionCategory(kind: .default)
    /// What changes a text.
    public static let edit = AccessibilityActionCategory(kind: .edit)
    private init(kind: Kind) { self.kind = kind }
    public init(_ name: Text) { kind = .named(name) }
    public init(_ nameKey: LocalizedStringKey) { self.init(Text(nameKey)) }
    @_disfavoredOverload
    public init(_ nameResource: LocalizedStringResource) { self.init(Text(nameResource)) }
    @_disfavoredOverload
    public init(_ name: some StringProtocol) { self.init(Text(name)) }
    func name(in environment: EnvironmentValues) -> String? {
        switch kind {
        case .default: nil
        case .edit: environment.locale.word("编辑", "Edit")
        case .named(let name): name.spoken(in: environment)
        }
    }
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
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent(_ label: LocalizedStringResource, _ value: Text, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(Text(label), value, importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent(_ label: LocalizedStringResource, _ valueResource: LocalizedStringResource, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(Text(label), Text(valueResource), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ label: LocalizedStringResource, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityCustomContent(Text(label), Text(value), importance: importance) }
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
    nonisolated public func accessibilityActions<Content: View>(@ViewBuilder _ content: () -> Content) -> some View { accessibilityActions(category: .default, content) }
    /// They are found together, under the name of the category.
    nonisolated public func accessibilityActions<Content: View>(category: AccessibilityActionCategory, @ViewBuilder _ content: () -> Content) -> some View {
        modifier(AccessibilityActionsModifier(category: category, content: content().buttonStyle(UnseenButtonStyle())))
    }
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
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent(_ label: LocalizedStringResource, _ value: Text, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(Text(label), value, importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent(_ label: LocalizedStringResource, _ valueResource: LocalizedStringResource, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(Text(label), Text(valueResource), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ label: LocalizedStringResource, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(Text(label), Text(value), importance: importance) }
    nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(Text(labelKey), Text(valueKey), importance: importance) }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ labelKey: LocalizedStringKey, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Content, Modifier> { accessibilityCustomContent(Text(labelKey), Text(value), importance: importance) }
}

/// The controls of a view that is never seen are what can be done to another.
private struct AccessibilityActionsModifier: PrimitiveModifier {
    let category: AccessibilityActionCategory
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
        let actions = side.controls(modifier.content, node, pass).map { SpokenDetails.Action(name: $0.name, perform: $0.press) }
        if let category = modifier.category.name(in: node.environment) { details.groups = [SpokenDetails.Group(name: category, isRotor: false, actions: actions)] } else { details.actions = actions }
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
