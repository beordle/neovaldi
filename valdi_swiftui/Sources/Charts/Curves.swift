import SwiftUI

/// How a line goes from one point to the next.
public struct InterpolationMethod: Hashable, Sendable, CustomStringConvertible {
    enum Method: Hashable, Sendable { case linear, monotone, cardinal(CGFloat), catmullRom(CGFloat), stepStart, stepCenter, stepEnd }
    let method: Method
    public var description: String { "\(method)" }
    public static var linear: InterpolationMethod { Self(method: .linear) }
    public static var monotone: InterpolationMethod { Self(method: .monotone) }
    /// A value holds from its point to the next.
    public static var stepStart: InterpolationMethod { Self(method: .stepStart) }
    public static var stepCenter: InterpolationMethod { Self(method: .stepCenter) }
    /// A value holds from the point before up to its own.
    public static var stepEnd: InterpolationMethod { Self(method: .stepEnd) }
    public static var cardinal: InterpolationMethod { cardinal(tension: 0) }
    /// From 0 to 1, where the points are joined by straight lines.
    public static func cardinal(tension: CGFloat) -> InterpolationMethod { Self(method: .cardinal(min(max(tension, 0), 1))) }
    public static var catmullRom: InterpolationMethod { catmullRom(alpha: 0.5) }
    public static func catmullRom(alpha: CGFloat) -> InterpolationMethod { Self(method: .catmullRom(min(max(alpha, 0), 1))) }
}

/// A line through points, which can be walked both ways.
struct Curve {
    enum Step { case line(CGPoint), cubic(CGPoint, CGPoint, CGPoint) }
    var start: CGPoint
    var steps: [Step] = []

    /// `isUpright` where the points follow each other from top to bottom.
    init?(_ points: [CGPoint], _ method: InterpolationMethod, isUpright: Bool = false) {
        guard let first = points.first else { return nil }
        start = first
        let last = points.count - 1
        guard last > 0 else { return }
        func hermite(_ index: Int, _ from: CGPoint, _ to: CGPoint) {
            let (a, b) = (points[index], points[index + 1])
            steps.append(.cubic(CGPoint(x: a.x + from.x / 3, y: a.y + from.y / 3), CGPoint(x: b.x - to.x / 3, y: b.y - to.y / 3), b))
        }
        steps.reserveCapacity(last)
        switch method.method {
        case .linear: steps = points.dropFirst().map { .line($0) }
        case .stepStart, .stepCenter, .stepEnd:
            for (a, b) in zip(points, points.dropFirst()) {
                let part: CGFloat = method.method == .stepStart ? 1 : method.method == .stepEnd ? 0 : 0.5
                if isUpright {
                    let middle = a.y + (b.y - a.y) * part
                    steps += [.line(CGPoint(x: a.x, y: middle)), .line(CGPoint(x: b.x, y: middle)), .line(b)]
                } else {
                    let middle = a.x + (b.x - a.x) * part
                    steps += [.line(CGPoint(x: middle, y: a.y)), .line(CGPoint(x: middle, y: b.y)), .line(b)]
                }
            }
        case .cardinal(let tension):
            // At each point it goes as from the one before to the one after.
            let share = (1 - tension) / 2
            func tangent(_ index: Int) -> CGPoint {
                let (a, b) = (points[max(index - 1, 0)], points[min(index + 1, last)])
                return CGPoint(x: (b.x - a.x) * share, y: (b.y - a.y) * share)
            }
            for index in 0..<last { hermite(index, tangent(index), tangent(index + 1)) }
        case .catmullRom(let alpha):
            func length(_ a: CGPoint, _ b: CGPoint) -> CGFloat { pow(hypot(b.x - a.x, b.y - a.y), alpha) }
            for index in 0..<last {
                let (a, b, c, d) = (points[max(index - 1, 0)], points[index], points[index + 1], points[min(index + 2, last)])
                let (before, own, after) = (length(a, b), length(b, c), length(c, d))
                func tangent(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint, _ first: CGFloat, _ second: CGFloat) -> CGPoint {
                    // At an end there is only one side.
                    guard first > 1e-6 else { return second > 1e-6 ? CGPoint(x: (r.x - q.x) / second, y: (r.y - q.y) / second) : .zero }
                    guard second > 1e-6 else { return CGPoint(x: (q.x - p.x) / first, y: (q.y - p.y) / first) }
                    func along(_ p: CGFloat, _ q: CGFloat, _ r: CGFloat) -> CGFloat { (q - p) / first - (r - p) / (first + second) + (r - q) / second }
                    return CGPoint(x: along(p.x, q.x, r.x), y: along(p.y, q.y, r.y))
                }
                guard own > 1e-6 else { steps.append(.line(c)); continue }
                let from = tangent(a, b, c, before, own), to = tangent(b, c, d, own, after)
                hermite(index, CGPoint(x: from.x * own, y: from.y * own), CGPoint(x: to.x * own, y: to.y * own))
            }
        case .monotone:
            // Turned, so that it is always x that goes on.
            let turned = isUpright ? points.map { CGPoint(x: $0.y, y: $0.x) } : points
            let slopes = zip(turned, turned.dropFirst()).map { a, b in b.x == a.x ? 0 : (b.y - a.y) / (b.x - a.x) }
            func slope(_ index: Int) -> CGFloat {
                if last == 1 { return slopes[0] }
                if index == 0 { return (3 * slopes[0] - slope(1)) / 2 }
                if index == last { return (3 * slopes[last - 1] - slope(last - 1)) / 2 }
                let (one, two) = (slopes[index - 1], slopes[index]), (h, k) = (turned[index].x - turned[index - 1].x, turned[index + 1].x - turned[index].x)
                // Level where it turns, and nowhere so steep that it would go beyond a point.
                guard one * two > 0, h + k != 0 else { return 0 }
                let mean = (one * k + two * h) / (h + k)
                return (one < 0 ? -1 : 1) * min(abs(one), abs(two), abs(mean) / 2) * 2
            }
            let all = (0...last).map(slope)
            for index in 0..<last {
                let h = turned[index + 1].x - turned[index].x
                func tangent(_ slope: CGFloat) -> CGPoint { isUpright ? CGPoint(x: slope * h, y: h) : CGPoint(x: h, y: slope * h) }
                hermite(index, tangent(all[index]), tangent(all[index + 1]))
            }
        }
    }
    /// The same in parts that each go on so far at most, for the engine draws what is large coarser. How many they are does not depend on the values, so that these can change in an animation.
    func parts(_ length: CGFloat, isUpright: Bool) -> [Curve] {
        func along(_ point: CGPoint) -> CGFloat { isUpright ? point.y : point.x }
        func between(_ a: CGPoint, _ b: CGPoint, _ part: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part) }
        var parts: [Curve] = [], part = self, at = start
        part.steps = []
        func add(_ step: Step, _ end: CGPoint) {
            if !part.steps.isEmpty, abs(along(end) - along(part.start)) > length + 0.5 {
                parts.append(part)
                (part.start, part.steps) = (at, [])
            }
            part.steps.append(step)
            at = end
        }
        for step in steps {
            let end = switch step { case .line(let end), .cubic(_, _, let end): end }
            let count = max(Int((abs(along(end) - along(at)) / length).rounded(.up)), 1), from = at
            guard count > 1 else { add(step, end); continue }
            switch step {
            case .line: for index in 1...count { let end = between(from, end, CGFloat(index) / CGFloat(count)); add(.line(end), end) }
            case .cubic(var one, var two, let end):
                for index in 0..<count {
                    let share = 1 / CGFloat(count - index), a = between(at, one, share), b = between(one, two, share), c = between(two, end, share), d = between(a, b, share), e = between(b, c, share)
                    let middle = index == count - 1 ? end : between(d, e, share)
                    add(.cubic(a, d, middle), middle)
                    (one, two) = (e, c)
                }
            }
        }
        return parts + [part]
    }
    var reversed: Curve {
        var other = self, at = start
        var back: [Step] = []
        for step in steps {
            switch step {
            case .line(let end): back.append(.line(at)); at = end
            case .cubic(let one, let two, let end): back.append(.cubic(two, one, at)); at = end
            }
        }
        (other.start, other.steps) = (at, back.reversed())
        return other
    }
    /// Goes on from where the path is, or begins there.
    func add(to path: inout Path, joins: Bool = false) {
        if joins { path.addLine(to: start) } else { path.move(to: start) }
        for step in steps {
            switch step {
            case .line(let end): path.addLine(to: end)
            case .cubic(let one, let two, let end): path.addCurve(to: end, control1: one, control2: two)
            }
        }
    }
}

extension StrokeStyle {
    /// What it draws along a line that is level or upright and ends flat, as boxes: these are sharp however long they are. Nil for any other line.
    func boxes(from a: CGPoint, to b: CGPoint) -> Path? {
        let isLevel = a.y == b.y, length = isLevel ? abs(b.x - a.x) : abs(b.y - a.y), start = isLevel ? min(a.x, b.x) : min(a.y, b.y), isBack = isLevel ? b.x < a.x : b.y < a.y
        guard isLevel || a.x == b.x, length > 0, length.isFinite, lineWidth > 0, lineCap == .butt, dash.allSatisfy({ $0 >= 0 }) else { return nil }
        func box(_ from: CGFloat, _ to: CGFloat) -> CGRect {
            let extent = to - from, from = start + (isBack ? length - to : from)
            return isLevel ? CGRect(x: from, y: a.y - lineWidth / 2, width: extent, height: lineWidth) : CGRect(x: a.x - lineWidth / 2, y: from, width: lineWidth, height: extent)
        }
        let whole = dash.reduce(0, +)
        guard whole > 0 else { return Path(box(0, length)) }
        // An odd number of lengths takes turns.
        let lengths = dash.count % 2 == 0 ? dash : dash + dash, period = lengths.reduce(0, +)
        guard length / period * CGFloat(lengths.count) < 4000 else { return nil }
        var path = Path(), index = 0, at = -(dashPhase.truncatingRemainder(dividingBy: period) + (dashPhase < 0 ? period : 0))
        while at < length {
            let end = at + lengths[index]
            if index % 2 == 0, end > 0, end > at { path.addRect(box(max(at, 0), min(end, length))) }
            (at, index) = (end, (index + 1) % lengths.count)
        }
        return path
    }
}
/// A part of a ring.
struct Sector {
    var center: CGPoint, inner: CGFloat, outer: CGFloat
    /// Clockwise from the top.
    var start: Double, end: Double
    /// How far its sides stay from where it would touch its neighbors.
    var inset: CGFloat = 0, corner: CGFloat = 0

    private func at(_ angle: Double, _ radius: CGFloat) -> CGPoint { CGPoint(x: center.x + radius * CGFloat(sin(angle)), y: center.y - radius * CGFloat(cos(angle))) }
    var middle: CGPoint { at((start + end) / 2, (inner + outer) / 2) }
    func contains(_ point: CGPoint) -> Bool {
        let (x, y) = (point.x - center.x, point.y - center.y), radius = hypot(x, y)
        guard radius >= inner, radius <= outer else { return false }
        var angle = Double(atan2(x, -y))
        while angle < start { angle += 2 * .pi }
        return angle <= end
    }
    /// Always of as many steps, so that one sector can become another.
    func path() -> Path {
        guard outer > 0, end > start else { return Path() }
        let sweep = end - start
        func arc(_ path: inout Path, _ center: CGPoint, _ radius: CGFloat, _ from: Double, _ to: Double, _ count: Int) {
            guard radius > 0 else { return (0..<count).forEach { _ in path.addCurve(to: center, control1: center, control2: center) } }
            let part = (to - from) / Double(count), reach = CGFloat(4 / 3 * tan(part / 4)) * radius
            func on(_ angle: Double) -> CGPoint { CGPoint(x: center.x + radius * CGFloat(sin(angle)), y: center.y - radius * CGFloat(cos(angle))) }
            for index in 0..<count {
                let (a, b) = (from + Double(index) * part, from + Double(index + 1) * part), (p, q) = (on(a), on(b))
                path.addCurve(to: q, control1: CGPoint(x: p.x + reach * CGFloat(cos(a)), y: p.y + reach * CGFloat(sin(a))),
                              control2: CGPoint(x: q.x - reach * CGFloat(cos(b)), y: q.y - reach * CGFloat(sin(b))))
            }
        }
        // A whole ring has no sides, and nothing beside it.
        if sweep > 2 * .pi - 1e-6 {
            return Path { path in
                path.move(to: at(start, outer))
                arc(&path, center, outer, start, start + 2 * .pi, 8)
                path.closeSubpath()
                guard inner > 0 else { return }
                path.move(to: at(start, inner))
                arc(&path, center, inner, start + 2 * .pi, start, 8)
                path.closeSubpath()
            }
        }
        let half = sweep / 2
        /// The angle by which something lies further in that stays so far from a side.
        func shift(_ distance: CGFloat, _ radius: CGFloat) -> Double { radius <= 0 ? .pi / 2 : Double(asin(min(max(distance / radius, 0), 1))) }
        // As round as there is room for: at the outer end, and between both ends.
        let opening = CGFloat(sin(min(half, .pi / 2)))
        let round = max(min(corner, (outer - inner) / 2, max((outer * opening - inset) / (1 + opening), 0)), 0)
        // The inner end is at a point where both sides meet, if that lies further out.
        let tip = min(half < .pi / 2 ? inset / max(CGFloat(sin(half)), 1e-6) : inset, outer), low = max(inner, min(tip, outer))
        let isPointed = low > inner || inner <= 0
        let inside = isPointed ? 0 : max(min(round, opening < 1 ? max((inner * opening - inset) / (1 - opening), 0) : round), 0)
        return Path { path in
            let far = outer - round, farShift = shift(inset + round, far)
            let first = start + farShift, last = end - farShift
            guard first <= last + 1e-9 else { return }
            /// A place on a side: so far along it from the center.
            func side(_ angle: Double, _ along: CGFloat, _ sign: Double) -> CGPoint {
                CGPoint(x: center.x + along * CGFloat(sin(angle)) + inset * CGFloat(sign * cos(angle)), y: center.y - along * CGFloat(cos(angle)) + inset * CGFloat(sign * sin(angle)))
            }
            func along(_ radius: CGFloat, _ distance: CGFloat) -> CGFloat { max(radius * radius - distance * distance, 0).squareRoot() }
            path.move(to: side(start, along(far, inset + round), 1))
            arc(&path, at(first, far), round, start - .pi / 2, first, 2)
            arc(&path, center, outer, first, last, 6)
            arc(&path, at(last, far), round, last, end + .pi / 2, 2)
            if isPointed {
                let point = at((start + end) / 2, inset > 0 && half < .pi / 2 ? tip : 0)
                path.addLine(to: point)
                (0..<10).forEach { _ in path.addCurve(to: point, control1: point, control2: point) }
            } else {
                let near = inner + inside, nearShift = shift(inset + inside, near), one = end - nearShift, two = start + nearShift
                path.addLine(to: side(end, along(near, inset + inside), -1))
                arc(&path, at(one, near), inside, end + .pi / 2, one + .pi, 2)
                arc(&path, center, inner, one, min(two, one), 6)
                arc(&path, at(two, near), inside, two + .pi, start + 1.5 * .pi, 2)
            }
            path.closeSubpath()
        }
    }
}
