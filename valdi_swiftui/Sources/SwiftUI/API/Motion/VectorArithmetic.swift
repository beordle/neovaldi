import Foundation

/// What can be animated: differences can be taken of it, and parts of them.
public protocol VectorArithmetic: AdditiveArithmetic {
    mutating func scale(by rhs: Double)
    var magnitudeSquared: Double { get }
}
extension VectorArithmetic {
    public func scaled(by rhs: Double) -> Self {
        var copy = self
        copy.scale(by: rhs)
        return copy
    }
    public mutating func interpolate(towards other: Self, amount: Double) { self += (other - self).scaled(by: amount) }
    public func interpolated(towards other: Self, amount: Double) -> Self {
        var copy = self
        copy.interpolate(towards: other, amount: amount)
        return copy
    }
}
extension Double: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= rhs }
    public var magnitudeSquared: Double { self * self }
}
extension Float: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= Float(rhs) }
    public var magnitudeSquared: Double { Double(self) * Double(self) }
}
extension CGFloat: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= CGFloat(rhs) }
    public var magnitudeSquared: Double { Double(self) * Double(self) }
}

/// The data of what has nothing to animate.
@frozen public struct EmptyAnimatableData: VectorArithmetic, Sendable {
    public init() {}
    public static var zero: EmptyAnimatableData { EmptyAnimatableData() }
    public static func + (a: Self, b: Self) -> Self { a }
    public static func - (a: Self, b: Self) -> Self { a }
    public static func += (a: inout Self, b: Self) {}
    public static func -= (a: inout Self, b: Self) {}
    public mutating func scale(by rhs: Double) {}
    public var magnitudeSquared: Double { 0 }
}

@frozen public struct AnimatablePair<First: VectorArithmetic, Second: VectorArithmetic>: VectorArithmetic {
    public var first: First
    public var second: Second
    public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
    public static var zero: Self { Self(.zero, .zero) }
    public static func + (a: Self, b: Self) -> Self { Self(a.first + b.first, a.second + b.second) }
    public static func - (a: Self, b: Self) -> Self { Self(a.first - b.first, a.second - b.second) }
    public static func += (a: inout Self, b: Self) { a.first += b.first; a.second += b.second }
    public static func -= (a: inout Self, b: Self) { a.first -= b.first; a.second -= b.second }
    public mutating func scale(by rhs: Double) {
        first.scale(by: rhs)
        second.scale(by: rhs)
    }
    public var magnitudeSquared: Double { first.magnitudeSquared + second.magnitudeSquared }
}
extension AnimatablePair: Sendable where First: Sendable, Second: Sendable {}

/// As many animatable values as wanted, side by side.
@frozen public struct AnimatableValues<each Value: VectorArithmetic>: VectorArithmetic {
    public var value: (repeat each Value)
    public init(_ value: repeat each Value) { self.value = (repeat each value) }
    public static var zero: Self { Self(repeat (each Value).zero) }
    public static func + (a: Self, b: Self) -> Self { Self(repeat (each a.value) + (each b.value)) }
    public static func - (a: Self, b: Self) -> Self { Self(repeat (each a.value) - (each b.value)) }
    public static func == (a: Self, b: Self) -> Bool {
        for (one, other) in repeat (each a.value, each b.value) { if one != other { return false } }
        return true
    }
    public mutating func scale(by rhs: Double) { value = (repeat (each value).scaled(by: rhs)) }
    public var magnitudeSquared: Double {
        var sum = 0.0
        for one in repeat each value { sum += one.magnitudeSquared }
        return sum
    }
}
extension AnimatableValues: Sendable where repeat each Value: Sendable {}

/// Any number of numbers, for what the runtime moves without knowing its type. The empty one is zero for every length.
struct Numbers: VectorArithmetic {
    var values: [Double] = []
    static var zero: Numbers { Numbers() }
    private static func both(_ a: Numbers, _ b: Numbers, _ sign: Double) -> Numbers {
        if b.values.isEmpty { return a }
        if a.values.isEmpty { return sign > 0 ? b : b.scaled(by: sign) }
        return Numbers(values: zip(a.values, b.values).map { $0 + sign * $1 })
    }
    static func + (a: Numbers, b: Numbers) -> Numbers { both(a, b, 1) }
    static func - (a: Numbers, b: Numbers) -> Numbers { both(a, b, -1) }
    mutating func scale(by rhs: Double) { for index in values.indices { values[index] *= rhs } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
}
