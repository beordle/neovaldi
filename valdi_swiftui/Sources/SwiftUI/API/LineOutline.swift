import Foundation

extension Path {
    /// What its lines cover when they are so wide and their ends are round, as closed contours that do
    /// not cross each other: filled by the even-odd rule, together with a body, they are holes in it.
    ///
    /// How far each point of a fine grid is from the nearest line is known exactly, and the contours are
    /// where that is half the width. So it does not matter how lines cross, meet or lie side by side.
    func outline(ofLines width: CGFloat) -> Path {
        var lines: [(CGPoint, CGPoint)] = []
        var last = CGPoint.zero, first = CGPoint.zero
        func curve(_ steps: Int, _ at: (CGFloat) -> CGPoint) {
            for step in 1...steps {
                let next = at(CGFloat(step) / CGFloat(steps))
                lines.append((last, next))
                last = next
            }
        }
        for element in elements {
            switch element {
            case .move(let to): (last, first) = (to, to)
            case .line(let to): curve(1) { _ in to }
            case .quadCurve(let to, let c):
                let from = last
                curve(12) { t in from * ((1 - t) * (1 - t)) + c * (2 * t * (1 - t)) + to * (t * t) }
            case .curve(let to, let a, let b):
                let from = last
                curve(12) { t in
                    let u = 1 - t
                    return from * (u * u * u) + a * (3 * u * u * t) + (b * (3 * u * t * t) + to * (t * t * t))
                }
            case .closeSubpath:
                curve(1) { _ in first }
            }
        }
        return DistanceField(lines, half: width / 2)?.outline ?? Path()
    }
}

private func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
private func * (a: CGPoint, by: CGFloat) -> CGPoint { CGPoint(x: a.x * by, y: a.y * by) }

private struct DistanceField {
    private let origin: CGPoint, cell: CGFloat, columns: Int, rows: Int
    /// The distance beyond half the width, which is negative on a line.
    private var beyond: [CGFloat]

    init?(_ lines: [(CGPoint, CGPoint)], half: CGFloat) {
        guard let first = lines.first, half > 0 else { return nil }
        var low = first.0, high = first.0
        for point in lines.flatMap({ [$0.0, $0.1] }) {
            (low.x, low.y, high.x, high.y) = (min(low.x, point.x), min(low.y, point.y), max(high.x, point.x), max(high.y, point.y))
        }
        cell = half / 3
        let margin = half + 2 * cell
        origin = CGPoint(x: low.x - margin, y: low.y - margin)
        columns = Int(((high.x - low.x + 2 * margin) / cell).rounded(.up)) + 1
        rows = Int(((high.y - low.y + 2 * margin) / cell).rounded(.up)) + 1
        beyond = Array(repeating: 2 * cell, count: columns * rows)
        for (from, to) in lines {
            func reach(_ a: CGFloat, _ b: CGFloat, _ start: CGFloat, _ count: Int) -> ClosedRange<Int> {
                max(0, Int((min(a, b) - margin - start) / cell))...min(count - 1, Int((max(a, b) + margin - start) / cell) + 1)
            }
            let x = to.x - from.x, y = to.y - from.y, size = x * x + y * y
            for row in reach(from.y, to.y, origin.y, rows) {
                for column in reach(from.x, to.x, origin.x, columns) {
                    let dx = origin.x + CGFloat(column) * cell - from.x, dy = origin.y + CGFloat(row) * cell - from.y
                    let along = size > 0 ? min(max((dx * x + dy * y) / size, 0), 1) : 0
                    let away = ((dx - along * x) * (dx - along * x) + (dy - along * y) * (dy - along * y)).squareRoot() - half
                    if away < beyond[row * columns + column] { beyond[row * columns + column] = away }
                }
            }
        }
    }

    /// The contours pass between neighbours of the grid of which one is on a line and one is not.
    var outline: Path {
        /// Such a pair: the first of the two, and whether the other is below it.
        struct Pair: Hashable { var column, row: Int, isBelow: Bool }
        var next: [Pair: Pair] = [:]
        for row in 0..<(rows - 1) {
            for column in 0..<(columns - 1) {
                let corners = [(column, row), (column + 1, row), (column + 1, row + 1), (column, row + 1)].map { beyond[$0.1 * columns + $0.0] }
                let covered = corners.map { $0 < 0 }
                guard covered.contains(true), covered.contains(false) else { continue }
                let sides = [Pair(column: column, row: row, isBelow: false), Pair(column: column + 1, row: row, isBelow: true),
                             Pair(column: column, row: row + 1, isBelow: false), Pair(column: column, row: row, isBelow: true)]
                // Around the cell, the contour comes in where a line begins and goes out where it ends.
                let entries = (0..<4).filter { !covered[$0] && covered[($0 + 1) % 4] }, exits = (0..<4).filter { covered[$0] && !covered[($0 + 1) % 4] }
                // Where two corners across from each other are covered, the middle tells whether they are one.
                let isJoined = corners.reduce(0, +) < 0
                for entry in entries {
                    let after = (1...3).map { (entry + $0) % 4 }.filter(exits.contains)
                    next[sides[entry]] = sides[isJoined ? after.last! : after.first!]
                }
            }
        }
        func place(_ pair: Pair) -> CGPoint {
            let other = pair.isBelow ? (pair.column, pair.row + 1) : (pair.column + 1, pair.row)
            let a = beyond[pair.row * columns + pair.column], b = beyond[other.1 * columns + other.0], part = a / (a - b)
            return CGPoint(x: origin.x + (CGFloat(pair.column) + (pair.isBelow ? 0 : part)) * cell, y: origin.y + (CGFloat(pair.row) + (pair.isBelow ? part : 0)) * cell)
        }
        var path = Path()
        while let start = next.keys.min(by: { ($0.row, $0.column, $0.isBelow ? 1 : 0) < ($1.row, $1.column, $1.isBelow ? 1 : 0) }) {
            var contour: [CGPoint] = [], at = start
            while let following = next.removeValue(forKey: at) {
                let point = place(at)
                // A point on the way straight on is not needed.
                if contour.count > 1 {
                    let a = contour[contour.count - 2], b = contour[contour.count - 1]
                    if abs((b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x)) < cell * cell * 0.01 { contour.removeLast() }
                }
                contour.append(point)
                at = following
            }
            path.move(to: contour[0])
            contour.dropFirst().forEach { path.addLine(to: $0) }
            path.closeSubpath()
        }
        return path
    }
}
