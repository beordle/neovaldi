import CoreGraphics
import HostServices
import UIKit

/// How a picture is made: nothing of it is there until a context wants it. Its origin is at the bottom left.
open class CIImage: NSObject, @unchecked Sendable {
    /// Where it has pixels; a plain color has them everywhere.
    public let extent: CGRect
    private let render: (Area) -> Tile
    private let given: CGImage?

    init(_ extent: CGRect, _ given: CGImage? = nil, _ render: @escaping (Area) -> Tile) {
        (self.extent, self.given, self.render) = (extent.isNull || extent.isEmpty ? .zero : extent, given, render)
    }
    /// The pixels there, with nothing where it has none.
    func tile(_ area: Area) -> Tile {
        let own = Area(extent), common = area.common(own)
        guard !common.isEmpty else { return Tile(area) }
        let tile = render(common)
        return common == area ? tile : Tile(area) { tile[$0, $1] }
    }

    /// Empty if the pixels of that picture cannot be had: of a file that is none of JPEG, PNG and GIF.
    public convenience init(cgImage image: CGImage) {
        guard let pixels = image._pixels() else {
            print("The pixels of this picture cannot be had at once")
            self.init(.zero) { Tile($0) }
            return
        }
        let (width, height, bytes, isWide) = (pixels.width, pixels.height, [UInt8](pixels.bytes), pixels.isWide)
        self.init(CGRect(x: 0, y: 0, width: width, height: height), image) { area in
            Tile(area) { x, y in
                let at = ((height - 1 - y) * width + x) * 4, opacity = Float(bytes[at + 3]) / 255
                var color = Pixel(Light.ofByte[Int(bytes[at])], Light.ofByte[Int(bytes[at + 1])], Light.ofByte[Int(bytes[at + 2])], 1)
                if isWide {
                    // Out of Display P3.
                    color = Pixel((color * Pixel(1.2249, -0.2249, 0, 0)).sum(), (color * Pixel(-0.0420, 1.0420, 0, 0)).sum(), (color * Pixel(-0.0197, -0.0786, 1.0983, 0)).sum(), 1)
                }
                return color * opacity
            }
        }
    }
    public convenience init(cgImage image: CGImage, options: [CIImageOption: Any]?) { self.init(cgImage: image) }
    public convenience init?(data: Data) { self.init(data: data, options: nil) }
    public convenience init?(data: Data, options: [CIImageOption: Any]?) {
        guard let image = CGImage(_file: data) else { return nil }
        self.init(cgImage: image)
    }
    public convenience init?(contentsOf url: URL) { self.init(contentsOf: url, options: nil) }
    public convenience init?(contentsOf url: URL, options: [CIImageOption: Any]?) {
        guard let data = try? Data(contentsOf: url) else { return nil }
        self.init(data: data)
    }
    /// That color everywhere.
    public convenience init(color: CIColor) {
        let light = color.light
        self.init(.infinite) { area in Tile(area) { _, _ in light } }
    }
    /// Rows of pixels, the topmost first.
    public convenience init(bitmapData data: Data, bytesPerRow: Int, size: CGSize, format: CIFormat, colorSpace: CGColorSpace?) {
        let (width, height, bytes) = (Int(size.width), Int(size.height), [UInt8](data)), order = format == .BGRA8 ? [2, 1, 0, 3] : format == .ARGB8 ? [1, 2, 3, 0] : [0, 1, 2, 3]
        self.init(CGRect(x: 0, y: 0, width: width, height: height)) { area in
            Tile(area) { x, y in
                let at = (height - 1 - y) * bytesPerRow + x * 4
                guard at + 4 <= bytes.count else { return .zero }
                let color = Pixel(Float(bytes[at + order[0]]), Float(bytes[at + order[1]]), Float(bytes[at + order[2]]), Float(bytes[at + order[3]])) / 255
                return color.w == 0 ? .zero : Light.pixel(Pixel(color.x / color.w, color.y / color.w, color.z / color.w, color.w))
            }
        }
    }
    open class func empty() -> CIImage { CIImage(.zero) { Tile($0) } }

    open class var black: CIImage { CIImage(color: .black) }
    open class var white: CIImage { CIImage(color: .white) }
    open class var gray: CIImage { CIImage(color: .gray) }
    open class var red: CIImage { CIImage(color: .red) }
    open class var green: CIImage { CIImage(color: .green) }
    open class var blue: CIImage { CIImage(color: .blue) }
    open class var cyan: CIImage { CIImage(color: .cyan) }
    open class var magenta: CIImage { CIImage(color: .magenta) }
    open class var yellow: CIImage { CIImage(color: .yellow) }
    open class var clear: CIImage { CIImage(color: .clear) }

    /// The one that it was made of, if nothing was done to it.
    open var cgImage: CGImage? { given }
    open var colorSpace: CGColorSpace? { given == nil ? nil : CGColorSpaceCreateDeviceRGB() }

    // MARK: What is made of it

    open func transformed(by matrix: CGAffineTransform) -> CIImage { transformed(by: matrix, isSmooth: true) }
    func transformed(by matrix: CGAffineTransform, isSmooth: Bool) -> CIImage {
        guard matrix.a * matrix.d != matrix.b * matrix.c else { return .empty() }
        let extent = extent.isInfinite ? extent : extent.applying(matrix)
        if matrix.a == 1, matrix.b == 0, matrix.c == 0, matrix.d == 1, matrix.tx == matrix.tx.rounded(), matrix.ty == matrix.ty.rounded() {
            let (x, y) = (Int(matrix.tx), Int(matrix.ty))
            return CIImage(extent) { area in
                var tile = Tile(area)
                tile.pixels = self.tile(Area(area.left - x, area.bottom - y, area.right - x, area.top - y)).pixels
                return tile
            }
        }
        let back = matrix.inverted()
        return CIImage(extent) { area in
            let from = CGRect(x: area.left, y: area.bottom, width: area.width, height: area.height).applying(back)
            let tile = self.tile(Area(from).wider(1))
            return Tile(area) { x, y in
                let point = CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5).applying(back)
                return isSmooth ? tile.between(Double(point.x), Double(point.y)) : tile[Int(point.x.rounded(.down)), Int(point.y.rounded(.down))]
            }
        }
    }
    open func transformed(by matrix: CGAffineTransform, highQualityDownsample: Bool) -> CIImage {
        let scale = min(hypot(matrix.a, matrix.b), hypot(matrix.c, matrix.d))
        guard highQualityDownsample, scale < 1, scale > 0, !extent.isInfinite else { return transformed(by: matrix) }
        return lanczos(Double(scale), Double(scale)).transformed(by: matrix.scaledBy(x: 1 / scale, y: 1 / scale))
    }
    /// Its pixels stay as they are when it is made larger afterwards.
    open func samplingNearest() -> CIImage { Nearest(self) }
    open func samplingLinear() -> CIImage { CIImage(extent, given, render) }
    open func cropped(to rect: CGRect) -> CIImage { CIImage(extent.intersection(rect)) { self.tile($0) } }
    /// The pixels at its edges go on for ever.
    open func clampedToExtent() -> CIImage {
        let own = Area(extent)
        guard !own.isEmpty, !extent.isInfinite else { return self }
        return CIImage(.infinite) { area in
            func near(_ value: Int, _ low: Int, _ high: Int) -> Int { min(max(value, low), high - 1) }
            let tile = self.tile(Area(near(area.left, own.left, own.right), near(area.bottom, own.bottom, own.top), near(area.right - 1, own.left, own.right) + 1, near(area.top - 1, own.bottom, own.top) + 1))
            return Tile(area) { tile[near($0, own.left, own.right), near($1, own.bottom, own.top)] }
        }
    }
    open func clamped(to rect: CGRect) -> CIImage { cropped(to: rect).clampedToExtent() }
    open func composited(over dest: CIImage) -> CIImage { with(dest, extent.union(dest.extent)) { $0 + $1 * (1 - $0.w) } }
    open func settingAlphaOne(in extent: CGRect) -> CIImage {
        let area = Area(extent)
        return CIImage(self.extent) { part in
            var tile = self.tile(part)
            for y in part.bottom..<part.top where y >= area.bottom && y < area.top { for x in part.left..<part.right where x >= area.left && x < area.right { tile[x, y].w = 1 } }
            return tile
        }
    }
    open func premultiplyingAlpha() -> CIImage { with(self, extent) { color, _ in Pixel(color.x * color.w, color.y * color.w, color.z * color.w, color.w) } }
    open func unpremultiplyingAlpha() -> CIImage { with(self, extent) { color, _ in color.w == 0 ? color : Pixel(color.x / color.w, color.y / color.w, color.z / color.w, color.w) } }
    open func applyingGaussianBlur(sigma: Double) -> CIImage { gaussian(sigma) }
    open func insertingIntermediate() -> CIImage { self }
    /// What is where after a camera was held so.
    open func oriented(_ orientation: CGImagePropertyOrientation) -> CIImage { transformed(by: orientationTransform(for: orientation)) }
    open func oriented(forExifOrientation orientation: Int32) -> CIImage { CGImagePropertyOrientation(rawValue: UInt32(orientation)).map(oriented) ?? self }
    open func orientationTransform(for orientation: CGImagePropertyOrientation) -> CGAffineTransform {
        let (w, h) = (extent.width, extent.height), turn: CGAffineTransform = switch orientation {
        case .up: .identity
        case .upMirrored: CGAffineTransform(-1, 0, 0, 1, w, 0)
        case .down: CGAffineTransform(-1, 0, 0, -1, w, h)
        case .downMirrored: CGAffineTransform(1, 0, 0, -1, 0, h)
        case .leftMirrored: CGAffineTransform(0, -1, -1, 0, h, w)
        case .right: CGAffineTransform(0, -1, 1, 0, 0, w)
        case .rightMirrored: CGAffineTransform(0, 1, 1, 0, 0, 0)
        case .left: CGAffineTransform(0, 1, -1, 0, h, 0)
        }
        return CGAffineTransform(translationX: -extent.minX, y: -extent.minY).concatenating(turn).concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY))
    }
    /// Itself if there is no such filter.
    open func applyingFilter(_ filterName: String, parameters params: [String: Any]) -> CIImage {
        guard let filter = CIFilter(name: filterName, parameters: params) else { return self }
        filter.setValue(self, forKey: kCIInputImageKey)
        return filter.outputImage ?? .empty()
    }
    open func applyingFilter(_ filterName: String) -> CIImage { applyingFilter(filterName, parameters: [:]) }

    /// Smaller or larger, each pixel made of all that are near it.
    func lanczos(_ x: Double, _ y: Double) -> CIImage {
        guard x > 0, y > 0, !extent.isInfinite else { return self }
        func weight(_ distance: Double) -> Double { distance == 0 ? 1 : abs(distance) >= 3 ? 0 : 3 * sin(.pi * distance) * sin(.pi * distance / 3) / (.pi * .pi * distance * distance) }
        /// Which pixels make one, and how much of each.
        func shares(_ at: Int, _ scale: Double) -> (first: Int, weights: [Float]) {
            let middle = (Double(at) + 0.5) / scale, wide = max(1, 1 / scale), first = Int((middle - 3 * wide).rounded(.down)), last = Int((middle + 3 * wide).rounded(.up))
            let weights = (first...last).map { weight((Double($0) + 0.5 - middle) / wide) }, sum = weights.reduce(0, +)
            return (first, weights.map { Float($0 / sum) })
        }
        let small = CGRect(x: extent.minX * x, y: extent.minY * y, width: extent.width * x, height: extent.height * y), clamped = clampedToExtent()
        return CIImage(small) { area in
            let columns = (area.left..<area.right).map { shares($0, x) }, rows = (area.bottom..<area.top).map { shares($0, y) }
            let from = Area(columns[0].first, rows[0].first, columns.last!.first + columns.last!.weights.count, rows.last!.first + rows.last!.weights.count), tile = clamped.tile(from)
            let lines = Tile(Area(area.left, from.bottom, area.right, from.top)) { column, row in
                let share = columns[column - area.left]
                var sum = Pixel.zero
                for (index, weight) in share.weights.enumerated() { sum += tile[share.first + index, row] * weight }
                return sum
            }
            return Tile(area) { column, row in
                let share = rows[row - area.bottom]
                var sum = Pixel.zero
                for (index, weight) in share.weights.enumerated() { sum += lines[column, share.first + index] * weight }
                return sum
            }
        }
    }
    open override var description: String { "<CIImage: extent \(extent)>" }

    private final class Nearest: CIImage, @unchecked Sendable {
        init(_ image: CIImage) { super.init(image.extent, image.given, image.render) }
        override func transformed(by matrix: CGAffineTransform) -> CIImage { transformed(by: matrix, isSmooth: false) }
    }
}
public struct CIImageOption: Hashable, RawRepresentable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let colorSpace = Self(rawValue: "CIImageColorSpace"), applyOrientationProperty = Self(rawValue: "CIImageApplyOrientationProperty")
}
public struct CIFormat: Hashable, RawRepresentable, Sendable {
    public var rawValue: Int32
    public init(rawValue: Int32) { self.rawValue = rawValue }
    public static let ARGB8 = CIFormat(rawValue: 23), BGRA8 = CIFormat(rawValue: 20), RGBA8 = CIFormat(rawValue: 24)
}
/// How a camera was held, as a file says it.
public enum CGImagePropertyOrientation: UInt32, Sendable { case up = 1, upMirrored, down, downMirrored, leftMirrored, right, rightMirrored, left }

extension CIImage {
    /// Nil for a symbol.
    public convenience init?(image: UIImage) { self.init(image: image, options: nil) }
    public convenience init?(image: UIImage, options: [CIImageOption: Any]?) {
        guard let image = image.cgImage else { return nil }
        self.init(cgImage: image)
    }
}
extension UIImage {
    public convenience init(ciImage: CIImage) { self.init(ciImage: ciImage, scale: 1) }
    /// It is made at once: there is no way here to draw what is not.
    public convenience init(ciImage: CIImage, scale: CGFloat) {
        self.init(_content: CIContext().createCGImage(ciImage, from: ciImage.extent).map { .picture($0, scale: scale) } ?? .nothing)
    }
}
