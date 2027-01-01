import Foundation

nonisolated public struct Path: Equatable, LosslessStringConvertible, Sendable {
    @frozen public enum Element: Equatable, Sendable {
        case move(to: CGPoint), line(to: CGPoint), quadCurve(to: CGPoint, control: CGPoint)
        case curve(to: CGPoint, control1: CGPoint, control2: CGPoint), closeSubpath
    }
    /// What the engine draws better, or moves by itself, when it is told what it is, is kept as that until something asks for its lines.
    indirect enum Segment: Equatable, Sendable {
        case element(Element)
        case ellipse(CGRect)
        case roundedRect(CGRect, CGSize, RoundedCornerStyle)
        case unevenRect(CGRect, RectangleCornerRadii, RoundedCornerStyle)
        case arc(center: CGPoint, radius: CGFloat, start: Double, sweep: Double)
        case trimmed(Path, from: CGFloat, to: CGFloat)
        case stroked(Path, StrokeStyle)
    }
    private(set) var segments: [Segment] = []

    public init() {}
    public init(_ rect: CGRect) { addRect(rect) }
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {
        addRoundedRect(in: rect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: style)
    }
    public init(roundedRect rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous) { addRoundedRect(in: rect, cornerSize: cornerSize, style: style) }
    public init(roundedRect rect: CGRect, cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) { addRoundedRect(in: rect, cornerRadii: cornerRadii, style: style) }
    public init(ellipseIn rect: CGRect) { addEllipse(in: rect) }
    public init(_ callback: (inout Path) -> Void) { callback(&self) }
    init(_ segment: Segment) { segments = [segment] }
    init(_ elements: [Element]) { segments = elements.map { .element($0) } }
    /// A part of no length is one that may yet grow.
    public var isEmpty: Bool { segments.isEmpty }

    /// What has no place, as after a division by zero, is left out: nothing here needs to reckon with such numbers.
    private mutating func put(_ segment: Segment) { if segment.isFinite { segments.append(segment) } }
    public mutating func move(to end: CGPoint) { put(.element(.move(to: end))) }
    public mutating func addLine(to end: CGPoint) { put(.element(.line(to: end))) }
    public mutating func addQuadCurve(to end: CGPoint, control: CGPoint) { put(.element(.quadCurve(to: end, control: control))) }
    public mutating func addCurve(to end: CGPoint, control1: CGPoint, control2: CGPoint) { put(.element(.curve(to: end, control1: control1, control2: control2))) }
    public mutating func closeSubpath() { segments.append(.element(.closeSubpath)) }

    private mutating func add(_ segment: Segment, _ transform: CGAffineTransform) {
        guard segment.isFinite else { return }
        if transform.isIdentity { segments.append(segment) } else { append(segment, as: Path(segment).applying(transform).segments) }
    }
    /// A segment by what it was turned into. An arc goes on from where the path is, also when it has become curves.
    private mutating func append(_ segment: Segment, as others: [Segment]) {
        var others = others
        if case .arc = segment, let last = segments.last, last != .element(.closeSubpath), case .element(.move(let to))? = others.first { others[0] = .element(.line(to: to)) }
        segments += others
    }
    public mutating func addRect(_ rect: CGRect, transform: CGAffineTransform = .identity) { add(.roundedRect(rect, .zero, .continuous), transform) }
    public mutating func addRoundedRect(in rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous, transform: CGAffineTransform = .identity) {
        // One that is part of a circle stays so where it is larger than there is room for.
        let isRound = cornerSize.width == cornerSize.height, half = min(rect.width, rect.height) / 2
        func fitting(_ corner: CGFloat, _ half: CGFloat) -> CGFloat { corner > 0 ? min(corner, max(half, 0)) : 0 }
        add(.roundedRect(rect, CGSize(width: fitting(cornerSize.width, isRound ? half : rect.width / 2), height: fitting(cornerSize.height, isRound ? half : rect.height / 2)), style), transform)
    }
    public mutating func addRoundedRect(in rect: CGRect, cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous, transform: CGAffineTransform = .identity) {
        let cornerRadii = RectangleCornerRadii { cornerRadii[$0].isFinite ? cornerRadii[$0] : cornerRadii[$0] > 0 ? min(rect.width, rect.height) : 0 }, radius = cornerRadii.topLeading
        let isEven = [cornerRadii.topTrailing, cornerRadii.bottomLeading, cornerRadii.bottomTrailing].allSatisfy { $0 == radius }
        add(isEven ? .roundedRect(rect, CGSize(width: radius, height: radius), style) : .unevenRect(rect, cornerRadii, style), transform)
    }
    public mutating func addEllipse(in rect: CGRect, transform: CGAffineTransform = .identity) {
        add(.ellipse(rect), transform)
    }
    public mutating func addRects(_ rects: [CGRect], transform: CGAffineTransform = .identity) { rects.forEach { addRect($0, transform: transform) } }
    public mutating func addLines(_ lines: [CGPoint]) {
        guard let first = lines.first else { return }
        move(to: first)
        lines.dropFirst().forEach { addLine(to: $0) }
    }
    public mutating func addRelativeArc(center: CGPoint, radius: CGFloat, startAngle: Angle, delta: Angle, transform: CGAffineTransform = .identity) {
        // More turns than these draw nothing new.
        let most = 32 * Double.pi, sweep = abs(delta.radians) <= most ? delta.radians : delta.radians.truncatingRemainder(dividingBy: 2 * .pi) + (delta.radians < 0 ? -most : most)
        add(.arc(center: center, radius: radius, start: startAngle.radians, sweep: sweep), transform)
    }
    public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool, transform: CGAffineTransform = .identity) {
        // `clockwise` is meant in coordinates whose y goes up, so on the screen it turns the other way.
        var sweep = endAngle.radians - startAngle.radians
        let turn = 2 * Double.pi
        if clockwise == (sweep > 0), sweep != 0 {
            sweep = sweep.truncatingRemainder(dividingBy: turn)
            if sweep != 0 { sweep += clockwise ? -turn : turn }
        }
        addRelativeArc(center: center, radius: radius, startAngle: startAngle, delta: Angle(radians: sweep), transform: transform)
    }
    /// Around the corner at `tangent1End`, from the way that comes there to the one to `tangent2End`.
    public mutating func addArc(tangent1End corner: CGPoint, tangent2End end: CGPoint, radius: CGFloat, transform: CGAffineTransform = .identity) {
        guard transform.isIdentity else {
            // The corner is one in the coordinates before the transform.
            var arc = Path()
            if let start = currentPoint { arc.move(to: start.applying(transform.inverted())) }
            arc.addArc(tangent1End: corner, tangent2End: end, radius: radius)
            segments += arc.applying(transform).segments.dropFirst(currentPoint == nil ? 0 : 1)
            return
        }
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
    public mutating func addPath(_ path: Path, transform: CGAffineTransform = .identity) {
        let others = path.applying(transform).segments
        // An arc goes on from where a path is, but that path is not this one.
        if case .arc(let center, let radius, let start, _)? = others.first, !segments.isEmpty { move(to: Self.point(center, radius, start)) }
        segments += others
    }
    private static func point(_ center: CGPoint, _ radius: CGFloat, _ angle: Double) -> CGPoint { CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y + radius * CGFloat(sin(angle))) }

    /// An arc of an ellipse, from where it starts, as cubics.
    static func curves(_ center: CGPoint, _ radius: CGSize, _ start: CGFloat, _ sweep: CGFloat, _ count: Int) -> [Element] {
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
            // From its right side on, as the angles are counted.
            case .ellipse(let r):
                elements.append(.move(to: CGPoint(x: r.maxX, y: r.midY)))
                elements += Self.curves(CGPoint(x: r.midX, y: r.midY), CGSize(width: r.width / 2, height: r.height / 2), 0, 2 * .pi, 4) + [.closeSubpath]
            case .roundedRect(let r, let corner, _):
                let corner = CGSize(width: min(max(corner.width, 0), r.width / 2), height: min(max(corner.height, 0), r.height / 2))
                elements += Self.box(r, [corner, corner, corner, corner])
            case .unevenRect(let r, let radii, _):
                let radii = radii.fitting(r.size)
                elements += Self.box(r, [radii.topTrailing, radii.bottomTrailing, radii.bottomLeading, radii.topLeading].map { CGSize(width: $0, height: $0) })
            case .arc(let center, let radius, let start, let sweep):
                let begin = Self.point(center, radius, start)
                if elements.last != .move(to: begin) { elements.append(elements.isEmpty || elements.last == .closeSubpath ? .move(to: begin) : .line(to: begin)) }
                elements += Self.curves(center, CGSize(width: radius, height: radius), CGFloat(start), CGFloat(sweep), max(1, Int((abs(sweep) / (.pi / 2) - 1e-9).rounded(.up))))
            case .trimmed(let path, let from, let to): elements += path.cut(from: from, to: to)
            case .stroked(let path, let style): elements += path.outlined(style)
            }
        }
        return elements
    }
    /// A box from the end of its top left corner on; `corners` begin at the top right.
    private static func box(_ r: CGRect, _ corners: [CGSize]) -> [Element] {
        var elements: [Element] = [.move(to: CGPoint(x: r.minX + corners[3].width, y: r.minY))]
        for (index, corner) in corners.enumerated() {
            let x = index < 2 ? r.maxX - corner.width : r.minX + corner.width, y = index == 0 || index == 3 ? r.minY + corner.height : r.maxY - corner.height
            let start = CGFloat(index - 1) * .pi / 2
            elements.append(.line(to: CGPoint(x: x + corner.width * cos(start), y: y + corner.height * sin(start))))
            if corner.width > 0, corner.height > 0 { elements += curves(CGPoint(x: x, y: y), corner, start, .pi / 2, 1) }
        }
        return elements + [.closeSubpath]
    }
    public func forEach(_ body: (Element) -> Void) { elements.forEach(body) }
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

    /// Where the next line starts.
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

    public func applying(_ transform: CGAffineTransform) -> Path {
        guard !transform.isIdentity else { return self }
        guard [transform.a, transform.b, transform.c, transform.d, transform.tx, transform.ty].allSatisfy(\.isFinite) else { return Path() }
        // What a transform keeps the kind of stays what it is.
        let isUpright = transform.b == 0 && transform.c == 0, scale = hypot(transform.a, transform.b)
        let keepsAngles = scale > 0 && abs(transform.a - transform.d) < 1e-9 * scale && abs(transform.b + transform.c) < 1e-9 * scale
        var path = Path()
        for segment in segments {
            switch segment {
            // In a mirror it starts at the other side.
            case .ellipse(let r) where isUpright && transform.a > 0 && transform.d > 0: path.segments.append(.ellipse(r.applying(transform)))
            case .roundedRect(let r, let corner, let style) where isUpright:
                path.segments.append(.roundedRect(r.applying(transform), CGSize(width: corner.width * abs(transform.a), height: corner.height * abs(transform.d)), style))
            case .unevenRect(let r, let radii, let style) where isUpright && keepsAngles && transform.a > 0: path.segments.append(.unevenRect(r.applying(transform), radii.scaled(by: scale), style))
            case .arc(let center, let radius, let start, let sweep) where keepsAngles:
                path.segments.append(.arc(center: center.applying(transform), radius: radius * scale, start: start + Double(atan2(transform.b, transform.a)), sweep: sweep))
            case .trimmed(let whole, let from, let to) where keepsAngles: path.segments.append(.trimmed(whole.applying(transform), from: from, to: to))
            case .stroked(let line, let style) where keepsAngles: path.segments.append(.stroked(line.applying(transform), style.scaled(by: scale)))
            case .element(let element): path.segments.append(.element(element.applying(transform)))
            default: path.append(segment, as: Path(segment).elements.map { .element($0.applying(transform)) })
            }
        }
        return path
    }
    public func offsetBy(dx: CGFloat, dy: CGFloat) -> Path { applying(CGAffineTransform(translationX: dx, y: dy)) }

    /// Made of numbers of lines and curves.
    init(numbers: [Double]) {
        var at = 3
        func point(_ place: Int) -> CGPoint { CGPoint(x: numbers[at + 1 + 2 * place], y: numbers[at + 2 + 2 * place]) }
        while at < numbers.count {
            switch numbers[at] {
            case 1: move(to: point(0)); at += 3
            case 2: addLine(to: point(0)); at += 3
            case 3: addQuadCurve(to: point(1), control: point(0)); at += 5
            case 4: addCurve(to: point(2), control1: point(0), control2: point(1)); at += 7
            default: closeSubpath(); at += 1
            }
        }
    }
    /// The numbers of the engine's `GeometricPath`, for an element of this size.
    func numbers(_ size: CGSize) -> [Double] {
        var numbers: [Double] = [Double(size.width), Double(size.height), 1]
        func add(_ kind: Double, _ values: CGFloat...) { numbers.append(kind); numbers.append(contentsOf: values.map(Double.init)) }
        func add(_ element: Element) {
            switch element {
            case .move(let p): add(1, p.x, p.y)
            case .line(let p): add(2, p.x, p.y)
            case .quadCurve(let p, let c): add(3, c.x, c.y, p.x, p.y)
            case .curve(let p, let a, let b): add(4, a.x, a.y, b.x, b.y, p.x, p.y)
            case .closeSubpath: add(7)
            }
        }
        for segment in segments {
            switch segment {
            case .element(let element): add(element)
            case .ellipse(let r): add(5, r.minX, r.minY, r.width, r.height, r.width / 2, r.height / 2)
            case .roundedRect(let r, let corner, _): add(5, r.minX, r.minY, r.width, r.height, corner.width, corner.height)
            case .arc(let center, let radius, let start, let sweep): add(6, center.x, center.y, radius, CGFloat(start), CGFloat(sweep))
            case .unevenRect, .trimmed, .stroked: Path(segment).elements.forEach(add)
            }
        }
        return numbers
    }
    /// The corners, when this is no more than a box with round corners that fills `size`.
    func boxCorners(_ size: CGSize) -> BoxCorners? { box.flatMap { $0.rect == CGRect(origin: .zero, size: size) ? $0.corners : nil } }
    /// The box that this is, wherever it lies, when it is no more than one.
    var box: (rect: CGRect, corners: BoxCorners)? { segments.count == 1 ? segments[0].box : nil }
    /// In a frame of its own size it is a view to the engine.
    package var isBox: Bool { box != nil }
    /// The boxes that this is, when it is nothing else, and more than one. Where they are seen through they may not lie over each other.
    func boxes(_ isEvenOdd: Bool, mayMeet: Bool) -> [(rect: CGRect, corners: BoxCorners)]? {
        guard segments.count > 1, segments.count <= 20_000 else { return nil }
        var boxes: [(rect: CGRect, corners: BoxCorners)] = []
        for segment in segments {
            guard let box = segment.box else { return nil }
            boxes.append(box)
        }
        if mayMeet, !isEvenOdd { return boxes }
        // From one side to the other each is compared with those that it can still meet.
        var open: [CGRect] = []
        for box in boxes.map(\.rect).sorted(by: { $0.minX < $1.minX }) {
            open.removeAll { $0.maxX <= box.minX }
            guard open.count < 200, !open.contains(where: { $0.minY < box.maxY && box.minY < $0.maxY }) else { return nil }
            open.append(box)
        }
        return boxes
    }
}
extension Path.Segment {
    /// The box that this is, if it is one.
    var box: (rect: CGRect, corners: BoxCorners)? {
        func even(_ rect: CGRect, _ corner: CGSize, _ style: RoundedCornerStyle) -> (rect: CGRect, corners: BoxCorners)? {
            let size = rect.size, half = CGSize(width: min(corner.width, size.width / 2), height: min(corner.height, size.height / 2))
            guard half.width == half.height || min(half.width, half.height) <= 0 else { return nil }
            let radius = max(min(half.width, half.height), 0)
            // A full circle is what it is said to be; the engine rounds one by itself.
            return (rect, BoxCorners(radii: RectangleCornerRadii(topLeading: radius, bottomLeading: radius, bottomTrailing: radius, topTrailing: radius),
                                     style: radius == min(size.width, size.height) / 2 ? .continuous : style))
        }
        switch self {
        case .ellipse(let rect): return even(rect, CGSize(width: rect.width / 2, height: rect.height / 2), .circular)
        case .roundedRect(let rect, let corner, let style): return even(rect, corner, style)
        case .unevenRect(let rect, let radii, let style): return (rect, BoxCorners(radii: radii.fitting(rect.size), style: style))
        default: return nil
        }
    }
}
/// The corners of a box, as large as they are drawn.
struct BoxCorners: Equatable {
    var radii: RectangleCornerRadii
    var style: RoundedCornerStyle
    var isEven: Bool { radii.topLeading == radii.topTrailing && radii.topLeading == radii.bottomLeading && radii.topLeading == radii.bottomTrailing }
    var attributes: [String: AttributeValue] {
        if isEven { return cornerAttributes(radii.topLeading, style: style) }
        var attributes = cornerAttributes(0, style: style)
        attributes["borderRadius"] = .string([radii.topLeading, radii.topTrailing, radii.bottomTrailing, radii.bottomLeading].map { "\(Double($0))" }.joined(separator: " "))
        return attributes
    }
}

extension Path.Segment {
    var isFinite: Bool {
        func isFinite(_ numbers: CGFloat...) -> Bool { numbers.allSatisfy(\.isFinite) }
        switch self {
        case .element(let element): return element.isFinite
        case .ellipse(let r), .roundedRect(let r, _, _), .unevenRect(let r, _, _): return isFinite(r.origin.x, r.origin.y, r.size.width, r.size.height)
        case .arc(let center, let radius, let start, let sweep): return isFinite(center.x, center.y, radius, CGFloat(start), CGFloat(sweep))
        case .trimmed, .stroked: return true
        }
    }
}
extension Path.Element {
    var isFinite: Bool {
        func isFinite(_ points: CGPoint...) -> Bool { points.allSatisfy { $0.x.isFinite && $0.y.isFinite } }
        return switch self {
        case .move(let to), .line(let to): isFinite(to)
        case .quadCurve(let to, let control): isFinite(to, control)
        case .curve(let to, let one, let two): isFinite(to, one, two)
        case .closeSubpath: true
        }
    }
    func applying(_ t: CGAffineTransform) -> Path.Element {
        switch self {
        case .move(let to): .move(to: to.applying(t))
        case .line(let to): .line(to: to.applying(t))
        case .quadCurve(let to, let control): .quadCurve(to: to.applying(t), control: control.applying(t))
        case .curve(let to, let one, let two): .curve(to: to.applying(t), control1: one.applying(t), control2: two.applying(t))
        case .closeSubpath: .closeSubpath
        }
    }
}

// MARK: As others have it

extension Path {
    public init(_ path: CGPath) {
        self.init(path._elements.map { element -> Element in
            switch element {
            case .move(let to): .move(to: to)
            case .line(let to): .line(to: to)
            case .quadCurve(let to, let control): .quadCurve(to: to, control: control)
            case .curve(let to, let one, let two): .curve(to: to, control1: one, control2: two)
            case .close: .closeSubpath
            }
        })
    }
    public init(_ path: CGMutablePath) { self.init(path as CGPath) }
    public var cgPath: CGPath {
        CGPath(_elements: elements.map { element -> CGPath._Element in
            switch element {
            case .move(let to): .move(to)
            case .line(let to): .line(to)
            case .quadCurve(let to, let control): .quadCurve(to, control: control)
            case .curve(let to, let one, let two): .curve(to, one, two)
            case .closeSubpath: .close
            }
        })
    }

    /// Numbers and then what they are for, as in PostScript: `m`, `l`, `q`, `c`, and `h` that closes.
    public var description: String {
        func text(_ points: CGPoint...) -> String { points.map { "\(Self.short($0.x)) \(Self.short($0.y)) " }.joined() }
        return elements.map { element in
            switch element {
            case .move(let to): text(to) + "m"
            case .line(let to): text(to) + "l"
            case .quadCurve(let to, let control): text(control, to) + "q"
            case .curve(let to, let one, let two): text(one, two, to) + "c"
            case .closeSubpath: "h"
            }
        }.joined(separator: " ")
    }
    private static func short(_ value: CGFloat) -> String {
        let value = Double(value)
        return value == value.rounded() && abs(value) < 1e9 ? "\(Int64(value))" : "\(value)"
    }
    public init?(_ string: String) {
        var numbers: [CGFloat] = [], elements: [Element] = []
        for word in string.split(whereSeparator: \.isWhitespace) {
            if let number = Double(word) { numbers.append(CGFloat(number)); continue }
            let points = stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
            switch (word, numbers.count) {
            case ("m", 2): elements.append(.move(to: points[0]))
            case ("l", 2): elements.append(.line(to: points[0]))
            case ("q", 4): elements.append(.quadCurve(to: points[1], control: points[0]))
            case ("c", 6): elements.append(.curve(to: points[2], control1: points[0], control2: points[1]))
            case ("h", 0): elements.append(.closeSubpath)
            default: return nil
            }
            numbers = []
        }
        guard numbers.isEmpty else { return nil }
        self.init(elements)
    }
}
