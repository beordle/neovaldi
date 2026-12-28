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

public final class CGImage: @unchecked Sendable {
    public let width, height: Int
    let steps: [CGContext.Step]
    init(width: Int, height: Int, _ steps: [CGContext.Step]) {
        self.width = width
        self.height = height
        self.steps = steps
    }

    /// `{"width", "height", "steps"}`; a step is `["fill", css, x, y, w, h]`, `["lines", css, width, [[x, y, …], …]]`
    /// or `["text", css, weight, size, x, y, text]`.
    public var _json: String {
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
