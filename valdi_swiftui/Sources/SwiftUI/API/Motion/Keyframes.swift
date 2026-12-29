import Foundation

/// How a value changes over time: in tracks, each for a part of it.
public protocol Keyframes<Value> {
    associatedtype Value = Body.Value
    associatedtype Body: Keyframes
    @KeyframesBuilder<Value> var body: Body { get }
    func _tracks() -> [_KeyframeTracks<Value>]
}
extension Keyframes where Value == Body.Value { public func _tracks() -> [_KeyframeTracks<Value>] { body._tracks() } }
extension Keyframes where Body == Never { public var body: Never { fatalError("\(Self.self) has no body") } }

/// The keyframes of one track, one after the other.
public protocol KeyframeTrackContent<Value> {
    associatedtype Value: Animatable = Body.Value
    associatedtype Body: KeyframeTrackContent
    @KeyframeTrackContentBuilder<Value> var body: Body { get }
    func _keyframes() -> [_Keyframe<Value>]
}
extension KeyframeTrackContent where Value == Body.Value { public func _keyframes() -> [_Keyframe<Value>] { body._keyframes() } }
extension KeyframeTrackContent where Body == Never { public var body: Never { fatalError("\(Self.self) has no body") } }

extension Never: Keyframes, KeyframeTrackContent {
    public typealias Value = Never
    public func _tracks() -> [_KeyframeTracks<Never>] { [] }
    public func _keyframes() -> [_Keyframe<Never>] { [] }
}
extension Never: Animatable {
    public typealias AnimatableData = EmptyAnimatableData
    public var animatableData: EmptyAnimatableData { get { EmptyAnimatableData() } set {} }
}

/// A track that is not yet said where it begins.
public struct _KeyframeTracks<Root> {
    /// From the first value and the speed there: what it does to the value as time goes by.
    let resolve: (Root, KeyframeTimeline<Root>.Moment?) -> KeyframeTimeline<Root>.Track
}
public struct _Keyframe<Value: Animatable> {
    enum Way { case move, linear(UnitCurve), spring(Spring, start: Value?), cubic(start: Value?, end: Value?) }
    let value: Value
    let duration: TimeInterval
    let way: Way
}

/// A value over time.
public struct KeyframeTimeline<Value> {
    struct Track {
        let duration: TimeInterval
        let apply: (inout Value, TimeInterval) -> Void
        /// How fast it goes at a time, as the data of the track's own type.
        let velocity: (TimeInterval) -> Any
        let part: AnyKeyPath
    }
    /// Another timeline at the time when this one takes over.
    struct Moment { let timeline: KeyframeTimeline; let time: TimeInterval }
    private let initialValue: Value
    private let tracks: [Track]
    public var duration: TimeInterval { tracks.map(\.duration).max() ?? 0 }

    public init(initialValue: Value, @KeyframesBuilder<Value> content: () -> some Keyframes<Value>) { self.init(value: initialValue, velocities: nil, content()) }
    init(value: Value, velocities: Moment?, _ content: some Keyframes<Value>) {
        initialValue = value
        tracks = content._tracks().map { $0.resolve(value, velocities) }
    }
    public func value(time: Double) -> Value {
        var value = initialValue
        for track in tracks { track.apply(&value, min(max(time, 0), track.duration)) }
        return value
    }
    public func value(progress: Double) -> Value { value(time: progress * duration) }
    func velocity(_ part: AnyKeyPath, _ time: TimeInterval) -> Any? {
        guard let track = tracks.last(where: { $0.part == part }), time < track.duration else { return nil }
        return track.velocity(time)
    }
}

public struct KeyframeTrack<Root, Value, Content: KeyframeTrackContent>: Keyframes where Value == Content.Value {
    public typealias Body = Never
    private let part: WritableKeyPath<Root, Value>
    private let content: Content
    public init(@KeyframeTrackContentBuilder<Root> content: () -> Content) where Root == Value {
        part = \.self
        self.content = content()
    }
    public init(_ keyPath: WritableKeyPath<Root, Value>, @KeyframeTrackContentBuilder<Value> content: () -> Content) {
        part = keyPath
        self.content = content()
    }
    public func _tracks() -> [_KeyframeTracks<Root>] {
        [_KeyframeTracks { [part, content] root, before in
            let first = root[keyPath: part]
            let velocity = before.flatMap { $0.timeline.velocity(part, $0.time) } as? Value.AnimatableData
            let way = KeyframeWay(first.animatableData, velocity ?? .zero, content._keyframes())
            return .init(duration: way.duration, apply: { value, time in
                var there = first
                there.animatableData = way.place(time).value
                value[keyPath: part] = there
            }, velocity: { way.place($0).velocity }, part: part)
        }]
    }
}

/// The keyframes of a track with their places in time, and how fast each is entered and left.
private struct KeyframeWay<Value: Animatable> {
    typealias Data = Value.AnimatableData
    private struct Step { let start, duration: Double; let from, to, enters, leaves: Data; let way: _Keyframe<Value>.Way }
    private var steps: [Step] = []
    private let first: Data
    private(set) var duration = 0.0

    init(_ first: Data, _ velocity: Data, _ keyframes: [_Keyframe<Value>]) {
        self.first = first
        var from = first, enters = velocity
        for (index, keyframe) in keyframes.enumerated() {
            let to = keyframe.value.animatableData, duration = keyframe.duration
            var leaves = Data.zero
            switch keyframe.way {
            case .move: break
            case .linear(let curve): leaves = Self.slope(from, to, duration).scaled(by: Self.speed(curve, at: 1, duration))
            case .spring(let spring, let start):
                if let start { enters = start.animatableData }
                leaves = spring.velocity(target: to - from, initialVelocity: enters, time: duration)
            case .cubic(let start, let end):
                if let start { enters = start.animatableData }
                if let end { leaves = end.animatableData } else if index + 1 < keyframes.count {
                    // Through the place as the next one goes on: with what lies on both sides of it, or as fast as that begins.
                    let next = keyframes[index + 1], after = next.value.animatableData
                    switch next.way {
                    case .cubic(let start?, _), .spring(_, let start?): leaves = start.animatableData
                    case .cubic: leaves = Self.slope(from, after, duration + next.duration)
                    case .linear(let curve): leaves = Self.slope(to, after, next.duration).scaled(by: Self.speed(curve, at: 0, next.duration))
                    case .spring, .move: break
                    }
                }
            }
            steps.append(Step(start: self.duration, duration: duration, from: from, to: to, enters: enters, leaves: leaves, way: keyframe.way))
            self.duration += duration
            (from, enters) = (to, leaves)
        }
    }
    private static func slope(_ from: Data, _ to: Data, _ duration: Double) -> Data { duration > 0 ? (to - from).scaled(by: 1 / duration) : .zero }
    /// How fast a curve goes there. Where it stands upright, as a circle does at one end, it is as fast as it is seen to be from one frame to the next.
    private static func speed(_ curve: UnitCurve, at part: Double, _ duration: Double) -> Double {
        let speed = curve.velocity(at: part)
        guard !speed.isFinite else { return speed }
        let frame = 1 / max(duration * 60, 1), low = max(part - frame, 0), high = min(part + frame, 1)
        return (curve.value(at: high) - curve.value(at: low)) / (high - low)
    }

    func place(_ time: Double) -> (value: Data, velocity: Data) {
        guard let step = steps.last(where: { $0.start <= time }) else { return (first, .zero) }
        let passed = time - step.start
        guard passed < step.duration else { return (step.to, .zero) }
        let part = passed / step.duration, change = step.to - step.from
        switch step.way {
        case .move: return (step.to, .zero)
        case .linear(let curve):
            return (step.from + change.scaled(by: curve.value(at: part)), change.scaled(by: Self.speed(curve, at: part, step.duration) / step.duration))
        case .spring(let spring, _):
            return (step.from + spring.value(target: change, initialVelocity: step.enters, time: passed), spring.velocity(target: change, initialVelocity: step.enters, time: passed))
        case .cubic:
            // Hermite's: both places and both speeds.
            let t = part, d = step.duration
            var value = step.from.scaled(by: 1 + t * t * (2 * t - 3)) + step.to.scaled(by: t * t * (3 - 2 * t))
            value += step.enters.scaled(by: d * t * (1 - t) * (1 - t)) + step.leaves.scaled(by: d * t * t * (t - 1))
            let velocity = change.scaled(by: 6 * t * (1 - t) / d) + step.enters.scaled(by: (1 - t) * (1 - 3 * t)) + step.leaves.scaled(by: t * (3 * t - 2))
            return (value, velocity)
        }
    }
}

// MARK: The kinds of keyframes

/// Is there at once.
public struct MoveKeyframe<Value: Animatable>: KeyframeTrackContent {
    public typealias Body = Never
    private let to: Value
    public init(_ to: Value) { self.to = to }
    public func _keyframes() -> [_Keyframe<Value>] { [_Keyframe(value: to, duration: 0, way: .move)] }
}
/// Straight there, as a curve says.
public struct LinearKeyframe<Value: Animatable>: KeyframeTrackContent {
    public typealias Body = Never
    private let to: Value, duration: TimeInterval, timingCurve: UnitCurve
    public init(_ to: Value, duration: TimeInterval, timingCurve: UnitCurve = .linear) {
        (self.to, self.duration, self.timingCurve) = (to, duration, timingCurve)
    }
    public func _keyframes() -> [_Keyframe<Value>] { [_Keyframe(value: to, duration: max(duration, 0), way: .linear(timingCurve))] }
}
/// Pulled there by a spring; for as long as that takes to settle, where no other time is said.
public struct SpringKeyframe<Value: Animatable>: KeyframeTrackContent {
    public typealias Body = Never
    private let to: Value, duration: TimeInterval?, spring: Spring, startVelocity: Value?
    public init(_ to: Value, duration: TimeInterval? = nil, spring: Spring = Spring(), startVelocity: Value? = nil) {
        (self.to, self.duration, self.spring, self.startVelocity) = (to, duration, spring, startVelocity)
    }
    public func _keyframes() -> [_Keyframe<Value>] { [_Keyframe(value: to, duration: max(duration ?? spring.settlingDuration, 0), way: .spring(spring, start: startVelocity))] }
}
/// Along a smooth curve through the keyframes before and after it.
public struct CubicKeyframe<Value: Animatable>: KeyframeTrackContent {
    public typealias Body = Never
    private let to: Value, duration: TimeInterval, startVelocity, endVelocity: Value?
    public init(_ to: Value, duration: TimeInterval, startVelocity: Value? = nil, endVelocity: Value? = nil) {
        (self.to, self.duration, self.startVelocity, self.endVelocity) = (to, duration, startVelocity, endVelocity)
    }
    public func _keyframes() -> [_Keyframe<Value>] { [_Keyframe(value: to, duration: max(duration, 0), way: .cubic(start: startVelocity, end: endVelocity))] }
}

// MARK: Builders

private struct SeveralKeyframes<Value: Animatable>: KeyframeTrackContent {
    typealias Body = Never
    let keyframes: [_Keyframe<Value>]
    func _keyframes() -> [_Keyframe<Value>] { keyframes }
}
private struct SeveralTracks<Value>: Keyframes {
    typealias Body = Never
    let tracks: [_KeyframeTracks<Value>]
    func _tracks() -> [_KeyframeTracks<Value>] { tracks }
}

@resultBuilder public struct KeyframeTrackContentBuilder<Value: Animatable> {
    public struct Conditional<ConditionalValue: Animatable, First: KeyframeTrackContent, Second: KeyframeTrackContent>: KeyframeTrackContent
        where ConditionalValue == First.Value, ConditionalValue == Second.Value {
        public typealias Value = ConditionalValue
        public typealias Body = Never
        enum Branch { case first(First), second(Second) }
        let branch: Branch
        public func _keyframes() -> [_Keyframe<ConditionalValue>] {
            switch branch {
            case .first(let first): first._keyframes()
            case .second(let second): second._keyframes()
            }
        }
    }
    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> K where K.Value == Value { expression }
    public static func buildArray(_ components: [some KeyframeTrackContent<Value>]) -> some KeyframeTrackContent<Value> { SeveralKeyframes(keyframes: components.flatMap { $0._keyframes() }) }
    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(first component: First) -> Conditional<Value, First, Second> { Conditional(branch: .first(component)) }
    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(second component: Second) -> Conditional<Value, First, Second> { Conditional(branch: .second(component)) }
    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where K.Value == Value { first }
    public static func buildPartialBlock(accumulated: some KeyframeTrackContent<Value>, next: some KeyframeTrackContent<Value>) -> some KeyframeTrackContent<Value> {
        SeveralKeyframes(keyframes: accumulated._keyframes() + next._keyframes())
    }
    public static func buildBlock() -> some KeyframeTrackContent<Value> { SeveralKeyframes<Value>(keyframes: []) }
}

/// Takes tracks, or the keyframes themselves of a value that is animated as a whole.
@resultBuilder public struct KeyframesBuilder<Value> {
    public static func buildExpression<K: Keyframes>(_ expression: K) -> K where K.Value == Value { expression }
    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> K where K.Value == Value { expression }
    public static func buildArray(_ components: [some KeyframeTrackContent<Value>]) -> some KeyframeTrackContent<Value> { SeveralKeyframes(keyframes: components.flatMap { $0._keyframes() }) }
    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(first component: First) -> KeyframeTrackContentBuilder<Value>.Conditional<Value, First, Second>
        where Value: Animatable { .init(branch: .first(component)) }
    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(second component: Second) -> KeyframeTrackContentBuilder<Value>.Conditional<Value, First, Second>
        where Value: Animatable { .init(branch: .second(component)) }
    public static func buildPartialBlock<K: Keyframes>(first: K) -> K where K.Value == Value { first }
    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where K.Value == Value { first }
    public static func buildPartialBlock(accumulated: some Keyframes<Value>, next: some Keyframes<Value>) -> some Keyframes<Value> { SeveralTracks(tracks: accumulated._tracks() + next._tracks()) }
    public static func buildPartialBlock(accumulated: some KeyframeTrackContent<Value>, next: some KeyframeTrackContent<Value>) -> some KeyframeTrackContent<Value> {
        SeveralKeyframes(keyframes: accumulated._keyframes() + next._keyframes())
    }
    public static func buildBlock() -> some Keyframes<Value> { SeveralTracks<Value>(tracks: []) }
    public static func buildFinalResult<Content: Keyframes>(_ component: Content) -> Content where Content.Value == Value { component }
    public static func buildFinalResult<Content: KeyframeTrackContent>(_ component: Content) -> KeyframeTrack<Value, Value, Content> where Content.Value == Value {
        KeyframeTrack { component }
    }
}
