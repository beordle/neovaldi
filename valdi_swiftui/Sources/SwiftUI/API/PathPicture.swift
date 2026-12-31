import CoreGraphics
import Foundation

/// A path as pixels. The engine asks each edge of a path at each pixel, and has an element for each view: thousands of edges or boxes are drawn here instead, in one go.
struct PathPicture {
    /// From how many boxes, and from how many other stretches on.
    static let boxes = 1000, edges = 400
    let image: CGImage
    /// Where it lies, in the points of the path.
    let place: CGRect

    /// Nil for a path that covers more than is kept as pixels.
    init?(_ path: Path, _ color: Color.RGBA, isEvenOdd: Bool, scale: CGFloat) {
        let elements = path.elements
        let bounds = Self.bounds(elements)
        guard !bounds.isNull, scale > 0 else { return nil }
        // On whole pixels, so that what is straight stays sharp.
        let left = (bounds.minX * scale).rounded(.down), top = (bounds.minY * scale).rounded(.down), right = (bounds.maxX * scale).rounded(.up), bottom = (bounds.maxY * scale).rounded(.up)
        guard right > left, bottom > top, right - left <= 4096, bottom - top <= 4096, (right - left) * (bottom - top) <= 6e6 else { return nil }
        var pixels = Pixels(width: Int(right - left), height: Int(bottom - top))
        func at(_ point: CGPoint) -> SIMD2<Float> { SIMD2(Float(point.x * scale - left), Float(point.y * scale - top)) }
        var start = SIMD2<Float>.zero, last = start
        for element in elements {
            switch element {
            case .move(let to):
                pixels.line(last, start)
                (start, last) = (at(to), at(to))
            case .line(let to): pixels.line(last, at(to)); last = at(to)
            case .quadCurve(let to, let control):
                let (a, c, b) = (last, at(control), at(to))
                pixels.curve(a, a + (c - a) * (2 / 3), b + (c - b) * (2 / 3), b)
                last = b
            case .curve(let to, let one, let two): pixels.curve(last, at(one), at(two), at(to)); last = at(to)
            case .closeSubpath: pixels.line(last, start); last = start
            }
        }
        pixels.line(last, start)
        image = CGImage(_file: PNG.file(pixels.width, pixels.height, pixels.filled(color, isEvenOdd: isEvenOdd)))!
        place = CGRect(x: left / scale, y: top / scale, width: (right - left) / scale, height: (bottom - top) / scale)
    }
    private static func bounds(_ elements: [Path.Element]) -> CGRect {
        var (left, top, right, bottom) = (CGFloat.infinity, CGFloat.infinity, -CGFloat.infinity, -CGFloat.infinity)
        // The handles of a curve lie around it.
        func add(_ points: CGPoint...) { for p in points { (left, top, right, bottom) = (min(left, p.x), min(top, p.y), max(right, p.x), max(bottom, p.y)) } }
        for element in elements {
            switch element {
            case .move(let to), .line(let to): add(to)
            case .quadCurve(let to, let control): add(to, control)
            case .curve(let to, let one, let two): add(to, one, two)
            case .closeSubpath: break
            }
        }
        return left < right && top < bottom && (right - left).isFinite && (bottom - top).isFinite ? CGRect(x: left, y: top, width: right - left, height: bottom - top) : .null
    }

    /// Each edge adds to the pixels of a row it crosses how much of them lies right of it; summed up from the left that is how much of each is inside.
    private struct Pixels {
        let width: Int, height: Int
        private var sums: [Float]
        init(width: Int, height: Int) { (self.width, self.height, sums) = (width, height, Array(repeating: 0, count: (width + 2) * height)) }

        mutating func curve(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ d: SIMD2<Float>) {
            func length(_ v: SIMD2<Float>) -> Float { (v * v).sum().squareRoot() }
            // As many steps as leave no more than a fiftieth of a pixel beside it.
            let steps = min(max(Int((max(length(a - b * 2 + c), length(b - c * 2 + d)) * 37.5).squareRoot().rounded(.up)), 1), 100)
            var last = a
            for step in 1...steps {
                let t = Float(step) / Float(steps), s = 1 - t
                let one = a * (s * s * s) + b * (3 * s * s * t), two = c * (3 * s * t * t) + d * (t * t * t), next = step == steps ? d : one + two
                line(last, next)
                last = next
            }
        }
        mutating func line(_ from: SIMD2<Float>, _ to: SIMD2<Float>) {
            guard from.y != to.y else { return }
            let way: Float = from.y < to.y ? 1 : -1, (a, b) = from.y < to.y ? (from, to) : (to, from)
            let slope = (b.x - a.x) / (b.y - a.y), row = width + 2
            for y in max(Int(a.y), 0)..<min(Int(b.y.rounded(.up)), height) {
                let top = max(a.y, Float(y)), bottom = min(b.y, Float(y + 1)), high = (bottom - top) * way
                guard bottom > top else { continue }
                let one = a.x + (top - a.y) * slope, two = a.x + (bottom - a.y) * slope
                let left = min(max(min(one, two), 0), Float(width)), right = min(max(one, two, left), Float(width))
                let first = Int(left), last = Int(right.rounded(.up))
                if last <= first + 1 {
                    let part = (left + right) / 2 - Float(first)
                    sums[y * row + first] += high * (1 - part)
                    sums[y * row + first + 1] += high * part
                    continue
                }
                // It goes over several pixels: how much lies right of it up to the end of each.
                var before: Float = 0
                let part = 1 / (right - left)
                for x in first..<last {
                    let (start, end) = (max(left, Float(x)), min(right, Float(x + 1)))
                    // What it passed before this pixel is all right of it here; of this one the part behind it.
                    let passed = (start - left) * part + (end - start) * part * (Float(x + 1) - (start + end) / 2)
                    sums[y * row + x] += high * (passed - before)
                    before = passed
                }
                sums[y * row + last] += high * (1 - before)
            }
        }
        func filled(_ color: Color.RGBA, isEvenOdd: Bool) -> [UInt8] {
            func byte(_ value: Double) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
            let (red, green, blue, opacity) = (byte(color.red), byte(color.green), byte(color.blue), Float(min(max(color.opacity, 0), 1)) * 255)
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            for y in 0..<height {
                var sum: Float = 0
                for x in 0..<width {
                    sum += sums[y * (width + 2) + x]
                    var part = abs(sum)
                    if isEvenOdd { part = part.truncatingRemainder(dividingBy: 2); if part > 1 { part = 2 - part } }
                    let at = (y * width + x) * 4
                    (pixels[at], pixels[at + 1], pixels[at + 2], pixels[at + 3]) = (red, green, blue, UInt8((min(part, 1) * opacity).rounded()))
                }
            }
            return pixels
        }
    }
}
