import Foundation

/// Which gestures a view hears: the one that is put on it, and those of the views in it.
public struct GestureMask: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let none: GestureMask = [], gesture = GestureMask(rawValue: 1), subviews = GestureMask(rawValue: 2), all: GestureMask = [.gesture, .subviews]
}

/// Callbacks of the engine on an element around the content, for what is not a gesture of an app's.
struct GestureModifier: PrimitiveModifier {
    let handlers: @MainActor () -> [String: Element.Handler]
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { GestureItem(self, inner, node) }
}
/// What is out of use does nothing, but still keeps a touch from what lies behind it. What it is in still hears a tap.
private let outOfUse: [String: Element.Handler] = ["onTouch": { _ in }]
@MainActor private final class GestureItem: ModifierItem<GestureModifier> {
    override var hitShape: ((CGSize) -> HitShape)? { inner.hitShape }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let handlers = modifier.handlers()
        wrap(frame, proposal, &pass, [:], handlers: node.environment.isEnabled ? handlers.mapValues { handler in
            { event in
                var event = event
                event.size = frame.size
                handler(event)
            }
        } : handlers.isEmpty ? [:] : outOfUse)
    }
}

struct GestureAttachment<G: Gesture>: PrimitiveModifier {
    enum Priority { case low, high, none }
    nonisolated(unsafe) let gesture: G
    var priority = Priority.low
    var mask = GestureMask.all
    var isEnabled = true
    nonisolated init(_ gesture: G, _ priority: Priority = .low, _ mask: GestureMask = .all, isEnabled: Bool = true) {
        (self.gesture, self.priority, self.mask, self.isEnabled) = (gesture, priority, mask, isEnabled)
    }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { AttachmentItem(self, inner, node) }
}
@MainActor private final class AttachmentItem<G: Gesture>: ModifierItem<GestureAttachment<G>> {
    private var recognizer: _Recognizer<G.Value>?
    private var context: _GestureContext!
    private var isOutside = false
    private var shape: HitShape?
    override var hitShape: ((CGSize) -> HitShape)? { inner.hitShape }

    override func take(_ modifier: Any) {
        super.take(modifier)
        recognizer?.take(self.modifier.gesture)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard modifier.isEnabled else {
            stop()
            return wrap(frame, proposal, &pass, [:])
        }
        var handlers: [String: Element.Handler] = [:], attributes: [String: AttributeValue] = [:]
        var hidden: Set<String> = modifier.mask.contains(.subviews) ? [] : Element.gestures
        if modifier.mask.contains(.gesture) {
            let recognizer = recognizer ?? make()
            // All of a box is hit anyway.
            shape = inner.hitShape?(frame.size)
            if shape?.path.boxRadius(frame.size) == 0 { shape = nil }
            if let shape { attributes = shape.extensions(of: frame.size) }
            context.spaces = pass.spaces
            let needs = recognizer.needs
            // Beside all others, it only listens to the fingers.
            context.isRaw = needs.isRaw || modifier.priority == .none
            let names = !context.isRaw ? needs.names : modifier.priority == .none ? ["onTouch"] : needs.names.union(["onTouch"])
            for name in names {
                handlers[name] = { [weak self] event in
                    var event = event
                    event.size = frame.size
                    self?.handle(name, event)
                }
            }
            if modifier.priority == .high { hidden.formUnion(needs.names.subtracting(["onTouch"])) }
            if names.contains("onLongPress"), let press = needs.pressDuration { attributes["longPressDuration"] = .number(press) }
        }
        wrap(frame, proposal, &pass, attributes, handlers: node.environment.isEnabled ? handlers : handlers.isEmpty ? [:] : outOfUse)
        if !node.environment.isEnabled { stop() }
        if !hidden.isEmpty { for index in pass.elements[pass.elements.count - 1].children.indices { pass.elements[pass.elements.count - 1].children[index].ignore(hidden) } }
    }
    private func make() -> _Recognizer<G.Value> {
        context = _GestureContext(node)
        context.wake = { [weak self] in self?.recognizer?.handle(.time) }
        let recognizer = G._makeRecognizer(modifier.gesture, context)
        self.recognizer = recognizer
        return recognizer
    }
    private func handle(_ name: String, _ event: ElementEvent) {
        guard let recognizer else { return }
        let isTouch = name == "onTouch"
        // In a gesture that is told from the fingers, the engine's own only keep others away.
        guard isTouch || !context.isRaw else { return }
        if name.hasSuffix("Tap") || event.state == 0 && !(isTouch && event.locations.count > 1) {
            isOutside = shape.map { !$0.contains(event.location) } ?? false
            if recognizer.isOver { recognizer.reset() }
        }
        guard !isOutside else { return }
        recognizer.handle(isTouch ? .touch(event) : .event(name, event))
    }
    private func stop() {
        guard let recognizer else { return }
        if !recognizer.isOver { recognizer.handle(.cancel) }
        recognizer.reset()
    }
    override func unmount() {
        super.unmount()
        stop()
    }
}
extension Element {
    static let gestures: Set = ["onTap", "onDoubleTap", "onLongPress", "onDrag", "onPinch", "onRotate", "onTouch"]
    /// Hears no more of these, here and in all that is in it.
    fileprivate mutating func ignore(_ names: Set<String>) {
        for name in names where handlers[name] != nil { (handlers[name], attributes[name]) = (nil, nil) }
        for index in children.indices { children[index].ignore(names) }
    }
}

extension View {
    nonisolated public func gesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View { modifier(GestureAttachment(gesture, .low, mask)) }
    nonisolated public func gesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View { modifier(GestureAttachment(gesture, .low, isEnabled: isEnabled)) }
    /// Before the gestures of the views in it.
    nonisolated public func highPriorityGesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View { modifier(GestureAttachment(gesture, .high, mask)) }
    nonisolated public func highPriorityGesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View { modifier(GestureAttachment(gesture, .high, isEnabled: isEnabled)) }
    /// Together with the gestures of the views in it.
    nonisolated public func simultaneousGesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View { modifier(GestureAttachment(gesture, .none, mask)) }
    nonisolated public func simultaneousGesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View { modifier(GestureAttachment(gesture, .none, isEnabled: isEnabled)) }

    nonisolated public func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> some View { modifier(TapModifier(count: count, action: action)) }
    nonisolated public func onTapGesture(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local, perform action: @escaping (CGPoint) -> Void) -> some View {
        modifier(SpatialTapModifier(gesture: SpatialTapGesture(count: count, coordinateSpace: coordinateSpace), action: action))
    }
    nonisolated public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform action: @escaping () -> Void,
                                               onPressingChanged: ((Bool) -> Void)? = nil) -> some View {
        modifier(LongPressModifier(gesture: LongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance), action: action, pressing: onPressingChanged))
    }
    @_disfavoredOverload
    nonisolated public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, pressing: ((Bool) -> Void)? = nil, perform action: @escaping () -> Void) -> some View {
        onLongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance, perform: action, onPressingChanged: pressing)
    }

    /// Told when a pointer comes over the view and when it leaves it.
    nonisolated public func onHover(perform action: @escaping (Bool) -> Void) -> some View {
        modifier(GestureModifier { ["onHoverChange": { action(($0.fields["hovered"] as? NSNumber)?.boolValue ?? false) }] })
    }
}
private struct TapModifier: ViewModifier {
    let count: Int
    nonisolated(unsafe) let action: () -> Void
    nonisolated init(count: Int, action: @escaping () -> Void) { (self.count, self.action) = (count, action) }
    func body(content: Content) -> some View { content.gesture(TapGesture(count: count).onEnded(action)) }
}
private struct SpatialTapModifier: ViewModifier {
    let gesture: SpatialTapGesture
    nonisolated(unsafe) let action: (CGPoint) -> Void
    nonisolated init(gesture: SpatialTapGesture, action: @escaping (CGPoint) -> Void) { (self.gesture, self.action) = (gesture, action) }
    func body(content: Content) -> some View { content.gesture(gesture.onEnded { action($0.location) }) }
}
private struct LongPressModifier: ViewModifier {
    let gesture: LongPressGesture
    nonisolated(unsafe) let action: () -> Void
    nonisolated(unsafe) let pressing: ((Bool) -> Void)?
    /// Whether a press goes on: it ends when it has become a long one, and when it has not.
    @GestureState(reset: { _, _ in }) private var isPressing: Bool?
    nonisolated init(gesture: LongPressGesture, action: @escaping () -> Void, pressing: ((Bool) -> Void)?) { (self.gesture, self.action, self.pressing) = (gesture, action, pressing) }
    func body(content: Content) -> some View {
        content.gesture(gesture.updating($isPressing) { value, state, _ in state = value }.onEnded { _ in action() })
            .onChange(of: isPressing) { _, now in pressing?(now != nil) }
    }
}

// MARK: Where a view is hit

public struct ContentShapeKinds: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// Where the gestures on the view are heard.
    public static let interaction = ContentShapeKinds(rawValue: 1)
}
struct HitShape {
    let path: Path
    let isEvenOdd: Bool
    func contains(_ point: CGPoint) -> Bool { path.covers(point, isEvenOdd: isEvenOdd) }
    /// How far it goes beyond the view itself.
    func extensions(of size: CGSize) -> [String: AttributeValue] {
        guard let bounds = path.extent else { return [:] }
        var attributes: [String: AttributeValue] = [:]
        for (name, length) in [("Left", -bounds.minX), ("Top", -bounds.minY), ("Right", bounds.maxX - size.width), ("Bottom", bounds.maxY - size.height)] where length > 0 {
            attributes["touchAreaExtension" + name] = .number(Double(length))
        }
        return attributes
    }
}
private struct ContentShapeModifier: PrimitiveModifier {
    let shape: (any Shape)?
    let isEvenOdd: Bool
    nonisolated init(shape: (any Shape)?, isEvenOdd: Bool) { (self.shape, self.isEvenOdd) = (shape, isEvenOdd) }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ContentShapeItem(self, inner, node) }
}
@MainActor private final class ContentShapeItem: ModifierItem<ContentShapeModifier> {
    override var hitShape: ((CGSize) -> HitShape)? {
        guard let shape = modifier.shape else { return inner.hitShape }
        return { [modifier] size in HitShape(path: shape.path(in: CGRect(origin: .zero, size: size)), isEvenOdd: modifier.isEvenOdd) }
    }
}
extension View {
    nonisolated public func contentShape<S: Shape>(_ shape: S, eoFill: Bool = false) -> some View { modifier(ContentShapeModifier(shape: shape, isEvenOdd: eoFill)) }
    nonisolated public func contentShape<S: Shape>(_ kind: ContentShapeKinds, _ shape: S, eoFill: Bool = false) -> some View {
        modifier(ContentShapeModifier(shape: kind.contains(.interaction) ? shape : nil, isEvenOdd: eoFill))
    }
}
