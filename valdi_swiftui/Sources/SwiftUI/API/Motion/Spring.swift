import Foundation

/// A mass on a spring that is slowed down: where it is, and how fast, at any time.
public struct Spring: Hashable, Sendable {
    public private(set) var mass: Double
    public private(set) var stiffness: Double
    public private(set) var damping: Double

    public init(duration: TimeInterval = 0.5, bounce: Double = 0.0) {
        self.init(response: duration, dampingRatio: bounce >= 0 ? max(1 - bounce, 0) : 1 / max(1 + bounce, 1e-3))
    }
    public init(response: Double, dampingRatio: Double) {
        let frequency = 2 * Double.pi / max(response, 1e-3)
        (mass, stiffness, damping) = (1, frequency * frequency, 2 * dampingRatio * frequency)
    }
    public init(mass: Double = 1.0, stiffness: Double, damping: Double, allowOverDamping: Bool = false) {
        self.mass = mass
        self.stiffness = stiffness
        self.damping = allowOverDamping ? damping : min(damping, 2 * (stiffness * mass).squareRoot())
    }
    public init(settlingDuration: TimeInterval, dampingRatio: Double, epsilon: Double = 0.001) {
        // Twice as stiff in its frequency, it settles in half the time.
        let one = Spring(response: 2 * .pi, dampingRatio: dampingRatio).settlingDuration(target: 1.0, epsilon: epsilon)
        self.init(response: 2 * .pi * settlingDuration / one, dampingRatio: dampingRatio)
    }

    public static var smooth: Spring { smooth() }
    public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Spring { Spring(duration: duration, bounce: extraBounce) }
    public static var snappy: Spring { snappy() }
    public static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Spring { Spring(duration: duration, bounce: 0.15 + extraBounce) }
    public static var bouncy: Spring { bouncy() }
    public static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Spring { Spring(duration: duration, bounce: 0.3 + extraBounce) }

    /// How far it swings in a second without damping, in radians.
    private var frequency: Double { (stiffness / mass).squareRoot() }
    public var response: Double { 2 * .pi / frequency }
    public var dampingRatio: Double { damping / (2 * (stiffness * mass).squareRoot()) }
    public var duration: TimeInterval { response }
    public var bounce: Double { dampingRatio <= 1 ? 1 - dampingRatio : 1 / dampingRatio - 1 }
    public var settlingDuration: TimeInterval { settlingDuration(target: 1.0, epsilon: 0.001) }

    /// What is left after a time of a distance of one at rest, and of a speed of one at the target; and how fast each of them is then.
    private func parts(_ time: Double) -> (distance: Double, speed: Double, distanceChange: Double, speedChange: Double) {
        let w = frequency, z = dampingRatio, t = max(time, 0)
        if abs(z - 1) < 1e-6 {
            let fade = exp(-w * t)
            return (fade * (1 + w * t), fade * t, -fade * w * w * t, fade * (1 - w * t))
        } else if z < 1 {
            let d = w * (1 - z * z).squareRoot(), fade = exp(-z * w * t), c = cos(d * t), s = sin(d * t)
            return (fade * (c + z * w / d * s), fade * s / d, -fade * w * w / d * s, fade * (c - z * w / d * s))
        }
        let root = w * (z * z - 1).squareRoot(), a = -z * w + root, b = -z * w - root, slow = exp(a * t), fast = exp(b * t)
        return ((a * fast - b * slow) / (a - b), (slow - fast) / (a - b), a * b * (fast - slow) / (a - b), (a * slow - b * fast) / (a - b))
    }

    public func value<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V {
        let parts = parts(time)
        return target.scaled(by: 1 - parts.distance) + initialVelocity.scaled(by: parts.speed)
    }
    public func velocity<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V {
        let parts = parts(time)
        return target.scaled(by: -parts.distanceChange) + initialVelocity.scaled(by: parts.speedChange)
    }
    public func update<V: VectorArithmetic>(value: inout V, velocity: inout V, target: V, deltaTime: TimeInterval) {
        let left = target - value, new = value + self.value(target: left, initialVelocity: velocity, time: deltaTime)
        velocity = self.velocity(target: left, initialVelocity: velocity, time: deltaTime)
        value = new
    }
    public func force<V: VectorArithmetic>(target: V, position: V, velocity: V) -> V {
        (target - position).scaled(by: stiffness) - velocity.scaled(by: damping)
    }

    /// When nothing that follows is farther from the target than `epsilon`.
    public func settlingDuration<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, epsilon: Double) -> TimeInterval {
        let w = frequency, z = dampingRatio, distance = target.magnitudeSquared.squareRoot()
        guard distance > 0 || initialVelocity != .zero else { return 0 }
        guard z > 0 else { return .infinity }
        // The swings lie under a line that falls evenly in its logarithm. With as much damping as it takes for none, a part of it grows with time.
        func left(_ t: Double) -> Double {
            if abs(z - 1) < 1e-6 {
                return (target.scaled(by: -1 - w * t) + initialVelocity.scaled(by: t)).magnitudeSquared.squareRoot() * exp(-w * t)
            }
            guard z < 1 else {
                let parts = parts(t)
                return (target.scaled(by: -parts.distance) + initialVelocity.scaled(by: parts.speed)).magnitudeSquared.squareRoot()
            }
            let d = w * (1 - z * z).squareRoot()
            let other = (initialVelocity - target.scaled(by: z * w)).scaled(by: 1 / d).magnitudeSquared
            return (distance * distance + other).squareRoot() * exp(-z * w * t)
        }
        var high = 1 / w
        while left(high) > epsilon, high < 1e6 { high *= 2 }
        var low = 0.0
        for _ in 0..<40 { let middle = (low + high) / 2; if left(middle) > epsilon { low = middle } else { high = middle } }
        return high
    }

    // Of things that are no vectors themselves, by the data that they animate by.
    private func moved<V: Animatable>(_ value: V, _ data: V.AnimatableData) -> V {
        var copy = value
        copy.animatableData = data
        return copy
    }
    public func value<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, time: TimeInterval) -> V {
        let from = fromValue.animatableData
        return moved(toValue, from + value(target: toValue.animatableData - from, initialVelocity: initialVelocity.animatableData, time: time))
    }
    public func velocity<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, time: TimeInterval) -> V {
        moved(toValue, velocity(target: toValue.animatableData - fromValue.animatableData, initialVelocity: initialVelocity.animatableData, time: time))
    }
    public func force<V: Animatable>(fromValue: V, toValue: V, position: V, velocity: V) -> V {
        let from = fromValue.animatableData
        return moved(toValue, force(target: toValue.animatableData - from, position: position.animatableData - from, velocity: velocity.animatableData))
    }
    public func settlingDuration<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, epsilon: Double) -> TimeInterval {
        settlingDuration(target: toValue.animatableData - fromValue.animatableData, initialVelocity: initialVelocity.animatableData, epsilon: epsilon)
    }
}
