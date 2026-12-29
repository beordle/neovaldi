import Foundation

/// How a value moves: asked for each frame how much of a change is done by then.
@preconcurrency public protocol CustomAnimation: Hashable, Sendable {
    /// The part of `value` that is there after `time`; none once the animation is over.
    nonisolated func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V?
    /// How fast it is then, where the animation knows.
    nonisolated func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V?
    /// Whether it takes over from the one before, with its state and its time. Else both run, and what they do adds up.
    nonisolated func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool
}
extension CustomAnimation {
    nonisolated public func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? { nil }
    nonisolated public func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool { false }
}

public protocol AnimationStateKey {
    associatedtype Value
    static var defaultValue: Value { get }
}
/// What an animation keeps from frame to frame.
public struct AnimationState<Value: VectorArithmetic> {
    fileprivate var values: [ObjectIdentifier: Any] = [:]
    public init() {}
    public subscript<K: AnimationStateKey>(key: K.Type) -> K.Value {
        get { values[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set { values[ObjectIdentifier(key)] = newValue }
    }
}
public struct AnimationContext<Value: VectorArithmetic> {
    public var state: AnimationState<Value>
    /// Whether what follows is only the tail of the movement.
    public var isLogicallyComplete = false
    public let environment: EnvironmentValues
    init(environment: EnvironmentValues, state: AnimationState<Value> = AnimationState()) {
        self.environment = environment
        self.state = state
    }
    public func withState<T: VectorArithmetic>(_ state: AnimationState<T>) -> AnimationContext<T> {
        var context = AnimationContext<T>(environment: environment, state: state)
        context.isLogicallyComplete = isLogicallyComplete
        return context
    }
}

// MARK: The animations of the framework

/// One whose end is known when it begins, and which the engine may be able to run by itself.
protocol PlannedAnimation: CustomAnimation {
    /// Until it is over, and until all but its tail is.
    var length: Double { get }
    var logicalLength: Double { get }
    var engineForm: EngineAnimation? { get }
}
/// What the engine animates: a duration with an easing, or a spring.
struct EngineAnimation: Hashable, Sendable {
    /// The numbers of the engine's `AnimationType`.
    enum Curve: UInt8, Sendable { case linear = 0, easeIn = 1, easeOut = 2, easeInOut = 3 }
    var duration: Double = 0
    var curve = Curve.easeInOut
    var stiffness: Double = 0
    var damping: Double = 0
}

struct CurveAnimation: PlannedAnimation {
    let curve: UnitCurve
    let duration: Double
    var length: Double { duration }
    var logicalLength: Double { duration }
    var engineForm: EngineAnimation? {
        let known: [(UnitCurve, EngineAnimation.Curve)] = [(.linear, .linear), (.easeIn, .easeIn), (.easeOut, .easeOut), (.easeInOut, .easeInOut)]
        return known.first { $0.0 == curve }.map { EngineAnimation(duration: duration, curve: $0.1) }
    }
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard time < duration else { context.isLogicallyComplete = true; return nil }
        return value.scaled(by: curve.value(at: max(time, 0) / duration))
    }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        guard time < duration else { return .zero }
        return value.scaled(by: curve.velocity(at: max(time, 0) / duration) / duration)
    }
}

/// A spring from wherever the value is to wherever it is wanted, with the speed that it has.
struct SpringAnimation: PlannedAnimation {
    let spring: Spring
    var initialVelocity = 0.0
    var blendDuration = 0.0
    /// Those that are told so add their movements up instead of taking over from one another.
    var isInterpolating = false
    /// `Animation.default` is equal only to itself.
    var isDefault = false

    var length: Double { initialVelocity == 0 ? spring.settlingDuration : spring.settlingDuration(target: 1.0, initialVelocity: initialVelocity, epsilon: 0.001) }
    var logicalLength: Double { min(spring.duration, length) }
    var engineForm: EngineAnimation? {
        guard initialVelocity == 0, spring.damping > 0 else { return nil }
        return EngineAnimation(stiffness: spring.stiffness / spring.mass, damping: spring.damping / spring.mass)
    }

    struct State<V: VectorArithmetic> {
        var value, velocity: V
        /// The time it stands for, and when this spring took over.
        var time, start: Double
        /// What is small beside it is nothing.
        var reach: Double
        /// The response to come from, while one spring turns into another.
        var response: Double?
    }
    enum Key<V: VectorArithmetic>: AnimationStateKey { static var defaultValue: State<V>? { nil } }

    private func blended(_ state: State<some VectorArithmetic>) -> Spring {
        let passed = state.time - state.start
        guard let response = state.response, blendDuration > 0, passed < blendDuration else { return spring }
        return Spring(response: response + (spring.response - response) * passed / blendDuration, dampingRatio: spring.dampingRatio)
    }
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        var state = context.state[Key<V>.self] ?? State(value: .zero, velocity: value.scaled(by: initialVelocity), time: 0, start: 0, reach: 0)
        blended(state).update(value: &state.value, velocity: &state.velocity, target: value, deltaTime: max(time - state.time, 0))
        state.time = time
        let left = (value - state.value).magnitudeSquared.squareRoot(), speed = state.velocity.magnitudeSquared.squareRoot() * spring.response / (2 * .pi)
        state.reach = max(state.reach, value.magnitudeSquared.squareRoot(), left, speed)
        context.state[Key<V>.self] = state
        if time - state.start >= spring.duration { context.isLogicallyComplete = true }
        guard max(left, speed) > 0.001 * state.reach else { context.isLogicallyComplete = true; return nil }
        return state.value
    }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        guard var state = context.state[Key<V>.self] else { return spring.velocity(target: value, initialVelocity: value.scaled(by: initialVelocity), time: time) }
        blended(state).update(value: &state.value, velocity: &state.velocity, target: value, deltaTime: max(time - state.time, 0))
        return state.velocity
    }
    func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        guard !isInterpolating else { return false }
        var there = context
        let place = previous.animate(value: value, time: time, context: &there)
        let speed = place == nil ? nil : previous.velocity(value: value, time: time, context: there)
        context.state[Key<V>.self] = State(value: place ?? value, velocity: speed ?? .zero, time: time, start: time, reach: 0, response: (previous.base as? SpringAnimation)?.spring.response)
        return true
    }
}

struct DelayAnimation: PlannedAnimation {
    let animation: Animation
    let delay: Double
    private var base: any CustomAnimation { animation.base }
    var length: Double { delay + (animation.plan?.length ?? 0) }
    var logicalLength: Double { delay + (animation.plan?.logicalLength ?? 0) }
    /// The engine begins at once.
    var engineForm: EngineAnimation? { delay == 0 ? animation.plan?.engineForm : nil }
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        time < delay ? .zero : base.animate(value: value, time: time - delay, context: &context)
    }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        time < delay ? .zero : base.velocity(value: value, time: time - delay, context: context)
    }
}

struct SpeedAnimation: PlannedAnimation {
    let animation: Animation
    let speed: Double
    private var base: any CustomAnimation { animation.base }
    var length: Double { speed > 0 ? (animation.plan?.length ?? 0) / speed : .infinity }
    var logicalLength: Double { speed > 0 ? (animation.plan?.logicalLength ?? 0) / speed : .infinity }
    var engineForm: EngineAnimation? {
        guard speed > 0, var form = animation.plan?.engineForm else { return nil }
        (form.duration, form.stiffness, form.damping) = (form.duration / speed, form.stiffness * speed * speed, form.damping * speed)
        return form
    }
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        base.animate(value: value, time: time * speed, context: &context)
    }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        base.velocity(value: value, time: time * speed, context: context)?.scaled(by: speed)
    }
    func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        // What takes over keeps the time that has passed, but at its own speed.
        guard let before = previous.base as? SpeedAnimation, before.speed == speed else { return false }
        return base.shouldMerge(previous: before.animation, value: value, time: time * speed, context: &context)
    }
}

struct RepeatAnimation: PlannedAnimation {
    let animation: Animation
    /// None to go on for ever.
    let count: Int?
    let autoreverses: Bool
    private var base: any CustomAnimation { animation.base }
    var length: Double { count.map { Double($0) * (animation.plan?.length ?? 0) } ?? .infinity }
    var logicalLength: Double { count.map { Double(max($0 - 1, 0)) * (animation.plan?.length ?? 0) + (animation.plan?.logicalLength ?? 0) } ?? .infinity }
    var engineForm: EngineAnimation? { count == 1 ? animation.plan?.engineForm : nil }

    private struct State<V: VectorArithmetic> { var index = 0, start = 0.0, inner = AnimationState<V>() }
    private enum Key<V: VectorArithmetic>: AnimationStateKey { static var defaultValue: State<V> { State() } }

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        var state = context.state[Key<V>.self]
        defer { context.state[Key<V>.self] = state }
        if let one = animation.plan?.length, one > 0, one.isFinite {
            // However late the frame comes, each repetition starts when the one before it ends.
            let index = Int(min(max(time, 0) / one, 1e9))
            if index > state.index { state = State(index: index, start: Double(index) * one) }
        }
        for _ in 0..<2 {
            guard state.index < count ?? .max else { break }
            var inside = context.withState(state.inner)
            inside.isLogicallyComplete = false
            if let part = base.animate(value: value, time: time - state.start, context: &inside) {
                state.inner = inside.state
                if inside.isLogicallyComplete, state.index == (count ?? 0) - 1 { context.isLogicallyComplete = true }
                return autoreverses && state.index % 2 == 1 ? value - part : part
            }
            state = State(index: state.index + 1, start: time)
        }
        if state.index < count ?? .max { return autoreverses && state.index % 2 == 1 ? value : .zero }
        context.isLogicallyComplete = true
        return nil
    }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        let state = context.state[Key<V>.self]
        let speed = base.velocity(value: value, time: time - state.start, context: context.withState(state.inner))
        return autoreverses && state.index % 2 == 1 ? speed?.scaled(by: -1) : speed
    }
}

struct LogicalAnimation: PlannedAnimation {
    let animation: Animation
    let after: Double
    private var base: any CustomAnimation { animation.base }
    var length: Double { animation.plan?.length ?? 0 }
    var logicalLength: Double { animation.plan.map { min(after, $0.logicalLength) } ?? after }
    var engineForm: EngineAnimation? { animation.plan?.engineForm }
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        if time >= after { context.isLogicallyComplete = true }
        return base.animate(value: value, time: time, context: &context)
    }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? { base.velocity(value: value, time: time, context: context) }
    func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        base.shouldMerge(previous: previous, value: value, time: time, context: &context)
    }
}
