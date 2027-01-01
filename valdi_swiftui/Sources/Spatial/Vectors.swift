import Foundation

func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }
func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
/// Of the same direction and as long as 1; one without a length stays as it is.
func unit(_ v: SIMD3<Double>) -> SIMD3<Double> {
    let length = dot(v, v).squareRoot()
    return length > 0 ? v / length : v
}
private func isNear(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ tolerance: Double) -> Bool { (0..<3).allSatisfy { abs(a[$0] - b[$0]) <= tolerance } }

/// A direction with a length.
public struct Vector3D: Hashable, Sendable, Codable, AdditiveArithmetic, CustomStringConvertible, CustomReflectable {
    public var vector: SIMD3<Double>
    public init() { vector = .zero }
    public init(x: Double = 0, y: Double = 0, z: Double = 0) { vector = SIMD3(x, y, z) }
    @_disfavoredOverload public init<T: BinaryFloatingPoint>(x: T, y: T, z: T) { self.init(x: Double(x), y: Double(y), z: Double(z)) }
    public init(vector: SIMD3<Double>) { self.vector = vector }
    public init(_ xyz: SIMD3<Double>) { vector = xyz }
    public init(_ xyz: SIMD3<Float>) { vector = SIMD3(xyz) }
    public init(_ axis: RotationAxis3D) { vector = axis.vector }
    public init(_ point: Point3D) { vector = point.vector }
    public init(_ size: Size3D) { vector = size.vector }
    public var x: Double { get { vector.x } set { vector.x = newValue } }
    public var y: Double { get { vector.y } set { vector.y = newValue } }
    public var z: Double { get { vector.z } set { vector.z = newValue } }
    public static let zero = Vector3D(), forward = Vector3D(x: 0, y: 0, z: 1), right = Vector3D(x: 1, y: 0, z: 0), up = Vector3D(x: 0, y: 1, z: 0)

    public var length: Double { lengthSquared.squareRoot() }
    public var lengthSquared: Double { dot(self) }
    public func dot(_ other: Vector3D) -> Double { Spatial.dot(vector, other.vector) }
    public func cross(_ other: Vector3D) -> Vector3D { Vector3D(Spatial.cross(vector, other.vector)) }
    public var normalized: Vector3D { Vector3D(unit(vector)) }
    public mutating func normalize() { self = normalized }
    /// The part of it that goes the way of the other.
    public func projected(_ other: Vector3D) -> Vector3D { other.lengthSquared == 0 ? .zero : other * (dot(other) / other.lengthSquared) }
    /// As light goes on from a mirror with this normal.
    public func reflected(_ normal: Vector3D) -> Vector3D { self - normal * (2 * dot(normal)) }
    /// The shortest turn that takes its direction to the other's.
    public func rotation(to other: Vector3D) -> Rotation3D { Rotation3D(from: vector, to: other.vector) }
    public func rotated(by rotation: Rotation3D) -> Vector3D { Vector3D(rotation.turned(vector)) }
    public func scaled(by size: Size3D) -> Vector3D { Vector3D(vector * size.vector) }
    public func scaledBy(x: Double = 1, y: Double = 1, z: Double = 1) -> Vector3D { Vector3D(vector * SIMD3(x, y, z)) }
    public func uniformlyScaled(by scale: Double) -> Vector3D { self * scale }

    public static prefix func - (vector: Vector3D) -> Vector3D { Vector3D(-vector.vector) }
    public static func + (lhs: Vector3D, rhs: Vector3D) -> Vector3D { Vector3D(lhs.vector + rhs.vector) }
    public static func + (lhs: Vector3D, rhs: Size3D) -> Size3D { Size3D(lhs.vector + rhs.vector) }
    public static func + (lhs: Size3D, rhs: Vector3D) -> Size3D { Size3D(lhs.vector + rhs.vector) }
    public static func + (lhs: Vector3D, rhs: Point3D) -> Point3D { Point3D(lhs.vector + rhs.vector) }
    public static func + (lhs: Point3D, rhs: Vector3D) -> Point3D { Point3D(lhs.vector + rhs.vector) }
    public static func - (lhs: Vector3D, rhs: Vector3D) -> Vector3D { Vector3D(lhs.vector - rhs.vector) }
    public static func - (lhs: Vector3D, rhs: Size3D) -> Size3D { Size3D(lhs.vector - rhs.vector) }
    public static func - (lhs: Size3D, rhs: Vector3D) -> Size3D { Size3D(lhs.vector - rhs.vector) }
    public static func - (lhs: Vector3D, rhs: Point3D) -> Point3D { Point3D(lhs.vector - rhs.vector) }
    public static func - (lhs: Point3D, rhs: Vector3D) -> Point3D { Point3D(lhs.vector - rhs.vector) }
    public static func * (lhs: Vector3D, rhs: Double) -> Vector3D { Vector3D(lhs.vector * rhs) }
    public static func * (lhs: Double, rhs: Vector3D) -> Vector3D { rhs * lhs }
    public static func / (lhs: Vector3D, rhs: Double) -> Vector3D { Vector3D(lhs.vector / rhs) }
    public static func += (lhs: inout Vector3D, rhs: Vector3D) { lhs = lhs + rhs }
    public static func -= (lhs: inout Vector3D, rhs: Vector3D) { lhs = lhs - rhs }
    public static func *= (lhs: inout Vector3D, rhs: Double) { lhs = lhs * rhs }
    public static func /= (lhs: inout Vector3D, rhs: Double) { lhs = lhs / rhs }
    public var description: String { "(x: \(x), y: \(y), z: \(z))" }
    public var customMirror: Mirror { Mirror(self, children: ["x": x, "y": y, "z": z]) }
}

/// A place.
public struct Point3D: Hashable, Sendable, Codable, CustomStringConvertible, CustomReflectable {
    public var vector: SIMD3<Double>
    public init() { vector = .zero }
    public init(x: Double = 0, y: Double = 0, z: Double = 0) { vector = SIMD3(x, y, z) }
    @_disfavoredOverload public init<T: BinaryFloatingPoint>(x: T, y: T, z: T) { self.init(x: Double(x), y: Double(y), z: Double(z)) }
    public init(vector: SIMD3<Double>) { self.vector = vector }
    public init(_ xyz: SIMD3<Double>) { vector = xyz }
    public init(_ xyz: SIMD3<Float>) { vector = SIMD3(xyz) }
    public init(_ xyz: Vector3D) { vector = xyz.vector }
    public init(_ size: Size3D) { vector = size.vector }
    public var x: Double { get { vector.x } set { vector.x = newValue } }
    public var y: Double { get { vector.y } set { vector.y = newValue } }
    public var z: Double { get { vector.z } set { vector.z = newValue } }
    public static let zero = Point3D()

    public func distance(to other: Point3D) -> Double { (self - other).length }
    /// The shortest turn around the origin that takes its direction to the other's.
    public func rotation(to other: Point3D) -> Rotation3D { Rotation3D(from: vector, to: other.vector) }
    public func rotated(by rotation: Rotation3D) -> Point3D { Point3D(rotation.turned(vector)) }
    public func rotated(by rotation: Rotation3D, around pivot: Point3D) -> Point3D { pivot + (self - pivot).rotated(by: rotation) }
    public func isApproximatelyEqual(to other: Point3D, tolerance: Double = sqrt(.ulpOfOne)) -> Bool { isNear(vector, other.vector, tolerance) }

    public static prefix func - (point: Point3D) -> Point3D { Point3D(-point.vector) }
    public static func + (lhs: Point3D, rhs: Size3D) -> Point3D { Point3D(lhs.vector + rhs.vector) }
    public static func + (lhs: Size3D, rhs: Point3D) -> Point3D { rhs + lhs }
    public static func - (lhs: Point3D, rhs: Point3D) -> Vector3D { Vector3D(lhs.vector - rhs.vector) }
    public static func - (lhs: Point3D, rhs: Size3D) -> Point3D { Point3D(lhs.vector - rhs.vector) }
    public static func - (lhs: Size3D, rhs: Point3D) -> Point3D { Point3D(lhs.vector - rhs.vector) }
    public static func * (lhs: Point3D, rhs: Double) -> Point3D { Point3D(lhs.vector * rhs) }
    public static func * (lhs: Double, rhs: Point3D) -> Point3D { rhs * lhs }
    public static func / (lhs: Point3D, rhs: Double) -> Point3D { Point3D(lhs.vector / rhs) }
    public static func += (lhs: inout Point3D, rhs: Vector3D) { lhs = lhs + rhs }
    public static func += (lhs: inout Point3D, rhs: Size3D) { lhs = lhs + rhs }
    public static func -= (lhs: inout Point3D, rhs: Vector3D) { lhs = lhs - rhs }
    public static func -= (lhs: inout Point3D, rhs: Size3D) { lhs = lhs - rhs }
    public static func *= (lhs: inout Point3D, rhs: Double) { lhs = lhs * rhs }
    public static func /= (lhs: inout Point3D, rhs: Double) { lhs = lhs / rhs }
    public var description: String { "(x: \(x), y: \(y), z: \(z))" }
    public var customMirror: Mirror { Mirror(self, children: ["x": x, "y": y, "z": z]) }
}

public struct Size3D: Hashable, Sendable, Codable, AdditiveArithmetic, CustomStringConvertible, CustomReflectable {
    public var vector: SIMD3<Double>
    public init() { vector = .zero }
    public init(width: Double = 0, height: Double = 0, depth: Double = 0) { vector = SIMD3(width, height, depth) }
    @_disfavoredOverload public init<T: BinaryFloatingPoint>(width: T, height: T, depth: T) { self.init(width: Double(width), height: Double(height), depth: Double(depth)) }
    public init(vector: SIMD3<Double>) { self.vector = vector }
    public init(_ xyz: SIMD3<Double>) { vector = xyz }
    public init(_ xyz: SIMD3<Float>) { vector = SIMD3(xyz) }
    public init(_ xyz: Vector3D) { vector = xyz.vector }
    public init(_ point: Point3D) { vector = point.vector }
    public var width: Double { get { vector.x } set { vector.x = newValue } }
    public var height: Double { get { vector.y } set { vector.y = newValue } }
    public var depth: Double { get { vector.z } set { vector.z = newValue } }
    public static let zero = Size3D(), one = Size3D(width: 1, height: 1, depth: 1)

    public static prefix func - (size: Size3D) -> Size3D { Size3D(-size.vector) }
    public static func + (lhs: Size3D, rhs: Size3D) -> Size3D { Size3D(lhs.vector + rhs.vector) }
    public static func - (lhs: Size3D, rhs: Size3D) -> Size3D { Size3D(lhs.vector - rhs.vector) }
    public static func * (lhs: Size3D, rhs: Double) -> Size3D { Size3D(lhs.vector * rhs) }
    public static func * (lhs: Double, rhs: Size3D) -> Size3D { rhs * lhs }
    public static func / (lhs: Size3D, rhs: Double) -> Size3D { Size3D(lhs.vector / rhs) }
    public static func += (lhs: inout Size3D, rhs: Size3D) { lhs = lhs + rhs }
    public static func += (lhs: inout Size3D, rhs: Vector3D) { lhs = lhs + rhs }
    public static func -= (lhs: inout Size3D, rhs: Size3D) { lhs = lhs - rhs }
    public static func -= (lhs: inout Size3D, rhs: Vector3D) { lhs = lhs - rhs }
    public static func *= (lhs: inout Size3D, rhs: Double) { lhs = lhs * rhs }
    public static func /= (lhs: inout Size3D, rhs: Double) { lhs = lhs / rhs }
    public var description: String { "(width: \(width), height: \(height), depth: \(depth))" }
    public var customMirror: Mirror { Mirror(self, children: ["width": width, "height": height, "depth": depth]) }
}
