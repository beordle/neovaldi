import Foundation

/// The furthest that a finger may go and still be said to stay.
private let slop: CGFloat = 10
private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

// MARK: Taps

nonisolated public struct TapGesture: Gesture {
    public typealias Value = Void
    public typealias Body = Never
    public var count: Int
    public init(count: Int = 1) { self.count = count }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Void> { TapRecognizer(gesture, context) { ($0.count, .local) } value: { _ in () } }
}
nonisolated public struct SpatialTapGesture: Gesture {
    public struct Value: Equatable, Sendable { public var location: CGPoint }
    public typealias Body = Never
    public var count: Int
    public var coordinateSpace: CoordinateSpace
    @available(*, deprecated) @_disfavoredOverload
    public init(count: Int = 1, coordinateSpace: CoordinateSpace = .local) { (self.count, self.coordinateSpace) = (count, coordinateSpace) }
    public init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local) { (self.count, self.coordinateSpace) = (count, coordinateSpace.coordinateSpace) }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> {
        TapRecognizer(gesture, context) { ($0.count, $0.coordinateSpace) } value: { Value(location: $0) }
    }
}
@MainActor private final class TapRecognizer<G: Gesture>: _Recognizer<G.Value> {
    private var gesture: G
    private let context: _GestureContext
    private let read: (G) -> (count: Int, space: CoordinateSpace), value: (CGPoint) -> G.Value
    private var start: CGPoint?, taps = 0, isDown = false, deadline = Double.infinity
    init(_ gesture: G, _ context: _GestureContext, read: @escaping (G) -> (count: Int, space: CoordinateSpace), value: @escaping (CGPoint) -> G.Value) {
        (self.gesture, self.context, self.read, self.value) = (gesture, context, read, value)
    }
    private var name: String { read(gesture).count == 2 ? "onDoubleTap" : "onTap" }
    override var needs: GestureNeeds { GestureNeeds(names: [name], isRaw: read(gesture).count > 2) }
    override func take(_ gesture: Any) { self.gesture = gesture as! G }
    override func handle(_ input: _GestureInput) {
        guard !isOver else { return }
        switch input {
        case .event(name, let event): phase = .ended(value(context.point(event, read(gesture).space)))
        case .touch(let event) where context.isRaw:
            let place = CGPoint(x: event.number("absoluteX"), y: event.number("absoluteY"))
            if event.state == 0 { (start, isDown, deadline) = (start ?? place, true, .infinity) }
            guard let start else { return }
            // Taps that belong together are not far from each other.
            if distance(start, place) > slop * (taps > 0 ? 4 : 1) { return phase = .failed }
            guard event.state == 2, isDown else { return }
            (isDown, taps) = (false, taps + 1)
            if taps >= read(gesture).count { phase = .ended(value(context.point(event, read(gesture).space))) } else {
                deadline = context.clock.time + 0.35
                context.wait(self, 0.35)
            }
        case .time: if context.clock.time >= deadline { phase = .failed }
        case .cancel: phase = .failed
        default: break
        }
    }
    override func reset() {
        super.reset()
        (start, taps, isDown, deadline) = (nil, 0, false, .infinity)
    }
}

nonisolated public struct LongPressGesture: Gesture {
    public typealias Value = Bool
    public typealias Body = Never
    public var minimumDuration: Double
    public var maximumDistance: CGFloat
    public init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10) { (self.minimumDuration, self.maximumDistance) = (minimumDuration, maximumDistance) }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Bool> { LongPressRecognizer(gesture, context) }
}
@MainActor private final class LongPressRecognizer: _Recognizer<Bool> {
    private var gesture: LongPressGesture
    private let context: _GestureContext
    private var start: CGPoint?, deadline = Double.infinity
    init(_ gesture: LongPressGesture, _ context: _GestureContext) { (self.gesture, self.context) = (gesture, context) }
    // The touch too: that a press has begun is said before it is known to be a long one. The engine lets a finger go as far as `slop`.
    override var needs: GestureNeeds { GestureNeeds(names: ["onLongPress", "onTouch"], isRaw: gesture.maximumDistance != slop, pressDuration: max(gesture.minimumDuration, 0.01)) }
    /// A press that has begun may still be anything.
    override var hasFinger: Bool { if case .ended = phase { true } else { false } }
    override func take(_ gesture: Any) { self.gesture = gesture as! LongPressGesture }
    override func handle(_ input: _GestureInput) {
        guard !isOver else { return }
        switch input {
        case .event("onLongPress", let event): if event.state == 0 { phase = .ended(true) }
        case .touch(let event):
            let place = CGPoint(x: event.number("absoluteX"), y: event.number("absoluteY"))
            if event.state == 0 {
                (start, phase) = (place, gesture.minimumDuration <= 0 ? .ended(true) : .active(true))
                guard context.isRaw else { return }
                deadline = context.clock.time + gesture.minimumDuration
                context.wait(self, gesture.minimumDuration)
            } else if event.state == 2 || start.map({ distance($0, place) > gesture.maximumDistance }) == true { phase = .failed }
        case .time: if context.clock.time >= deadline { phase = .ended(true) }
        case .cancel: phase = .failed
        default: break
        }
    }
    override func reset() {
        super.reset()
        (start, deadline) = (nil, .infinity)
        context.clock.leave(self)
    }
}

// MARK: Drags

public struct DragGesture: Gesture {
    public struct Value: Equatable, Sendable {
        public var time: Date
        public var location: CGPoint
        public var startLocation: CGPoint
        public var translation: CGSize { CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y) }
        /// In points per second.
        public var velocity: CGSize
        /// Where the finger would come to if it were slowed down from here.
        public var predictedEndLocation: CGPoint { CGPoint(x: location.x + velocity.width / 4, y: location.y + velocity.height / 4) }
        public var predictedEndTranslation: CGSize { CGSize(width: translation.width + velocity.width / 4, height: translation.height + velocity.height / 4) }
    }
    public typealias Body = Never
    public var minimumDistance: CGFloat
    public var coordinateSpace: CoordinateSpace
    @available(*, deprecated) @_disfavoredOverload
    public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) { (self.minimumDistance, self.coordinateSpace) = (minimumDistance, coordinateSpace) }
    public init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol = .local) {
        (self.minimumDistance, self.coordinateSpace) = (minimumDistance, coordinateSpace.coordinateSpace)
    }
    public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> { DragRecognizer(gesture, context) }
}
/// How fast numbers have changed lately.
private struct Speed {
    private var samples: [(time: Double, x: CGFloat, y: CGFloat)] = []
    mutating func add(_ time: Double, _ x: CGFloat, _ y: CGFloat = 0) {
        samples.append((time, x, y))
        while samples.count > 2, samples[1].time < time - 0.08 { samples.removeFirst() }
    }
    var now: CGSize {
        // One that has rested before it is let go has no speed.
        guard let first = samples.first, let last = samples.last, last.time - first.time > 0.001 else { return .zero }
        return CGSize(width: (last.x - first.x) / (last.time - first.time), height: (last.y - first.y) / (last.time - first.time))
    }
}
@MainActor private final class DragRecognizer: _Recognizer<DragGesture.Value> {
    private var gesture: DragGesture
    private let context: _GestureContext
    private var start: CGPoint?, startInWindow = CGPoint.zero, speed = Speed(), isActive = false
    init(_ gesture: DragGesture, _ context: _GestureContext) { (self.gesture, self.context) = (gesture, context) }
    // One without a distance begins with the touch itself. The engine lets go of a finger after its own distance.
    override var needs: GestureNeeds {
        gesture.minimumDistance <= 0 ? GestureNeeds(names: ["onTouch"], isImmediate: true) : GestureNeeds(names: ["onDrag"], isRaw: gesture.minimumDistance < slop)
    }
    override func take(_ gesture: Any) { self.gesture = gesture as! DragGesture }
    override func handle(_ input: _GestureInput) {
        guard !isOver else { return }
        switch input {
        case .touch(let event) where context.isRaw || gesture.minimumDistance <= 0: follow(event, CGPoint.zero)
        case .event("onDrag", let event): follow(event, CGPoint(x: event.number("deltaX"), y: event.number("deltaY")))
        case .cancel: phase = .failed
        default: break
        }
    }
    private func follow(_ event: ElementEvent, _ way: CGPoint) {
        let location = context.point(event, gesture.coordinateSpace), window = CGPoint(x: event.number("absoluteX"), y: event.number("absoluteY"))
        if start == nil || event.state == 0 {
            // The engine's begins once it is known to be one; how far it had gone by then it says.
            start = CGPoint(x: location.x - way.x, y: location.y - way.y)
            startInWindow = CGPoint(x: window.x - way.x, y: window.y - way.y)
            speed = Speed()
        }
        speed.add(context.time(event), window.x, window.y)
        let went = event.fields["absoluteX"] == nil ? distance(location, start!) : distance(window, startInWindow)
        if went >= gesture.minimumDistance { isActive = true }
        let value = DragGesture.Value(time: Date(), location: location, startLocation: start!, velocity: speed.now)
        if event.state == 2 { phase = isActive ? .ended(value) : .failed } else if isActive { phase = .active(value) }
    }
    override func reset() {
        super.reset()
        (start, isActive) = (nil, false)
    }
}

// MARK: Two fingers

nonisolated public struct MagnifyGesture: Gesture {
    public struct Value: Equatable, Sendable {
        public var time: Date
        /// How much larger than at the beginning.
        public var magnification: CGFloat
        /// By how much that changes in a second.
        public var velocity: CGFloat
        /// The middle between the fingers at the beginning, in sizes of the view.
        public var startAnchor: UnitPoint
        public var startLocation: CGPoint
    }
    public typealias Body = Never
    public var minimumScaleDelta: CGFloat
    public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> {
        PairOfFingersRecognizer(gesture, context, name: "onPinch", field: "scale", rest: 1) { abs($0 - 1) >= Double($1.minimumScaleDelta) } value: {
            Value(time: Date(), magnification: $0, velocity: $1, startAnchor: $2, startLocation: $3)
        } measure: { one, two, start, _ in Double(distance(one, two) / max(distance(start.0, start.1), 1)) }
    }
}
nonisolated public struct RotateGesture: Gesture {
    public struct Value: Equatable, Sendable {
        public var time: Date
        public var rotation: Angle
        public var velocity: Angle
        public var startAnchor: UnitPoint
        public var startLocation: CGPoint
    }
    public typealias Body = Never
    public var minimumAngleDelta: Angle
    public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> {
        PairOfFingersRecognizer(gesture, context, name: "onRotate", field: "rotation", rest: 0) { abs($0) >= $1.minimumAngleDelta.radians } value: {
            Value(time: Date(), rotation: .radians(Double($0)), velocity: .radians(Double($1)), startAnchor: $2, startLocation: $3)
        } measure: { one, two, start, last in
            let angle = Double(atan2(two.y - one.y, two.x - one.x) - atan2(start.1.y - start.0.y, start.1.x - start.0.x))
            // The same way round as before, also past the half turn.
            return angle + ((last - angle) / (2 * .pi)).rounded() * 2 * .pi
        }
    }
}
/// The older one: only how much larger.
nonisolated public struct MagnificationGesture: Gesture {
    public typealias Value = CGFloat
    public var minimumScaleDelta: CGFloat
    public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }
    @MainActor public var body: _MapGesture<MagnifyGesture, CGFloat> { MagnifyGesture(minimumScaleDelta: minimumScaleDelta).map(\.magnification) }
}
/// The older one: only how far round.
nonisolated public struct RotationGesture: Gesture {
    public typealias Value = Angle
    public var minimumAngleDelta: Angle
    public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta }
    @MainActor public var body: _MapGesture<RotateGesture, Angle> { RotateGesture(minimumAngleDelta: minimumAngleDelta).map(\.rotation) }
}
@MainActor private final class PairOfFingersRecognizer<G: Gesture>: _Recognizer<G.Value> {
    private var gesture: G
    private let context: _GestureContext
    private let name: String, field: String, rest: Double
    private let isEnough: (Double, G) -> Bool
    private let value: (CGFloat, CGFloat, UnitPoint, CGPoint) -> G.Value
    private let measure: (CGPoint, CGPoint, (CGPoint, CGPoint), Double) -> Double
    private var fingers: (CGPoint, CGPoint)?, start = CGPoint.zero, anchor = UnitPoint.center, last: Double, speed = Speed(), isActive = false, isBegun = false
    init(_ gesture: G, _ context: _GestureContext, name: String, field: String, rest: Double, isEnough: @escaping (Double, G) -> Bool,
         value: @escaping (CGFloat, CGFloat, UnitPoint, CGPoint) -> G.Value, measure: @escaping (CGPoint, CGPoint, (CGPoint, CGPoint), Double) -> Double) {
        (self.gesture, self.context, self.name, self.field, self.rest, last) = (gesture, context, name, field, rest, rest)
        (self.isEnough, self.value, self.measure) = (isEnough, value, measure)
    }
    override var needs: GestureNeeds { GestureNeeds(names: [name]) }
    override func take(_ gesture: Any) { self.gesture = gesture as! G }
    override func handle(_ input: _GestureInput) {
        guard !isOver else { return }
        switch input {
        case .event(name, let event):
            if !isBegun { begin(event.location, event) }
            follow(event.number(field), event, isEnd: event.state == 2)
        case .touch(let event) where context.isRaw:
            let points = event.locations
            if event.state == 2 || points.count < 2 {
                if fingers != nil { follow(last, event, isEnd: true) } else if event.state == 2 { phase = .failed }
                return
            }
            if fingers == nil {
                fingers = (points[0], points[1])
                begin(CGPoint(x: (points[0].x + points[1].x) / 2, y: (points[0].y + points[1].y) / 2), event)
            }
            follow(measure(points[0], points[1], fingers!, last), event, isEnd: false)
        case .cancel: phase = .failed
        default: break
        }
    }
    private func begin(_ location: CGPoint, _ event: ElementEvent) {
        (isBegun, start, speed) = (true, location, Speed())
        anchor = UnitPoint(x: event.size.width > 0 ? location.x / event.size.width : 0.5, y: event.size.height > 0 ? location.y / event.size.height : 0.5)
    }
    private func follow(_ number: Double, _ event: ElementEvent, isEnd: Bool) {
        last = number
        speed.add(context.time(event), number)
        if isEnough(number, gesture) { isActive = true }
        let value = value(number, speed.now.width, anchor, start)
        if isEnd { phase = isActive ? .ended(value) : .failed } else if isActive { phase = .active(value) }
    }
    override func reset() {
        super.reset()
        (fingers, last, isActive, isBegun) = (nil, rest, false, false)
    }
}

// MARK: Every finger

/// The fingers on a view, each by itself.
public struct SpatialEventCollection: Collection, Equatable {
    public struct Event: Identifiable, Hashable {
        public struct ID: Hashable, Sendable { let number: Int }
        public enum Phase: Hashable, Sendable { case active, ended, cancelled }
        public var id: ID
        public var timestamp: TimeInterval
        public var location: CGPoint
        public var phase: Phase
    }
    public struct Iterator: IteratorProtocol {
        fileprivate var events: IndexingIterator<[Event]>
        public mutating func next() -> Event? { events.next() }
    }
    public struct Index: Comparable {
        fileprivate let number: Int
        public static func < (a: Index, b: Index) -> Bool { a.number < b.number }
    }
    fileprivate var events: [Event] = []
    public var startIndex: Index { Index(number: 0) }
    public var endIndex: Index { Index(number: events.count) }
    public func index(after i: Index) -> Index { Index(number: i.number + 1) }
    public subscript(position: Index) -> Event { events[position.number] }
    public subscript(index: Event.ID) -> Event? { events.first { $0.id == index } }
    public func makeIterator() -> Iterator { Iterator(events: events.makeIterator()) }
}
nonisolated public struct SpatialEventGesture: Gesture {
    public typealias Value = SpatialEventCollection
    public typealias Body = Never
    public let coordinateSpace: CoordinateSpace
    public init(coordinateSpace: any CoordinateSpaceProtocol = .local) { self.coordinateSpace = coordinateSpace.coordinateSpace }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> { FingersRecognizer(gesture, context) }
}
@MainActor private final class FingersRecognizer: _Recognizer<SpatialEventCollection> {
    private var gesture: SpatialEventGesture
    private let context: _GestureContext
    private var down: [SpatialEventCollection.Event] = [], last = 0
    init(_ gesture: SpatialEventGesture, _ context: _GestureContext) { (self.gesture, self.context) = (gesture, context) }
    override var needs: GestureNeeds { GestureNeeds(names: ["onTouch"], isImmediate: true) }
    override func take(_ gesture: Any) { self.gesture = gesture as! SpatialEventGesture }
    override func handle(_ input: _GestureInput) {
        guard !isOver else { return }
        guard case .touch(let event) = input else {
            guard case .cancel = input, !down.isEmpty else { return }
            return phase = .ended(collection(of: .cancelled, []))
        }
        let time = context.time(event), at = context.point(event, gesture.coordinateSpace), away = CGPoint(x: at.x - event.location.x, y: at.y - event.location.y)
        var points = event.state == 2 ? [] : event.locations.map { CGPoint(x: $0.x + away.x, y: $0.y + away.y) }
        // The engine tells of the fingers in a row that closes up when one leaves: each goes on as the one that was closest.
        var there: [SpatialEventCollection.Event] = [], left: [SpatialEventCollection.Event] = []
        let known = down.sorted { a, b in (points.map { distance($0, a.location) }.min() ?? 0) < (points.map { distance($0, b.location) }.min() ?? 0) }
        for var finger in known {
            guard let index = points.indices.min(by: { distance(points[$0], finger.location) < distance(points[$1], finger.location) }) else {
                left.append(finger)
                continue
            }
            (finger.location, finger.timestamp) = (points.remove(at: index), time)
            there.append(finger)
        }
        for point in points {
            last += 1
            there.append(.init(id: .init(number: last), timestamp: time, location: point, phase: .active))
        }
        down = there.sorted { $0.id.number < $1.id.number }
        let value = collection(of: .ended, left)
        phase = event.state == 2 ? .ended(value) : .active(value)
    }
    private func collection(of phase: SpatialEventCollection.Event.Phase, _ left: [SpatialEventCollection.Event]) -> SpatialEventCollection {
        let gone = (phase == .cancelled ? down : left).map { finger in
            var finger = finger
            finger.phase = phase
            return finger
        }
        return SpatialEventCollection(events: phase == .cancelled ? gone : down + gone)
    }
    override func reset() {
        super.reset()
        down = []
    }
}
