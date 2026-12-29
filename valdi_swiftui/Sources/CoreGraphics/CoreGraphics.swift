@_exported import Foundation

public enum CGLineCap: Int32, Sendable { case butt, round, square }
public enum CGLineJoin: Int32, Sendable { case miter, round, bevel }

/// A color in sRGB.
public final class CGColor: Equatable, @unchecked Sendable {
    private let channels: [CGFloat]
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
    private var fillColor = CGColor(red: 0, green: 0, blue: 0, alpha: 1), strokeColor = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
    private var lineWidth: CGFloat = 1
    private var path: [[CGPoint]] = []

    enum Step {
        case fill(CGRect, CGColor)
        case lines([[CGPoint]], CGColor, width: CGFloat)
        case text(String, CGPoint, CGColor, size: CGFloat, weight: Int)
    }

    /// For a picture of this size, with the origin at the top.
    public init(_pictureOf size: CGSize) { self.size = size }

    public func setFillColor(_ color: CGColor) { fillColor = color }
    public func setStrokeColor(_ color: CGColor) { strokeColor = color }
    public func setLineWidth(_ width: CGFloat) { lineWidth = width }
    public func fill(_ rect: CGRect) { steps.append(.fill(rect, fillColor)) }
    public func stroke(_ rect: CGRect) {
        let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
        steps.append(.lines([corners + corners.prefix(2)], strokeColor, width: lineWidth))
    }
    public func move(to point: CGPoint) { path.append([point]) }
    public func addLine(to point: CGPoint) {
        guard !path.isEmpty else { return }
        path[path.count - 1].append(point)
    }
    public func strokePath() {
        steps.append(.lines(path, strokeColor, width: lineWidth))
        path = []
    }
    /// `point` is the top left of the text.
    public func _drawText(_ text: String, at point: CGPoint, _ color: CGColor, size: CGFloat, weight: Int) {
        steps.append(.text(text, point, color, size: size, weight: weight))
    }

    public func makeImage() -> CGImage? { CGImage(width: Int(size.width), height: Int(size.height), steps) }
}

/// A picture: the steps that draw it, the file it is in, or one that the host holds. Its pixels are nowhere here.
public final class CGImage: @unchecked Sendable {
    public let width, height: Int
    private let content: Content
    private enum Content { case steps([CGContext.Step]), file(Data), held(_HeldPicture) }
    private init(_ width: Int, _ height: Int, _ content: Content) {
        self.width = width
        self.height = height
        self.content = content
    }
    convenience init(width: Int, height: Int, _ steps: [CGContext.Step]) { self.init(width, height, .steps(steps)) }
    /// The picture in a JPEG or PNG file, which is decoded when it is shown. Nil if it is neither.
    public convenience init?(_file data: Data) {
        guard let size = PictureFile.size(of: data) else { return nil }
        self.init(size.width, size.height, .file(data))
    }
    public convenience init(_held picture: _HeldPicture, width: Int, height: Int) { self.init(width, height, .held(picture)) }

    /// What the host is handed to show it.
    public enum _Source { case steps(json: String), file(Data), held(UInt32) }
    public var _source: _Source {
        switch content {
        case .steps(let steps): .steps(json: json(steps))
        case .file(let data): .file(data)
        case .held(let picture): .held(picture.number)
        }
    }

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
        let bytes = [UInt8](data.prefix(24))
        let size: (Int, Int)?
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), bytes.count == 24 {
            func number(_ at: Int) -> Int? { Int(exactly: bytes[at..<at + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }) }
            size = number(16).flatMap { width in number(20).map { (width, $0) } }
        } else if bytes.starts(with: [0xFF, 0xD8]) { size = data.withUnsafeBytes(jpegSize) } else { size = nil }
        guard let size, size.0 > 0, size.1 > 0 else { return nil }
        return size
    }
    /// A JPEG is a list of segments; the one of the frame has the size.
    private static func jpegSize(_ bytes: UnsafeRawBufferPointer) -> (Int, Int)? {
        var at = 2
        func number(_ at: Int) -> Int { Int(bytes[at]) << 8 | Int(bytes[at + 1]) }
        while at + 9 <= bytes.count, bytes[at] == 0xFF {
            let kind = bytes[at + 1]
            switch kind {
            // Any number of these may stand before a segment.
            case 0xFF: at += 1
            // These have no length.
            case 0x01, 0xD0...0xD8: at += 2
            case 0xC0...0xCF where ![0xC4, 0xC8, 0xCC].contains(kind): return (number(at + 7), number(at + 5))
            // The picture itself, or the end: too late for its size.
            case 0xD9, 0xDA: return nil
            default: at += 2 + number(at + 2)
            }
        }
        return nil
    }
}
