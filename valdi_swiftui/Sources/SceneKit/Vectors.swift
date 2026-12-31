@_exported import UIKit

public struct SCNVector3: Equatable, Sendable {
    public var x, y, z: Float
    public init() { self.init(0 as Float, 0, 0) }
    public init(x: Float, y: Float, z: Float) { self.x = x; self.y = y; self.z = z }
    public init(_ x: Float, _ y: Float, _ z: Float) { self.init(x: x, y: y, z: z) }
    public init(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) { self.init(Float(x), Float(y), Float(z)) }
    public init(_ x: Double, _ y: Double, _ z: Double) { self.init(Float(x), Float(y), Float(z)) }
    public init(_ x: Int, _ y: Int, _ z: Int) { self.init(Float(x), Float(y), Float(z)) }
    public init(_ v: SIMD3<Float>) { self.init(v.x, v.y, v.z) }
    public init(_ v: SIMD3<Double>) { self.init(v.x, v.y, v.z) }
    var simd: SIMD3<Float> { SIMD3(x, y, z) }
}

func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { (a * b).sum() }
func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
func length(_ v: SIMD3<Float>) -> Float { dot(v, v).squareRoot() }
func normalize(_ v: SIMD3<Float>) -> SIMD3<Float> {
    let length = length(v)
    return length > 0 ? v / length : v
}

/// Four columns, applied to columns on its right.
struct Matrix: Equatable {
    var columns: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    static func == (a: Matrix, b: Matrix) -> Bool { a.columns == b.columns }
    static let identity = Matrix(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1)))

    static func * (m: Matrix, v: SIMD4<Float>) -> SIMD4<Float> {
        m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w
    }
    static func * (a: Matrix, b: Matrix) -> Matrix { Matrix(columns: (a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3)) }
    func point(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let q = self * SIMD4(p, 1)
        return SIMD3(q.x, q.y, q.z) / (q.w == 0 ? 1 : q.w)
    }
    func direction(_ d: SIMD3<Float>) -> SIMD3<Float> {
        let q = self * SIMD4(d, 0)
        return SIMD3(q.x, q.y, q.z)
    }

    var inverse: Matrix {
        // Gauss with pivots, on the rows of [self | 1].
        var rows = (0..<4).map { row -> [Float] in
            [columns.0[row], columns.1[row], columns.2[row], columns.3[row]] + (0..<4).map { $0 == row ? 1 : 0 }
        }
        for column in 0..<4 {
            let pivot = (column..<4).max { abs(rows[$0][column]) < abs(rows[$1][column]) }!
            rows.swapAt(column, pivot)
            // One that is flat has none; what is drawn or hit with it is nothing.
            guard rows[column][column] != 0 else { return Matrix(columns: (.zero, .zero, .zero, .zero)) }
            let scale = 1 / rows[column][column]
            for index in 0..<8 { rows[column][index] *= scale }
            for row in 0..<4 where row != column && rows[row][column] != 0 {
                let factor = rows[row][column]
                for index in 0..<8 { rows[row][index] -= factor * rows[column][index] }
            }
        }
        func column(_ c: Int) -> SIMD4<Float> { SIMD4(rows[0][c], rows[1][c], rows[2][c], rows[3][c]) }
        return Matrix(columns: (column(4), column(5), column(6), column(7)))
    }

    /// What normals are turned with: right also where the scale is not the same on every axis.
    var normals: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) {
        let x = SIMD3(columns.0.x, columns.0.y, columns.0.z), y = SIMD3(columns.1.x, columns.1.y, columns.1.z), z = SIMD3(columns.2.x, columns.2.y, columns.2.z)
        let sign: Float = dot(cross(x, y), z) < 0 ? -1 : 1
        return (SIMD4(cross(y, z) * sign, 0), SIMD4(cross(z, x) * sign, 0), SIMD4(cross(x, y) * sign, 0))
    }

    /// The same without anything getting smaller: `scale` is half the height of what is seen.
    static func orthographic(scale: Float, aspect: Float, near: Float, far: Float) -> Matrix {
        Matrix(columns: (SIMD4(1 / (scale * aspect), 0, 0, 0), SIMD4(0, 1 / scale, 0, 0), SIMD4(0, 0, 1 / (near - far), 0), SIMD4(0, 0, near / (near - far), 1)))
    }
    /// From eye space to a depth of 0 (near) to 1. `fieldOfView` is the vertical angle.
    static func perspective(fieldOfView: Float, aspect: Float, near: Float, far: Float) -> Matrix {
        let y = 1 / tan(fieldOfView / 2)
        return Matrix(columns: (SIMD4(y / aspect, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, far / (near - far), -1), SIMD4(0, 0, near * far / (near - far), 0)))
    }
}

/// A turn, as a unit quaternion.
struct Turn: Equatable {
    var v: SIMD4<Float>
    static let none = Turn(v: SIMD4(0, 0, 0, 1))
    init(v: SIMD4<Float>) { self.v = v }
    init(_ angle: Float, around axis: SIMD3<Float>) { v = SIMD4(normalize(axis) * sin(angle / 2), cos(angle / 2)) }
    /// Around x first, then y, then z, all axes standing still.
    init(eulerAngles e: SIMD3<Float>) {
        self = Turn(e.z, around: SIMD3(0, 0, 1)) * Turn(e.y, around: SIMD3(0, 1, 0)) * Turn(e.x, around: SIMD3(1, 0, 0))
    }
    /// Takes the axes to these three, which stand square on each other.
    init(x: SIMD3<Float>, y: SIMD3<Float>, z: SIMD3<Float>) {
        let trace = x.x + y.y + z.z
        if trace > 0 {
            let s = (trace + 1).squareRoot() * 2
            v = SIMD4((y.z - z.y) / s, (z.x - x.z) / s, (x.y - y.x) / s, s / 4)
        } else if x.x > y.y, x.x > z.z {
            let s = (1 + x.x - y.y - z.z).squareRoot() * 2
            v = SIMD4(s / 4, (x.y + y.x) / s, (z.x + x.z) / s, (y.z - z.y) / s)
        } else if y.y > z.z {
            let s = (1 + y.y - x.x - z.z).squareRoot() * 2
            v = SIMD4((x.y + y.x) / s, s / 4, (y.z + z.y) / s, (z.x - x.z) / s)
        } else {
            let s = (1 + z.z - x.x - y.y).squareRoot() * 2
            v = SIMD4((z.x + x.z) / s, (y.z + z.y) / s, s / 4, (x.y - y.x) / s)
        }
    }
    static func * (a: Turn, b: Turn) -> Turn {
        let p = SIMD3(a.v.x, a.v.y, a.v.z), q = SIMD3(b.v.x, b.v.y, b.v.z)
        return Turn(v: SIMD4(a.v.w * q + b.v.w * p + cross(p, q), a.v.w * b.v.w - dot(p, q)))
    }
    func callAsFunction(_ d: SIMD3<Float>) -> SIMD3<Float> {
        let q = SIMD3(v.x, v.y, v.z), t = 2 * cross(q, d)
        return d + v.w * t + cross(q, t)
    }
    var eulerAngles: SIMD3<Float> {
        let x = self(SIMD3(1, 0, 0)), y = self(SIMD3(0, 1, 0)), z = self(SIMD3(0, 0, 1))
        let up = asin(max(-1, min(1, -x.z)))
        // Looking straight along the middle axis, the other two are one: it is counted as the last.
        guard abs(x.z) < 0.99999 else { return SIMD3(0, up, atan2(-y.x, y.y)) }
        return SIMD3(atan2(y.z, z.z), up, atan2(x.y, x.x))
    }
    /// The part `t` of the shorter way from one to the other.
    static func between(_ a: Turn, _ b: Turn, _ t: Float) -> Turn {
        var cosine = (a.v * b.v).sum()
        let end = cosine < 0 ? -b.v : b.v
        cosine = min(abs(cosine), 1)
        let angle = acos(cosine)
        let mixed = angle < 0.001 ? a.v + (end - a.v) * t : (a.v * sin((1 - t) * angle) + end * sin(t * angle)) / sin(angle)
        return Turn(v: mixed / (mixed * mixed).sum().squareRoot())
    }
}

/// How something stands in what it is in.
struct Placement: Equatable {
    var position = SIMD3<Float>.zero, turn = Turn.none, scale = SIMD3<Float>.one, opacity: Float = 1
    var matrix: Matrix {
        Matrix(columns: (SIMD4(turn(SIMD3(scale.x, 0, 0)), 0), SIMD4(turn(SIMD3(0, scale.y, 0)), 0), SIMD4(turn(SIMD3(0, 0, scale.z)), 0), SIMD4(position, 1)))
    }
    static func between(_ a: Placement, _ b: Placement, _ t: Float) -> Placement {
        Placement(position: a.position + (b.position - a.position) * t, turn: .between(a.turn, b.turn, t), scale: a.scale + (b.scale - a.scale) * t,
                  opacity: a.opacity + (b.opacity - a.opacity) * t)
    }
}
