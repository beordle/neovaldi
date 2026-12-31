import CoreGraphics
import SwiftUI

extension Dimension {
    /// Its scale in space, where the chart is 1 long, around the middle, unless the app says from where to where it goes.
    var inSpace: PositionScale {
        var scale = scale
        (scale.start, scale.end) = places ?? (-0.5 + min(padding?.start ?? 0, 0.5), 0.5 - min(padding?.end ?? 0, 0.5))
        return scale
    }
}
/// From where to where a chart in space reaches.
struct SpaceBox: Equatable {
    var low = SIMD3<Double>(repeating: -0.5), high = SIMD3<Double>(repeating: 0.5)
    init(_ dimensions: [Dimension?]) {
        for (index, dimension) in dimensions.enumerated() {
            guard let places = dimension?.places, places.0 != places.1 else { continue }
            (low[index], high[index]) = (Double(min(places.0, places.1)), Double(max(places.0, places.1)))
        }
    }
    var middle: SIMD3<Double> { (low + high) / 2 }
}

/// A function of two values at evenly spread places of its chart.
struct SurfaceGrid {
    let places: [(x: Double, z: Double)]
    /// Row after row: `x` goes along a row. Not a number where the function is none.
    let heights: [Double]
    init(_ surface: SurfaceFunction, x: PositionScale, z: PositionScale, cells: Int) {
        func at(_ place: CGFloat, _ scale: PositionScale) -> Double? { switch scale.datum(at: place) { case .number(let value), .date(let value): value; default: nil } }
        func along(_ scale: PositionScale) -> [(place: CGFloat, value: Double?, step: Double)] {
            let step = scale.length / CGFloat(cells)
            return (0...cells).map { index in
                let place = scale.start + CGFloat(index) * step, value = at(place, scale)
                return (place, value, (value ?? 0) - (at(place - step / 1000, scale) ?? .nan))
            }
        }
        let across = along(x), away = along(z)
        var places: [(x: Double, z: Double)] = [], heights: [Double] = []
        for row in away {
            for column in across {
                places.append((Double(column.place), Double(row.place)))
                guard let x = column.value, let z = row.value else { heights.append(.nan); continue }
                let height = surface.height(x, z)
                heights.append(height.isFinite ? height : Self.limit(surface.height, x, z, column.step, row.step))
            }
        }
        (self.places, self.heights) = (places, heights)
    }
    /// `sin(x) / x` is no number at 0, and yet its surface has no hole there: right beside it all heights agree.
    private static func limit(_ height: (Double, Double) -> Double, _ x: Double, _ z: Double, _ dx: Double, _ dz: Double) -> Double {
        /// The mean of four places around it, and how far they are apart.
        func ring(_ part: Double) -> (mean: Double, spread: Double)? {
            let all = [height(x - dx * part, z), height(x + dx * part, z), height(x, z - dz * part), height(x, z + dz * part)]
            guard all.allSatisfy(\.isFinite) else { return nil }
            return (all.reduce(0, +) / 4, all.max()! - all.min()!)
        }
        guard let near = ring(0.01), let middle = ring(0.1), let far = ring(1) else { return .nan }
        // The nearer, the less changes, and the less the sides are apart; at a jump or a pole that is not so.
        let least = 1e-9 * max(abs(near.mean), 1)
        guard abs(near.mean - middle.mean) <= max(abs(middle.mean - far.mean) / 2, least), near.spread <= max(middle.spread / 2, least) else { return .nan }
        return near.mean
    }
}

/// What a chart in space shows, as triangles: everything that looks alike is one mesh.
struct Solids: Equatable {
    struct Mesh: Equatable {
        var places: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = []
        /// In linear light, one for each corner; empty where the look has one for all.
        var colors: [SIMD4<Float>] = []
        var corners: [UInt32] = []
    }
    struct Look: Hashable {
        /// Encoded, in sRGB.
        var color: SIMD4<Double>
        /// Whether its corners have colors of their own.
        var isPainted = false
        var metalness, roughness: Double
        /// Something that shines through is drawn by itself, in its order.
        var number: Int?
        /// It has no inside: both sides are seen.
        var isThin: Bool
    }
    private(set) var parts: [(look: Look, mesh: Mesh)] = []
    static func == (a: Solids, b: Solids) -> Bool { a.parts.count == b.parts.count && zip(a.parts, b.parts).allSatisfy { $0.look == $1.look && $0.mesh == $1.mesh } }

    /// Where a mark lies: for a screen reader and for a finger.
    private(set) var extents: [Int: (low: SIMD3<Double>, high: SIMD3<Double>)] = [:]
    private(set) var surfaces: [Int: Mesh] = [:]

    private(set) var scales: [PositionScale?] = []
    private let box: SpaceBox

    @MainActor init(_ model: ChartModel, x: PlannedAxis?, y: PlannedAxis?, z: PlannedAxis?, box: SpaceBox, in environment: EnvironmentValues) {
        scales = [x, y, z].map { $0?.dimension.inSpace }
        self.box = box
        var places: [Look: Int] = [:]
        let points = model.marks.lazy.filter { $0.kind == .point }.count, segments = points > 1500 ? 8 : points > 300 ? 12 : 24
        var shapes: [BasicChart3DSymbolShape: Mesh] = [:]
        for (index, mark) in model.marks.enumerated() {
            let paint = Paint(mark, model, box, scales[1], environment)
            var mesh: Mesh, isThin = false
            /// Where a point of it is in what a gradient is laid out in, from 0 to 1.
            let unit: (SIMD3<Double>) -> CGPoint
            switch mark.kind {
            case .point:
                guard let place = point(mark) else { continue }
                let symbol = mark.solid.symbol ?? .sphere, size = Double(max(mark.solid.size ?? 0.04, 0)), turn = mark.solid.rotation ?? .identity
                let shape = shapes[symbol] ?? .symbol(symbol.figure, segments: segments)
                shapes[symbol] = shape
                mesh = shape
                func turned(_ v: SIMD3<Float>) -> SIMD3<Float> { turn == .identity ? v : SIMD3<Float>(Vector3D(SIMD3<Double>(v)).rotated(by: turn).vector) }
                mesh.places = shape.places.map { SIMD3<Float>(place) + turned($0) * Float(size) }
                if turn != .identity { mesh.normals = shape.normals.map(turned) }
                extents[index] = (place - size / 2, place + size / 2)
                unit = { CGPoint(x: ($0.x - place.x) / max(size, 1e-9) + 0.5, y: 0.5 - ($0.y - place.y) / max(size, 1e-9)) }
            case .rule, .rectangle:
                let spans = Direction.allCases.enumerated().map { span(mark[$1], $0) }
                guard spans.allSatisfy({ $0 != nil }) else { continue }
                let low = SIMD3(spans[0]!.0, spans[1]!.0, spans[2]!.0), high = SIMD3(spans[0]!.1, spans[1]!.1, spans[2]!.1)
                let long = Direction.allCases.enumerated().compactMap { isRange(mark[$1]) ? $0 : nil }
                guard long.count == (mark.kind == .rule ? 1 : 2) else { continue }
                mesh = mark.kind == .rule ? .rule(from: low, to: high, along: long[0]) : .plane(from: low, to: high, long[0], long[1])
                isThin = mark.kind == .rectangle
                let (lower, upper) = (Self.least(low, high), Self.most(low, high)), (across, up) = mark.kind == .rule ? (long[0], long[0]) : (long[0], long[1]), size = upper - lower
                extents[index] = (lower, upper)
                // As seen from its front, from the right or from above.
                unit = { CGPoint(x: size[across] > 0 ? ($0[across] - lower[across]) / size[across] : 0.5, y: size[up] > 0 ? up == 1 ? (upper[up] - $0[up]) / size[up] : ($0[up] - lower[up]) / size[up] : 0.5) }
            case .surface:
                guard let surface = mark.surface, let x = scales[0], let y = scales[1], let z = scales[2] else { continue }
                mesh = .surface(SurfaceGrid(surface, x: x, z: z, cells: 96), y, within: (Float(box.low.y), Float(box.high.y)))
                guard !mesh.corners.isEmpty else { continue }
                isThin = true
                surfaces[index] = mesh
                let heights = mesh.places.map(\.y)
                extents[index] = (SIMD3(box.low.x, Double(heights.min()!), box.low.z), SIMD3(box.high.x, Double(heights.max()!), box.high.z))
                unit = { CGPoint(x: ($0.x - box.low.x) / (box.high.x - box.low.x), y: ($0.z - box.low.z) / (box.high.z - box.low.z)) }
            default: continue
            }
            var look = Look(color: paint.plain ?? .one, metalness: min(max(mark.solid.metalness ?? 0, 0), 1), roughness: min(max(mark.solid.roughness ?? 0.6, 0), 1), number: nil, isThin: isThin)
            var isClear = look.color.w < 1
            if paint.plain == nil {
                mesh.colors = zip(mesh.places, mesh.normals).map { place, normal in
                    let color = paint.color(at: SIMD3<Double>(place), normal, unit)
                    isClear = isClear || color.w < 1
                    return SIMD4(Float(_DisplayP3.light(color.x)), Float(_DisplayP3.light(color.y)), Float(_DisplayP3.light(color.z)), Float(color.w))
                }
                look.isPainted = true
            }
            if isClear { look.number = index }
            guard let place = places[look] else {
                places[look] = parts.count
                parts.append((look, mesh))
                continue
            }
            parts[place].mesh.append(mesh)
        }
    }
    static func least(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> { a.replacing(with: b, where: b .< a) }
    static func most(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> { a.replacing(with: b, where: b .> a) }

    // MARK: Places

    private func isRange(_ place: Mark.Place) -> Bool {
        switch place {
        // A day is one date, though it takes some time.
        case .value(let value): value.interval.map { $0.unit == nil } ?? false
        case .span, .fixedSpan: true
        case .fixed: false
        }
    }
    private func span(_ place: Mark.Place, _ axis: Int) -> (Double, Double)? {
        let scale = scales[axis], (low, high) = (box.low[axis], box.high[axis])
        switch place {
        case .fixed(let at): let place = at.map(Double.init) ?? (low + high) / 2; return (place, place)
        case .fixedSpan(let start, let end): return (start.map(Double.init) ?? low, end.map(Double.init) ?? high)
        case .value(let value):
            if isRange(place) { return scale?.center(value.datum).flatMap { a in scale?.center(value.interval!.end).map { (Double(a), Double($0)) } } }
            return scale?.center(value).map { (Double($0), Double($0)) }
        case .span(let start, let end): return scale?.center(start).flatMap { a in scale?.center(end).map { (Double(a), Double($0)) } }
        }
    }
    private func point(_ mark: Mark) -> SIMD3<Double>? {
        guard !Direction.allCases.contains(where: { isRange(mark[$0]) }), let x = span(mark.x, 0), let y = span(mark.y, 1), let z = span(mark.z, 2) else { return nil }
        return SIMD3(x.0, y.0, z.0)
    }
}

/// What color a mark has at each of its points.
private struct Paint {
    /// The one that all of it has, if it has only one.
    private(set) var plain: SIMD4<Double>?
    private var style: _SampledStyle?, heights: (Double, Double)?, opacity = 1.0

    @MainActor init(_ mark: Mark, _ model: ChartModel, _ box: SpaceBox, _ y: PositionScale?, _ environment: EnvironmentValues) {
        switch mark.solid.style?.kind {
        case .normal?: return
        case .height(let gradient, let range)?:
            style = _SampledStyle(LinearGradient(gradient: gradient, startPoint: .leading, endPoint: .trailing), in: environment, size: CGSize(width: 1, height: 1))
            let ends = range.flatMap { range in y?.position(Double(range.lowerBound)).flatMap { low in y?.position(Double(range.upperBound)).map { (Double(low), Double($0)) } } }
            heights = ends ?? (y.map { (Double($0.start), Double($0.end)) } ?? (box.low.y, box.high.y))
        case nil:
            let style = _SampledStyle(PlotGeometry.style(mark, model).style, in: environment, size: CGSize(width: 1, height: 1))
            self.style = style
            if style.isPlain { plain = style[.zero] }
        }
    }
    func color(at place: SIMD3<Double>, _ normal: SIMD3<Float>, _ unit: (SIMD3<Double>) -> CGPoint) -> SIMD4<Double> {
        guard let style else { return SIMD4(SIMD3<Double>(normal) * 0.5 + 0.5, 1) }
        if let heights { return style[CGPoint(x: heights.1 == heights.0 ? 0.5 : (place.y - heights.0) / (heights.1 - heights.0), y: 0.5)] }
        return style[unit(place)]
    }
}

// MARK: Meshes

private func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
private func unit(_ v: SIMD3<Float>) -> SIMD3<Float> { let length = (v * v).sum().squareRoot(); return length > 0 ? v / length : SIMD3(0, 1, 0) }

extension Solids.Mesh {
    mutating func append(_ other: Solids.Mesh) {
        let start = UInt32(places.count)
        places += other.places
        normals += other.normals
        colors += other.colors
        corners += other.corners.map { $0 + start }
    }
    /// The outline goes around the y axis: `outline` has the radius and the height at both ends of each part, from the top, and where it faces there.
    private init(around segments: Int, _ outline: [(from: SIMD2<Float>, to: SIMD2<Float>, facing: (SIMD2<Float>, SIMD2<Float>))]) {
        for part in outline {
            let start = UInt32(places.count)
            for step in 0...segments {
                let angle = Float(step) / Float(segments) * 2 * .pi, (s, c) = (sin(angle), cos(angle))
                for (place, facing) in [(part.from, part.facing.0), (part.to, part.facing.1)] {
                    places.append(SIMD3(s * place.x, place.y, c * place.x))
                    normals.append(SIMD3(s * facing.x, facing.y, c * facing.x))
                }
            }
            for step in 0..<UInt32(segments) {
                let a = start + step * 2
                if part.from.x > 0 { corners += [a, a + 1, a + 2] }
                if part.to.x > 0 { corners += [a + 2, a + 1, a + 3] }
            }
        }
    }
    /// A symbol that fits in a box of 1.
    static func symbol(_ figure: BasicChart3DSymbolShape.Figure, segments: Int) -> Self {
        let up = SIMD2<Float>(0, 1), down = SIMD2<Float>(0, -1), out = SIMD2<Float>(1, 0)
        switch figure {
        case .sphere:
            let rows = segments / 2
            func at(_ row: Int) -> SIMD2<Float> { let angle = Float(row) / Float(rows) * .pi; return SIMD2(row == 0 || row == rows ? 0 : sin(angle), cos(angle)) }
            return Self(around: segments, (0..<rows).map { (at($0) / 2, at($0 + 1) / 2, (at($0), at($0 + 1))) })
        case .cylinder: return Self(around: segments, [(SIMD2(0, 0.5), SIMD2(0.5, 0.5), (up, up)), (SIMD2(0.5, 0.5), SIMD2(0.5, -0.5), (out, out)), (SIMD2(0.5, -0.5), SIMD2(0, -0.5), (down, down))])
        case .cone:
            let side = SIMD2<Float>(1, 0.5) / Float(1.25).squareRoot()
            return Self(around: segments, [(SIMD2(0, 0.5), SIMD2(0.5, -0.5), (side, side)), (SIMD2(0.5, -0.5), SIMD2(0, -0.5), (down, down))])
        case .cube:
            var cube = Self()
            for axis in 0..<3 {
                for side in [Float(-0.5), 0.5] {
                    var normal = SIMD3<Float>.zero, right = SIMD3<Float>.zero
                    normal[axis] = side * 2
                    right[(axis + 1) % 3] = 1
                    let up = cross(normal, right), middle = normal / 2
                    cube.append(Self(places: [middle - right / 2 - up / 2, middle + right / 2 - up / 2, middle + right / 2 + up / 2, middle - right / 2 + up / 2],
                                     normals: Array(repeating: normal, count: 4), corners: [0, 1, 2, 0, 2, 3]))
                }
            }
            return cube
        }
    }
    static func rule(from a: SIMD3<Double>, to b: SIMD3<Double>, along axis: Int) -> Self {
        let thick: Float = 0.006, length = Float(abs(b[axis] - a[axis])), middle = SIMD3<Float>((a + b) / 2)
        var rule = symbol(.cylinder, segments: 12)
        /// From the y axis to this one, without mirroring it.
        func turned(_ v: SIMD3<Float>) -> SIMD3<Float> { axis == 1 ? v : axis == 0 ? SIMD3(v.y, v.z, v.x) : SIMD3(v.z, v.x, v.y) }
        rule.places = rule.places.map { middle + turned($0 * SIMD3(thick, length, thick)) }
        rule.normals = rule.normals.map(turned)
        return rule
    }
    static func plane(from a: SIMD3<Double>, to b: SIMD3<Double>, _ u: Int, _ v: Int) -> Self {
        // Light may shine on it, and a gradient go over it, only at corners.
        let cells = 12
        var plane = Self(), normal = SIMD3<Float>.zero
        normal[3 - u - v] = 1
        for row in 0...cells {
            for column in 0...cells {
                var place = a
                place[u] += (b[u] - a[u]) * Double(column) / Double(cells)
                place[v] += (b[v] - a[v]) * Double(row) / Double(cells)
                plane.places.append(SIMD3<Float>(place))
                plane.normals.append(normal)
            }
        }
        plane.corners = cellCorners(cells)
        let (x, y) = (plane.places[1] - plane.places[0], plane.places[cells + 1] - plane.places[0])
        if (cross(x, y) * normal).sum() < 0 { plane.normals = plane.normals.map { -$0 } }
        return plane
    }
    private static func cellCorners(_ cells: Int) -> [UInt32] {
        (0..<UInt32(cells)).flatMap { row in
            (0..<UInt32(cells)).flatMap { column -> [UInt32] in
                let a = row * UInt32(cells + 1) + column, b = a + UInt32(cells + 1)
                return [a, a + 1, b, a + 1, b + 1, b]
            }
        }
    }
    /// A surface, cut off where the chart ends.
    static func surface(_ grid: SurfaceGrid, _ scale: PositionScale, within ends: (Float, Float)) -> Self {
        let count = Int(Double(grid.places.count).squareRoot().rounded())
        var mesh = Self()
        mesh.places = zip(grid.places, grid.heights).map { place, height in
            SIMD3(Float(place.x), height.isFinite ? scale.position(height).map { Float($0) } ?? .nan : .nan, Float(place.z))
        }
        mesh.normals = mesh.places.indices.map { index in
            let (row, column) = (index / count, index % count), here = mesh.places[index]
            /// From the neighbor before to the one after, of those that there are.
            func way(_ before: Int?, _ after: Int?) -> SIMD3<Float> {
                let a = before.map { mesh.places[$0] }, b = after.map { mesh.places[$0] }
                return (b.flatMap { $0.y.isNaN ? nil : $0 } ?? here) - (a.flatMap { $0.y.isNaN ? nil : $0 } ?? here)
            }
            let normal = unit(cross(way(row > 0 ? index - count : nil, row < count - 1 ? index + count : nil), way(column > 0 ? index - 1 : nil, column < count - 1 ? index + 1 : nil)))
            return normal.y < 0 ? -normal : normal
        }
        let cells = cellCorners(count - 1)
        for start in stride(from: 0, to: cells.count, by: 3) {
            let corners = cells[start..<start + 3]
            let heights = corners.map { mesh.places[Int($0)].y }
            guard heights.allSatisfy(\.isFinite) else { continue }
            if heights.allSatisfy({ $0 >= ends.0 - 1e-5 && $0 <= ends.1 + 1e-5 }) { mesh.corners += corners; continue }
            if heights.allSatisfy({ $0 < ends.0 }) || heights.allSatisfy({ $0 > ends.1 }) { continue }
            var cut = corners.map { (mesh.places[Int($0)], mesh.normals[Int($0)]) }
            for (end, side) in [(ends.0, Float(1)), (ends.1, -1)] {
                var kept: [(SIMD3<Float>, SIMD3<Float>)] = []
                for (index, corner) in cut.enumerated() {
                    let next = cut[(index + 1) % cut.count], a = (corner.0.y - end) * side, b = (next.0.y - end) * side
                    if a >= 0 { kept.append(corner) }
                    if a >= 0 && b < 0 || a < 0 && b >= 0 {
                        let part = a / (a - b)
                        kept.append((corner.0 + (next.0 - corner.0) * part, unit(corner.1 + (next.1 - corner.1) * part)))
                    }
                }
                cut = kept
            }
            guard cut.count > 2 else { continue }
            let start = UInt32(mesh.places.count)
            mesh.places += cut.map(\.0)
            mesh.normals += cut.map(\.1)
            for index in 1..<UInt32(cut.count - 1) { mesh.corners += [start, start + index, start + index + 1] }
        }
        return mesh.used()
    }
    /// Without what no triangle has.
    private func used() -> Self {
        var numbers = [UInt32?](repeating: nil, count: places.count), mesh = Self()
        for corner in corners {
            if numbers[Int(corner)] == nil {
                numbers[Int(corner)] = UInt32(mesh.places.count)
                mesh.places.append(places[Int(corner)])
                mesh.normals.append(normals[Int(corner)])
            }
            mesh.corners.append(numbers[Int(corner)]!)
        }
        return mesh
    }
}
