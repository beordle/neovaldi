@_exported import Foundation

public enum CGLineCap: Int32, Sendable { case butt, round, square }
public enum CGLineJoin: Int32, Sendable { case miter, round, bevel }

/// A color in sRGB.
/// What the numbers of a color stand for. Colors are kept in sRGB, so there is that one, and its form for colors outside of it.
public final class CGColorSpace: Equatable, Sendable {
    public static let sRGB = "kCGColorSpaceSRGB", extendedSRGB = "kCGColorSpaceExtendedSRGB"
    public let name: String?
    /// Nil for a space that is not there.
    public init?(name: String) {
        guard [Self.sRGB, Self.extendedSRGB].contains(name) else { return nil }
        self.name = name
    }
    public var numberOfComponents: Int { 3 }
    public static func == (a: CGColorSpace, b: CGColorSpace) -> Bool { a.name == b.name }
}
public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace(name: CGColorSpace.sRGB)! }

public final class CGColor: Equatable, @unchecked Sendable {
    private let channels: [CGFloat]
    /// Red, green, blue and alpha.
    public convenience init?(colorSpace space: CGColorSpace, components: UnsafePointer<CGFloat>) {
        self.init(srgbRed: components[0], green: components[1], blue: components[2], alpha: components[3])
    }
    public var colorSpace: CGColorSpace? { CGColorSpaceCreateDeviceRGB() }
    public init(srgbRed red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { channels = [red, green, blue, alpha] }
    public convenience init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { self.init(srgbRed: red, green: green, blue: blue, alpha: alpha) }
    public var components: [CGFloat]? { channels }
    public var numberOfComponents: Int { channels.count }
    public var alpha: CGFloat { channels[3] }
    public static func == (a: CGColor, b: CGColor) -> Bool { a.channels == b.channels }
}

/// Keeps what is drawn as a list of steps, which whoever shows the picture carries out: on the web that is
/// the browser, with its fonts.
public final class CGContext {
    private(set) var steps: [Step] = []
    private let size: CGSize
    /// Where the picture begins, in what is drawn.
    private let origin: CGPoint
    private var fillColor = CGColor(red: 0, green: 0, blue: 0, alpha: 1), strokeColor = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
    private var lineWidth: CGFloat = 1
    private var path: [[CGPoint]] = []

    enum Step {
        case fill(CGRect, CGColor)
        case lines([[CGPoint]], CGColor, width: CGFloat)
        case text(String, CGPoint, CGColor, size: CGFloat, weight: Int)
    }

    /// For a picture of this size, with the origin at the top.
    public convenience init(_pictureOf size: CGSize) { self.init(_pictureOf: CGRect(origin: .zero, size: size)) }
    /// Of this part of what is drawn.
    public init(_pictureOf part: CGRect) { (size, origin) = (part.size, part.origin) }
    private func placed(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x - origin.x, y: point.y - origin.y) }

    public func setFillColor(_ color: CGColor) { fillColor = color }
    public func setStrokeColor(_ color: CGColor) { strokeColor = color }
    public func setLineWidth(_ width: CGFloat) { lineWidth = width }
    public func fill(_ rect: CGRect) { steps.append(.fill(CGRect(origin: placed(rect.origin), size: rect.size), fillColor)) }
    public func stroke(_ rect: CGRect) {
        let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
        steps.append(.lines([(corners + corners.prefix(2)).map(placed)], strokeColor, width: lineWidth))
    }
    public func move(to point: CGPoint) { path.append([placed(point)]) }
    public func addLine(to point: CGPoint) {
        guard !path.isEmpty else { return }
        path[path.count - 1].append(placed(point))
    }
    public func strokePath() {
        steps.append(.lines(path, strokeColor, width: lineWidth))
        path = []
    }
    /// `point` is the top left of the text.
    public func _drawText(_ text: String, at point: CGPoint, _ color: CGColor, size: CGFloat, weight: Int) {
        steps.append(.text(text, placed(point), color, size: size, weight: weight))
    }

    public func makeImage() -> CGImage? { CGImage(width: Int(size.width), height: Int(size.height), steps) }
}

/// A picture: the steps that draw it, the file it is in, where that file is, or one that the host holds. Its pixels are nowhere here.
public final class CGImage: @unchecked Sendable {
    public let width, height: Int
    private let content: Content
    private enum Content { case steps([CGContext.Step]), file(Data), path(String, isVector: Bool), held(_HeldPicture, isStill: Bool) }
    private init(_ width: Int, _ height: Int, _ content: Content) {
        self.width = width
        self.height = height
        self.content = content
    }
    convenience init(width: Int, height: Int, _ steps: [CGContext.Step]) { self.init(width, height, .steps(steps)) }
    /// The picture in a JPEG, PNG, GIF or WebP file, which is decoded when it is shown. Nil if it is none of them.
    public convenience init?(_file data: Data) {
        guard let size = PictureFile.size(of: data) else { return nil }
        self.init(size.width, size.height, .file(data))
    }
    /// The picture in a file of the app's, which the host reads itself. A vector has `width` and `height` in points, and is drawn as large as it is shown.
    public convenience init(_path path: String, width: Int, height: Int, isVector: Bool = false) { self.init(width, height, .path(path, isVector: isVector)) }
    /// How the camera was held that took the picture in a file, as Exif counts it; it is shown upright.
    public static func _turn(ofFile data: Data) -> Int { PictureFile.turn(of: data) }
    public convenience init(_held picture: _HeldPicture, width: Int, height: Int) { self.init(width, height, .held(picture, isStill: false)) }
    /// The same one, which is not one of many that follow each other, and so is shown as one in a file is.
    public convenience init(_still image: CGImage) {
        if case .held(let picture, _) = image.content { self.init(image.width, image.height, .held(picture, isStill: true)) } else { self.init(image.width, image.height, image.content) }
    }

    /// What the host is handed to show it.
    public enum _Source { case steps(json: String), file(Data), path(String), held(UInt32) }
    public var _source: _Source {
        switch content {
        case .steps(let steps): .steps(json: json(steps))
        case .file(let data): .file(data)
        case .path(let path, _): .path(path)
        case .held(let picture, _): .held(picture.number)
        }
    }

    /// How many pixels to decode it into, where it is shown on so many: a picture may have far more, and those that are not seen take memory and
    /// flicker. Nil for as many as it has.
    public func _fit(_ shown: CGSize, _ smoothing: _Smoothing) -> _Fit? {
        guard width > 0, height > 0, shown.width >= 1, shown.height >= 1 else { return nil }
        var size = (width: width, height: height)
        /// How many times as wide and high a picture can be made and still be one that a device has room for.
        let most = (Double(16 << 20) / (Double(width) * Double(height))).squareRoot()
        switch content {
        case .steps, .held(_, isStill: false): return nil
        case .path(_, isVector: true):
            // In steps, so that one that grows is not drawn anew for each frame.
            let part = max(shown.width / CGFloat(width), shown.height / CGFloat(height)), step = CGFloat(min(pow(2, (log2(Double(part)) * 2).rounded(.up) / 2), most))
            return _Fit(width: max(1, Int((CGFloat(width) * step).rounded(.up))), height: max(1, Int((CGFloat(height) * step).rounded(.up))), smoothing: .high)
        case .file, .path, .held:
            if smoothing == .none {
                // Each of its pixels becomes a square of several, whose edges are all that is smoothed then.
                let part = Double(max(shown.width / CGFloat(width), shown.height / CGFloat(height)))
                let times = max(1, Int(min(part.rounded(.up), most)))
                return times == 1 ? nil : _Fit(width: width * times, height: height * times, smoothing: .none)
            }
            func isLarge() -> Bool { size.width * size.height > 1 << 20 }
            while CGFloat(size.width) >= 2 * shown.width, CGFloat(size.height) >= 2 * shown.height, smoothing != .low || isLarge() { size = (size.width / 2, size.height / 2) }
            return size.width == width ? nil : _Fit(width: size.width, height: size.height, smoothing: smoothing)
        }
    }
    /// How pixels become others.
    public enum _Smoothing: Int32, Sendable { case none, low, medium, high }
    public struct _Fit: Equatable, Sendable { public var width, height: Int, smoothing: _Smoothing }

    /// `{"width", "height", "steps"}`; a step is `["fill", css, x, y, w, h]`, `["lines", css, width, [[x, y, …], …]]`
    /// or `["text", css, weight, size, x, y, text]`.
    private func json(_ steps: [CGContext.Step]) -> String {
        func css(_ color: CGColor) -> String {
            let c = color.components!
            return "rgba(" + c.prefix(3).map { "\(Int(($0 * 255).rounded()))" }.joined(separator: ",") + ",\(Double(c[3])))"
        }
        let steps = steps.map { step -> [Any] in
            switch step {
            case .fill(let rect, let color): return ["fill", css(color), Double(rect.minX), Double(rect.minY), Double(rect.width), Double(rect.height)]
            case .lines(let lines, let color, let width): return ["lines", css(color), Double(width), lines.map { $0.flatMap { [Double($0.x), Double($0.y)] } }]
            case .text(let text, let point, let color, let size, let weight): return ["text", css(color), weight, Double(size), Double(point.x), Double(point.y), text]
            }
        }
        let content: [String: Any] = ["width": width, "height": height, "steps": steps]
        return String(decoding: (try? JSONSerialization.data(withJSONObject: content, options: .sortedKeys)) ?? Data(), as: UTF8.self)
    }
}

/// A picture that the host has under a number, such as one of a video, for as long as something here refers to it.
public final class _HeldPicture: Sendable {
    public let number: UInt32
    private let release: @Sendable (UInt32) -> Void
    public init(_ number: UInt32, release: @escaping @Sendable (UInt32) -> Void) {
        self.number = number
        self.release = release
    }
    deinit { release(number) }
}

/// What the beginning of a file says about the picture in it.
enum PictureFile {
    static func size(of data: Data) -> (width: Int, height: Int)? {
        let bytes = [UInt8](data.prefix(30))
        let size: (Int, Int)?
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), bytes.count >= 24 {
            func number(_ at: Int) -> Int? { Int(exactly: bytes[at..<at + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }) }
            size = number(16).flatMap { width in number(20).map { (width, $0) } }
        } else if bytes.starts(with: "GIF87a".utf8) || bytes.starts(with: "GIF89a".utf8), bytes.count >= 10 {
            size = (Int(bytes[6]) | Int(bytes[7]) << 8, Int(bytes[8]) | Int(bytes[9]) << 8)
        } else if bytes.starts(with: "RIFF".utf8), bytes.count == 30, bytes[8..<12].elementsEqual("WEBP".utf8) { size = webpSize(bytes) }
        else if bytes.starts(with: [0xFF, 0xD8]) { size = data.withUnsafeBytes(jpegSize).map { ($0.0, $0.1) } } else { size = nil }
        guard let size, size.0 > 0, size.1 > 0 else { return nil }
        return size
    }
    private static func webpSize(_ bytes: [UInt8]) -> (Int, Int)? {
        func number(_ at: Int, _ count: Int) -> Int { (0..<count).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) } }
        return switch String(decoding: bytes[12..<16], as: UTF8.self) {
        case "VP8X": (1 + number(24, 3), 1 + number(27, 3))
        case "VP8L": (1 + (number(21, 3) & 0x3FFF), 1 + (number(22, 3) >> 6 & 0x3FFF))
        case "VP8 ": (number(26, 2) & 0x3FFF, number(28, 2) & 0x3FFF)
        default: nil
        }
    }
    /// A JPEG is a list of segments; the one of the frame has the size, and one before it says whether the camera was held on its side.
    private static func jpegSize(_ bytes: UnsafeRawBufferPointer) -> (Int, Int, turn: Int)? {
        var at = 2, turn = 1
        func number(_ at: Int) -> Int { Int(bytes[at]) << 8 | Int(bytes[at + 1]) }
        while at + 9 <= bytes.count, bytes[at] == 0xFF {
            let kind = bytes[at + 1]
            switch kind {
            // Any number of these may stand before a segment.
            case 0xFF: at += 1
            // These have no length.
            case 0x01, 0xD0...0xD8: at += 2
            case 0xC0...0xCF where ![0xC4, 0xC8, 0xCC].contains(kind): return turn > 4 ? (number(at + 5), number(at + 7), turn) : (number(at + 7), number(at + 5), turn)
            // The picture itself, or the end: too late for its size.
            case 0xD9, 0xDA: return nil
            default:
                let end = at + 2 + number(at + 2)
                if kind == 0xE1, end <= bytes.count, at + 4 < end { turn = Self.turn(UnsafeRawBufferPointer(rebasing: bytes[(at + 4)..<end])) }
                at = end
            }
        }
        return nil
    }
    /// How the camera was held that took a JPEG, as Exif counts it: 1 upright, from 5 on on its side.
    static func turn(of data: Data) -> Int { data.starts(with: [0xFF, 0xD8]) ? data.withUnsafeBytes(jpegSize)?.turn ?? 1 : 1 }
    /// What the segment of the camera says: a table, whose entry 0x0112 is that.
    private static func turn(_ bytes: UnsafeRawBufferPointer) -> Int {
        guard bytes.count >= 16, bytes.starts(with: [0x45, 0x78, 0x69, 0x66, 0, 0]) else { return 1 }
        let isLittle = bytes[6] == 0x49
        func number(_ at: Int, _ count: Int) -> Int? {
            guard at >= 0, at + count <= bytes.count else { return nil }
            return (0..<count).reduce(0) { $0 << 8 | Int(bytes[at + (isLittle ? count - 1 - $1 : $1)]) }
        }
        // More than a segment can hold is no place in it.
        guard let table = number(12, 2).flatMap({ high in number(10, 2).map { isLittle ? (high, $0) : ($0, high) } }), table.0 == 0, let count = number(6 + table.1, 2) else { return 1 }
        for entry in 0..<count {
            let at = 8 + table.1 + entry * 12
            guard let tag = number(at, 2) else { return 1 }
            if tag == 0x0112 { return number(at + 8, 2).flatMap { (1...8).contains($0) ? $0 : nil } ?? 1 }
        }
        return 1
    }
}
