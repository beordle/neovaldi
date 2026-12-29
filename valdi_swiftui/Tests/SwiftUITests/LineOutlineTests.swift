import Foundation
import Testing
@testable import SwiftUI

@MainActor @Suite("The outline of lines") struct LineOutlineTests {
    /// Whether the even-odd rule fills a point of closed contours made of lines.
    private func fills(_ path: Path, _ p: CGPoint) -> Bool {
        var inside = false, last = CGPoint.zero, first = CGPoint.zero
        func edge(_ a: CGPoint, _ b: CGPoint) {
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
        }
        path.forEach { element in
            switch element {
            case .move(let to): (last, first) = (to, to)
            case .line(let to): edge(last, to); last = to
            case .closeSubpath: edge(last, first); last = first
            default: Issue.record("a contour is made of lines")
            }
        }
        return inside
    }
    private func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let x = b.x - a.x, y = b.y - a.y, size = x * x + y * y
        let t = size > 0 ? min(max(((p.x - a.x) * x + (p.y - a.y) * y) / size, 0), 1) : 0
        return hypot(p.x - a.x - t * x, p.y - a.y - t * y)
    }
    /// The points where the outline and the distance to the lines do not agree, but for those at the very edge.
    private func disagreements(_ lines: Path, _ width: CGFloat) -> Int {
        // A corner between two lines is cut off by less than half a cell of the grid it is found on.
        let tolerance = width / 6 * 0.45
        var pieces: [(CGPoint, CGPoint)] = [], last = CGPoint.zero, first = CGPoint.zero
        lines.forEach { element in
            switch element {
            case .move(let to): (last, first) = (to, to)
            case .line(let to): pieces.append((last, to)); last = to
            case .closeSubpath: pieces.append((last, first)); last = first
            case .quadCurve(let to, let c):
                let from = last
                for step in 1...24 {
                    let t = CGFloat(step) / 24, u = 1 - t
                    let p = CGPoint(x: u * u * from.x + 2 * u * t * c.x + t * t * to.x, y: u * u * from.y + 2 * u * t * c.y + t * t * to.y)
                    pieces.append((last, p)); last = p
                }
            case .curve(let to, let a, let b):
                let from = last
                for step in 1...24 {
                    let t = CGFloat(step) / 24, u = 1 - t, x = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
                    let p = CGPoint(x: x.0 * from.x + x.1 * a.x + x.2 * b.x + x.3 * to.x, y: x.0 * from.y + x.1 * a.y + x.2 * b.y + x.3 * to.y)
                    pieces.append((last, p)); last = p
                }
            }
        }
        let outline = lines.outline(ofLines: width)
        var wrong = 0
        for x in stride(from: -1.03, to: 25, by: 0.47) {
            for y in stride(from: -1.07, to: 25, by: 0.47) {
                let p = CGPoint(x: x, y: y), away = pieces.map { distance(p, $0.0, $0.1) }.min() ?? 99
                if abs(away - width / 2) > tolerance, fills(outline, p) != (away < width / 2) { wrong += 1 }
            }
        }
        return wrong
    }

    @Test func linesThatCrossMeetAndCloseAreCoveredOnce() {
        let grid = CGRect(x: 0, y: 0, width: 24, height: 24)
        for lines in ["M6 6 L18 18 M18 6 L6 18", "M4 7.5 L12 12 L20 7.5 M12 12 L12 21", "O 12 12 5", "M12 9 L12.1 9", "M4 4 L20 4 L20 20 L4 20 Z M4 12 L20 12", "M3 12 L21 12 M12 12 L12 3"] {
            #expect(disagreements(SymbolDrawing.path(lines, in: grid), 1.4) == 0, "\(lines)")
        }
    }
    @Test func anyLinesAreCoveredOnce() {
        var state: UInt64 = 7
        func random() -> CGFloat { state = state &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((state >> 33) % 21) + 2 }
        for seed in 0..<60 {
            var lines = Path()
            for _ in 0...(seed % 4) {
                lines.move(to: CGPoint(x: random(), y: random()))
                for _ in 0...(seed % 3) { lines.addLine(to: CGPoint(x: random(), y: random())) }
                if seed % 5 == 0 { lines.closeSubpath() }
            }
            #expect(disagreements(lines, 0.9) == 0, "seed \(seed)")
        }
    }
    @Test func theMarksOfEverySymbolAreHoles() {
        let grid = CGRect(x: 0, y: 0, width: 24, height: 24)
        for (name, outline) in iconOutlines.sorted(by: { $0.key < $1.key }) {
            let marks = SymbolDrawing.path(SymbolDrawing.parts(of: name, outline).onTop, in: grid)
            if !marks.isEmpty { #expect(disagreements(marks, 1.4) <= 1, "\(name)") }
            // Where lines meet at a sharp angle more of the corner is cut off.
            #expect(disagreements(SymbolDrawing.path(outline, in: grid), 2) <= 1, "\(name) on a plate")
        }
    }
}
