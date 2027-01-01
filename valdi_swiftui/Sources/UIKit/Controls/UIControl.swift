import CoreGraphics
import FoundationAdditions

/// Something in a menu, or that a control does.
@preconcurrency @MainActor open class UIMenuElement: NSObject {
    public enum State: Int, Sendable { case off = 0, on, mixed }
    public struct Attributes: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let disabled = Attributes(rawValue: 1), destructive = Attributes(rawValue: 2), hidden = Attributes(rawValue: 4), keepsMenuPresented = Attributes(rawValue: 8)
    }
    open fileprivate(set) var title: String, image: UIImage?
    fileprivate init(title: String, image: UIImage?) { (self.title, self.image) = (title, image) }
}
public typealias UIActionHandler = (UIAction) -> Void
open class UIAction: UIMenuElement {
    public struct Identifier: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
    }
    public let identifier: Identifier
    open var discoverabilityTitle: String?, attributes: Attributes, state: State
    /// Who did it.
    open fileprivate(set) var sender: Any?
    private let handler: UIActionHandler
    public init(title: String = "", image: UIImage? = nil, identifier: Identifier? = nil, discoverabilityTitle: String? = nil, attributes: Attributes = [], state: State = .off, handler: @escaping UIActionHandler) {
        (self.identifier, self.discoverabilityTitle, self.attributes, self.state, self.handler) = (identifier ?? Identifier(UUID().uuidString), discoverabilityTitle, attributes, state, handler)
        super.init(title: title, image: image)
    }
    open override var title: String { get { super.title } set { super.title = newValue } }
    open override var image: UIImage? { get { super.image } set { super.image = newValue } }
    func perform(_ sender: Any?) {
        self.sender = sender
        handler(self)
        self.sender = nil
    }
}

/// A view that tells the app what the user does with it.
open class UIControl: UIView {
    public struct Event: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let touchDown = Event(rawValue: 1), touchDownRepeat = Event(rawValue: 2), touchDragInside = Event(rawValue: 4), touchDragOutside = Event(rawValue: 8)
        public static let touchDragEnter = Event(rawValue: 16), touchDragExit = Event(rawValue: 32), touchUpInside = Event(rawValue: 64), touchUpOutside = Event(rawValue: 128), touchCancel = Event(rawValue: 256)
        public static let valueChanged = Event(rawValue: 1 << 12), primaryActionTriggered = Event(rawValue: 1 << 13), menuActionTriggered = Event(rawValue: 1 << 14)
        public static let editingDidBegin = Event(rawValue: 1 << 16), editingChanged = Event(rawValue: 1 << 17), editingDidEnd = Event(rawValue: 1 << 18), editingDidEndOnExit = Event(rawValue: 1 << 19)
        public static let allTouchEvents = Event(rawValue: 0xFFF), allEditingEvents = Event(rawValue: 0xF0000), allEvents = Event(rawValue: 0xFFFF_FFFF)
    }
    public struct State: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let normal: State = [], highlighted = State(rawValue: 1), disabled = State(rawValue: 2), selected = State(rawValue: 4), focused = State(rawValue: 8)
    }
    public override init(frame: CGRect) { super.init(frame: frame) }
    public init(frame: CGRect, primaryAction: UIAction?) {
        super.init(frame: frame)
        if let primaryAction { addAction(primaryAction, for: .primaryActionTriggered) }
    }
    open var isEnabled = true { didSet { if isEnabled != oldValue { _changed() } } }
    open var isSelected = false { didSet { if isSelected != oldValue { _changed() } } }
    open var isHighlighted = false { didSet { if isHighlighted != oldValue { _changed() } } }
    open var state: State { [isEnabled ? [] : .disabled, isSelected ? .selected : [], isHighlighted ? .highlighted : []] }

    private struct Target {
        weak var object: AnyObject?
        /// Nobody in particular: whoever has the keyboard, and those after them.
        let isAnyone: Bool
        let action: Selector
        var events: Event
    }
    private var targets: [Target] = [], actions: [(action: UIAction, events: Event)] = []
    /// The target is not kept.
    open func addTarget(_ target: Any?, action: Selector, for controlEvents: Event) { targets.append(Target(object: target as AnyObject?, isAnyone: target == nil, action: action, events: controlEvents)) }
    open func addAction(_ action: UIAction, for controlEvents: Event) {
        if let known = actions.firstIndex(where: { $0.action.identifier == action.identifier }) { actions[known] = (action, actions[known].events.union(controlEvents)) } else { actions.append((action, controlEvents)) }
    }
    open func removeAction(_ action: UIAction, for controlEvents: Event) { removeAction(identifiedBy: action.identifier, for: controlEvents) }
    open func removeAction(identifiedBy actionIdentifier: UIAction.Identifier, for controlEvents: Event) {
        for index in actions.indices where actions[index].action.identifier == actionIdentifier { actions[index].events.subtract(controlEvents) }
        actions.removeAll { $0.events.isEmpty }
    }
    open var allTargets: Set<AnyHashable> { Set(targets.compactMap { ($0.object as? NSObject).map(AnyHashable.init) }) }
    open var allControlEvents: Event { targets.reduce(into: actions.reduce(into: []) { $0.formUnion($1.events) }) { $0.formUnion($1.events) } }
    open func sendAction(_ action: Selector, to target: Any?, for event: UIEvent?) { UIApplication.shared.sendAction(action, to: target, from: self, for: event) }
    open func sendAction(_ action: UIAction) { action.perform(self) }
    open func sendActions(for controlEvents: Event) {
        targets.removeAll { !$0.isAnyone && $0.object == nil }
        for one in targets where !one.events.isDisjoint(with: controlEvents) { sendAction(one.action, to: one.object, for: nil) }
        for one in actions where !one.events.isDisjoint(with: controlEvents) { sendAction(one.action) }
    }
}
