import Foundation

/// How far a gesture has got.
public enum _GesturePhase<Value> { case possible, active(Value), ended(Value), failed }

public enum _GestureInput {
    /// The engine recognized something, and lets no other gesture have it.
    case event(String, ElementEvent)
    /// What the fingers do, whoever else hears of it.
    case touch(ElementEvent)
    /// Something that was waited for is due.
    case time
    /// Nothing more comes.
    case cancel

    /// Whether the fingers have left.
    var isEnd: Bool {
        switch self {
        case .event(_, let event), .touch(let event): event.state == 2
        case .time, .cancel: false
        }
    }
}

/// What a gesture asks of the engine.
///
/// A gesture that the engine knows is left to it: it settles which of several gets the fingers, also with a scroll view. What
/// it does not know is told from the fingers themselves, and the engine is asked for what comes closest, so that others keep out.
struct GestureNeeds {
    /// Names of the engine's callbacks.
    var names: Set<String>
    var isRaw = false
    /// Whether it has a finger as soon as that is down.
    var isImmediate = false
    /// How long a press is a long one.
    var pressDuration: Double?
    static func both(_ a: GestureNeeds, _ b: GestureNeeds) -> GestureNeeds {
        GestureNeeds(names: a.names.union(b.names), isRaw: a.isRaw || b.isRaw, isImmediate: a.isImmediate || b.isImmediate, pressDuration: a.pressDuration ?? b.pressDuration)
    }
    /// The engine gives the fingers to one of these.
    var areRivals: Bool { names.isSuperset(of: ["onTap", "onDoubleTap"]) || names.contains("onLongPress") && !names.isDisjoint(with: ["onDrag", "onPinch", "onRotate"]) }
}

/// What the recognizers of one gesture have in common: the view that it is on.
@MainActor public final class _GestureContext {
    unowned let node: _ViewNode
    var isRaw = false
    var spaces: [AnyHashable: WindowPlace] = [:]
    var wake: () -> Void = {}
    var clock: MotionClock { node.graph.clock }
    init(_ node: _ViewNode) { self.node = node }

    /// Where the event is, as seen from a coordinate space.
    func point(_ event: ElementEvent, _ space: CoordinateSpace) -> CGPoint {
        let window = CGPoint(x: event.number("absoluteX"), y: event.number("absoluteY"))
        switch space {
        case .local: return event.location
        case .global: return window
        case .named(let name):
            return spaces[name]?.now.coordinates.inside(window) ?? window
        }
    }
    func wait(_ owner: AnyObject, _ seconds: Double) { clock.call(owner, at: clock.time + seconds) { [weak self] in self?.wake() } }
    /// When the event was, by any clock that goes forward.
    func time(_ event: ElementEvent) -> Double { event.fields["eventTime"] == nil ? clock.time : event.number("eventTime") }
}

/// Follows one gesture on one view.
@MainActor open class _Recognizer<Value> {
    final var phase = _GesturePhase<Value>.possible
    var needs: GestureNeeds { GestureNeeds(names: []) }
    /// Whether it is this gesture that the finger is about, and no other that it would go before.
    var hasFinger: Bool {
        switch phase {
        case .active, .ended: true
        case .possible, .failed: false
        }
    }
    /// The gesture as the view has it now.
    func take(_ gesture: Any) {}
    func handle(_ input: _GestureInput) {}
    /// Begins anew.
    func reset() { phase = .possible }
    final var isOver: Bool {
        switch phase {
        case .ended, .failed: true
        default: false
        }
    }
}

// MARK: Recognizers around others

@MainActor final class BodyRecognizer<G: Gesture>: _Recognizer<G.Value> where G.Value == G.Body.Value {
    private let context: _GestureContext
    private var properties = PropertyStorage()
    private var inner: _Recognizer<G.Value>!
    init(_ gesture: G, _ context: _GestureContext) {
        self.context = context
        super.init()
        var gesture = gesture
        properties.install(in: &gesture, of: context.node)
        inner = G.Body._makeRecognizer(gesture.body, context)
    }
    override var needs: GestureNeeds { inner.needs }
    override var hasFinger: Bool { inner.hasFinger }
    override func take(_ gesture: Any) {
        var gesture = gesture as! G
        properties.install(in: &gesture, of: context.node)
        inner.take(gesture.body)
    }
    override func handle(_ input: _GestureInput) {
        inner.handle(input)
        phase = inner.phase
    }
    override func reset() {
        super.reset()
        inner.reset()
    }
}
@MainActor final class AnyRecognizer<Value>: _Recognizer<Value> {
    private let context: _GestureContext
    private let open: (Any) -> any Gesture<Value>
    private var type: Any.Type
    private var inner: _Recognizer<Value>
    init(_ gesture: any Gesture<Value>, _ context: _GestureContext, open: @escaping (Any) -> any Gesture<Value>) {
        self.context = context
        self.open = open
        type = Swift.type(of: gesture)
        inner = Self.make(gesture, context)
    }
    private static func make<G: Gesture<Value>>(_ gesture: G, _ context: _GestureContext) -> _Recognizer<Value> { G._makeRecognizer(gesture, context) }
    override var needs: GestureNeeds { inner.needs }
    override var hasFinger: Bool { inner.hasFinger }
    override func take(_ gesture: Any) {
        let gesture = open(gesture)
        if Swift.type(of: gesture) == type { inner.take(gesture) } else {
            inner.handle(.cancel)
            type = Swift.type(of: gesture)
            inner = Self.make(gesture, context)
            phase = .possible
        }
    }
    override func handle(_ input: _GestureInput) {
        inner.handle(input)
        phase = inner.phase
    }
    override func reset() {
        super.reset()
        inner.reset()
    }
}
/// Tells the app what a gesture does: of each moment of it, and once of its end.
@MainActor final class ActionRecognizer<G: Gesture, Base: Gesture>: _Recognizer<Base.Value> {
    private var gesture: G
    private let inner: _Recognizer<Base.Value>
    private let base: KeyPath<G, Base>
    private let act: (G, _GesturePhase<Base.Value>) -> Void
    init(_ gesture: G, _ inner: _Recognizer<Base.Value>, base: KeyPath<G, Base>, act: @escaping (G, _GesturePhase<Base.Value>) -> Void) {
        (self.gesture, self.inner, self.base, self.act) = (gesture, inner, base, act)
    }
    override var needs: GestureNeeds { inner.needs }
    override var hasFinger: Bool { inner.hasFinger }
    override func take(_ gesture: Any) {
        self.gesture = gesture as! G
        inner.take(self.gesture[keyPath: base])
    }
    override func handle(_ input: _GestureInput) {
        guard !isOver else { return }
        inner.handle(input)
        phase = inner.phase
        if case .possible = phase { return }
        act(gesture, phase)
    }
    override func reset() {
        super.reset()
        inner.reset()
    }
}
@MainActor final class MapRecognizer<Base: Gesture, Value>: _Recognizer<Value> {
    private var gesture: _MapGesture<Base, Value>
    private let inner: _Recognizer<Base.Value>
    init(_ gesture: _MapGesture<Base, Value>, _ context: _GestureContext) {
        self.gesture = gesture
        inner = Base._makeRecognizer(gesture.base, context)
    }
    override var needs: GestureNeeds { inner.needs }
    override var hasFinger: Bool { inner.hasFinger }
    override func take(_ gesture: Any) {
        self.gesture = gesture as! _MapGesture<Base, Value>
        inner.take(self.gesture.base)
    }
    override func handle(_ input: _GestureInput) {
        inner.handle(input)
        phase = switch inner.phase {
        case .possible: .possible
        case .active(let value): .active(gesture.transform(value))
        case .ended(let value): .ended(gesture.transform(value))
        case .failed: .failed
        }
    }
    override func reset() {
        super.reset()
        inner.reset()
    }
}

/// Two recognizers under one.
@MainActor class PairRecognizer<G: Gesture, First: Gesture, Second: Gesture>: _Recognizer<G.Value> {
    let context: _GestureContext
    let first: _Recognizer<First.Value>
    let second: _Recognizer<Second.Value>
    private let parts: (G) -> (First, Second)
    init(_ gesture: G, _ context: _GestureContext, parts: @escaping (G) -> (First, Second)) {
        self.context = context
        self.parts = parts
        let (one, two) = parts(gesture)
        first = First._makeRecognizer(one, context)
        second = Second._makeRecognizer(two, context)
    }
    override final func take(_ gesture: Any) {
        let (one, two) = parts(gesture as! G)
        first.take(one)
        second.take(two)
    }
    override func reset() {
        super.reset()
        first.reset()
        second.reset()
    }
    /// Whether the touch is over for the engine. It does not say that a gesture will not come any more: one that has not begun by then
    /// has failed, and one that is recognized after all, as a tap is, begins anew.
    final func isLast(_ input: _GestureInput) -> Bool { !context.isRaw && input.isEnd }
}
@MainActor final class SimultaneousRecognizer<First: Gesture, Second: Gesture>: PairRecognizer<SimultaneousGesture<First, Second>, First, Second> {
    init(_ gesture: SimultaneousGesture<First, Second>, _ context: _GestureContext) { super.init(gesture, context) { ($0.first, $0.second) } }
    override var needs: GestureNeeds {
        var needs = GestureNeeds.both(first.needs, second.needs)
        if needs.areRivals { needs.isRaw = true }
        return needs
    }
    override var hasFinger: Bool { first.hasFinger || second.hasFinger }
    override func handle(_ input: _GestureInput) {
        if !first.isOver { first.handle(input) }
        if !second.isOver { second.handle(input) }
        var value = SimultaneousGesture<First, Second>.Value(), isActive = false, isEnded = false
        switch first.phase {
        case .active(let one): (value.first, isActive) = (one, true)
        case .ended(let one): (value.first, isEnded) = (one, true)
        default: break
        }
        switch second.phase {
        case .active(let two): (value.second, isActive) = (two, true)
        case .ended(let two): (value.second, isEnded) = (two, true)
        default: break
        }
        // Nothing goes on, and what has not begun by now does not.
        let areOver = first.isOver && second.isOver || !isActive && (isEnded && !context.isRaw || isLast(input))
        if areOver { phase = isEnded ? .ended(value) : .failed } else if isActive || isEnded { phase = .active(value) }
    }
}
@MainActor final class SequenceRecognizer<First: Gesture, Second: Gesture>: PairRecognizer<SequenceGesture<First, Second>, First, Second> {
    private var touch: ElementEvent?
    init(_ gesture: SequenceGesture<First, Second>, _ context: _GestureContext) { super.init(gesture, context) { ($0.first, $0.second) } }
    /// Others are kept away by the first alone: what comes after it has the fingers then.
    override var needs: GestureNeeds { GestureNeeds(names: first.needs.names, isRaw: true, isImmediate: first.needs.isImmediate, pressDuration: first.needs.pressDuration) }
    override var hasFinger: Bool { first.hasFinger }
    override func handle(_ input: _GestureInput) {
        if case .touch(let event) = input { touch = event }
        if case .ended(let one) = first.phase { return goOn(one, input) }
        first.handle(input)
        switch first.phase {
        case .possible: break
        case .active(let one): phase = .active(.first(one))
        case .failed: phase = .failed
        case .ended(let one):
            phase = .active(.second(one, nil))
            // The finger that is still down is one that comes down, for the second.
            if let touch, touch.state != 2 { goOn(one, .touch(touch.with(state: 0))) }
        }
    }
    private func goOn(_ one: First.Value, _ input: _GestureInput) {
        second.handle(input)
        switch second.phase {
        case .possible: phase = .active(.second(one, nil))
        case .active(let two): phase = .active(.second(one, two))
        case .ended(let two): phase = .ended(.second(one, two))
        case .failed: phase = .failed
        }
    }
}
@MainActor final class ExclusiveRecognizer<First: Gesture, Second: Gesture>: PairRecognizer<ExclusiveGesture<First, Second>, First, Second> {
    init(_ gesture: ExclusiveGesture<First, Second>, _ context: _GestureContext) { super.init(gesture, context) { ($0.first, $0.second) } }
    override var needs: GestureNeeds { .both(first.needs, second.needs) }
    override var hasFinger: Bool { if case .active(.first) = phase { first.hasFinger } else if case .active(.second) = phase { second.hasFinger } else { super.hasFinger } }
    override func handle(_ input: _GestureInput) {
        if !first.isOver { first.handle(input) }
        if !second.isOver { second.handle(input) }
        switch first.phase {
        case .active(let one): phase = .active(.first(one))
        case .ended(let one): phase = .ended(.first(one))
        // What the engine recognizes as the second is not the first any more.
        case .possible where context.isRaw: break
        case .possible, .failed:
            switch second.phase {
            case .possible: if isLast(input) { phase = .failed }
            case .active(let two): phase = .active(.second(two))
            case .ended(let two): phase = .ended(.second(two))
            case .failed: if first.isOver || isLast(input) { phase = .failed }
            }
        }
    }
}
extension ElementEvent {
    func with(state: Int) -> ElementEvent {
        var event = self
        event.fields["state"] = NSNumber(value: state)
        return event
    }
}
