import Foundation

/// A stretch of a path as a line from point to point.
package struct Polyline {
    package var points: [CGPoint]
    /// Whether the line turns at a point, or is only bent there: the points inside of a curve.
    package var isCorner: [Bool]
    package var isClosed: Bool
    /// With the way back to its start.
    package var whole: [CGPoint] { isClosed ? points + [points[0]] : points }
    package var length: CGFloat { zip(whole, whole.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) } }
    /// Above 0 or below, by the way it goes around.
    package var area: CGFloat { zip(whole, whole.dropFirst()).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y } / 2 }
}

extension CGPath {
    /// Its lines, with curves in steps too short to see.
    package func lines() -> [Polyline] {
        // Finer for something small, which may be drawn larger.
        let box = boundingBox, tolerance = min(max(max(box.isNull ? 0 : box.width, box.isNull ? 0 : box.height) / 2000, 1e-6), 0.05)
        var lines: [Polyline] = [], line = Polyline(points: [], isCorner: [], isClosed: false)
        func finish() { if line.points.count > 1 { lines.append(line) }; line = Polyline(points: [], isCorner: [], isClosed: false) }
        func add(_ point: CGPoint, _ isCorner: Bool = true) {
            if let last = line.points.last, hypot(last.x - point.x, last.y - point.y) < tolerance / 100 { return }
            line.points.append(point)
            line.isCorner.append(isCorner)
        }
        func curve(_ to: CGPoint, _ one: CGPoint, _ two: CGPoint) {
            let from = line.points.last ?? to
            func bend(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGFloat { hypot(a.x - 2 * b.x + c.x, a.y - 2 * b.y + c.y) }
            // How far a chord is from its curve goes by the square of its length.
            let wanted = (0.75 * max(bend(from, one, two), bend(one, two, to)) / tolerance).squareRoot(), steps = wanted < 100 ? max(Int(wanted.rounded(.up)), 1) : 100
            for step in 1...steps {
                let t = CGFloat(step) / CGFloat(steps), s = 1 - t
                func at(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat { s * s * s * a + 3 * s * s * t * b + 3 * s * t * t * c + t * t * t * d }
                add(step == steps ? to : CGPoint(x: at(from.x, one.x, two.x, to.x), y: at(from.y, one.y, two.y, to.y)), step == steps)
            }
        }
        for element in _elements {
            switch element {
            case .move(let to): finish(); add(to)
            case .line(let to): add(to)
            case .quadCurve(let to, let control):
                let from = line.points.last ?? to
                func third(_ end: CGPoint) -> CGPoint { CGPoint(x: end.x + (control.x - end.x) * 2 / 3, y: end.y + (control.y - end.y) * 2 / 3) }
                curve(to, third(from), third(to))
            case .curve(let to, let one, let two): curve(to, one, two)
            case .close:
                guard let first = line.points.first else { break }
                if line.points.count > 1, let last = line.points.last, hypot(last.x - first.x, last.y - first.y) < tolerance / 100 {
                    line.points.removeLast()
                    line.isCorner.removeLast()
                }
                line.isClosed = line.points.count > 1
                finish()
                add(first)
            }
        }
        finish()
        // Where a curve meets the next in its own direction, there is no corner either.
        for index in lines.indices {
            let points = lines[index].points, count = points.count
            for at in points.indices where lines[index].isCorner[at] && (lines[index].isClosed || at > 0 && at < count - 1) {
                let a = points[(at + count - 1) % count], b = points[at], c = points[(at + 1) % count]
                let turn = atan2((b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x), (b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y))
                if abs(turn) < 0.25 { lines[index].isCorner[at] = false }
            }
        }
        return lines
    }

    // MARK: Measuring

    /// How often it goes around a point, and how often it passes it.
    private static func turns(_ lines: [Polyline], around p: CGPoint) -> (winding: Int, crossings: Int) {
        var winding = 0, crossings = 0
        for line in lines {
            let points = line.points
            var a = points[points.count - 1]
            for b in points {
                // A contour is filled as if it were closed.
                if (a.y <= p.y) != (b.y <= p.y), a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x) > p.x {
                    crossings += 1
                    winding += b.y > a.y ? 1 : -1
                }
                a = b
            }
        }
        return (winding, crossings)
    }
    package static func contains(_ lines: [Polyline], _ point: CGPoint, eoFill: Bool) -> Bool {
        let turns = turns(lines, around: point)
        return eoFill ? turns.crossings % 2 != 0 : turns.winding != 0
    }
    public func contains(_ point: CGPoint, using rule: CGPathFillRule = .winding, transform: CGAffineTransform = .identity) -> Bool {
        let path = transform.isIdentity ? self : CGPath(_elements: _elements.map { $0.applying(transform) })
        return Self.contains(path.lines(), point, eoFill: rule == .evenOdd)
    }
}

public enum CGPathFillRule: Int, Sendable { case winding, evenOdd }
