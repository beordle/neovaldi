import Foundation

/// How the points of a view move: a row times the matrix. Its last column makes what is farther away smaller.
@frozen public struct ProjectionTransform: Equatable, Sendable {
    public var m11: CGFloat = 1, m12: CGFloat = 0, m13: CGFloat = 0
    public var m21: CGFloat = 0, m22: CGFloat = 1, m23: CGFloat = 0
    public var m31: CGFloat = 0, m32: CGFloat = 0, m33: CGFloat = 1
    @inlinable public init() {}
    @inlinable public init(_ m: CGAffineTransform) { (m11, m12, m21, m22, m31, m32) = (m.a, m.b, m.c, m.d, m.tx, m.ty) }
    @inlinable public init(_ m: CATransform3D) {
        (m11, m12, m13, m21, m22, m23, m31, m32, m33) = (m.m11, m.m12, m.m14, m.m21, m.m22, m.m24, m.m41, m.m42, m.m44)
    }
    @inlinable public var isIdentity: Bool { self == ProjectionTransform() }
    @inlinable public var isAffine: Bool { m13 == 0 && m23 == 0 && m33 == 1 }
    /// False where there is no way back; it stays as it is then.
    public mutating func invert() -> Bool {
        let a = m22 * m33 - m23 * m32, b = m23 * m31 - m21 * m33, c = m21 * m32 - m22 * m31, whole = m11 * a + m12 * b + m13 * c
        guard whole != 0 else { return false }
        let old = self
        (m11, m21, m31) = (a / whole, b / whole, c / whole)
        (m12, m22, m32) = ((old.m13 * old.m32 - old.m12 * old.m33) / whole, (old.m11 * old.m33 - old.m13 * old.m31) / whole, (old.m12 * old.m31 - old.m11 * old.m32) / whole)
        (m13, m23, m33) = ((old.m12 * old.m23 - old.m13 * old.m22) / whole, (old.m13 * old.m21 - old.m11 * old.m23) / whole, (old.m11 * old.m22 - old.m12 * old.m21) / whole)
        return true
    }
    public func inverted() -> ProjectionTransform { var other = self; _ = other.invert(); return other }
    /// First this one, then the other.
    @inlinable public func concatenating(_ rhs: ProjectionTransform) -> ProjectionTransform {
        func row(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
            let first = x * rhs.m11 + y * rhs.m21 + w * rhs.m31, second = x * rhs.m12 + y * rhs.m22 + w * rhs.m32
            return (first, second, x * rhs.m13 + y * rhs.m23 + w * rhs.m33)
        }
        var m = ProjectionTransform()
        (m.m11, m.m12, m.m13) = row(m11, m12, m13)
        (m.m21, m.m22, m.m23) = row(m21, m22, m23)
        (m.m31, m.m32, m.m33) = row(m31, m32, m33)
        return m
    }
}

/// How an element lies, as the engine takes it: scaled, then turned on the screen, tilted out of it, and moved, all about its middle.
struct Pose: Equatable {
    var scale = CGSize(width: 1, height: 1)
    var turn = 0.0, tiltX = 0.0, tiltY = 0.0
    var shift = CGSize.zero
    /// How far the engine's eye is from the screen.
    static let eye: CGFloat = 900

    var outer: [String: AttributeValue] {
        var attributes: [String: AttributeValue] = [
            "translationX": .number(Double(shift.width)), "translationY": .number(Double(shift.height)), "rotation": .number(turn),
        ]
        if tiltX != 0 || tiltY != 0 { attributes["tiltX"] = .number(tiltX); attributes["tiltY"] = .number(tiltY) }
        return attributes
    }
    var inner: [String: AttributeValue] { ["scaleX": .number(Double(scale.width)), "scaleY": .number(Double(scale.height))] }

    /// From where the sides of a flat thing go in space, whose third number is how far away.
    init(_ across: SIMD3<Double>, _ down: SIMD3<Double>, shift: CGSize) {
        func length(_ v: SIMD3<Double>) -> Double { (v * v).sum().squareRoot() }
        self.shift = shift
        var width = length(across)
        let u = width > 1e-9 ? across / width : SIMD3(1, 0, 0)
        // What is askew is drawn upright: only its height counts.
        let upright = down - u * (u * down).sum(), height = length(upright)
        let v = height > 1e-9 ? upright / height : SIMD3(-u.y, u.x, 0)
        var normal = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
        var facing = u
        // Seen from behind it is its own mirror image, tilted the other way.
        if normal.z < 0 { normal = -normal; facing = -u; width = -width }
        let sine = min(max(normal.y, -1), 1), x = asin(sine), y = atan2(-normal.x, normal.z)
        let first = SIMD3(cos(y), 0, sin(y)), second = SIMD3(sin(x) * sin(y), cos(x), -sin(x) * cos(y))
        turn = atan2((facing * second).sum(), (facing * first).sum())
        (tiltX, tiltY) = (x * 180 / .pi, y * 180 / .pi)
        if abs(tiltX) < 1e-9 { tiltX = 0 }
        if abs(tiltY) < 1e-9 { tiltY = 0 }
        // Turned by half, it is upside down instead: an animation of a mirror image goes through a line, not around.
        if abs(abs(turn) - .pi) < 1e-9, width < 0 { turn = 0; width = -width; scale = CGSize(width: width, height: -height) } else { scale = CGSize(width: width, height: height) }
    }
    /// For something of `size` whose corner is where `m` starts from.
    init(_ m: ProjectionTransform, _ size: CGSize) {
        let x = size.width / 2, y = size.height / 2
        let w = m.m13 * x + m.m23 * y + m.m33, scale = w != 0 ? 1 / w : 1
        let middle = CGPoint(x: (m.m11 * x + m.m21 * y + m.m31) * scale, y: (m.m12 * x + m.m22 * y + m.m32) * scale)
        // Around the middle; the last of each is how fast it gets smaller.
        let g = m.m13 * scale, h = m.m23 * scale
        let a = Double(m.m11 * scale - middle.x * g), b = Double(m.m12 * scale - middle.y * g), c = Double(m.m21 * scale - middle.x * h), d = Double(m.m22 * scale - middle.y * h)
        // What gets smaller goes away, as far as it takes for its length to stay what it was.
        func depth(_ x: Double, _ y: Double, _ fall: CGFloat) -> Double { abs(fall) < 1e-9 ? 0 : max(1 - x * x - y * y, 0).squareRoot() * (fall > 0 ? 1 : -1) }
        self.init(SIMD3(a, b, depth(a, b, g)), SIMD3(c, d, depth(c, d, h)), shift: CGSize(width: middle.x - x, height: middle.y - y))
    }
    /// Turned in space about an axis through `anchor`, which lies `anchorZ` before the screen.
    init(_ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint, anchorZ: CGFloat, perspective: CGFloat, _ size: CGSize) {
        var axis = SIMD3(Double(axis.x), Double(axis.y), Double(axis.z))
        let length = (axis * axis).sum().squareRoot()
        axis = length > 0 ? axis / length : SIMD3(0, 0, 1)
        let c = cos(length > 0 ? angle.radians : 0), s = sin(length > 0 ? angle.radians : 0)
        /// Towards the eye is up in here.
        func turned(_ v: SIMD3<Double>) -> SIMD3<Double> {
            let cross = SIMD3(axis.y * v.z - axis.z * v.y, axis.z * v.x - axis.x * v.z, axis.x * v.y - axis.y * v.x)
            let along = axis * ((axis * v).sum() * (1 - c))
            return v * c + cross * s + along
        }
        let away = SIMD3(1.0, 1.0, -1.0), from = SIMD3(Double((0.5 - anchor.x) * size.width), Double((0.5 - anchor.y) * size.height), -Double(anchorZ))
        let across = turned(SIMD3(1, 0, 0)) * away, down = turned(SIMD3(0, 1, 0)) * away, flat = SIMD3(1.0, 1.0, 0.0)
        // From so far away that the engine's eye would be too near, it is only as much narrower as it is turned; also seen from behind.
        // What that would make askew the engine can only tilt.
        if max(perspective, 0) * 2 * Self.eye < max(size.width, size.height), abs((across * down * flat).sum()) < 1e-6 {
            let middle = turned(from)
            self.init(across * flat, down * flat, shift: CGSize(width: CGFloat(middle.x - from.x), height: CGFloat(middle.y - from.y)))
            return
        }
        let middle = turned(from), depth = 1 - (middle.z - from.z) * Double(perspective) / Double(Self.eye), near = depth > 0.05 ? 1 / depth : 20
        let shift = CGSize(width: CGFloat(middle.x * near - from.x), height: CGFloat(middle.y * near - from.y))
        self.init(across * near, down * near, shift: shift)
    }
}
