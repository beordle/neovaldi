import Foundation

/// How a change comes about over time.
public struct Animation: Hashable, Sendable {
    public let base: any CustomAnimation

    public init<A: CustomAnimation>(_ base: A) { self.base = base }

    public static func == (a: Animation, b: Animation) -> Bool {
        func same<A: CustomAnimation>(_ one: A) -> Bool { (b.base as? A) == one }
        return same(a.base)
    }
    public func hash(into hasher: inout Hasher) { base.hash(into: &hasher) }

    /// What is known of its end, unless it is an app's own or made of one.
    var plan: (any PlannedAnimation)? {
        switch base {
        case let base as DelayAnimation: base.animation.plan == nil ? nil : base
        case let base as SpeedAnimation: base.animation.plan == nil ? nil : base
        case let base as RepeatAnimation: base.animation.plan == nil ? nil : base
        case let base as LogicalAnimation: base.animation.plan == nil ? nil : base
        default: base as? any PlannedAnimation
        }
    }

    // MARK: Curves

    private static func timed(_ curve: UnitCurve, _ duration: Double) -> Animation { Animation(CurveAnimation(curve: curve, duration: duration)) }
    public static var linear: Animation { linear(duration: 0.35) }
    public static func linear(duration: TimeInterval) -> Animation { timed(.linear, duration) }
    public static var easeIn: Animation { easeIn(duration: 0.35) }
    public static func easeIn(duration: TimeInterval) -> Animation { timed(.easeIn, duration) }
    public static var easeOut: Animation { easeOut(duration: 0.35) }
    public static func easeOut(duration: TimeInterval) -> Animation { timed(.easeOut, duration) }
    public static var easeInOut: Animation { easeInOut(duration: 0.35) }
    public static func easeInOut(duration: TimeInterval) -> Animation { timed(.easeInOut, duration) }
    public static func timingCurve(_ curve: UnitCurve, duration: TimeInterval) -> Animation { timed(curve, duration) }
    public static func timingCurve(_ p1x: Double, _ p1y: Double, _ p2x: Double, _ p2y: Double, duration: TimeInterval = 0.35) -> Animation {
        timed(.bezier(startControlPoint: UnitPoint(x: p1x, y: p1y), endControlPoint: UnitPoint(x: p2x, y: p2y)), duration)
    }

    // MARK: Springs

    public static let `default` = Animation(SpringAnimation(spring: Spring(response: 0.55, dampingRatio: 1), isDefault: true))
    private static func persistent(_ spring: Spring, _ blendDuration: Double) -> Animation { Animation(SpringAnimation(spring: spring, blendDuration: blendDuration)) }
    public static var spring: Animation { spring() }
    public static func spring(response: Double = 0.5, dampingFraction: Double = 0.825, blendDuration: TimeInterval = 0) -> Animation {
        persistent(Spring(response: response, dampingRatio: dampingFraction), blendDuration)
    }
    @_disfavoredOverload
    public static func spring(duration: TimeInterval = 0.5, bounce: Double = 0.0, blendDuration: Double = 0) -> Animation {
        persistent(Spring(duration: duration, bounce: bounce), blendDuration)
    }
    public static func spring(_ spring: Spring, blendDuration: TimeInterval = 0.0) -> Animation { persistent(spring, blendDuration) }
    public static var smooth: Animation { smooth() }
    public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Animation { spring(.smooth(duration: duration, extraBounce: extraBounce)) }
    public static var snappy: Animation { snappy() }
    public static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Animation { spring(.snappy(duration: duration, extraBounce: extraBounce)) }
    public static var bouncy: Animation { bouncy() }
    public static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Animation { spring(.bouncy(duration: duration, extraBounce: extraBounce)) }
    public static var interactiveSpring: Animation { interactiveSpring() }
    public static func interactiveSpring(response: Double = 0.15, dampingFraction: Double = 0.86, blendDuration: TimeInterval = 0.25) -> Animation {
        persistent(Spring(response: response, dampingRatio: dampingFraction), blendDuration)
    }
    @_disfavoredOverload
    public static func interactiveSpring(duration: TimeInterval = 0.15, extraBounce: Double = 0.0, blendDuration: TimeInterval = 0.25) -> Animation {
        persistent(Spring(duration: duration, bounce: 0.14 + extraBounce), blendDuration)
    }
    public static var interpolatingSpring: Animation { interpolatingSpring() }
    public static func interpolatingSpring(_ spring: Spring, initialVelocity: Double = 0.0) -> Animation {
        Animation(SpringAnimation(spring: spring, initialVelocity: initialVelocity, isInterpolating: true))
    }
    public static func interpolatingSpring(duration: TimeInterval = 0.5, bounce: Double = 0.0, initialVelocity: Double = 0.0) -> Animation {
        interpolatingSpring(Spring(duration: duration, bounce: bounce), initialVelocity: initialVelocity)
    }
    public static func interpolatingSpring(mass: Double = 1.0, stiffness: Double, damping: Double, initialVelocity: Double = 0.0) -> Animation {
        interpolatingSpring(Spring(mass: mass, stiffness: stiffness, damping: damping, allowOverDamping: true), initialVelocity: initialVelocity)
    }

    // MARK: Changes to an animation

    public func delay(_ delay: TimeInterval) -> Animation { Animation(DelayAnimation(animation: self, delay: max(delay, 0))) }
    public func speed(_ speed: Double) -> Animation { Animation(SpeedAnimation(animation: self, speed: speed)) }
    public func repeatCount(_ repeatCount: Int, autoreverses: Bool = true) -> Animation {
        Animation(RepeatAnimation(animation: self, count: repeatCount, autoreverses: autoreverses))
    }
    public func repeatForever(autoreverses: Bool = true) -> Animation { Animation(RepeatAnimation(animation: self, count: nil, autoreverses: autoreverses)) }
    public func logicallyComplete(after duration: TimeInterval) -> Animation { Animation(LogicalAnimation(animation: self, after: duration)) }

    // MARK: For animations made of others

    public func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? { base.animate(value: value, time: time, context: &context) }
    public func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? { base.velocity(value: value, time: time, context: context) }
    public func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        base.shouldMerge(previous: previous, value: value, time: time, context: &context)
    }
}
extension Animation: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { String(describing: base) }
    public var debugDescription: String { String(reflecting: base) }
    public var customMirror: Mirror { Mirror(self, children: ["base": base]) }
}
