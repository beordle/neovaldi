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
private let outOfUse: Element.Handler = { _ in }
@MainActor private final class GestureItem: ModifierItem<GestureModifier> {
    /// The gestures that last, and those of them that have begun: they hear their end also when the view went out of use meanwhile.
    private static let lasting: Set = ["onTouch", "onDrag", "onPinch"]
    private var begun: Set<String> = []
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let isEnabled = node.environment.isEnabled, all = modifier.handlers()
        var handlers: [String: Element.Handler] = [:]
        for (name, handler) in all where isEnabled || begun.contains(name) {
            handlers[name] = { [weak self] event in
                if Self.lasting.contains(name), let self {
                    let wasOn = event.state == 2 ? begun.remove(name) != nil : begun.contains(name)
                    if isEnabled { if event.state != 2 { begun.insert(name) } } else if event.state != 2 || !wasOn { return }
                }
                var event = event
                event.size = frame.size
                ElementEvent.handled = event
                defer { ElementEvent.handled = nil }
                handler(event)
            }
        }
        if !isEnabled, !all.isEmpty, handlers["onTouch"] == nil { handlers["onTouch"] = outOfUse }
        wrap(frame, proposal, &pass, [:], handlers: handlers)
    }
}

struct GestureAttachment<G: Gesture>: PrimitiveModifier {
    nonisolated(unsafe) let gesture: G
    var priority = GesturePriority.low
    var mask = GestureMask.all
    var isEnabled = true
    nonisolated init(_ gesture: G, _ priority: GesturePriority = .low, _ mask: GestureMask = .all, isEnabled: Bool = true) {
        (self.gesture, self.priority, self.mask, self.isEnabled) = (gesture, priority, mask, isEnabled)
    }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { AttachmentItem(self, inner, node) }
}
@MainActor private final class AttachmentItem<G: Gesture>: ModifierItem<GestureAttachment<G>>, TouchHearer {
    private var recognizer: _Recognizer<G.Value>?
    private var context: _GestureContext!
    private var isOutside = false
    private var shape: HitShape?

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
            shape = inner.hitShape(frame.size, proposal)
            if shape?.path.boxCorners(frame.size)?.radii == RectangleCornerRadii() { shape = nil }
            if let shape { attributes = shape.extensions(of: frame.size) }
            context.spaces = pass.spaces
            let needs = recognizer.needs
            // Beside all others, it only listens to the fingers.
            context.isRaw = needs.isRaw || modifier.priority == .beside
            let names = !context.isRaw ? needs.names : modifier.priority == .beside ? ["onTouch"] : needs.names.union(["onTouch"])
            for name in names {
                handlers[name] = { [weak self] event in
                    guard let self else { return }
                    var event = event
                    event.size = frame.size
                    // In a gesture that is told from the fingers, the engine's own only keep others away.
                    guard name == "onTouch" || !self.context.isRaw, !self.isEnding || event.state == 2 && self.standing.isDown else { return }
                    // There may have been no frame for long.
                    self.graph.clock.look()
                    self.graph.touches.hear(self, name, event)
                }
            }
            // One that has the finger as soon as it is down leaves nothing to the views in it.
            if modifier.priority == .high { hidden.formUnion(needs.isImmediate ? Element.gestures : needs.names.subtracting(["onTouch"])) }
            if names.contains("onLongPress"), let press = needs.pressDuration { attributes["longPressDuration"] = .number(press) }
        }
        // What has begun hears its end also when the view goes out of use meanwhile, and nothing else.
        isEnding = !node.environment.isEnabled && isGoing && standing.isDown
        let isUsed = (node.environment.isEnabled || isEnding) && !handlers.isEmpty
        wrap(frame, proposal, &pass, attributes, handlers: isUsed ? handlers : handlers.isEmpty ? [:] : ["onTouch": outOfUse])
        if isUsed { graph.touches.join(self) } else { stop() }
        if !hidden.isEmpty { for index in pass.elements[pass.elements.count - 1].children.indices { pass.elements[pass.elements.count - 1].children[index].ignore(hidden) } }
    }
    private func make() -> _Recognizer<G.Value> {
        context = _GestureContext(node)
        context.wake = { [weak self] in
            self?.recognizer?.handle(.time)
            self?.graph.touches.settle()
        }
        let recognizer = G._makeRecognizer(modifier.gesture, context)
        self.recognizer = recognizer
        return recognizer
    }

    // MARK: Among others
    var precedence: GesturePriority { modifier.priority }
    var standing = TouchStanding()
    var kept: [(name: String, event: ElementEvent)] = []
    /// Whether a finger came to it, and whether another gesture has got that.
    private var isBegun = false, isOut = false, isEnding = false
    var isGoing: Bool { isBegun && !isOut && recognizer?.isOver == false }
    var isUndecided: Bool { isGoing && recognizer?.hasFinger == false }
    var hasFinger: Bool { !isOut && (standing.isDown || standing.isLetGo) && recognizer?.hasFinger == true }

    func hear(_ name: String, _ event: ElementEvent) {
        guard let recognizer else { return }
        let isTouch = name == "onTouch", isTap = name.hasSuffix("Tap")
        if isTap || event.state == 0 && !(isTouch && event.locations.count > 1) {
            isOutside = shape.map { !$0.contains(event.location) } ?? false
            (isBegun, isOut) = (!isOutside, false)
            if recognizer.isOver { recognizer.reset() }
        }
        guard !isOutside, !isOut else { return }
        standing = TouchStanding(isDown: !isTap && event.state != 2, isLetGo: isTap || event.state == 2)
        recognizer.handle(isTouch ? .touch(event) : .event(name, event))
    }
    func giveUp() {
        kept = []
        if isGoing { recognizer?.handle(.cancel) }
        isOut = true
    }
    private func stop() {
        guard let recognizer else { return }
        if !recognizer.isOver { recognizer.handle(.cancel) }
        recognizer.reset()
        (kept, isBegun, standing) = ([], false, TouchStanding())
        graph.touches.leave(self)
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
    nonisolated public func simultaneousGesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View { modifier(GestureAttachment(gesture, .beside, mask)) }
    nonisolated public func simultaneousGesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View { modifier(GestureAttachment(gesture, .beside, isEnabled: isEnabled)) }

    nonisolated public func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> some View { modifier(TapModifier(count: count, action: action)) }
    nonisolated public func onTapGesture(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local, perform action: @escaping (CGPoint) -> Void) -> some View {
        modifier(SpatialTapModifier(gesture: SpatialTapGesture(count: count, coordinateSpace: coordinateSpace), action: action))
    }
    nonisolated public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform action: @escaping () -> Void,
                                               onPressingChanged: ((Bool) -> Void)? = nil) -> some View {
        gesture(PressGesture(gesture: LongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance), action: action, pressing: onPressingChanged))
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
/// Whether a pointer is over a view, and where.
@frozen public enum HoverPhase: Equatable, Sendable { case active(CGPoint), ended }
private struct HoverModifier: PrimitiveModifier {
    let space: CoordinateSpace
    nonisolated(unsafe) let action: (HoverPhase) -> Void
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { HoverItem(self, inner, node) }
}
/// The engine says when a pointer comes and goes, and the window where it is.
@MainActor private final class HoverItem: ModifierItem<HoverModifier> {
    private var isOver = false
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let isEnabled = node.environment.isEnabled, place = pass.place(of: frame), spaces = pass.spaces
        let tell = { [weak self] (point: CGPoint) in
            guard let self else { return }
            let at = switch modifier.space { case .local: place.now.coordinates.inside(point); case .global: point; case .named(let name): spaces[name]?.now.coordinates.inside(point) ?? point }
            modifier.action(.active(at))
        }
        graph.hovering[ObjectIdentifier(self)] = isOver && isEnabled ? tell : nil
        wrap(frame, proposal, &pass, [:], handlers: isEnabled || isOver ? ["onHoverChange": { [weak self] event in
            guard let self else { return }
            isOver = (event.fields["hovered"] as? NSNumber)?.boolValue ?? false
            graph.hovering[ObjectIdentifier(self)] = isOver ? tell : nil
            if isOver { tell(graph.pointer) } else { modifier.action(.ended) }
        }] : [:])
    }
    override func unmount() {
        super.unmount()
        graph.hovering[ObjectIdentifier(self)] = nil
    }
}
extension View {
    /// Told where a pointer is as it moves over the view, and when it leaves it.
    nonisolated public func onContinuousHover(coordinateSpace: some CoordinateSpaceProtocol = .local, perform action: @escaping (HoverPhase) -> Void) -> some View {
        modifier(HoverModifier(space: coordinateSpace.coordinateSpace, action: action))
    }
    @_disfavoredOverload
    nonisolated public func onContinuousHover(coordinateSpace: CoordinateSpace = .local, perform action: @escaping (HoverPhase) -> Void) -> some View {
        modifier(HoverModifier(space: coordinateSpace, action: action))
    }
}
private struct TapModifier: ViewModifier {
    let count: Int
    nonisolated(unsafe) let action: () -> Void
    nonisolated init(count: Int, action: @escaping () -> Void) { (self.count, self.action) = (count, action) }
    func body(content: Content) -> some View { content.gesture(TapGesture(count: count).onEnded(action)) }
}
private struct SpatialTapModifier: ViewModifier {
    nonisolated(unsafe) let gesture: SpatialTapGesture
    nonisolated(unsafe) let action: (CGPoint) -> Void
    nonisolated init(gesture: SpatialTapGesture, action: @escaping (CGPoint) -> Void) { (self.gesture, self.action) = (gesture, action) }
    func body(content: Content) -> some View { content.gesture(gesture.onEnded { action($0.location) }) }
}

/// A long press that tells of each press, as soon as it begins and ends: also of one that is over before the views are shown anew.
nonisolated private struct PressGesture: Gesture {
    typealias Value = Bool
    typealias Body = Never
    let gesture: LongPressGesture
    let action: () -> Void
    let pressing: ((Bool) -> Void)?
    @MainActor static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Bool> {
        var isPressing = false
        func tell(_ gesture: Self, _ now: Bool) {
            guard now != isPressing else { return }
            isPressing = now
            gesture.pressing?(now)
        }
        return ActionRecognizer(gesture, LongPressGesture._makeRecognizer(gesture.gesture, context), base: \.gesture) { gesture, phase in
            if case .failed = phase { return tell(gesture, false) }
            tell(gesture, true)
            guard case .ended = phase else { return }
            gesture.action()
            tell(gesture, false)
        }
    }
}

// MARK: Where a view is hit

public struct ContentShapeKinds: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// Where the gestures on the view are heard.
    public static let interaction = ContentShapeKinds(rawValue: 1)
    /// What is carried when the view is dragged, and what stands over its menu, are cut to the shape.
    public static let dragPreview = ContentShapeKinds(rawValue: 2), contextMenuPreview = ContentShapeKinds(rawValue: 4)
    /// The place that a screen reader is told of, and outlines, is that of the shape.
    public static let accessibility = ContentShapeKinds(rawValue: 32)
}
struct HitShape {
    let path: Path
    let isEvenOdd: Bool
    /// The same, where what it is of lies at a place in something else.
    func moved(by way: CGPoint) -> HitShape {
        way == .zero ? self : HitShape(path: path.offsetBy(dx: way.x, dy: way.y), isEvenOdd: isEvenOdd)
    }
    func contains(_ point: CGPoint) -> Bool { path.contains(point, eoFill: isEvenOdd) }
    /// How far it goes beyond the view itself.
    func extensions(of size: CGSize) -> [String: AttributeValue] {
        let bounds = path.boundingRect
        guard !bounds.isNull else { return [:] }
        var attributes: [String: AttributeValue] = [:]
        for (name, length) in [("Left", -bounds.minX), ("Top", -bounds.minY), ("Right", bounds.maxX - size.width), ("Bottom", bounds.maxY - size.height)] where length > 0 {
            attributes["touchAreaExtension" + name] = .number(Double(length))
        }
        return attributes
    }
}
private struct ContentShapeModifier: PrimitiveModifier {
    let kinds: ContentShapeKinds
    let shape: any Shape
    let isEvenOdd: Bool
    nonisolated init(kinds: ContentShapeKinds = .interaction, shape: any Shape, isEvenOdd: Bool) { (self.kinds, self.shape, self.isEvenOdd) = (kinds, shape, isEvenOdd) }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ContentShapeItem(self, inner, node) }
}
@MainActor private final class ContentShapeItem: ModifierItem<ContentShapeModifier> {
    override func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? {
        guard modifier.kinds.contains(.interaction) else { return super.hitShape(size, proposal) }
        return HitShape(path: modifier.shape.path(in: CGRect(origin: .zero, size: size)), isEvenOdd: modifier.isEvenOdd)
    }
    override func contentShape(_ kind: ContentShapeKinds) -> (any Shape)? { modifier.kinds.contains(kind) ? modifier.shape : inner.contentShape(kind) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard modifier.kinds.contains(.accessibility) else { return inner.render(frame, proposal, &pass) }
        wrap(frame, proposal, &pass, [:])
        let bounds = modifier.shape.path(in: CGRect(origin: .zero, size: frame.size)).boundingRect
        guard !bounds.isNull else { return }
        var details = SpokenDetails()
        details.frame = bounds
        pass.elements[pass.elements.count - 1].describe([:], details)
    }
}
extension View {
    nonisolated public func contentShape<S: Shape>(_ shape: S, eoFill: Bool = false) -> some View { modifier(ContentShapeModifier(shape: shape, isEvenOdd: eoFill)) }
    nonisolated public func contentShape<S: Shape>(_ kind: ContentShapeKinds, _ shape: S, eoFill: Bool = false) -> some View {
        modifier(ContentShapeModifier(kinds: kind, shape: shape, isEvenOdd: eoFill))
    }
}
