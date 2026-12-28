import UIKit

/// A bent sheet of quadrilaterals, seen from its front.
struct Surface {
    struct Corner { var position, normal: SIMD3<Float>; var uv: SIMD2<Float> }
    var corners: [Corner] = [], indices: [UInt32] = []

    /// `at` is given parts from 0 to 1 of the way to the right and down, as seen from the front.
    init(columns: [Float], rows: [Float], _ at: (Float, Float) -> Corner) {
        for row in rows { for column in columns { corners.append(at(column, row)) } }
        let width = UInt32(columns.count)
        for row in 0..<UInt32(rows.count - 1) {
            for column in 0..<width - 1 {
                let a = row * width + column, b = a + 1, c = a + width, d = c + 1
                indices += [a, c, b, b, c, d]
            }
        }
    }
    static func steps(_ count: Int) -> [Float] { (0...count).map { Float($0) / Float(count) } }

    /// A flat round, at `y`, seen from above or from below.
    static func disk(radius: Float, y: Float, facesUp: Bool, segments: Int) -> Surface {
        Surface(columns: steps(segments), rows: [0, 1]) { turn, out in
            let angle = (facesUp ? 1 : -1) * turn * 2 * .pi, x = sin(angle) * out, z = cos(angle) * out
            return Corner(position: SIMD3(x * radius, y, z * radius), normal: SIMD3(0, facesUp ? 1 : -1, 0), uv: SIMD2(x / 2 + 0.5, z / 2 + 0.5))
        }
    }
    /// Around the y axis, from one radius at the top to one at the bottom.
    static func side(top: Float, bottom: Float, height: Float, segments: Int) -> Surface {
        let slope = normalize(SIMD3(height, bottom - top, 0))
        return Surface(columns: steps(segments), rows: [0, 1]) { turn, down in
            let angle = turn * 2 * .pi, radius = top + (bottom - top) * down
            return Corner(position: SIMD3(sin(angle) * radius, height * (0.5 - down), cos(angle) * radius),
                          normal: SIMD3(sin(angle) * slope.x, slope.y, cos(angle) * slope.x), uv: SIMD2(turn, down))
        }
    }
}

extension Shape3D {
    /// Each surface becomes an element.
    convenience init(_ surfaces: [Surface]) {
        var corners: [Surface.Corner] = [], elements: [SCNGeometryElement] = []
        for surface in surfaces {
            let start = UInt32(corners.count)
            elements.append(SCNGeometryElement(indices: surface.indices.map { $0 + start }, primitiveType: .triangles))
            corners += surface.corners
        }
        self.init([SCNGeometrySource(vertices: corners.map { SCNVector3($0.position) }), SCNGeometrySource(normals: corners.map { SCNVector3($0.normal) }),
                   SCNGeometrySource(textureCoordinates: corners.map { CGPoint(x: CGFloat($0.uv.x), y: CGFloat($0.uv.y)) })], elements)
    }
}

/// Its elements are the front (z), the right, the back, the left, the top and the bottom.
public class SCNBox: SCNGeometry {
    public convenience init(width: CGFloat, height: CGFloat, length: CGFloat, chamferRadius: CGFloat) {
        let half = SIMD3(Float(width), Float(height), Float(length)) / 2
        let radius = max(0, min(Float(chamferRadius), half.min()))
        // The way right and down on each face, and out of it.
        let faces: [(right: SIMD3<Float>, down: SIMD3<Float>, out: SIMD3<Float>)] = [
            (SIMD3(1, 0, 0), SIMD3(0, -1, 0), SIMD3(0, 0, 1)), (SIMD3(0, 0, -1), SIMD3(0, -1, 0), SIMD3(1, 0, 0)),
            (SIMD3(-1, 0, 0), SIMD3(0, -1, 0), SIMD3(0, 0, -1)), (SIMD3(0, 0, 1), SIMD3(0, -1, 0), SIMD3(-1, 0, 0)),
            (SIMD3(1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0)), (SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, -1, 0)),
        ]
        self.init(Shape3D(faces.map { right, down, out in
            /// Where a side of this half length has corners: evenly spread over the turn of a rounded edge.
            func places(_ half: Float) -> [Float] {
                guard radius > 0 else { return [0, 1] }
                let round = (0...4).map { radius * (1 - tan(Float($0) / 4 * .pi / 4)) / (2 * half) }.reversed()
                return Array(round) + round.reversed().map { 1 - $0 }
            }
            let halfRight = abs(dot(right, half)), halfDown = abs(dot(down, half)), halfOut = abs(dot(out, half))
            return Surface(columns: places(halfRight), rows: places(halfDown)) { u, v in
                let flat = right * ((2 * u - 1) * halfRight) + down * ((2 * v - 1) * halfDown) + out * halfOut
                guard radius > 0 else { return .init(position: flat, normal: out, uv: SIMD2(u, v)) }
                let inner = simd_max(-(half - radius), simd_min(half - radius, flat)), normal = normalize(flat - inner)
                return .init(position: inner + normal * radius, normal: normal, uv: SIMD2(u, v))
            }
        }))
    }
}

public class SCNSphere: SCNGeometry {
    public private(set) var radius: CGFloat = 0
    public convenience init(radius: CGFloat) {
        self.init(Shape3D(Self.surfaces(radius, 48)))
        self.radius = radius
    }
    public var segmentCount = 48 { didSet { setShape(Self.surfaces(radius, max(3, segmentCount))) } }
    private static func surfaces(_ radius: CGFloat, _ segments: Int) -> [Surface] {
        [Surface(columns: Surface.steps(segments), rows: Surface.steps(max(2, segments / 2))) { turn, down in
            let around = turn * 2 * .pi, from = down * .pi
            let normal = SIMD3(sin(from) * sin(around), cos(from), sin(from) * cos(around))
            return .init(position: normal * Float(radius), normal: normal, uv: SIMD2(turn, down))
        }]
    }
}

/// Its elements are the side, the top and the bottom.
public class SCNCylinder: SCNGeometry {
    public convenience init(radius: CGFloat, height: CGFloat) { self.init(Shape3D(coneSurfaces(Float(radius), Float(radius), Float(height)))) }
}
/// Its elements are the side, and the top and the bottom where they have a radius.
public class SCNCone: SCNGeometry {
    public convenience init(topRadius: CGFloat, bottomRadius: CGFloat, height: CGFloat) {
        self.init(Shape3D(coneSurfaces(Float(topRadius), Float(bottomRadius), Float(height))))
    }
}
private func coneSurfaces(_ top: Float, _ bottom: Float, _ height: Float) -> [Surface] {
    [.side(top: top, bottom: bottom, height: height, segments: 48)]
        + (top > 0 ? [.disk(radius: top, y: height / 2, facesUp: true, segments: 48)] : [])
        + (bottom > 0 ? [.disk(radius: bottom, y: -height / 2, facesUp: false, segments: 48)] : [])
}

public class SCNTorus: SCNGeometry {
    public convenience init(ringRadius: CGFloat, pipeRadius: CGFloat) {
        let ring = Float(ringRadius), pipe = Float(pipeRadius)
        self.init(Shape3D([Surface(columns: Surface.steps(48), rows: Surface.steps(24)) { turn, around in
            let angle = turn * 2 * .pi, roll = -around * 2 * .pi
            let normal = SIMD3(sin(angle) * cos(roll), sin(roll), cos(angle) * cos(roll))
            return .init(position: SIMD3(sin(angle), 0, cos(angle)) * ring + normal * pipe, normal: normal, uv: SIMD2(turn, around))
        }]))
    }
}
