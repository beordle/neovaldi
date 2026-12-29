import Foundation

nonisolated public struct Path: Shape, Equatable {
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
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) { addRoundedRect(in: rect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius)) }
    public init(ellipseIn rect: CGRect) { addEllipse(in: rect) }
    public init(_ callback: (inout Path) -> Void) { callback(&self) }
    public var isEmpty: Bool { segments.isEmpty }
    nonisolated public func path(in rect: CGRect) -> Path { self }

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
    public mutating func addRoundedRect(in rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous) { segments.append(.roundedRect(rect, cornerSize)) }
    public mutating func addEllipse(in rect: CGRect) { segments.append(.roundedRect(rect, CGSize(width: rect.width / 2, height: rect.height / 2))) }
    public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool) {
        // `clockwise` is meant in coordinates whose y goes up, so on the screen it turns the other way.
        var sweep = endAngle.radians - startAngle.radians
        let turn = 2 * Double.pi
        if clockwise { while sweep > 0 { sweep -= turn } } else { while sweep < 0 { sweep += turn } }
        segments.append(.arc(center: center, radius: radius, start: startAngle.radians, sweep: sweep))
    }

    /// Around the corner at `tangent1End`, from the way that comes there to the one to `tangent2End`.
    public mutating func addArc(tangent1End corner: CGPoint, tangent2End end: CGPoint, radius: CGFloat) {
        guard let start = currentPoint else { return move(to: corner) }
        let a = CGPoint(x: start.x - corner.x, y: start.y - corner.y), b = CGPoint(x: end.x - corner.x, y: end.y - corner.y)
        let lengthA = hypot(a.x, a.y), lengthB = hypot(b.x, b.y), cross = a.x * b.y - a.y * b.x
        guard radius > 0, lengthA > 0, lengthB > 0, abs(cross) > 1e-6 * lengthA * lengthB else { return addLine(to: corner) }
        let half = atan2(abs(cross), a.x * b.x + a.y * b.y) / 2, reach = radius / tan(half)
        let from = CGPoint(x: corner.x + a.x / lengthA * reach, y: corner.y + a.y / lengthA * reach)
        let to = CGPoint(x: corner.x + b.x / lengthB * reach, y: corner.y + b.y / lengthB * reach)
        addLine(to: from)
        // One cubic for a turn of up to half a circle: exact to a thousandth for a right angle, which a corner mostly is.
        let turn = CGFloat.pi - 2 * half, steps = max(1, Int((turn / (.pi / 2)).rounded(.up)))
        let towards = CGPoint(x: a.x / lengthA + b.x / lengthB, y: a.y / lengthA + b.y / lengthB), length = hypot(towards.x, towards.y)
        let center = CGPoint(x: corner.x + towards.x / length * radius / sin(half), y: corner.y + towards.y / length * radius / sin(half))
        let first = atan2(from.y - center.y, from.x - center.x)
        Self.curves(center, CGSize(width: radius, height: radius), first, cross > 0 ? -turn : turn, steps).forEach { segments.append(.element($0)) }
        // Where it ends exactly, whatever the rounding.
        if case .element(.curve(_, let one, let two))? = segments.last { segments[segments.count - 1] = .element(.curve(to: to, control1: one, control2: two)) }
    }
    public mutating func addPath(_ path: Path) { segments.append(contentsOf: path.segments) }

    /// An arc of an ellipse, from where it starts, as cubics.
    private static func curves(_ center: CGPoint, _ radius: CGSize, _ start: CGFloat, _ sweep: CGFloat, _ count: Int) -> [Element] {
        let step = sweep / CGFloat(count), handle = 4 / 3 * tan(step / 4)
        func at(_ angle: CGFloat, _ along: CGFloat = 0) -> CGPoint {
            CGPoint(x: center.x + radius.width * (cos(angle) - along * sin(angle)), y: center.y + radius.height * (sin(angle) + along * cos(angle)))
        }
        return (0..<count).map { index in
            let from = start + CGFloat(index) * step
            return .curve(to: at(from + step), control1: at(from, handle), control2: at(from + step, -handle))
        }
    }

    /// All of it as lines and curves.
    var elements: [Element] {
        var elements: [Element] = []
        for segment in segments {
            switch segment {
            case .element(let element): elements.append(element)
            case .roundedRect(let r, let corner):
                let x = min(max(corner.width, 0), r.width / 2), y = min(max(corner.height, 0), r.height / 2)
                elements.append(.move(to: CGPoint(x: r.minX + x, y: r.minY)))
                let corners = [CGPoint(x: r.maxX - x, y: r.minY + y), CGPoint(x: r.maxX - x, y: r.maxY - y), CGPoint(x: r.minX + x, y: r.maxY - y), CGPoint(x: r.minX + x, y: r.minY + y)]
                for (index, center) in corners.enumerated() {
                    let start = CGFloat(index - 1) * .pi / 2
                    elements.append(.line(to: CGPoint(x: center.x + x * cos(start), y: center.y + y * sin(start))))
                    if x > 0, y > 0 { elements += Self.curves(center, CGSize(width: x, height: y), start, .pi / 2, 1) }
                }
                elements.append(.closeSubpath)
            case .arc(let center, let radius, let start, let sweep):
                let begin = CGPoint(x: center.x + radius * CGFloat(cos(start)), y: center.y + radius * CGFloat(sin(start)))
                elements.append(elements.isEmpty || elements.last == .closeSubpath ? .move(to: begin) : .line(to: begin))
                elements += Self.curves(center, CGSize(width: radius, height: radius), CGFloat(start), CGFloat(sweep), max(1, Int((abs(sweep) / (.pi / 2)).rounded(.up))))
            }
        }
        return elements
    }
    public func forEach(_ body: (Element) -> Void) { elements.forEach(body) }
    /// Where the next line starts.
    /// The smallest box around what it draws; the handles of a curve may lie beside it.
    public var boundingRect: CGRect {
        var points: [CGPoint] = [], last = CGPoint.zero
        // Where a curve turns back along one axis: the zeros of its derivative.
        func turns(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> [CGFloat] {
            let p = -a + 3 * b - 3 * c + d, q = 2 * (a - 2 * b + c), r = b - a
            if abs(p) < 1e-12 { return abs(q) < 1e-12 ? [] : [-r / q] }
            let root = q * q - 4 * p * r
            return root < 0 ? [] : [(-q + root.squareRoot()) / (2 * p), (-q - root.squareRoot()) / (2 * p)]
        }
        for element in elements {
            switch element {
            case .move(let to), .line(let to):
                points.append(to)
                last = to
            case .quadCurve(let to, let control):
                func at(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat) -> CGFloat { (1 - t) * (1 - t) * a + 2 * t * (1 - t) * b + t * t * c }
                let ts = [(last.x - control.x) / (last.x - 2 * control.x + to.x), (last.y - control.y) / (last.y - 2 * control.y + to.y)]
                for t in ts where t > 0 && t < 1 { points.append(CGPoint(x: at(t, last.x, control.x, to.x), y: at(t, last.y, control.y, to.y))) }
                points.append(to)
                last = to
            case .curve(let to, let one, let two):
                func at(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
                    let u = 1 - t
                    return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
                }
                for t in turns(last.x, one.x, two.x, to.x) + turns(last.y, one.y, two.y, to.y) where t > 0 && t < 1 {
                    points.append(CGPoint(x: at(t, last.x, one.x, two.x, to.x), y: at(t, last.y, one.y, two.y, to.y)))
                }
                points.append(to)
                last = to
            case .closeSubpath: break
            }
        }
        guard let left = points.map(\.x).min(), let right = points.map(\.x).max(), let top = points.map(\.y).min(), let bottom = points.map(\.y).max() else { return .null }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    public var currentPoint: CGPoint? {
        var start: CGPoint?, current: CGPoint?
        for element in elements {
            switch element {
            case .move(let to): (start, current) = (to, to)
            case .line(let to), .quadCurve(let to, _), .curve(let to, _, _): current = to
            case .closeSubpath: current = start
            }
        }
        return current
    }
    func mapped(_ move: (CGPoint) -> CGPoint) -> Path {
        var path = Path()
        path.segments = elements.map { element in
            switch element {
            case .move(let to): .element(.move(to: move(to)))
            case .line(let to): .element(.line(to: move(to)))
            case .quadCurve(let to, let control): .element(.quadCurve(to: move(to), control: move(control)))
            case .curve(let to, let one, let two): .element(.curve(to: move(to), control1: move(one), control2: move(two)))
            case .closeSubpath: .element(.closeSubpath)
            }
        }
        return path
    }

    /// Its lines, with curves in steps too short to see.
    fileprivate var lines: [[CGPoint]] {
        var lines: [[CGPoint]] = [], line: [CGPoint] = []
        func close() { if line.count > 1 { lines.append(line) }; line = [] }
        for element in elements {
            func curve(_ to: CGPoint, _ one: CGPoint, _ two: CGPoint) {
                let from = line.last ?? to
                let length = hypot(one.x - from.x, one.y - from.y) + hypot(two.x - one.x, two.y - one.y) + hypot(to.x - two.x, to.y - two.y)
                let steps = min(max(Int(length / 2), 4), 64)
                for step in 1...steps {
                    let t = CGFloat(step) / CGFloat(steps), s = 1 - t
                    func at(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat { s * s * s * a + 3 * s * s * t * b + 3 * s * t * t * c + t * t * t * d }
                    line.append(CGPoint(x: at(from.x, one.x, two.x, to.x), y: at(from.y, one.y, two.y, to.y)))
                }
            }
            switch element {
            case .move(let to): close(); line = [to]
            case .line(let to): line.append(to)
            case .quadCurve(let to, let control):
                let from = line.last ?? to
                func third(_ end: CGPoint) -> CGPoint { CGPoint(x: end.x + (control.x - end.x) * 2 / 3, y: end.y + (control.y - end.y) * 2 / 3) }
                curve(to, third(from), third(to))
            case .curve(let to, let one, let two): curve(to, one, two)
            case .closeSubpath:
                let first = line.first
                if let first { line.append(first) }
                close()
                if let first { line = [first] }
            }
        }
        close()
        return lines
    }
    /// The box around it.
    var extent: CGRect? {
        let points = lines.joined()
        guard let first = points.first else { return nil }
        let (left, right) = points.reduce((first.x, first.x)) { (min($0.0, $1.x), max($0.1, $1.x)) }
        let (top, bottom) = points.reduce((first.y, first.y)) { (min($0.0, $1.y), max($0.1, $1.y)) }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
    /// Whether a point is inside: by how often its contours go round it.
    func covers(_ point: CGPoint, isEvenOdd: Bool = false) -> Bool {
        var turns = 0, crossings = 0
        for line in lines {
            for (from, to) in zip(line, line.dropFirst() + line.prefix(1)) where (from.y <= point.y) != (to.y <= point.y) {
                guard point.x < from.x + (point.y - from.y) * (to.x - from.x) / (to.y - from.y) else { continue }
                crossings += 1
                turns += to.y > from.y ? 1 : -1
            }
        }
        return isEvenOdd ? crossings % 2 == 1 : turns != 0
    }
    /// The dashes of a line along it. The engine ends each line round, so one that ends flat is drawn that much shorter.
    func dashed(_ stroke: StrokeStyle) -> Path {
        let total = stroke.dash.reduce(0, +)
        guard total > 0, stroke.dash.allSatisfy({ $0 >= 0 }) else { return self }
        // An odd number of lengths takes turns: what is a dash the first time is a gap the next.
        let lengths = stroke.dash.count % 2 == 0 ? stroke.dash : stroke.dash + stroke.dash
        var path = Path()
        for line in lines {
            var phase = stroke.dashPhase.truncatingRemainder(dividingBy: lengths.reduce(0, +)), index = 0
            if phase < 0 { phase += lengths.reduce(0, +) }
            while phase >= lengths[index] { phase -= lengths[index]; index = (index + 1) % lengths.count }
            var dash: [CGPoint] = index % 2 == 0 ? [line[0]] : [], left = lengths[index] - phase
            func finish() {
                let ends = stroke.lineCap == .butt ? Self.shortened(dash, by: stroke.lineWidth / 2) : dash
                path.addLines(ends)
                dash = []
            }
            for (from, to) in zip(line, line.dropFirst()) {
                let length = hypot(to.x - from.x, to.y - from.y)
                var done: CGFloat = 0
                while length - done > left {
                    done += left
                    let point = CGPoint(x: from.x + (to.x - from.x) * done / length, y: from.y + (to.y - from.y) * done / length)
                    if index % 2 == 0 { dash.append(point); finish() } else { dash = [point] }
                    index = (index + 1) % lengths.count
                    left = lengths[index]
                    // A length of nothing takes its turn all the same.
                    if left == 0 { index = (index + 1) % lengths.count; left = lengths[index]; if index % 2 == 0 { dash = [point] } else { finish() } }
                }
                left -= length - done
                if index % 2 == 0 { dash.append(to) }
            }
            if index % 2 == 0 { finish() }
        }
        return path
    }
    private static func shortened(_ line: [CGPoint], by amount: CGFloat) -> [CGPoint] {
        func cut(_ line: [CGPoint]) -> [CGPoint] {
            var left = amount
            for (index, (from, to)) in zip(line, line.dropFirst()).enumerated() {
                let length = hypot(to.x - from.x, to.y - from.y)
                if length > left { return [CGPoint(x: from.x + (to.x - from.x) * left / length, y: from.y + (to.y - from.y) * left / length)] + line[(index + 1)...] }
                left -= length
            }
            return []
        }
        let length = zip(line, line.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        guard length > 2 * amount + 0.1 else {
            // Shorter than it is wide: a dot in its middle.
            guard let first = line.first, let last = line.last else { return line }
            let middle = CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2)
            return [middle, CGPoint(x: middle.x + 0.1, y: middle.y)]
        }
        return cut(cut(line).reversed()).reversed()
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
    /// How long the dashes and the gaps between them are, in turn; none for one line.
    public var dash: [CGFloat]
    public var dashPhase: CGFloat
    public var miterLimit: CGFloat
    public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {
        self.miterLimit = miterLimit
        self.dash = dash
        self.dashPhase = dashPhase
        self.lineWidth = lineWidth
        self.lineCap = lineCap
        self.lineJoin = lineJoin
    }
}
public struct FillStyle: Equatable, Sendable {
    /// Whether only what lies in an odd number of its contours is inside, so that one in another is a hole.
    public var isEOFilled: Bool
    public var isAntialiased: Bool
    public init(eoFill: Bool = false, antialiased: Bool = true) {
        isEOFilled = eoFill
        isAntialiased = antialiased
    }
}

nonisolated public protocol Shape: View, Animatable, Sendable {
    nonisolated func path(in rect: CGRect) -> Path
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize
}
extension Shape {
    nonisolated public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    nonisolated public func fill<S: ShapeStyle>(_ content: S = .foreground, style: FillStyle = FillStyle()) -> some View {
        _ShapeView(shape: self, style: content, isEvenOdd: style.isEOFilled)
    }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View {
        _ShapeView(shape: self, style: content, stroke: StrokeStyle(lineWidth: lineWidth))
    }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> some View {
        _ShapeView(shape: self, style: content, stroke: style)
    }
    nonisolated public func stroke(style: StrokeStyle) -> some Shape { _StrokedShape(shape: self, stroke: style) }
    nonisolated public func stroke(lineWidth: CGFloat = 1) -> some Shape { stroke(style: StrokeStyle(lineWidth: lineWidth)) }
    nonisolated public func trim(from startFraction: CGFloat = 0, to endFraction: CGFloat = 1) -> some Shape { _TrimmedShape(shape: self, start: startFraction, end: endFraction) }
    nonisolated public func rotation(_ angle: Angle, anchor: UnitPoint = .center) -> some Shape { _RotatedShape(shape: self, angle: angle, anchor: anchor) }
}
/// What a shape says about how its path is drawn.
private protocol DrawnShape {
    var trim: (start: CGFloat, end: CGFloat)? { get }
    var stroke: StrokeStyle? { get }
    /// Whether its path stays as it is, whatever its own data are.
    var keepsPath: Bool { get }
}
extension Shape {
    fileprivate var keepsPath: Bool { (self as? any DrawnShape)?.keepsPath ?? (AnimatableData.self == EmptyAnimatableData.self) }
}
extension _ShapeView: MovedByAttributes {
    /// The radius of a box, and the width and the ends of a line, are attributes that the engine moves.
    var isMovedByAttributes: Bool {
        let line = stroke ?? (shape as? any DrawnShape)?.stroke
        if let line { return line.dash.isEmpty && shape.keepsPath }
        return shape is RoundedRectangle
    }
}
struct _TrimmedShape<S: Shape>: Shape, DrawnShape {
    var shape: S
    var start, end: CGFloat
    var trim: (start: CGFloat, end: CGFloat)? { (start, end) }
    var stroke: StrokeStyle? { (shape as? any DrawnShape)?.stroke }
    var keepsPath: Bool { shape.keepsPath }
    nonisolated func path(in rect: CGRect) -> Path { shape.path(in: rect) }
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
}
struct _StrokedShape<S: Shape>: Shape, DrawnShape {
    var shape: S
    var stroke: StrokeStyle?
    var trim: (start: CGFloat, end: CGFloat)? { (shape as? any DrawnShape)?.trim }
    var keepsPath: Bool { shape.keepsPath }
    nonisolated func path(in rect: CGRect) -> Path { shape.path(in: rect) }
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
}
struct _RotatedShape<S: Shape>: Shape, DrawnShape {
    var shape: S
    var angle: Angle
    var anchor: UnitPoint
    var trim: (start: CGFloat, end: CGFloat)? { (shape as? any DrawnShape)?.trim }
    var stroke: StrokeStyle? { (shape as? any DrawnShape)?.stroke }
    var keepsPath: Bool { false }
    nonisolated func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.minX + anchor.x * rect.width, y: rect.minY + anchor.y * rect.height)
        let sine = CGFloat(sin(angle.radians)), cosine = CGFloat(cos(angle.radians))
        return shape.path(in: rect).mapped { point in
            let x = point.x - center.x, y = point.y - center.y
            return CGPoint(x: center.x + x * cosine - y * sine, y: center.y + x * sine + y * cosine)
        }
    }
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
}

public struct _ShapeView<S: Shape, Style: ShapeStyle>: View {
    var shape: S
    let style: Style
    let stroke: StrokeStyle?
    let isEvenOdd: Bool
    nonisolated init(shape: S, style: Style, stroke: StrokeStyle? = nil, isEvenOdd: Bool = false) {
        self.shape = shape
        self.style = style
        self.stroke = stroke
        self.isEvenOdd = isEvenOdd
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
        let view = node.view, shape = view.shape as? any DrawnShape
        draw(view.shape.path(in: CGRect(origin: .zero, size: frame.size)), view.style._resolve(in: node.environment).paint, frame, &pass,
             stroke: view.stroke ?? shape?.stroke, trim: shape?.trim, isEvenOdd: view.isEvenOdd)
    }
}
extension LayoutItem {
    /// Puts a path into a frame, whose corner is its origin.
    final func draw(_ path: Path, _ paint: Paint, _ frame: CGRect, _ pass: inout RenderPass, purpose: String = "", stroke: StrokeStyle? = nil,
                    trim: (start: CGFloat, end: CGFloat)? = nil, isEvenOdd: Bool = false) {
        // A box is a view: it is the cheapest for the engine, and its size animates as a frame does.
        if stroke == nil, let radius = path.boxRadius(frame.size) {
            let corners = cornerAttributes(radius)
            if case .glass(let glass) = paint {
                pass.add(elementID("glass" + purpose), "LiquidGlassView", frame, glass.attributes.merging(corners) { a, _ in a })
            } else {
                pass.add(elementID("view" + purpose), "view", frame, ["background": .string(paint.css)].merging(corners) { a, _ in a })
            }
            return
        }
        var attributes: [String: AttributeValue] = [:]
        if let stroke {
            attributes["path"] = .numbers((stroke.dash.isEmpty ? path : path.dashed(stroke)).numbers(frame.size))
            attributes["strokeColor"] = .string(paint.color.css)
            attributes["strokeWidth"] = .number(Double(stroke.lineWidth))
            attributes["strokeCap"] = .string(["butt", "round", "square"][Int(stroke.lineCap.rawValue)])
            attributes["strokeJoin"] = .string(["miter", "round", "bevel"][Int(stroke.lineJoin.rawValue)])
            if let trim {
                attributes["strokeStart"] = .number(Double(trim.start))
                attributes["strokeEnd"] = .number(Double(trim.end))
            }
        } else {
            attributes["path"] = .numbers(path.numbers(frame.size))
            if case .gradient = paint { attributes["fillGradient"] = .string(paint.css) } else { attributes["fillColor"] = .string(paint.color.css) }
            if isEvenOdd { attributes["fillRule"] = .string("evenodd") }
        }
        pass.add(elementID("shape" + purpose), "shape", frame, attributes)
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
    var shape: S
    var amount: CGFloat
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
    nonisolated func path(in rect: CGRect) -> Path {
        // No further than to its middle.
        let amount = min(amount, min(rect.width, rect.height) / 2)
        return shape._cornersInset(by: amount).path(in: rect.insetBy(dx: amount, dy: amount))
    }
}

public enum RoundedCornerStyle: Sendable { case circular, continuous }
public struct Rectangle: InsettableShape {
    nonisolated public init() {}
    nonisolated public func path(in rect: CGRect) -> Path { Path(rect) }
}
public struct RoundedRectangle: InsettableShape {
    public var cornerSize: CGSize
    nonisolated public init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) { self.cornerSize = cornerSize }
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
