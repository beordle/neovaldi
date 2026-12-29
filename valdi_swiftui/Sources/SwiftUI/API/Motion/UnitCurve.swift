import Foundation

/// How far along a movement is at each part of its time, both from 0 to 1.
public struct UnitCurve: Hashable, Sendable {
    private enum Kind: Hashable, Sendable {
        case linear, circularIn, circularOut, circularInOut
        /// What `circularInOut` is with x and y swapped.
        case circularOutIn
        case bezier(CGPoint, CGPoint)
        /// A bezier read the other way: from y to x.
        case swapped(CGPoint, CGPoint)
    }
    private let kind: Kind
    private init(_ kind: Kind) { self.kind = kind }

    public static let linear = UnitCurve(.linear)
    public static let easeIn = bezier(startControlPoint: UnitPoint(x: 0.42, y: 0), endControlPoint: UnitPoint(x: 1, y: 1))
    public static let easeOut = bezier(startControlPoint: UnitPoint(x: 0, y: 0), endControlPoint: UnitPoint(x: 0.58, y: 1))
    public static let easeInOut = bezier(startControlPoint: UnitPoint(x: 0.42, y: 0), endControlPoint: UnitPoint(x: 0.58, y: 1))
    public static let circularEaseIn = UnitCurve(.circularIn), circularEaseOut = UnitCurve(.circularOut), circularEaseInOut = UnitCurve(.circularInOut)
    /// The x of a control point outside of 0 to 1 is taken to the nearer end: there would be two places at one time.
    public static func bezier(startControlPoint: UnitPoint, endControlPoint: UnitPoint) -> UnitCurve {
        UnitCurve(.bezier(CGPoint(x: min(max(startControlPoint.x, 0), 1), y: startControlPoint.y), CGPoint(x: min(max(endControlPoint.x, 0), 1), y: endControlPoint.y)))
    }

    public var inverse: UnitCurve {
        switch kind {
        case .linear: self
        case .circularIn: UnitCurve(.circularOut)
        case .circularOut: UnitCurve(.circularIn)
        case .circularInOut: UnitCurve(.circularOutIn)
        case .circularOutIn: UnitCurve(.circularInOut)
        case .bezier(let one, let two): UnitCurve(.swapped(one, two))
        case .swapped(let one, let two): UnitCurve(.bezier(one, two))
        }
    }

    public func value(at progress: Double) -> Double {
        let x = min(max(progress, 0), 1)
        switch kind {
        case .linear: return x
        case .circularIn: return Self.arcIn(x)
        case .circularOut: return 1 - Self.arcIn(1 - x)
        case .circularInOut: return x < 0.5 ? Self.arcIn(2 * x) / 2 : 1 - Self.arcIn(2 - 2 * x) / 2
        case .circularOutIn: return x < 0.5 ? (1 - Self.arcIn(1 - 2 * x)) / 2 : (1 + Self.arcIn(2 * x - 1)) / 2
        case .bezier(let one, let two):
            if x == 0 || x == 1 { return x }
            return Self.point(Self.parameter(x, one.x, two.x), one.y, two.y)
        case .swapped(let one, let two):
            if x == 0 || x == 1 { return x }
            return Self.point(Self.parameter(x, one.y, two.y), one.x, two.x)
        }
    }

    public func velocity(at progress: Double) -> Double {
        let x = min(max(progress, 0), 1)
        func bezier(_ along: (CGFloat, CGFloat), _ up: (CGFloat, CGFloat)) -> Double {
            let t = Self.parameter(x, along.0, along.1), run = Self.slope(t, along.0, along.1), rise = Self.slope(t, up.0, up.1)
            // Where both stand still, at an end whose control point lies on it, the direction is that to the other one.
            if abs(run) < 1e-9 { return abs(rise) < 1e-9 ? (value(at: min(x + 1e-4, 1)) - value(at: max(x - 1e-4, 0))) / (min(x + 1e-4, 1) - max(x - 1e-4, 0)) : .infinity }
            return rise / run
        }
        switch kind {
        case .linear: return 1
        case .circularIn: return Self.arcSlope(x)
        case .circularOut: return Self.arcSlope(1 - x)
        case .circularInOut: return Self.arcSlope(x < 0.5 ? 2 * x : 2 - 2 * x)
        case .circularOutIn: return Self.arcSlope(abs(1 - 2 * x))
        case .bezier(let one, let two): return bezier((one.x, two.x), (one.y, two.y))
        case .swapped(let one, let two): return bezier((one.y, two.y), (one.x, two.x))
        }
    }

    private static func arcIn(_ x: Double) -> Double { 1 - max(1 - x * x, 0).squareRoot() }
    private static func arcSlope(_ x: Double) -> Double { x >= 1 ? .infinity : x / (1 - x * x).squareRoot() }

    // One coordinate of a cubic from 0 to 1.
    private static func point(_ t: Double, _ one: CGFloat, _ two: CGFloat) -> Double {
        let u = 1 - t
        return 3 * u * u * t * Double(one) + 3 * u * t * t * Double(two) + t * t * t
    }
    private static func slope(_ t: Double, _ one: CGFloat, _ two: CGFloat) -> Double {
        let u = 1 - t
        return 3 * u * u * Double(one) + 6 * u * t * Double(two - one) + 3 * t * t * (1 - Double(two))
    }
    /// Where along the cubic a coordinate is `x`: by Newton's steps, and by halving where those leave the interval that holds it.
    private static func parameter(_ x: Double, _ one: CGFloat, _ two: CGFloat) -> Double {
        var low = 0.0, high = 1.0, t = x
        for _ in 0..<32 {
            let error = point(t, one, two) - x
            if abs(error) < 1e-9 { return t }
            if error > 0 { high = t } else { low = t }
            let steep = slope(t, one, two), next = t - error / steep
            t = abs(steep) > 1e-6 && next > low && next < high ? next : (low + high) / 2
        }
        return t
    }
}
