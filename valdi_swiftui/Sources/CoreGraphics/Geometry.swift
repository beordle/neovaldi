import Foundation

public func CGPointMake(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
public func CGSizeMake(_ width: CGFloat, _ height: CGFloat) -> CGSize { CGSize(width: width, height: height) }
public func CGRectMake(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect { CGRect(x: x, y: y, width: width, height: height) }

/// How points move: `x' = a x + c y + tx`, `y' = b x + d y + ty`.
public struct CGAffineTransform: Hashable, Sendable {
    public var a, b, c, d, tx, ty: CGFloat
    public init() { self.init(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0) }
    public init(a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat, tx: CGFloat, ty: CGFloat) {
        (self.a, self.b, self.c, self.d, self.tx, self.ty) = (a, b, c, d, tx, ty)
    }
    public init(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ tx: CGFloat, _ ty: CGFloat) { self.init(a: a, b: b, c: c, d: d, tx: tx, ty: ty) }
    public init(translationX x: CGFloat, y: CGFloat) { self.init(a: 1, b: 0, c: 0, d: 1, tx: x, ty: y) }
    public init(scaleX x: CGFloat, y: CGFloat) { self.init(a: x, b: 0, c: 0, d: y, tx: 0, ty: 0) }
    public init(rotationAngle angle: CGFloat) { self.init(a: cos(angle), b: sin(angle), c: -sin(angle), d: cos(angle), tx: 0, ty: 0) }

    public static let identity = CGAffineTransform()
    public var isIdentity: Bool { self == .identity }

    /// First this one, then the other.
    public func concatenating(_ next: CGAffineTransform) -> CGAffineTransform {
        CGAffineTransform(a: a * next.a + b * next.c, b: a * next.b + b * next.d, c: c * next.a + d * next.c, d: c * next.b + d * next.d,
                          tx: tx * next.a + ty * next.c + next.tx, ty: tx * next.b + ty * next.d + next.ty)
    }
    // These are done to a point before this one is.
    public func translatedBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { CGAffineTransform(translationX: x, y: y).concatenating(self) }
    public func scaledBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { CGAffineTransform(scaleX: x, y: y).concatenating(self) }
    public func rotated(by angle: CGFloat) -> CGAffineTransform { CGAffineTransform(rotationAngle: angle).concatenating(self) }
    /// The way back; itself where there is none.
    public func inverted() -> CGAffineTransform {
        let area = a * d - b * c
        guard area != 0 else { return self }
        return CGAffineTransform(a: d / area, b: -b / area, c: -c / area, d: a / area, tx: (c * ty - d * tx) / area, ty: (b * tx - a * ty) / area)
    }
}

extension CGPoint {
    public func applying(_ t: CGAffineTransform) -> CGPoint { CGPoint(x: t.a * x + t.c * y + t.tx, y: t.b * x + t.d * y + t.ty) }
}
extension CGSize {
    public func applying(_ t: CGAffineTransform) -> CGSize { CGSize(width: t.a * width + t.c * height, height: t.b * width + t.d * height) }
}
extension CGRect {
    /// The upright box around where the corners go.
    public func applying(_ t: CGAffineTransform) -> CGRect {
        guard !isNull else { return self }
        let corners = [CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: minY), CGPoint(x: minX, y: maxY), CGPoint(x: maxX, y: maxY)].map { $0.applying(t) }
        let left = corners.map(\.x).min()!, top = corners.map(\.y).min()!
        return CGRect(x: left, y: top, width: corners.map(\.x).max()! - left, height: corners.map(\.y).max()! - top)
    }
}

/// Lines and curves, as they were added.
public class CGPath: Equatable, @unchecked Sendable {
    public enum _Element: Equatable, Sendable {
        case move(CGPoint), line(CGPoint), quadCurve(CGPoint, control: CGPoint), curve(CGPoint, CGPoint, CGPoint), close
        var points: [CGPoint] {
            switch self {
            case .move(let to), .line(let to): [to]
            case .quadCurve(let to, let control): [control, to]
            case .curve(let to, let one, let two): [one, two, to]
            case .close: []
            }
        }
        func applying(_ t: CGAffineTransform) -> _Element {
            switch self {
            case .move(let to): .move(to.applying(t))
            case .line(let to): .line(to.applying(t))
            case .quadCurve(let to, let control): .quadCurve(to.applying(t), control: control.applying(t))
            case .curve(let to, let one, let two): .curve(to.applying(t), one.applying(t), two.applying(t))
            case .close: .close
            }
        }
    }
    public fileprivate(set) var _elements: [_Element]
    public init(_elements: [_Element]) { self._elements = _elements }
    public convenience init(rect: CGRect, transform: UnsafePointer<CGAffineTransform>?) {
        let path = CGMutablePath()
        path.addRect(rect, transform: transform?.pointee ?? .identity)
        self.init(_elements: path._elements)
    }
    public convenience init(ellipseIn rect: CGRect, transform: UnsafePointer<CGAffineTransform>?) {
        let path = CGMutablePath()
        path.addEllipse(in: rect, transform: transform?.pointee ?? .identity)
        self.init(_elements: path._elements)
    }
    public static func == (a: CGPath, b: CGPath) -> Bool { a._elements == b._elements }

    public var isEmpty: Bool { _elements.isEmpty }
    public var currentPoint: CGPoint {
        var start = CGPoint.zero, current = CGPoint.zero
        for element in _elements {
            if case .move(let to) = element { start = to }
            current = element.points.last ?? start
        }
        return current
    }
    /// Around all its points, also those that only bend a curve.
    public var boundingBox: CGRect {
        let points = _elements.flatMap(\.points)
        guard let left = points.map(\.x).min(), let top = points.map(\.y).min() else { return .null }
        return CGRect(x: left, y: top, width: points.map(\.x).max()! - left, height: points.map(\.y).max()! - top)
    }
    public func copy() -> CGPath? { CGPath(_elements: _elements) }
    public func mutableCopy() -> CGMutablePath? { CGMutablePath(_elements: _elements) }
}

public final class CGMutablePath: CGPath, @unchecked Sendable {
    public init() { super.init(_elements: []) }
    override init(_elements: [_Element]) { super.init(_elements: _elements) }
    private func add(_ element: _Element, _ transform: CGAffineTransform) { _elements.append(transform.isIdentity ? element : element.applying(transform)) }

    public func move(to point: CGPoint, transform: CGAffineTransform = .identity) { add(.move(point), transform) }
    public func addLine(to point: CGPoint, transform: CGAffineTransform = .identity) { add(.line(point), transform) }
    public func addQuadCurve(to end: CGPoint, control: CGPoint, transform: CGAffineTransform = .identity) { add(.quadCurve(end, control: control), transform) }
    public func addCurve(to end: CGPoint, control1: CGPoint, control2: CGPoint, transform: CGAffineTransform = .identity) { add(.curve(end, control1, control2), transform) }
    public func closeSubpath() { _elements.append(.close) }
    public func addLines(between points: [CGPoint], transform: CGAffineTransform = .identity) {
        for (index, point) in points.enumerated() { add(index == 0 ? .move(point) : .line(point), transform) }
    }
    public func addRect(_ rect: CGRect, transform: CGAffineTransform = .identity) {
        addLines(between: [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)],
                 transform: transform)
        closeSubpath()
    }
    public func addEllipse(in rect: CGRect, transform: CGAffineTransform = .identity) {
        let box = CGAffineTransform(a: rect.width / 2, b: 0, c: 0, d: rect.height / 2, tx: rect.midX, ty: rect.midY).concatenating(transform)
        add(.move(CGPoint(x: 1, y: 0)), box)
        arc(from: 0, by: 2 * .pi, box)
        closeSubpath()
    }
    public func addArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool, transform: CGAffineTransform = .identity) {
        var sweep = endAngle - startAngle
        if clockwise { while sweep > 0 { sweep -= 2 * .pi } } else { while sweep < 0 { sweep += 2 * .pi } }
        let circle = CGAffineTransform(a: radius, b: 0, c: 0, d: radius, tx: center.x, ty: center.y).concatenating(transform)
        let start = CGPoint(x: cos(startAngle), y: sin(startAngle))
        add(_elements.isEmpty || _elements.last == .close ? .move(start) : .line(start), circle)
        arc(from: startAngle, by: sweep, circle)
    }
    /// Along a circle of radius 1, a quarter of it at most in each curve.
    private func arc(from start: CGFloat, by sweep: CGFloat, _ transform: CGAffineTransform) {
        let count = max(1, Int((abs(sweep) / (.pi / 2) - 1e-9).rounded(.up))), step = sweep / CGFloat(count), handle = 4 / 3 * tan(step / 4)
        for index in 0..<count {
            let a = start + CGFloat(index) * step, b = a + step
            add(.curve(CGPoint(x: cos(b), y: sin(b)), CGPoint(x: cos(a) - handle * sin(a), y: sin(a) + handle * cos(a)),
                       CGPoint(x: cos(b) + handle * sin(b), y: sin(b) - handle * cos(b))), transform)
        }
    }
    public func addPath(_ path: CGPath, transform: CGAffineTransform = .identity) { path._elements.forEach { add($0, transform) } }
}
