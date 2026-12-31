import Foundation

/// What two areas make together. The curves of the result are lines, too short to see.
extension CGPath {
    public func intersection(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { combined(other, rule) { $0 && $1 } }
    public func union(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { combined(other, rule) { $0 || $1 } }
    public func subtracting(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { combined(other, rule) { $0 && !$1 } }
    public func symmetricDifference(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { combined(other, rule) { $0 != $1 } }
    /// The same area without lines within. One that has none stays as it is, with its curves.
    public func normalized(using rule: CGPathFillRule = .winding) -> CGPath { combined(CGMutablePath(), rule) { a, _ in a } }

    public func lineIntersection(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { line(where: other, rule == .evenOdd) { $0 } }
    public func lineSubtraction(_ other: CGPath, using rule: CGPathFillRule = .winding) -> CGPath { line(where: other, rule == .evenOdd) { !$0 } }

    /// The boundary of what `isIn` says of being in one and in the other: every line of the two, cut where lines cross, is a part
    /// of it when only one of its sides is in. So it does not matter how the two touch, cross or lie on each other.
    private func combined(_ other: CGPath, _ rule: CGPathFillRule, _ isIn: (Bool, Bool) -> Bool) -> CGPath {
        let eoFill = rule == .evenOdd, ours = lines(), theirs = other.lines(), scale = Self.extent(ours + theirs)
        guard scale > 0 else { return CGPath(_elements: []) }
        // Points closer than this are one.
        let near = scale * 1e-7
        var places: [SIMD2<Int64>: [Int]] = [:], points: [CGPoint] = []
        /// The number of a point, that of the one near it if there is one.
        func key(_ p: CGPoint) -> Int {
            let cell = SIMD2(Int64((p.x / near / 4).rounded()), Int64((p.y / near / 4).rounded()))
            for x in -1...1 {
                for y in -1...1 {
                    for index in places[SIMD2(cell.x + Int64(x), cell.y + Int64(y))] ?? [] where hypot(points[index].x - p.x, points[index].y - p.y) <= near * 4 { return index }
                }
            }
            points.append(p)
            places[cell, default: []].append(points.count - 1)
            return points.count - 1
        }
        var pieces: [(from: CGPoint, to: CGPoint)] = [], known: Set<[Int]> = [], turned = 0
        let sides = Self.sides(ours + theirs), parts = Self.cutAtCrossings(sides, near)
        for (a, b) in parts {
            let ends = [key(a), key(b)]
            guard ends[0] != ends[1], !known.contains(ends), !known.contains(ends.reversed()) else { continue }
            known.insert(ends)
            let length = hypot(b.x - a.x, b.y - a.y), beside = min(scale * 1e-6, length * 0.1)
            func isInside(_ side: CGFloat) -> Bool {
                let p = CGPoint(x: (a.x + b.x) / 2 - (b.y - a.y) / length * beside * side, y: (a.y + b.y) / 2 + (b.x - a.x) / length * beside * side)
                return isIn(Self.contains(ours, p, eoFill: eoFill), Self.contains(theirs, p, eoFill: eoFill))
            }
            let one = isInside(1), two = isInside(-1)
            // All go around the inside the same way.
            if one != two { pieces.append(one ? (a, b) : (b, a)); turned += one ? 0 : 1 }
        }
        // Nothing crosses, lies within or goes the other way around: this is it already.
        if theirs.isEmpty, pieces.count == sides.count, parts.count == sides.count, turned == 0 || turned == pieces.count, ours.allSatisfy(\.isClosed) { return CGPath(_elements: _elements) }
        var starts: [Int: [Int]] = [:]
        for (index, piece) in pieces.enumerated() { starts[key(piece.from), default: []].append(index) }
        var used = [Bool](repeating: false, count: pieces.count)
        let path = CGMutablePath()
        for first in pieces.indices where !used[first] {
            var contour = [pieces[first].from], at = first
            while true {
                used[at] = true
                let piece = pieces[at], d = CGPoint(x: piece.to.x - piece.from.x, y: piece.to.y - piece.from.y)
                /// Where contours meet in a point, the sharpest turn towards the inside keeps them apart.
                func turn(_ index: Int) -> CGFloat {
                    let e = CGPoint(x: pieces[index].to.x - pieces[index].from.x, y: pieces[index].to.y - pieces[index].from.y)
                    return atan2(d.x * e.y - d.y * e.x, d.x * e.x + d.y * e.y)
                }
                guard let next = starts[key(piece.to), default: []].filter({ !used[$0] }).max(by: { turn($0) < turn($1) }) else { break }
                contour.append(piece.to)
                at = next
            }
            Self.withoutPointsOnLines(contour, near).map { path.addLines(between: $0); path.closeSubpath() }
        }
        return path
    }
    private static func extent(_ lines: [Polyline]) -> CGFloat {
        let points = lines.flatMap(\.points)
        guard let left = points.map(\.x).min(), let top = points.map(\.y).min() else { return 0 }
        return max(points.map(\.x).max()! - left, points.map(\.y).max()! - top)
    }
    private static func sides(_ lines: [Polyline]) -> [(CGPoint, CGPoint)] {
        lines.flatMap { line in line.points.indices.map { (line.points[$0], line.points[($0 + 1) % line.points.count]) } }
    }
    private static func cutAtCrossings(_ sides: [(CGPoint, CGPoint)], _ near: CGFloat) -> [(CGPoint, CGPoint)] {
        sides.indices.flatMap { index -> [(CGPoint, CGPoint)] in
            let (a, b) = sides[index]
            return cut(a, b, by: sides.indices.lazy.filter { $0 != index }.map { sides[$0] }, near)
        }
    }
    /// A line in the parts between where the others cross or touch it.
    private static func cut<S: Sequence>(_ a: CGPoint, _ b: CGPoint, by others: S, _ near: CGFloat) -> [(CGPoint, CGPoint)] where S.Element == (CGPoint, CGPoint) {
        let d = CGPoint(x: b.x - a.x, y: b.y - a.y), length = hypot(d.x, d.y)
        guard length > near else { return [] }
        let left = min(a.x, b.x) - near, right = max(a.x, b.x) + near, top = min(a.y, b.y) - near, bottom = max(a.y, b.y) + near
        var cuts: [CGFloat] = []
        for (c, e) in others where max(c.x, e.x) >= left && min(c.x, e.x) <= right && max(c.y, e.y) >= top && min(c.y, e.y) <= bottom {
            // Ends of the other that lie on this one.
            for p in [c, e] {
                let along = ((p.x - a.x) * d.x + (p.y - a.y) * d.y) / length, beside = abs((p.x - a.x) * d.y - (p.y - a.y) * d.x) / length
                if beside <= near, along > near, along < length - near { cuts.append(along / length) }
            }
            let f = CGPoint(x: e.x - c.x, y: e.y - c.y), area = d.x * f.y - d.y * f.x
            guard abs(area) > 1e-12 * length * hypot(f.x, f.y) else { continue }
            let t = ((c.x - a.x) * f.y - (c.y - a.y) * f.x) / area, u = ((c.x - a.x) * d.y - (c.y - a.y) * d.x) / area
            if t * length > near, (1 - t) * length > near, u > 0, u < 1 { cuts.append(t) }
        }
        var parts: [(CGPoint, CGPoint)] = [], from = a, last: CGFloat = 0
        for t in cuts.sorted() where (t - last) * length > near {
            let to = CGPoint(x: a.x + d.x * t, y: a.y + d.y * t)
            parts.append((from, to))
            (from, last) = (to, t)
        }
        return parts + [(from, b)]
    }
    private static func withoutPointsOnLines(_ points: [CGPoint], _ near: CGFloat) -> [CGPoint]? {
        var kept: [CGPoint] = []
        for (index, p) in points.enumerated() {
            let a = kept.last ?? points[points.count - 1], b = points[(index + 1) % points.count], length = hypot(b.x - a.x, b.y - a.y)
            let isOnLine = length > 0 && abs((p.x - a.x) * (b.y - a.y) - (p.y - a.y) * (b.x - a.x)) / length < near && (p.x - a.x) * (b.x - p.x) + (p.y - a.y) * (b.y - p.y) > 0
            if !isOnLine { kept.append(p) }
        }
        return kept.count > 2 ? kept : nil
    }

    private func line(where other: CGPath, _ eoFill: Bool, _ isKept: (Bool) -> Bool) -> CGPath {
        let area = other.lines(), near = Self.extent(lines() + area) * 1e-7, sides = Self.sides(area)
        let path = CGMutablePath()
        for line in lines() {
            let whole = line.whole
            var runs: [[CGPoint]] = [], isOn = false, isWhole = true
            for (a, b) in zip(whole, whole.dropFirst()) {
                for (from, to) in Self.cut(a, b, by: sides, near) {
                    guard isKept(Self.contains(area, CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2), eoFill: eoFill)) else { (isOn, isWhole) = (false, false); continue }
                    if isOn { runs[runs.count - 1].append(to) } else { runs.append([from, to]) }
                    isOn = true
                }
            }
            if line.isClosed, isWhole { path.addLines(between: line.points); path.closeSubpath(); continue }
            // What goes on over where the contour starts is one line.
            if line.isClosed, isOn, runs.count > 1, runs[0][0] == whole[0] { runs[0] = runs.removeLast() + runs[0].dropFirst() }
            runs.forEach { path.addLines(between: $0) }
        }
        return path
    }
}
