import Foundation

public struct Path: Equatable, Sendable {
    public enum Element: Equatable, Sendable {
        case move(to: CGPoint), line(to: CGPoint), quadCurve(to: CGPoint, control: CGPoint)
        case curve(to: CGPoint, control1: CGPoint, control2: CGPoint), closeSubpath
    }
    enum Segment: Equatable, Sendable {
        case element(Element)
        case roundedRect(CGRect, CGSize)
        case arc(center: CGPoint, radius: CGFloat, start: Double, sweep: Double)
    }
    private(set) var segments: [Segment] = []

    public init() {}
    public init(_ rect: CGRect) { addRect(rect) }
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat) { addRoundedRect(in: rect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius)) }
    public init(ellipseIn rect: CGRect) { addEllipse(in: rect) }
    public init(_ callback: (inout Path) -> Void) { callback(&self) }
    public var isEmpty: Bool { segments.isEmpty }

    public mutating func move(to point: CGPoint) { segments.append(.element(.move(to: point))) }
    public mutating func addLine(to point: CGPoint) { segments.append(.element(.line(to: point))) }
    public mutating func addLines(_ lines: [CGPoint]) {
        guard let first = lines.first else { return }
        move(to: first)
        lines.dropFirst().forEach { addLine(to: $0) }
    }
    public mutating func addQuadCurve(to point: CGPoint, control: CGPoint) { segments.append(.element(.quadCurve(to: point, control: control))) }
    public mutating func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        segments.append(.element(.curve(to: point, control1: control1, control2: control2)))
    }
    public mutating func closeSubpath() { segments.append(.element(.closeSubpath)) }
    public mutating func addRect(_ rect: CGRect) { segments.append(.roundedRect(rect, .zero)) }
    public mutating func addRoundedRect(in rect: CGRect, cornerSize: CGSize) { segments.append(.roundedRect(rect, cornerSize)) }
    public mutating func addEllipse(in rect: CGRect) { segments.append(.roundedRect(rect, CGSize(width: rect.width / 2, height: rect.height / 2))) }
    public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool) {
        // `clockwise` is meant in coordinates whose y goes up, so on the screen it turns the other way.
        var sweep = endAngle.radians - startAngle.radians
        let turn = 2 * Double.pi
        if clockwise { while sweep > 0 { sweep -= turn } } else { while sweep < 0 { sweep += turn } }
        segments.append(.arc(center: center, radius: radius, start: startAngle.radians, sweep: sweep))
    }

    /// The numbers of the engine's `GeometricPath`, for an element of this size.
    func numbers(_ size: CGSize) -> [Double] {
        var numbers: [Double] = [Double(size.width), Double(size.height), 1]
        func add(_ kind: Double, _ values: CGFloat...) { numbers.append(kind); numbers.append(contentsOf: values.map(Double.init)) }
        for segment in segments {
            switch segment {
            case .element(.move(let p)): add(1, p.x, p.y)
            case .element(.line(let p)): add(2, p.x, p.y)
            case .element(.quadCurve(let p, let c)): add(3, c.x, c.y, p.x, p.y)
            case .element(.curve(let p, let a, let b)): add(4, a.x, a.y, b.x, b.y, p.x, p.y)
            case .roundedRect(let r, let corner): add(5, r.minX, r.minY, r.width, r.height, corner.width, corner.height)
            case .arc(let center, let radius, let start, let sweep): add(6, center.x, center.y, radius, CGFloat(start), CGFloat(sweep))
            case .element(.closeSubpath): add(7)
            }
        }
        return numbers
    }
    /// The corner radius, when this is no more than a box with round corners that fills `size`.
    func boxRadius(_ size: CGSize) -> CGFloat? {
        guard segments.count == 1, case .roundedRect(let rect, let corner) = segments[0],
              rect == CGRect(origin: .zero, size: size), corner.width == corner.height else { return nil }
        return min(corner.width, min(size.width, size.height) / 2)
    }
}

public struct Angle: Hashable, Comparable, Sendable {
    public var radians: Double
    public var degrees: Double { get { radians * 180 / .pi } set { radians = newValue * .pi / 180 } }
    public init() { radians = 0 }
    public init(radians: Double) { self.radians = radians }
    public init(degrees: Double) { radians = degrees * .pi / 180 }
    public static func radians(_ radians: Double) -> Angle { Angle(radians: radians) }
    public static func degrees(_ degrees: Double) -> Angle { Angle(degrees: degrees) }
    public static let zero = Angle()
    public static func < (a: Angle, b: Angle) -> Bool { a.radians < b.radians }
}

public struct StrokeStyle: Equatable, Sendable {
    public var lineWidth: CGFloat
    public var lineCap: CGLineCap
    public var lineJoin: CGLineJoin
    public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter) {
        self.lineWidth = lineWidth
        self.lineCap = lineCap
        self.lineJoin = lineJoin
    }
}
public enum CGLineCap: Int32, Sendable { case butt, round, square }
public enum CGLineJoin: Int32, Sendable { case miter, round, bevel }

public protocol Shape: View, Sendable {
    nonisolated func path(in rect: CGRect) -> Path
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize
}
extension Shape {
    nonisolated public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle(), stroke: nil) }
    nonisolated public func fill<S: ShapeStyle>(_ content: S) -> some View { _ShapeView(shape: self, style: content, stroke: nil) }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1) -> some View {
        _ShapeView(shape: self, style: content, stroke: StrokeStyle(lineWidth: lineWidth))
    }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle) -> some View { _ShapeView(shape: self, style: content, stroke: style) }
    nonisolated public func trim(from start: CGFloat = 0, to end: CGFloat = 1) -> _TrimmedShape<Self> { _TrimmedShape(shape: self, start: start, end: end) }
}
public struct _TrimmedShape<S: Shape>: Shape {
    let shape: S
    let start, end: CGFloat
    nonisolated public func path(in rect: CGRect) -> Path { shape.path(in: rect) }
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle(), stroke: nil) }
}
private protocol Trimmed { var start: CGFloat { get }; var end: CGFloat { get } }
extension _TrimmedShape: Trimmed {}

public struct _ShapeView<S: Shape, Style: ShapeStyle>: View {
    let shape: S
    nonisolated(unsafe) let style: Style
    let stroke: StrokeStyle?
    nonisolated init(shape: S, style: Style, stroke: StrokeStyle?) {
        self.shape = shape
        self.style = style
        self.stroke = stroke
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { ShapeItem($0) } }
}

@MainActor private final class ShapeItem<S: Shape, Style: ShapeStyle>: LayoutItem {
    private unowned let node: LeafNode<_ShapeView<S, Style>>
    init(_ node: LeafNode<_ShapeView<S, Style>>) {
        self.node = node
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { node.view.shape.sizeThatFits(proposal) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let view = node.view
        let paint = view.style._resolve(in: node.environment).paint
        let path = view.shape.path(in: CGRect(origin: .zero, size: frame.size))
        // A box is a view: it is the cheapest for the engine, and its size animates as a frame does.
        if view.stroke == nil, let radius = path.boxRadius(frame.size) {
            pass.add(elementID("view"), "view", frame, ["background": .string(paint.css)].merging(cornerAttributes(radius, frame.size)) { a, _ in a })
            return
        }
        var attributes: [String: AttributeValue] = ["path": .numbers(path.numbers(frame.size))]
        if let stroke = view.stroke {
            attributes["strokeColor"] = .string(paint.color.css)
            attributes["strokeWidth"] = .number(Double(stroke.lineWidth))
            attributes["strokeCap"] = .string(["butt", "round", "square"][Int(stroke.lineCap.rawValue)])
            attributes["strokeJoin"] = .string(["miter", "round", "bevel"][Int(stroke.lineJoin.rawValue)])
            if let trim = view.shape as? any Trimmed {
                attributes["strokeStart"] = .number(Double(trim.start))
                attributes["strokeEnd"] = .number(Double(trim.end))
            }
        } else if case .gradient = paint {
            attributes["fillGradient"] = .string(paint.css)
        } else {
            attributes["fillColor"] = .string(paint.css)
        }
        pass.add(elementID("shape"), "shape", frame, attributes)
    }
}

/// A shape whose line can lie wholly inside its frame.
public protocol InsettableShape: Shape { nonisolated func _cornersInset(by amount: CGFloat) -> Self }
extension InsettableShape {
    nonisolated public func _cornersInset(by amount: CGFloat) -> Self { self }
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View {
        strokeBorder(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> some View {
        inset(by: style.lineWidth / 2).stroke(content, style: style)
    }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { _InsetShape(shape: self, amount: amount) }
}
struct _InsetShape<S: InsettableShape>: InsettableShape {
    let shape: S
    let amount: CGFloat
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
    nonisolated func path(in rect: CGRect) -> Path {
        // No further than to its middle.
        let amount = min(amount, min(rect.width, rect.height) / 2)
        return shape._cornersInset(by: amount).path(in: rect.insetBy(dx: amount, dy: amount))
    }
    var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle(), stroke: nil) }
}

public enum RoundedCornerStyle: Sendable { case circular, continuous }
public struct Rectangle: InsettableShape {
    nonisolated public init() {}
    nonisolated public func path(in rect: CGRect) -> Path { Path(rect) }
}
public struct RoundedRectangle: InsettableShape {
    public var cornerSize: CGSize
    nonisolated public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) { cornerSize = CGSize(width: cornerRadius, height: cornerRadius) }
    nonisolated public func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRoundedRect(in: rect, cornerSize: cornerSize)
        return path
    }
    nonisolated public func _cornersInset(by amount: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: max(cornerSize.width - amount, 0)) }
}
public struct Capsule: InsettableShape {
    nonisolated public init(style: RoundedCornerStyle = .continuous) {}
    nonisolated public func path(in rect: CGRect) -> Path { Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2) }
}
public struct Ellipse: InsettableShape {
    nonisolated public init() {}
    nonisolated public func path(in rect: CGRect) -> Path { Path(ellipseIn: rect) }
}
public struct Circle: InsettableShape {
    nonisolated public init() {}
    nonisolated public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let size = proposal.replacingUnspecifiedDimensions()
        let side = min(size.width, size.height)
        return CGSize(width: side, height: side)
    }
    nonisolated public func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        return Path(ellipseIn: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side))
    }
}
extension Shape where Self == Rectangle { public static var rect: Rectangle { Rectangle() } }
extension Shape where Self == Capsule { public static var capsule: Capsule { Capsule() } }
extension Shape where Self == Circle { public static var circle: Circle { Circle() } }
extension Shape where Self == RoundedRectangle { public static func rect(cornerRadius: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius) } }
