import Foundation
import CoreGraphics
import Testing
@testable import SwiftUI

@MainActor struct PathTests {
    private let box = CGRect(x: 0, y: 0, width: 40, height: 20)
    private func isNear(_ a: CGRect, _ b: CGRect, _ slack: CGFloat = 0.01) -> Bool {
        abs(a.minX - b.minX) < slack && abs(a.minY - b.minY) < slack && abs(a.width - b.width) < slack && abs(a.height - b.height) < slack
    }

    @Test func aPathIsReadBackFromWhatItSays() {
        var path = Path()
        path.move(to: CGPoint(x: 1, y: 2))
        path.addLine(to: CGPoint(x: 3.5, y: 4))
        path.addQuadCurve(to: CGPoint(x: 5, y: 6), control: CGPoint(x: 7, y: 8))
        path.addCurve(to: CGPoint(x: 9, y: 10), control1: CGPoint(x: 11, y: 12), control2: CGPoint(x: 13, y: 14))
        path.closeSubpath()
        #expect(path.description == "1 2 m 3.5 4 l 7 8 5 6 q 11 12 13 14 9 10 c h")
        #expect(Path(path.description)?.elements == path.elements)
        #expect(Path("1 2 what") == nil)
        #expect(Path(path.cgPath).elements == path.elements)
    }
    @Test func aPathKnowsWhatIsInIt() {
        let ring = Path { $0.addEllipse(in: CGRect(x: 0, y: 0, width: 20, height: 20)); $0.addEllipse(in: CGRect(x: 5, y: 5, width: 10, height: 10)) }
        #expect(ring.contains(CGPoint(x: 2, y: 10)) && ring.contains(CGPoint(x: 10, y: 10)))
        #expect(!ring.contains(CGPoint(x: 10, y: 10), eoFill: true) && !ring.contains(CGPoint(x: 1, y: 1)))
    }
    @Test func anArcGoesTheWayItIsTold() {
        let quarter = Path { $0.addArc(center: .zero, radius: 10, startAngle: .zero, endAngle: .degrees(90), clockwise: false) }
        #expect(isNear(quarter.boundingRect, CGRect(x: 0, y: 0, width: 10, height: 10)))
        let rest = Path { $0.addArc(center: .zero, radius: 10, startAngle: .zero, endAngle: .degrees(90), clockwise: true) }
        #expect(isNear(rest.boundingRect, CGRect(x: -10, y: -10, width: 20, height: 20)))
        let corner = Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 10, y: 0), tangent2End: CGPoint(x: 10, y: 10), radius: 4) }
        #expect(isNear(corner.boundingRect, CGRect(x: 0, y: 0, width: 10, height: 4)))
    }
    @Test func aTrimmedPathIsThatPartOfItsLength() {
        let line = Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 10, y: 0)); $0.addLine(to: CGPoint(x: 10, y: 10)) }
        #expect(isNear(line.trimmedPath(from: 0.25, to: 0.75).boundingRect, CGRect(x: 5, y: 0, width: 5, height: 5)))
        #expect(line.trimmedPath(from: 0.7, to: 0.3).elements.isEmpty)
    }
    @Test func aStrokedPathIsTheOutlineOfItsLine() {
        let line = Path { $0.move(to: CGPoint(x: 10, y: 10)); $0.addLine(to: CGPoint(x: 30, y: 10)) }
        #expect(isNear(line.strokedPath(StrokeStyle(lineWidth: 4)).boundingRect, CGRect(x: 10, y: 8, width: 20, height: 4)))
        #expect(isNear(line.strokedPath(StrokeStyle(lineWidth: 4, lineCap: .square)).boundingRect, CGRect(x: 8, y: 8, width: 24, height: 4)))
        let corner = Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 10, y: 0)); $0.addLine(to: CGPoint(x: 10, y: 10)) }
        #expect(corner.strokedPath(StrokeStyle(lineWidth: 2, lineJoin: .miter)).contains(CGPoint(x: 10.9, y: -0.9)))
        #expect(!corner.strokedPath(StrokeStyle(lineWidth: 2, lineJoin: .bevel)).contains(CGPoint(x: 10.9, y: -0.9)))
    }
    @Test func areasAreJoinedAndCut() {
        let left = Path(CGRect(x: 0, y: 0, width: 10, height: 10)), right = Path(CGRect(x: 5, y: 0, width: 10, height: 10))
        #expect(isNear(left.intersection(right).boundingRect, CGRect(x: 5, y: 0, width: 5, height: 10)))
        #expect(isNear(left.union(right).boundingRect, CGRect(x: 0, y: 0, width: 15, height: 10)))
        #expect(isNear(left.subtracting(right).boundingRect, CGRect(x: 0, y: 0, width: 5, height: 10)))
        let either = left.symmetricDifference(right)
        #expect(either.contains(CGPoint(x: 2, y: 5)) && either.contains(CGPoint(x: 12, y: 5)) && !either.contains(CGPoint(x: 7, y: 5), eoFill: true))
        let line = Path { $0.move(to: CGPoint(x: -5, y: 5)); $0.addLine(to: CGPoint(x: 20, y: 5)) }
        #expect(isNear(line.lineIntersection(left).boundingRect, CGRect(x: 0, y: 5, width: 10, height: 0)))
        #expect(line.lineSubtraction(left).contains(CGPoint(x: 5, y: 5)) == false)
    }
    @Test func aRingStartsAtTheRight() {
        #expect(isNear(Circle().trim(from: 0, to: 0.25).path(in: CGRect(x: 0, y: 0, width: 20, height: 20)).boundingRect, CGRect(x: 10, y: 10, width: 10, height: 10)))
        let screen = Screen { Circle().trim(from: 0, to: 0.25).stroke(.red, style: StrokeStyle(lineWidth: 4, lineCap: .round)).frame(width: 40, height: 40) }
        let line = screen.all.first { $0.attributes["strokeEnd"] as? Double == 0.25 }!
        // The engine starts where the path does: after the size and how it is scaled comes a move to the right side.
        #expect(Array((line.attributes["path"] as! [Double]).prefix(6)) == [40, 40, 1, 1, 40, 20])
        #expect(Circle().path(in: CGRect(x: 0, y: 0, width: 20, height: 20)).offsetBy(dx: 1, dy: 0).box?.rect == CGRect(x: 1, y: 0, width: 20, height: 20))
    }
    @Test(.timeLimit(.minutes(10))) func pointsThatAreNowhereAreLeftOut() {
        let broken = Path { $0.move(to: .zero); $0.addQuadCurve(to: CGPoint(x: 10, y: CGFloat.nan), control: CGPoint(x: 5, y: 5)); $0.addLine(to: CGPoint(x: 10, y: 0)) }
        #expect(broken.description == "0 0 m 10 0 l")
        _ = Screen { broken.stroke(.red, lineWidth: 3) }
        #expect(!Path { $0.addArc(center: .zero, radius: .infinity, startAngle: .zero, endAngle: .degrees(90), clockwise: false) }.contains(.zero))
        for end in [Double.infinity, -.infinity, .nan] { #expect(Path { $0.addArc(center: .zero, radius: 5, startAngle: .zero, endAngle: Angle(radians: end), clockwise: end > 0) }.isEmpty) }
        let far = Path { $0.addArc(center: .zero, radius: 5, startAngle: .zero, endAngle: Angle(radians: 1e18), clockwise: true); $0.addRelativeArc(center: .zero, radius: 5, startAngle: .zero, delta: Angle(radians: 1e18)) }
        #expect(isNear(far.boundingRect, CGRect(x: -5, y: -5, width: 10, height: 10)))
        let huge = Path { $0.move(to: .zero); $0.addQuadCurve(to: CGPoint(x: 1e308, y: 0), control: CGPoint(x: -1e308, y: 1e308)) }
        #expect(!huge.contains(CGPoint(x: 0, y: -1)))
        #expect(broken.applying(CGAffineTransform(scaleX: .infinity, y: 1)).isEmpty)
        #expect(RoundedRectangle(cornerRadius: .infinity).path(in: box).box?.corners.radii.topLeading == 10)
        // Too large a corner makes a capsule, no ellipse.
        #expect(RoundedRectangle(cornerRadius: 100).path(in: box).box?.corners.radii.topLeading == 10)
    }
    @Test func anArcOfAnotherPathIsNotJoined() {
        let arc = Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 10, startAngle: .zero, endAngle: .degrees(90), clockwise: false) }
        for transform in [CGAffineTransform.identity, CGAffineTransform(scaleX: 1, y: 2)] {
            let path = Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 5, y: 0)); $0.addPath(arc, transform: transform) }
            #expect(path.description.hasPrefix(transform.isIdentity ? "0 0 m 5 0 l 60 50 m 60 5" : "0 0 m 5 0 l 60 100 m 60 1"))
        }
        // One that is drawn on goes on from where the path is.
        #expect(Path { $0.move(to: .zero); $0.addArc(center: CGPoint(x: 50, y: 50), radius: 10, startAngle: .zero, endAngle: .degrees(90), clockwise: false) }.description.hasPrefix("0 0 m 60 50 l"))
    }
    @Test func anUnevenBoxIsOneElement() {
        let screen = Screen { UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 0, bottomTrailingRadius: 4, topTrailingRadius: 2).fill(.red).frame(width: 40, height: 20) }
        let node = screen.all.first { $0.attributes["background"] as? String == Color.red.resolved(in: EnvironmentValues()).css }!
        #expect(node.name == "view" && node.attributes["borderRadius"] as? String == "8.0 2.0 4.0 0.0")
    }
    @Test func shapesAreChangedAsTheirPathsAre() {
        #expect(isNear(Rectangle().offset(x: 3, y: 4).path(in: box).boundingRect, CGRect(x: 3, y: 4, width: 40, height: 20)))
        #expect(isNear(Rectangle().scale(0.5).path(in: box).boundingRect, CGRect(x: 10, y: 5, width: 20, height: 10)))
        #expect(isNear(Rectangle().size(width: 10, height: 10, anchor: .bottomTrailing).path(in: box).boundingRect, CGRect(x: 30, y: 10, width: 10, height: 10)))
        #expect(isNear(Rectangle().transform(CGAffineTransform(translationX: 1, y: 1)).path(in: box).boundingRect, CGRect(x: 1, y: 1, width: 40, height: 20)))
        #expect(isNear(Circle().subtracting(Rectangle().offset(x: 20)).path(in: box).boundingRect, CGRect(x: 10, y: 0, width: 10, height: 20), 0.05))
        #expect(AnyShape(Circle()).path(in: box) == Circle().path(in: box))
    }
    @Test func aConcentricBoxLeavesTheSameRoomAllAround() {
        let screen = Screen {
            ConcentricRectangle().fill(.red).padding(10).containerShape(RoundedRectangle(cornerRadius: 30)).frame(width: 100, height: 100)
        }
        let node = screen.all.first { $0.attributes["background"] as? String == Color.red.resolved(in: EnvironmentValues()).css }!
        #expect(node.attributes["borderRadius"] as? Double == 20)
        let relative = Screen { ContainerRelativeShape().fill(.red).padding(10).containerShape(RoundedRectangle(cornerRadius: 30)).frame(width: 100, height: 100) }
        #expect(relative.all.contains { $0.attributes["borderRadius"] as? Double == 20 })
    }
    @Test func fillsAndLinesAreDrawnOverEachOther() {
        let screen = Screen { Circle().fill(.red).stroke(.blue, lineWidth: 2).frame(width: 40, height: 40) }
        let drawn = screen.all.filter { $0.attributes["background"] != nil || $0.attributes["strokeColor"] != nil }.dropFirst()
        #expect(drawn.count == 2 && drawn.last!.attributes["strokeWidth"] as? Double == 2)
    }
}
