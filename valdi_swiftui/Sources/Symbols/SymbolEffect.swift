/// How a symbol, or a layer of it, is moved, and how much of it is drawn.
package struct SymbolPose: Hashable, Sendable {
    package var opacity = 1.0, scale = 1.0, turn = 0.0
    /// Of its own height; `x` to the right, `ahead` the way the language is read.
    package var x = 0.0, y = 0.0, ahead = 0.0
    /// Its lines are drawn from here to there.
    package var begun = 0.0, drawn = 1.0
    package init(opacity: Double = 1, scale: Double = 1, turn: Double = 0, x: Double = 0, y: Double = 0, ahead: Double = 0, begun: Double = 0, drawn: Double = 1) {
        (self.opacity, self.scale, self.turn, self.x, self.y, self.ahead, self.begun, self.drawn) = (opacity, scale, turn, x, y, ahead, begun, drawn)
    }
    package func joined(with other: SymbolPose) -> SymbolPose {
        SymbolPose(opacity: opacity * other.opacity, scale: scale * other.scale, turn: turn + other.turn, x: x + other.x, y: y + other.y, ahead: ahead + other.ahead, begun: max(begun, other.begun), drawn: min(drawn, other.drawn))
    }
    package static let rest = SymbolPose()
}

/// What an effect comes to.
public struct SymbolEffectConfiguration: Hashable, Sendable {
    package struct Step: Hashable, Sendable {
        package var pose: SymbolPose
        package var duration: Double
        /// It is there at once, and waits.
        package var jumps = false
        package init(_ pose: SymbolPose, _ duration: Double, jumps: Bool = false) { (self.pose, self.duration, self.jumps) = (pose, duration, jumps) }
    }
    /// Which layers do it when.
    package enum Order: Hashable, Sendable {
        /// The symbol as a whole.
        case whole
        /// Each layer begins a moment after the one before.
        case byLayer
        /// Each layer begins when the one before is done.
        case individually
    }
    /// How the layers that show a value are lit, one after another.
    package struct Lights: Hashable, Sendable {
        /// Only one at a time, and not all up to it.
        package var isIterative = false
        /// Those that are not lit are not seen at all.
        package var hidesOthers = false
        /// Each second time the other way.
        package var isReversing = false
    }
    /// How another symbol takes the place of one.
    package struct Replacement: Hashable, Sendable {
        /// How large the old one is when it is gone, where it does not just go; and the new one when it comes.
        package var goes: Double?
        package var comes: Double
        /// What the two have in common stays.
        package var keepsShared = false
    }
    package enum Kind: Hashable, Sendable {
        /// Where the symbol goes, one after another, from how it is and back there.
        case steps([Step])
        /// How it is for as long as the effect is on, or before it comes and after it went.
        case rest(SymbolPose)
        case lights(Lights)
        case replacement(Replacement)
        /// Whatever is usual where it is used.
        case usual
    }
    package var kind: Kind
    package var order = Order.whole
    /// The last layer is the first.
    package var isReversed = false
    /// Only the sign itself, and not what it stands on, where its layers do it apart.
    package var isOfSign = false
    package init(_ kind: Kind, _ order: Order = .whole, isReversed: Bool = false, isOfSign: Bool = false) {
        (self.kind, self.order, self.isReversed, self.isOfSign) = (kind, order, isReversed, isOfSign)
    }
}

/// An effect on images that show symbols.
public protocol SymbolEffect: Hashable, Sendable { var configuration: SymbolEffectConfiguration { get } }
/// Done once for each change of a value.
public protocol DiscreteSymbolEffect {}
/// Done for as long as it is on.
public protocol IndefiniteSymbolEffect {}
/// Done as a symbol comes or goes.
public protocol TransitionSymbolEffect {}
/// Done as an image shows another symbol, or another state of the same one.
public protocol ContentTransitionSymbolEffect {}

public struct SymbolEffectOptions: Hashable, Sendable {
    public struct RepeatBehavior: Hashable, Sendable {
        package var count: Int?
        package var delay: Double?
        public static var continuous: RepeatBehavior { RepeatBehavior(delay: 0) }
        public static var periodic: RepeatBehavior { RepeatBehavior() }
        public static func periodic(_ count: Int? = nil, delay: Double? = nil) -> RepeatBehavior { RepeatBehavior(count: count, delay: delay) }
    }
    /// How often; nil for as an effect does it by itself.
    package enum Times: Hashable, Sendable { case once, times(Int), always }
    package var times: Times?
    package var rate = 1.0, delay = 0.0
    public static var `default`: SymbolEffectOptions { SymbolEffectOptions() }
    public static var repeating: SymbolEffectOptions { SymbolEffectOptions().repeating }
    public static var nonRepeating: SymbolEffectOptions { SymbolEffectOptions().nonRepeating }
    public static func `repeat`(_ count: Int?) -> SymbolEffectOptions { SymbolEffectOptions().repeat(count) }
    public static func `repeat`(_ behavior: RepeatBehavior) -> SymbolEffectOptions { SymbolEffectOptions().repeat(behavior) }
    public static func speed(_ speed: Double) -> SymbolEffectOptions { SymbolEffectOptions().speed(speed) }
    public var repeating: SymbolEffectOptions { var options = self; options.times = .always; return options }
    public var nonRepeating: SymbolEffectOptions { var options = self; options.times = .once; return options }
    public func `repeat`(_ count: Int?) -> SymbolEffectOptions { var options = self; options.times = count.map { .times($0) }; return options }
    public func `repeat`(_ behavior: RepeatBehavior) -> SymbolEffectOptions {
        var options = self
        options.times = behavior.count.map { .times($0) } ?? .always
        options.delay = max(behavior.delay ?? 0.6, 0)
        return options
    }
    public func speed(_ speed: Double) -> SymbolEffectOptions { var options = self; options.rate = speed; return options }
}
