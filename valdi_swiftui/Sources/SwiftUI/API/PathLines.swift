import Foundation

/// A stretch of a path as a line from point to point.
struct Polyline {
    var points: [CGPoint]
    /// Whether the line turns at a point, or is only bent there: the points inside of a curve.
    var isCorner: [Bool]
    var isClosed: Bool
    /// With the way back to its start.
    var whole: [CGPoint] { isClosed ? points + [points[0]] : points }
    var length: CGFloat { zip(whole, whole.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) } }
}

extension Path {
    /// Its lines, with curves in steps too short to see.
    func flattened() -> [Polyline] {
        let elements = elements
        // Finer for something small, which may be drawn larger.
        let box = boundingRect, tolerance = min(max(max(box.isNull ? 0 : box.width, box.isNull ? 0 : box.height) / 2000, 1e-6), 0.05)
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
        for element in elements {
            switch element {
            case .move(let to): finish(); add(to)
            case .line(let to): add(to)
            case .quadCurve(let to, let control):
                let from = line.points.last ?? to
                func third(_ end: CGPoint) -> CGPoint { CGPoint(x: end.x + (control.x - end.x) * 2 / 3, y: end.y + (control.y - end.y) * 2 / 3) }
                curve(to, third(from), third(to))
            case .curve(let to, let one, let two): curve(to, one, two)
            case .closeSubpath:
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
    static func contains(_ lines: [Polyline], _ point: CGPoint, eoFill: Bool) -> Bool {
        let turns = turns(lines, around: point)
        return eoFill ? turns.crossings % 2 != 0 : turns.winding != 0
    }
    public func contains(_ point: CGPoint, eoFill: Bool = false) -> Bool { Self.contains(flattened(), point, eoFill: eoFill) }

    // MARK: Parts of it

    public func trimmedPath(from: CGFloat, to: CGFloat) -> Path {
        if from <= 0, to >= 1 { return self }
        return from <= to ? Path(.trimmed(self, from: max(from, 0), to: min(to, 1))) : Path()
    }
    /// What lies between two parts of its length, all its contours one after another.
    func cut(from: CGFloat, to: CGFloat) -> [Element] {
        let lines = flattened(), length = lines.reduce(0) { $0 + $1.length }
        guard length > 0 else { return [] }
        let start = from * length, end = to * length
        var elements: [Element] = [], at: CGFloat = 0
        for line in lines {
            let whole = line.whole, own = line.length
            defer { at += own }
            if at >= start, at + own <= end {
                elements.append(.move(to: whole[0]))
                elements += whole.dropFirst().dropLast(line.isClosed ? 1 : 0).map { .line(to: $0) }
                if line.isClosed { elements.append(.closeSubpath) }
                continue
            }
            var here = at, isOn = false
            for (a, b) in zip(whole, whole.dropFirst()) {
                let step = hypot(b.x - a.x, b.y - a.y)
                defer { here += step }
                guard step > 0, here + step > start, here < end else { continue }
                func point(_ along: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * along / step, y: a.y + (b.y - a.y) * along / step) }
                if !isOn { elements.append(.move(to: point(max(start - here, 0)))); isOn = true }
                elements.append(.line(to: here + step <= end ? b : point(end - here)))
            }
        }
        return elements
    }

    /// The dashes of a line along it. The engine ends each line round (`endsRound`), so there one that ends flat is drawn that much shorter.
    func dashed(_ stroke: StrokeStyle, endsRound: Bool = true) -> Path {
        let total = stroke.dash.reduce(0, +)
        guard total > 0, stroke.dash.allSatisfy({ $0 >= 0 }) else { return self }
        // An odd number of lengths takes turns: what is a dash the first time is a gap the next.
        let lengths = stroke.dash.count % 2 == 0 ? stroke.dash : stroke.dash + stroke.dash
        var path = Path()
        for line in flattened().map(\.whole) {
            var phase = stroke.dashPhase.truncatingRemainder(dividingBy: lengths.reduce(0, +)), index = 0
            if phase < 0 { phase += lengths.reduce(0, +) }
            while phase >= lengths[index] { phase -= lengths[index]; index = (index + 1) % lengths.count }
            var dash: [CGPoint] = index % 2 == 0 ? [line[0]] : [], left = lengths[index] - phase
            func finish() {
                let ends = endsRound && stroke.lineCap == .butt ? Self.shortened(dash, by: stroke.lineWidth / 2) : dash
                // A dash of no length is a dot, unless its ends are flat.
                path.addLines(ends.count == 1 && stroke.lineCap != .butt ? [ends[0], CGPoint(x: ends[0].x + 0.01, y: ends[0].y)] : ends)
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


    // MARK: Strokes

    /// Nothing for a line without a width.
    public func strokedPath(_ style: StrokeStyle) -> Path { style.lineWidth > 0 ? Path(.stroked(self, style)) : Path() }

    /// Whether the engine, which ends and joins every line round, draws a line of this style as it is meant: where that is
    /// round, too thin to tell, or has neither ends nor corners.
    func isDrawnRound(_ style: StrokeStyle) -> Bool {
        if style.lineWidth <= 1.5 || style.lineCap == .round && style.lineJoin == .round { return true }
        guard style.dash.isEmpty || style.lineCap == .round else { return false }
        if segments.count == 1, case .ellipse(let r) = segments[0], r.width > 0, r.height > 0 { return true }
        if segments.count == 1, case .roundedRect(_, let corner, _) = segments[0], min(corner.width, corner.height) > 0 { return true }
        return flattened().allSatisfy { line in
            (line.isClosed || style.lineCap == .round) && (style.lineJoin == .round || !line.isCorner.indices.contains { line.isCorner[$0] && (line.isClosed || $0 > 0 && $0 < line.points.count - 1) })
        }
    }

    /// The outline of its line, to be filled by the nonzero rule.
    func outlined(_ style: StrokeStyle) -> [Element] {
        let half = style.lineWidth / 2
        guard half > 0 else { return [] }
        return (style.dash.isEmpty ? self : dashed(style, endsRound: false)).flattened().flatMap { line -> [Element] in
            let points = line.points, count = points.count
            guard count > 1 else { return [] }
            var outline: [Element] = []
            func contour(_ side: [CGPoint]) {
                outline.append(.move(to: side[0]))
                outline += side.dropFirst().map { .line(to: $0) } + [.closeSubpath]
            }
            /// Along one side; on the way back that is the other.
            func side(_ points: [CGPoint], _ isCorner: [Bool], _ isClosed: Bool) -> [CGPoint] {
                var side: [CGPoint] = []
                for index in 0..<count {
                    let p = points[index]
                    let before = index > 0 || isClosed ? Self.direction(points[(index + count - 1) % count], p) : nil
                    let after = index < count - 1 || isClosed ? Self.direction(p, points[(index + 1) % count]) : nil
                    guard let a = before, let b = after else {
                        let d = (before ?? after)!
                        side.append(CGPoint(x: p.x + d.y * half, y: p.y - d.x * half))
                        continue
                    }
                    side += Self.join(p, a, b, half, isCorner[index] ? style.lineJoin : nil, style.miterLimit)
                }
                return side
            }
            let there = side(points, line.isCorner, line.isClosed), back = side(points.reversed(), line.isCorner.reversed(), line.isClosed)
            if line.isClosed {
                contour(there)
                contour(back)
            } else {
                contour(there + Self.cap(points[count - 1], Self.direction(points[count - 2], points[count - 1]), half, style.lineCap)
                        + back + Self.cap(points[0], Self.direction(points[1], points[0]), half, style.lineCap))
            }
            return outline
        }
    }
    private static func direction(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        let length = max(hypot(b.x - a.x, b.y - a.y), .leastNormalMagnitude)
        return CGPoint(x: (b.x - a.x) / length, y: (b.y - a.y) / length)
    }
    /// The left side of a line about a point where it turns from one direction to another; without a join it only bends there.
    private static func join(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint, _ half: CGFloat, _ join: CGLineJoin?, _ miterLimit: CGFloat) -> [CGPoint] {
        let from = CGPoint(x: p.x + a.y * half, y: p.y - a.x * half), to = CGPoint(x: p.x + b.y * half, y: p.y - b.x * half)
        let turn = atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y)
        // Half as wide as the whole turn: how much farther out the tip of a corner is.
        let cosine = cos(turn / 2), tip = CGPoint(x: (a.y + b.y) / 2, y: -(a.x + b.x) / 2), reach = max(tip.x * tip.x + tip.y * tip.y, 1e-12)
        func miter() -> CGPoint { CGPoint(x: p.x + tip.x / reach * half, y: p.y + tip.y / reach * half) }
        guard let join else { return cosine > 0.5 ? [miter()] : [from, to] }
        // Inside of the turn the two sides cross; by way of the point itself, what they cut off is filled once.
        if turn < 0 { return [from, p, to] }
        switch join {
        case .miter where cosine > 0 && 1 / cosine <= miterLimit: return [miter()]
        case .miter, .bevel: return [from, to]
        case .round: return arc(p, half, from, turn)
        }
    }
    private static func arc(_ center: CGPoint, _ half: CGFloat, _ from: CGPoint, _ turn: CGFloat) -> [CGPoint] {
        let start = atan2(from.y - center.y, from.x - center.x)
        let steps = max(1, Int((abs(turn) / max(2 * acos(max(1 - 0.05 / half, 0)), 0.1)).rounded(.up)))
        return (0...steps).map { CGPoint(x: center.x + half * cos(start + turn * CGFloat($0) / CGFloat(steps)), y: center.y + half * sin(start + turn * CGFloat($0) / CGFloat(steps))) }
    }
    /// From the left side of where a line ends to the right one.
    private static func cap(_ p: CGPoint, _ d: CGPoint, _ half: CGFloat, _ cap: CGLineCap) -> [CGPoint] {
        switch cap {
        case .butt: []
        case .square: [CGPoint(x: p.x + (d.y + d.x) * half, y: p.y + (d.y - d.x) * half), CGPoint(x: p.x + (d.x - d.y) * half, y: p.y + (d.y + d.x) * half)]
        case .round: arc(p, half, CGPoint(x: p.x + d.y * half, y: p.y - d.x * half), .pi)
        }
    }
}
