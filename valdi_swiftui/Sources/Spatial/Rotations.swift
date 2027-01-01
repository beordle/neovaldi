import Foundation

/// What something turns around.
public struct RotationAxis3D: Hashable, Sendable, Codable, CustomStringConvertible, CustomReflectable {
    public var vector: SIMD3<Double>
    public init() { vector = .zero }
    public init(x: Double = 0, y: Double = 0, z: Double = 0) { vector = SIMD3(x, y, z) }
    @_disfavoredOverload public init<T: BinaryFloatingPoint>(x: T, y: T, z: T) { self.init(x: Double(x), y: Double(y), z: Double(z)) }
    public init(vector: SIMD3<Double>) { self.vector = vector }
    public init(_ xyz: SIMD3<Double>) { vector = xyz }
    public init(_ xyz: SIMD3<Float>) { vector = SIMD3(xyz) }
    public init(_ xyz: Vector3D) { vector = xyz.vector }
    public var x: Double { get { vector.x } set { vector.x = newValue } }
    public var y: Double { get { vector.y } set { vector.y = newValue } }
    public var z: Double { get { vector.z } set { vector.z = newValue } }
    public var isZero: Bool { vector == .zero }
    public static let x = RotationAxis3D(x: 1, y: 0, z: 0), y = RotationAxis3D(x: 0, y: 1, z: 0), z = RotationAxis3D(x: 0, y: 0, z: 1)
    public static let xy = RotationAxis3D(x: 1, y: 1, z: 0), yz = RotationAxis3D(x: 0, y: 1, z: 1), xz = RotationAxis3D(x: 1, y: 0, z: 1), xyz = RotationAxis3D(x: 1, y: 1, z: 1)
    public static let zero = RotationAxis3D()
    public var description: String { "(x: \(x), y: \(y), z: \(z))" }
    public var customMirror: Mirror { Mirror(self, children: ["x": x, "y": y, "z": z]) }
}

/// A turn in space, as a unit quaternion.
public struct Rotation3D: Hashable, Sendable, Codable, CustomStringConvertible, CustomReflectable {
    /// Its imaginary parts, and the real one last.
    public var vector: SIMD4<Double>
    private init(_ vector: SIMD4<Double>) { self.vector = vector }
    public init() { vector = SIMD4(0, 0, 0, 1) }
    /// An axis without a length turns nothing.
    public init(angle: Angle2D, axis: RotationAxis3D) {
        self.init()
        guard !axis.isZero else { return }
        vector = SIMD4(unit(axis.vector) * Foundation.sin(angle.radians / 2), Foundation.cos(angle.radians / 2))
    }
    public init(axis: RotationAxis3D, angle: Angle2D) { self.init(angle: angle, axis: axis) }
    /// Takes the z axis to `forward`, as upright as can be.
    public init(forward: Vector3D) { self.init(forward: forward, up: .up) }
    public init(forward: Vector3D, up: Vector3D) {
        let z = unit(forward.vector)
        var x = cross(up.vector, z)
        // Straight along `up`, any direction is as upright as another.
        if dot(x, x) < 1e-18 { x = cross(abs(z.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 0, 1), z) }
        x = unit(x)
        self.init(z == .zero ? SIMD4(0, 0, 0, 1) : Self.quaternion(x, cross(z, x), z))
    }
    /// Looks from one place to another.
    public init(position: Point3D = Point3D(x: 0, y: 0, z: 0), target: Point3D, up: Vector3D = Vector3D(x: 0, y: 1, z: 0)) { self.init(forward: target - position, up: up) }
    public init(eye: Point3D, target: Point3D, up: Vector3D = Vector3D(x: 0, y: 1, z: 0)) { self.init(position: eye, target: target, up: up) }
    init(from a: SIMD3<Double>, to b: SIMD3<Double>) {
        let a = unit(a), b = unit(b), cosine = dot(a, b)
        self.init()
        guard a != .zero, b != .zero else { return }
        if cosine < -1 + 1e-12 {
            // The other way: half a turn around anything that stands square on it.
            vector = SIMD4(unit(cross(a, abs(a.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0))), 0)
        } else { vector = Self.normalized(SIMD4(cross(a, b), 1 + cosine)) }
    }
    /// The one that takes the axes to these three, which stand square on each other.
    private static func quaternion(_ x: SIMD3<Double>, _ y: SIMD3<Double>, _ z: SIMD3<Double>) -> SIMD4<Double> {
        let trace = x.x + y.y + z.z
        if trace > 0 { return normalized(SIMD4(y.z - z.y, z.x - x.z, x.y - y.x, trace + 1)) }
        // By the largest part, so that nothing is divided by next to nothing.
        if x.x > y.y, x.x > z.z { return normalized(SIMD4(1 + x.x - y.y - z.z, x.y + y.x, z.x + x.z, y.z - z.y)) }
        if y.y > z.z { return normalized(SIMD4(x.y + y.x, 1 + y.y - x.x - z.z, y.z + z.y, z.x - x.z)) }
        return normalized(SIMD4(z.x + x.z, y.z + z.y, 1 + z.z - x.x - y.y, x.y - y.x))
    }
    private static func normalized(_ q: SIMD4<Double>) -> SIMD4<Double> {
        let length = (q * q).sum().squareRoot()
        return length > 0 ? q / length : SIMD4(0, 0, 0, 1)
    }
    private var imaginary: SIMD3<Double> { SIMD3(vector.x, vector.y, vector.z) }
    func turned(_ v: SIMD3<Double>) -> SIMD3<Double> {
        let t = 2 * cross(imaginary, v)
        return v + vector.w * t + cross(imaginary, t)
    }

    /// From 0 to a whole turn.
    public var angle: Angle2D {
        get { Angle2D(radians: 2 * Foundation.atan2(dot(imaginary, imaginary).squareRoot(), vector.w)) }
        set { self = Rotation3D(angle: newValue, axis: axis) }
    }
    public var axis: RotationAxis3D {
        get { RotationAxis3D(unit(imaginary)) }
        set { self = Rotation3D(angle: angle, axis: newValue) }
    }
    public static let identity = Rotation3D(), zero = Rotation3D()
    public var isIdentity: Bool { abs(vector.w) == 1 }
    public var isZero: Bool { isIdentity }
    public var inverse: Rotation3D { Rotation3D(SIMD4(-imaginary, vector.w)) }
    public func isApproximatelyEqual(to other: Rotation3D, tolerance: Double = sqrt(.ulpOfOne)) -> Bool {
        // A quaternion and its negative are the same turn.
        let sign: Double = (vector * other.vector).sum() < 0 ? -1 : 1
        return (0..<4).allSatisfy { abs(vector[$0] - sign * other.vector[$0]) <= tolerance }
    }

    /// The part of it that is a turn around that axis; `swing` is the rest, which is done after it.
    public func twist(twistAxis: RotationAxis3D) -> Rotation3D {
        let axis = unit(twistAxis.vector)
        return Rotation3D(Self.normalized(SIMD4(axis * dot(imaginary, axis), vector.w)))
    }
    public func swing(twistAxis: RotationAxis3D) -> Rotation3D { self * twist(twistAxis: twistAxis).inverse }
    public func swingTwist(twistAxis: RotationAxis3D) -> (swing: Rotation3D, twist: Rotation3D) { (swing(twistAxis: twistAxis), twist(twistAxis: twistAxis)) }

    /// Which way around to go from one to the other.
    public enum SlerpPath: Hashable, Sendable { case automatic, shortest, longest }
    public static func slerp(from: Rotation3D, to: Rotation3D, t: Double, along path: SlerpPath = .shortest) -> Rotation3D {
        var cosine = (from.vector * to.vector).sum(), end = to.vector
        if path == .shortest && cosine < 0 || path == .longest && cosine > 0 { (cosine, end) = (-cosine, -end) }
        let angle = Foundation.acos(min(max(cosine, -1), 1)), s = Foundation.sin(angle)
        guard s > 1e-9 else { return Rotation3D(normalized(from.vector + (end - from.vector) * t)) }
        return Rotation3D(normalized((from.vector * Foundation.sin((1 - t) * angle) + end * Foundation.sin(t * angle)) / s))
    }
    /// The turn on the right is done first.
    public static func * (lhs: Rotation3D, rhs: Rotation3D) -> Rotation3D {
        let (p, q) = (lhs.imaginary, rhs.imaginary)
        return Rotation3D(SIMD4(lhs.vector.w * q + rhs.vector.w * p + cross(p, q), lhs.vector.w * rhs.vector.w - dot(p, q)))
    }
    public static func *= (lhs: inout Rotation3D, rhs: Rotation3D) { lhs = lhs * rhs }
    /// A part of the turn: half of it for 0.5.
    public static func * (lhs: Rotation3D, rhs: Double) -> Rotation3D { slerp(from: .identity, to: lhs, t: rhs) }
    public static func * (lhs: Double, rhs: Rotation3D) -> Rotation3D { rhs * lhs }
    public var description: String { "(axis: \(axis), angle: \(angle))" }
    public var customMirror: Mirror { Mirror(self, children: ["axis": axis, "angle": angle]) }
}
