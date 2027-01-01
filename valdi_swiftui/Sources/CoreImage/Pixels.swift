import CoreGraphics
import Foundation

/// Red, green, blue and opacity in numbers that go with the light, the colors times the opacity, as filters reckon.
typealias Pixel = SIMD4<Float>

/// Between the numbers of sRGB and those of light.
enum Light {
    static func decoded(_ value: Float) -> Float { value.magnitude <= 0.04045 ? value / 12.92 : (value < 0 ? -1 : 1) * powf((value.magnitude + 0.055) / 1.055, 2.4) }
    static func encoded(_ value: Float) -> Float { value.magnitude <= 0.0031308 ? value * 12.92 : (value < 0 ? -1 : 1) * (1.055 * powf(value.magnitude, 1 / 2.4) - 0.055) }
    static func pixel(_ color: Pixel) -> Pixel { Pixel(decoded(color.x), decoded(color.y), decoded(color.z), 1) * color.w }
    /// For each byte.
    static let ofByte: [Float] = (0..<256).map { decoded(Float($0) / 255) }
    /// The byte for each of so many steps of light.
    static let toByte: [UInt8] = (0...0xFFFF).map { UInt8((encoded(Float($0) / 0xFFFF) * 255).rounded()) }
    static func byte(_ value: Float) -> UInt8 { toByte[Int(min(max(value, 0), 1) * 0xFFFF + 0.5)] }
    static func luminance(_ color: Pixel) -> Float { (color * Pixel(0.2126, 0.7152, 0.0722, 0)).sum() }
}

/// Whole pixels from one place up to another; `y` goes up.
struct Area: Equatable {
    var left, bottom, right, top: Int
    var width: Int { right - left }
    var height: Int { top - bottom }
    var isEmpty: Bool { width <= 0 || height <= 0 }
    init(_ left: Int, _ bottom: Int, _ right: Int, _ top: Int) { (self.left, self.bottom, self.right, self.top) = (left, bottom, right, top) }
    /// All pixels that a rectangle touches, as far as numbers reach that can be reckoned with.
    init(_ rect: CGRect) {
        func whole(_ value: CGFloat, _ rule: FloatingPointRoundingRule) -> Int { Int(min(max(value.rounded(rule), -0x2000_0000), 0x2000_0000)) }
        self = rect.isNull ? Area(0, 0, 0, 0) : Area(whole(rect.minX, .down), whole(rect.minY, .down), whole(rect.maxX, .up), whole(rect.maxY, .up))
    }
    func wider(_ x: Int, _ y: Int) -> Area { Area(left - x, bottom - y, right + x, top + y) }
    func wider(_ by: Int) -> Area { wider(by, by) }
    func common(_ other: Area) -> Area { Area(max(left, other.left), max(bottom, other.bottom), min(right, other.right), min(top, other.top)) }
}

/// A part of a picture.
struct Tile {
    let area: Area
    var pixels: [Pixel]
    init(_ area: Area) { (self.area, pixels) = (area, Array(repeating: .zero, count: max(0, area.width) * max(0, area.height))) }
    @inline(__always) init(_ area: Area, _ pixel: (_ x: Int, _ y: Int) -> Pixel) {
        self.init(area)
        var at = 0
        for y in area.bottom..<max(area.bottom, area.top) { for x in area.left..<max(area.left, area.right) { pixels[at] = pixel(x, y); at += 1 } }
    }
    /// Nothing is around it.
    subscript(x: Int, y: Int) -> Pixel {
        @inline(__always) get { x < area.left || y < area.bottom || x >= area.right || y >= area.top ? .zero : pixels[(y - area.bottom) * area.width + x - area.left] }
        @inline(__always) set { pixels[(y - area.bottom) * area.width + x - area.left] = newValue }
    }
    /// Between the middles of pixels.
    @inline(__always) func between(_ x: Double, _ y: Double) -> Pixel {
        let (x, y) = (x - 0.5, y - 0.5), (left, bottom) = (x.rounded(.down), y.rounded(.down)), (u, v) = (Float(x - left), Float(y - bottom)), (i, j) = (Int(left), Int(bottom))
        let low = self[i, j] * (1 - u) + self[i + 1, j] * u, high = self[i, j + 1] * (1 - u) + self[i + 1, j + 1] * u
        return low * (1 - v) + high * v
    }
}

extension CIImage {
    /// Each pixel for itself, with the opacity not in the colors.
    func colors(_ change: @escaping (Pixel) -> Pixel) -> CIImage {
        CIImage(extent) { area in
            var tile = self.tile(area)
            for index in tile.pixels.indices {
                var color = tile.pixels[index]
                let opacity = color.w
                if opacity > 0, opacity < 1 { color /= opacity; color.w = opacity }
                color = change(color)
                tile.pixels[index] = Pixel(color.x * color.w, color.y * color.w, color.z * color.w, color.w)
            }
            return tile
        }
    }
    /// Each with that of another picture at its place.
    func with(_ other: CIImage, _ extent: CGRect, _ change: @escaping (Pixel, Pixel) -> Pixel) -> CIImage {
        CIImage(extent) { area in
            var tile = self.tile(area)
            let others = other.tile(area)
            for index in tile.pixels.indices { tile.pixels[index] = change(tile.pixels[index], others.pixels[index]) }
            return tile
        }
    }

    // MARK: Blurs

    func gaussian(_ sigma: Double) -> CIImage {
        guard sigma > 0.01 else { return self }
        let margin = Int((3 * sigma).rounded(.up))
        return CIImage(extent.insetBy(dx: -CGFloat(margin), dy: -CGFloat(margin))) { area in
            var tile = self.tile(area.wider(margin))
            if sigma < 3 {
                let weights = (-margin...margin).map { Float(exp(-Double($0 * $0) / (2 * sigma * sigma))) }, sum = weights.reduce(0, +)
                let row = Row.weights(weights.map { $0 / sum })
                tile = tile.across(row).upright(row)
            } else {
                // Three even blurs are as good as one, and take as long for every radius.
                let ideal = (4 * sigma * sigma + 1).squareRoot(), low = Int(ideal) % 2 == 0 ? Int(ideal) - 1 : Int(ideal)
                let few = Int(((12 * sigma * sigma - Double(3 * low * low + 12 * low + 9)) / Double(-4 * low - 4)).rounded())
                for turn in 0..<3 {
                    let row = Row.even((turn < few ? low : low + 2) / 2)
                    tile = tile.across(row).upright(row)
                }
            }
            return Tile(area) { tile[$0, $1] }
        }
    }
    /// The mean of a square with this distance from its middle to its sides.
    func box(_ radius: Int) -> CIImage {
        guard radius > 0 else { return self }
        return CIImage(extent.insetBy(dx: -CGFloat(radius), dy: -CGFloat(radius))) { area in
            let tile = self.tile(area.wider(radius)).across(.even(radius)).upright(.even(radius))
            return Tile(area) { tile[$0, $1] }
        }
    }
    func disc(_ radius: Int) -> CIImage {
        guard radius > 0 else { return self }
        let halves = (-radius...radius).map { Int(Double(radius * radius - $0 * $0).squareRoot()) }, count = Float(halves.reduce(0) { $0 + 2 * $1 + 1 })
        return CIImage(extent.insetBy(dx: -CGFloat(radius), dy: -CGFloat(radius))) { area in
            let wide = area.wider(radius)
            var sums = self.tile(Area(wide.left - 1, wide.bottom, wide.right, wide.top))
            for y in wide.bottom..<wide.top { for x in wide.left..<wide.right { sums[x, y] += sums[x - 1, y] } }
            return Tile(area) { x, y in
                var sum = Pixel.zero
                for (row, half) in halves.enumerated() { sum += sums[x + half, y + row - radius] - sums[x - half - 1, y + row - radius] }
                return sum / count
            }
        }
    }
    /// Along a line of this half length.
    func motion(_ radius: Double, _ angle: Double) -> CIImage {
        guard radius > 0.5 else { return self }
        let steps = Int(radius.rounded(.up)), (x, y) = (cos(angle), sin(angle)), margin = steps + 1
        return CIImage(extent.insetBy(dx: -CGFloat(margin), dy: -CGFloat(margin))) { area in
            let tile = self.tile(area.wider(margin))
            return Tile(area) { i, j in
                var sum = Pixel.zero
                for step in -steps...steps { sum += tile.between(Double(i) + 0.5 + Double(step) * x, Double(j) + 0.5 + Double(step) * y) }
                return sum / Float(2 * steps + 1)
            }
        }
    }

    // MARK: Cells

    /// The cell of a pixel: points, one in each square of a grid, lie a little beside its middle, and the nearest one counts.
    static func nearest(_ x: Double, _ y: Double, _ size: Double, _ center: CGPoint) -> (x: Double, y: Double, distance: Double) {
        let u = (x - Double(center.x)) / size, v = (y - Double(center.y)) / size, (i, j) = (Int(u.rounded(.down)), Int(v.rounded(.down)))
        var best = (x: 0.0, y: 0.0, distance: Double.infinity)
        for row in j - 1...j + 1 {
            for column in i - 1...i + 1 {
                let chance = scattered(column, row)
                let (a, b) = (Double(column) + 0.5 + (chance.0 - 0.5) * 0.8, Double(row) + 0.5 + (chance.1 - 0.5) * 0.8), distance = (a - u) * (a - u) + (b - v) * (b - v)
                if distance < best.distance { best = (a, b, distance) }
            }
        }
        return (Double(center.x) + best.x * size, Double(center.y) + best.y * size, best.distance.squareRoot() * size)
    }
    /// Two numbers from 0 to 1 that are always the same for a cell and look like chance.
    static func scattered(_ x: Int, _ y: Int) -> (Double, Double) {
        var bits = UInt64(truncatingIfNeeded: x) &* 0x9E37_79B9_7F4A_7C15 ^ UInt64(truncatingIfNeeded: y) &* 0xC2B2_AE3D_27D4_EB4F
        bits = (bits ^ bits >> 30) &* 0xBF58_476D_1CE4_E5B9
        bits = (bits ^ bits >> 27) &* 0x94D0_49BB_1331_11EB
        bits ^= bits >> 31
        return (Double(bits & 0xFFFF_FFFF) / 4_294_967_296, Double(bits >> 32) / 4_294_967_296)
    }
}

/// What is taken of a pixel's neighbors on each side in a line.
enum Row {
    case weights([Float]), even(Int)
}
extension Tile {
    func across(_ row: Row) -> Tile {
        var result = Tile(area)
        pixels.withUnsafeBufferPointer { from in result.pixels.withUnsafeMutableBufferPointer { to in
            for y in 0..<max(0, area.height) { Self.line(row, from.baseAddress! + y * area.width, to.baseAddress! + y * area.width, area.width, 1) }
        } }
        return result
    }
    func upright(_ row: Row) -> Tile {
        var result = Tile(area)
        pixels.withUnsafeBufferPointer { from in result.pixels.withUnsafeMutableBufferPointer { to in
            for x in 0..<max(0, area.width) { Self.line(row, from.baseAddress! + x, to.baseAddress! + x, area.height, area.width) }
        } }
        return result
    }
    private static func line(_ row: Row, _ from: UnsafePointer<Pixel>, _ to: UnsafeMutablePointer<Pixel>, _ count: Int, _ step: Int) {
        switch row {
        case .weights(let weights):
            let half = weights.count / 2
            for at in 0..<count {
                var sum = Pixel.zero
                for other in max(0, at - half)...min(count - 1, at + half) { sum += from[other * step] * weights[other - at + half] }
                to[at * step] = sum
            }
        case .even(let half):
            var sum = Pixel.zero
            let share = 1 / Float(2 * half + 1)
            for at in 0..<min(half, count) { sum += from[at * step] }
            for at in 0..<count {
                if at + half < count { sum += from[(at + half) * step] }
                to[at * step] = sum * share
                if at - half >= 0 { sum -= from[(at - half) * step] }
            }
        }
    }
}
