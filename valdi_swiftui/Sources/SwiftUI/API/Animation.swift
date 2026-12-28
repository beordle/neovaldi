import Foundation

public struct Transaction {
    public var animation: Animation?
    public var disablesAnimations = false
    public init() {}
    public init(animation: Animation?) { self.animation = animation }
    @MainActor static var current = Transaction()
}

/// A curve as the engine animates it: a duration with an easing, or a spring.
public struct Animation: Equatable, Sendable {
    /// The numbers of the engine's `AnimationType`.
    enum Curve: UInt8, Sendable { case linear = 0, easeIn = 1, easeOut = 2, easeInOut = 3 }
    var duration: Double
    var curve: Curve = .easeInOut
    var stiffness: Double = 0
    var damping: Double = 0

    private static func timed(_ duration: Double, _ curve: Curve) -> Animation { Animation(duration: duration, curve: curve) }
    private static func oscillation(_ response: Double, fraction: Double) -> Animation {
        let frequency = 2 * Double.pi / max(response, 0.01)
        return Animation(duration: 0, stiffness: frequency * frequency, damping: 2 * fraction * frequency)
    }

    public static let `default` = oscillation(0.55, fraction: 1)
    public static var easeInOut: Animation { easeInOut(duration: 0.35) }
    public static func easeInOut(duration: TimeInterval) -> Animation { timed(duration, .easeInOut) }
    public static var easeIn: Animation { easeIn(duration: 0.35) }
    public static func easeIn(duration: TimeInterval) -> Animation { timed(duration, .easeIn) }
    public static var easeOut: Animation { easeOut(duration: 0.35) }
    public static func easeOut(duration: TimeInterval) -> Animation { timed(duration, .easeOut) }
    public static var linear: Animation { linear(duration: 0.35) }
    public static func linear(duration: TimeInterval) -> Animation { timed(duration, .linear) }
    public static var spring: Animation { oscillation(0.5, fraction: 0.825) }
    public static func spring(response: Double = 0.5, dampingFraction: Double = 0.825, blendDuration: TimeInterval = 0) -> Animation {
        oscillation(response, fraction: dampingFraction)
    }
    @_disfavoredOverload
    public static func spring(duration: TimeInterval = 0.5, bounce: Double = 0.0, blendDuration: Double = 0) -> Animation {
        oscillation(duration, fraction: bounce >= 0 ? 1 - bounce : 1 / (1 + bounce))
    }
    public static var snappy: Animation { snappy() }
    public static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Animation { oscillation(duration, fraction: 0.85 - extraBounce) }
    public static var smooth: Animation { smooth() }
    public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Animation { oscillation(duration, fraction: 1 - extraBounce) }
    public static var bouncy: Animation { bouncy() }
    public static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0.0) -> Animation { oscillation(duration, fraction: 0.7 - extraBounce) }
}

@MainActor public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
    try withTransaction(Transaction(animation: animation), body)
}

public func withTransaction<Result>(_ transaction: Transaction, _ body: () throws -> Result) rethrows -> Result {
    let previous = MainActor.assumeIsolated {
        let previous = Transaction.current
        Transaction.current = transaction
        return UncheckedBox(previous)
    }
    defer { MainActor.assumeIsolated { Transaction.current = previous.value } }
    return try body()
}
