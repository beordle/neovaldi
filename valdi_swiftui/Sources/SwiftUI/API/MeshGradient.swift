import Foundation

/// Colors at the points of a net, which bends as the points are moved.
nonisolated public struct MeshGradient: ShapeStyle, Equatable {
    /// A point of the net, and where its lines leave it to each side: `position` and the control points are in the unit square.
    public struct BezierPoint: Equatable, Sendable {
        public var position, leadingControlPoint, topControlPoint, trailingControlPoint, bottomControlPoint: SIMD2<Float>
        public init(position: SIMD2<Float>, leadingControlPoint: SIMD2<Float>, topControlPoint: SIMD2<Float>, trailingControlPoint: SIMD2<Float>, bottomControlPoint: SIMD2<Float>) {
            (self.position, self.leadingControlPoint, self.topControlPoint) = (position, leadingControlPoint, topControlPoint)
            (self.trailingControlPoint, self.bottomControlPoint) = (trailingControlPoint, bottomControlPoint)
        }
    }
    public enum Locations: Equatable, Sendable { case points([SIMD2<Float>]), bezierPoints([BezierPoint]) }
    public enum Colors: Equatable, Sendable { case colors([Color]), resolvedColors([Color.Resolved]) }

    public var width, height: Int
    /// Row by row, from the top left on.
    public var locations: Locations
    public var colors: Colors
    /// Where the net leaves something free.
    public var background: Color
    public var smoothsColors: Bool
    public var colorSpace: Gradient.ColorSpace

    public init(width: Int, height: Int, locations: Locations, colors: Colors, background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        (self.width, self.height, self.locations, self.colors) = (width, height, locations, colors)
        (self.background, self.smoothsColors, self.colorSpace) = (background, smoothsColors, colorSpace)
    }
    public init(width: Int, height: Int, points: [SIMD2<Float>], colors: [Color], background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .points(points), colors: .colors(colors), background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }
    public init(width: Int, height: Int, points: [SIMD2<Float>], resolvedColors: [Color.Resolved], background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .points(points), colors: .resolvedColors(resolvedColors), background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }
    public init(width: Int, height: Int, bezierPoints: [BezierPoint], colors: [Color], background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .bezierPoints(bezierPoints), colors: .colors(colors), background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }
    public init(width: Int, height: Int, bezierPoints: [BezierPoint], resolvedColors: [Color.Resolved], background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .bezierPoints(bezierPoints), colors: .resolvedColors(resolvedColors), background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        let colors = switch colors {
        case .colors(let colors): colors.map { $0.resolved(in: environment) }
        case .resolvedColors(let colors): colors.map { Color($0).resolved(in: environment) }
        }
        let ground = background.resolved(in: environment)
        guard width > 1, height > 1, colors.count >= width * height, let net = net else { return _ResolvedStyle(paint: .color(ground)) }
        let picture = MeshPicture.picture(net, colors, width: width, height: height, ground: ground, isSmooth: smoothsColors, isPerceptual: colorSpace == .perceptual)
        return _ResolvedStyle(paint: .picture(PicturePaint(picture: picture, color: colors[0])))
    }
    private var net: [BezierPoint]? {
        switch locations {
        case .bezierPoints(let points): return points.count >= width * height ? points : nil
        case .points(let points):
            guard points.count >= width * height else { return nil }
            return (0..<width * height).map { index in
                // The lines go through a point in the direction from the one before it to the one after it.
                let column = index % width, row = index / width, p = points[index]
                let left = column > 0 ? points[index - 1] : p, right = column < width - 1 ? points[index + 1] : p
                let above = row > 0 ? points[index - width] : p, below = row < height - 1 ? points[index + width] : p
                let along = (right - left) / (column > 0 && column < width - 1 ? 6 : 3), down = (below - above) / (row > 0 && row < height - 1 ? 6 : 3)
                return BezierPoint(position: p, leadingControlPoint: p - along, topControlPoint: p - down, trailingControlPoint: p + along, bottomControlPoint: p + down)
            }
        }
    }
}
extension MeshGradient: View {}

/// The engine has a mesh of its own, of nine points that stay where they are. So another is a picture: it has no edges, and a small one
/// drawn large shows none either.
enum MeshPicture {
    private static let side = 64
    private struct Request: Equatable {
        let net: [MeshGradient.BezierPoint], colors: [Color.RGBA], width: Int, height: Int, ground: Color.RGBA, isSmooth, isPerceptual: Bool
    }
    /// The last ones: a view asks for the same again each time it is laid out.
    nonisolated(unsafe) private static var made: [(Request, CGImage)] = []

    static func picture(_ net: [MeshGradient.BezierPoint], _ colors: [Color.RGBA], width: Int, height: Int, ground: Color.RGBA, isSmooth: Bool, isPerceptual: Bool) -> CGImage {
        let request = Request(net: net, colors: colors, width: width, height: height, ground: ground, isSmooth: isSmooth, isPerceptual: isPerceptual)
        if let known = made.first(where: { $0.0 == request }) { return known.1 }
        let picture = CGImage(_file: PNG.file(side, side, pixels(request)))!
        made.append((request, picture))
        if made.count > 8 { made.removeFirst() }
        return picture
    }

    /// Red, green, blue and opacity, as the numbers that are mixed.
    private static func numbers(_ color: Color.RGBA, _ isPerceptual: Bool) -> SIMD4<Double> {
        let c = isPerceptual ? Oklab(color).values : SIMD3(color.red, color.green, color.blue)
        return SIMD4(c, color.opacity)
    }
    private static func pixels(_ request: Request) -> [UInt8] {
        let (net, width, height) = (request.net, request.width, request.height)
        let colors = request.colors.map { numbers($0, request.isPerceptual) }
        var pixels = [SIMD4<Double>?](repeating: nil, count: side * side)
        func cubic(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>, _ d: SIMD2<Double>, _ t: Double) -> SIMD2<Double> {
            let s = 1 - t, first = a * (s * s * s) + b * (3 * s * s * t)
            return first + c * (3 * s * t * t) + d * (t * t * t)
        }
        func at(_ p: SIMD2<Float>) -> SIMD2<Double> { SIMD2(Double(p.x), Double(p.y)) }
        let steps = max(2, 2 * side / max(width - 1, height - 1) / 3)
        for row in 0..<height - 1 {
            for column in 0..<width - 1 {
                let a = net[row * width + column], b = net[row * width + column + 1], c = net[(row + 1) * width + column], d = net[(row + 1) * width + column + 1]
                /// A Coons patch: between its four sides, each a curve.
                func place(_ u: Double, _ v: Double) -> SIMD2<Double> {
                    let top = cubic(at(a.position), at(a.trailingControlPoint), at(b.leadingControlPoint), at(b.position), u)
                    let bottom = cubic(at(c.position), at(c.trailingControlPoint), at(d.leadingControlPoint), at(d.position), u)
                    let left = cubic(at(a.position), at(a.bottomControlPoint), at(c.topControlPoint), at(c.position), v)
                    let right = cubic(at(b.position), at(b.bottomControlPoint), at(d.topControlPoint), at(d.position), v)
                    let across = top * (1 - v) + bottom * v, down = left * (1 - u) + right * u
                    let upper = at(a.position) * (1 - u) + at(b.position) * u, lower = at(c.position) * (1 - u) + at(d.position) * u
                    return across + down - (upper * (1 - v) + lower * v)
                }
                func color(_ u: Double, _ v: Double) -> SIMD4<Double> {
                    guard request.isSmooth else {
                        let upper = colors[row * width + column] * (1 - u) + colors[row * width + column + 1] * u
                        let lower = colors[(row + 1) * width + column] * (1 - u) + colors[(row + 1) * width + column + 1] * u
                        return upper * (1 - v) + lower * v
                    }
                    // Through all the colors of a line without a bend at any of them.
                    func line(_ index: Int) -> SIMD4<Double> { smooth((-1...2).map { colors[index * width + min(max(column + $0, 0), width - 1)] }, u) }
                    return smooth((-1...2).map { line(min(max(row + $0, 0), height - 1)) }, v)
                }
                var above: [(SIMD2<Double>, SIMD4<Double>)] = []
                for i in 0...steps {
                    let v = Double(i) / Double(steps)
                    let line = (0...steps).map { j in let u = Double(j) / Double(steps); return (place(u, v) * Double(side), color(u, v)) }
                    if i > 0 {
                        for j in 0..<steps {
                            triangle(above[j], above[j + 1], line[j], &pixels)
                            triangle(above[j + 1], line[j + 1], line[j], &pixels)
                        }
                    }
                    above = line
                }
            }
        }
        let ground = request.ground
        return pixels.flatMap { pixel -> [UInt8] in
            var color = pixel.map { p in request.isPerceptual ? Oklab(values: SIMD3(p.x, p.y, p.z)).color(opacity: p.w) : Color.RGBA(red: p.x, green: p.y, blue: p.z, opacity: p.w) } ?? ground
            if color.opacity < 1, pixel != nil, ground.opacity > 0 {
                let whole = color.opacity + ground.opacity * (1 - color.opacity)
                color = ground.mixed(with: color, by: whole > 0 ? color.opacity / whole : 0)
                color.opacity = whole
            }
            return [color.red, color.green, color.blue, color.opacity].map { UInt8((min(max($0, 0), 1) * 255).rounded()) }
        }
    }
    /// Between the middle two of four, bent as the outer two say, and never beyond either.
    private static func smooth(_ c: [SIMD4<Double>], _ t: Double) -> SIMD4<Double> {
        let before = (c[2] - c[0]) * 0.5, after = (c[3] - c[1]) * 0.5, t2 = t * t, t3 = t2 * t
        let ends = c[1] * (2 * t3 - 3 * t2 + 1) + c[2] * (3 * t2 - 2 * t3), bends = before * (t3 - 2 * t2 + t) + after * (t3 - t2)
        return simdClamped(ends + bends, c[1], c[2])
    }
    private static func simdClamped(_ v: SIMD4<Double>, _ a: SIMD4<Double>, _ b: SIMD4<Double>) -> SIMD4<Double> {
        let low = a.replacing(with: b, where: b .< a), high = a.replacing(with: b, where: b .> a)
        return v.clamped(lowerBound: low, upperBound: high)
    }
    private static func triangle(_ a: (SIMD2<Double>, SIMD4<Double>), _ b: (SIMD2<Double>, SIMD4<Double>), _ c: (SIMD2<Double>, SIMD4<Double>), _ pixels: inout [SIMD4<Double>?]) {
        func side2(_ p: SIMD2<Double>, _ q: SIMD2<Double>, _ r: SIMD2<Double>) -> Double { (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) }
        let area = side2(a.0, b.0, c.0)
        guard abs(area) > 1e-12 else { return }
        let left = min(a.0.x, b.0.x, c.0.x), right = max(a.0.x, b.0.x, c.0.x), top = min(a.0.y, b.0.y, c.0.y), bottom = max(a.0.y, b.0.y, c.0.y)
        let columns = max(Int((left - 0.5).rounded(.up)), 0)..<max(min(Int((right - 0.5).rounded(.down)) + 1, side), max(Int((left - 0.5).rounded(.up)), 0))
        let rows = max(Int((top - 0.5).rounded(.up)), 0)..<max(min(Int((bottom - 0.5).rounded(.down)) + 1, side), max(Int((top - 0.5).rounded(.up)), 0))
        for y in rows {
            for x in columns {
                let p = SIMD2(Double(x) + 0.5, Double(y) + 0.5)
                let u = side2(b.0, c.0, p) / area, v = side2(c.0, a.0, p) / area, w = 1 - u - v
                if u >= -1e-9, v >= -1e-9, w >= -1e-9 { pixels[y * side + x] = a.1 * u + b.1 * v + c.1 * w }
            }
        }
    }
}

/// Pixels as a file that any host reads.
enum PNG {
    /// `pixels` has red, green, blue and opacity of each, from the top left on.
    static func file(_ width: Int, _ height: Int, _ pixels: [UInt8]) -> Data {
        var file: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        func bytes(_ value: UInt32) -> [UInt8] { [UInt8(value >> 24 & 255), UInt8(value >> 16 & 255), UInt8(value >> 8 & 255), UInt8(value & 255)] }
        func chunk(_ name: String, _ content: [UInt8]) {
            let named = Array(name.utf8) + content
            file += bytes(UInt32(content.count)) + named + bytes(checksum(named))
        }
        chunk("IHDR", bytes(UInt32(width)) + bytes(UInt32(height)) + [8, 6, 0, 0, 0])
        var rows: [UInt8] = []
        rows.reserveCapacity(height * (width * 4 + 1))
        for row in 0..<height { rows.append(0); rows += pixels[row * width * 4..<(row + 1) * width * 4] }
        // As zlib has it when nothing is made smaller: blocks of at most 65535 bytes.
        var stream: [UInt8] = [0x78, 0x01], at = 0
        while at < rows.count || rows.isEmpty {
            let count = min(rows.count - at, 65535)
            stream += [at + count == rows.count ? 1 : 0, UInt8(count & 255), UInt8(count >> 8), UInt8(~count & 255), UInt8(~count >> 8 & 255)]
            stream += rows[at..<at + count]
            at += count
            if count == 0 { break }
        }
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in rows { a = (a + UInt32(byte)) % 65521; b = (b + a) % 65521 }
        chunk("IDAT", stream + bytes(b << 16 | a))
        chunk("IEND", [])
        return Data(file)
    }
    private static let table: [UInt32] = (0..<256).map { index in (0..<8).reduce(UInt32(index)) { value, _ in value & 1 == 1 ? 0xEDB88320 ^ (value >> 1) : value >> 1 } }
    private static func checksum(_ bytes: [UInt8]) -> UInt32 { ~bytes.reduce(~UInt32(0)) { table[Int(($0 ^ UInt32($1)) & 255)] ^ ($0 >> 8) } }
}
