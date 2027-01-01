import Foundation

/// An angle, kept in radians.
public struct Angle2D: Hashable, Sendable, Codable, Comparable, AdditiveArithmetic, CustomStringConvertible, CustomReflectable {
    public var radians: Double
    public var degrees: Double { radians * 180 / .pi }
    public init() { radians = 0 }
    public init(radians: Double) { self.radians = radians }
    @_disfavoredOverload public init<T: BinaryFloatingPoint>(radians: T) { self.init(radians: Double(radians)) }
    public init(degrees: Double) { radians = degrees * .pi / 180 }
    @_disfavoredOverload public init<T: BinaryFloatingPoint>(degrees: T) { self.init(degrees: Double(degrees)) }
    public static func degrees(_ degrees: Double) -> Angle2D { Angle2D(degrees: degrees) }
    public static func radians(_ radians: Double) -> Angle2D { Angle2D(radians: radians) }
    public static var zero: Angle2D { Angle2D() }
    /// The same direction, from -180° to 180°.
    public var normalized: Angle2D { Angle2D(radians: radians.remainder(dividingBy: 2 * .pi)) }

    public static func acos(_ x: Double) -> Angle2D { Angle2D(radians: Foundation.acos(x)) }
    public static func acosh(_ x: Double) -> Angle2D { Angle2D(radians: Foundation.acosh(x)) }
    public static func asin(_ x: Double) -> Angle2D { Angle2D(radians: Foundation.asin(x)) }
    public static func asinh(_ x: Double) -> Angle2D { Angle2D(radians: Foundation.asinh(x)) }
    public static func atan(_ x: Double) -> Angle2D { Angle2D(radians: Foundation.atan(x)) }
    public static func atan2(y: Double, x: Double) -> Angle2D { Angle2D(radians: Foundation.atan2(y, x)) }
    public static func atanh(_ x: Double) -> Angle2D { Angle2D(radians: Foundation.atanh(x)) }

    public static func < (lhs: Angle2D, rhs: Angle2D) -> Bool { lhs.radians < rhs.radians }
    public static prefix func + (angle: Angle2D) -> Angle2D { angle }
    public static prefix func - (angle: Angle2D) -> Angle2D { Angle2D(radians: -angle.radians) }
    public static func + (lhs: Angle2D, rhs: Angle2D) -> Angle2D { Angle2D(radians: lhs.radians + rhs.radians) }
    public static func - (lhs: Angle2D, rhs: Angle2D) -> Angle2D { Angle2D(radians: lhs.radians - rhs.radians) }
    public static func += (lhs: inout Angle2D, rhs: Angle2D) { lhs = lhs + rhs }
    public static func -= (lhs: inout Angle2D, rhs: Angle2D) { lhs = lhs - rhs }
    public var description: String { "(radians: \(radians))" }
    public var customMirror: Mirror { Mirror(self, children: ["radians": radians, "degrees": degrees]) }
}
public func cos(_ angle: Angle2D) -> Double { Foundation.cos(angle.radians) }
public func cosh(_ angle: Angle2D) -> Double { Foundation.cosh(angle.radians) }
public func sin(_ angle: Angle2D) -> Double { Foundation.sin(angle.radians) }
public func sinh(_ angle: Angle2D) -> Double { Foundation.sinh(angle.radians) }
public func tan(_ angle: Angle2D) -> Double { Foundation.tan(angle.radians) }
public func tanh(_ angle: Angle2D) -> Double { Foundation.tanh(angle.radians) }
