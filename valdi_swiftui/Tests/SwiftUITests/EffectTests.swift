import Foundation
@testable import CoreGraphics
import Testing
@testable import SwiftUI

@MainActor struct EffectTests {
    private func matrix(_ screen: Screen) -> [Double]? { screen.all.lazy.compactMap { $0.attributes["colorMatrix"] as? [Double] }.first }
    private func apply(_ m: ColorMatrix, _ c: [Double]) -> [Double] { (0..<4).map { row in (0..<4).reduce(m.rows[row * 5 + 4]) { $0 + m.rows[row * 5 + $1] * c[$1] } } }
    private func isNear(_ a: [Double], _ b: [Double]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) < 0.002 } }

    @Test func colorsAreMovedByAMatrix() {
        #expect(matrix(Screen { Color.red.brightness(0.25) }) == ColorMatrix.brightness(0.25).rows)
        #expect(isNear(apply(.invert(1), [0.2, 0.4, 1, 0.5]), [0.8, 0.6, 0, 0.5]))
        #expect(isNear(apply(.contrast(2), [0.5, 0.75, 0.25, 1]), [0.5, 1, 0, 1]))
        #expect(isNear(apply(.saturation(0), [1, 0, 0, 1]), [0.2126, 0.2126, 0.2126, 1]))
        #expect(isNear(apply(.hueRotation(.zero), [0.3, 0.6, 0.1, 1]), [0.3, 0.6, 0.1, 1]))
        #expect(isNear(Array(apply(.hueRotation(.degrees(77)), [0.4, 0.4, 0.4, 1]).prefix(3)), [0.4, 0.4, 0.4]))
        #expect(isNear(apply(.luminanceToAlpha, [1, 1, 1, 1]), [0, 0, 0, 1]) && isNear(apply(.luminanceToAlpha, [0, 0, 0, 1]), [0, 0, 0, 0]))
        #expect(matrix(Screen { Color.red.colorMultiply(.white) }) == ColorMatrix().rows)
    }
    @Test func aBlurIsTwiceAsWideForTheEngine() {
        #expect(Screen { Color.red.blur(radius: 5) }.all.contains { $0.attributes["contentBlur"] as? Double == 10 })
        let opaque = Screen { Color.red.blur(radius: 5, opaque: true) }
        #expect(opaque.all.contains { $0.attributes["isolated"] as? Bool == true && $0.children.last?.attributes["blendMode"] as? String == "destinationIn" })
    }
    @Test func whatIsCutToABoxIsNoLayer() {
        let screen = Screen { Color.red.clipShape(.rect(cornerRadius: 8)).frame(width: 40, height: 40) }
        #expect(screen.all.contains { $0.attributes["slowClipping"] as? Bool == true && $0.attributes["borderRadius"] as? Double == 8 })
        #expect(!screen.all.contains { $0.attributes["isolated"] != nil })
        struct Triangle: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: r.origin); $0.addLine(to: CGPoint(x: r.maxX, y: r.minY)); $0.addLine(to: CGPoint(x: r.minX, y: r.maxY)); $0.closeSubpath() } } }
        let cut = Screen { Color.red.clipShape(Triangle()).frame(width: 40, height: 40) }.all.first { $0.attributes["isolated"] as? Bool == true }!
        #expect(cut.children.last!.attributes["blendMode"] as? String == "destinationIn" && cut.children.last!.children.first?.name == "shape")
    }
    private struct Triangle: Shape { nonisolated func path(in r: CGRect) -> Path { Path { $0.move(to: r.origin); $0.addLine(to: CGPoint(x: r.maxX, y: r.minY)); $0.addLine(to: CGPoint(x: r.minX, y: r.maxY)); $0.closeSubpath() } } }
    /// What lies under it in the color of its shadow.
    private func shadows(_ screen: Screen) -> [RecordingBackend.Node] { screen.all.filter { $0.attributes["colorMatrix"] != nil } }
    @Test func everythingCastsAShadow() {
        let picture = Image(decorative: CGImage(width: 8, height: 4, []), scale: 1)
        for (view, name) in [(AnyView(Triangle().fill(.red).frame(width: 40, height: 40)), "shape"), (AnyView(Circle().stroke(.red, lineWidth: 4).frame(width: 40, height: 40)), "shape"),
                             (AnyView(Image(systemName: "xmark")), "shape"), (AnyView(picture), "ExternalTextureView"), (AnyView(Color.red.frame(width: 40, height: 40).clipShape(Triangle())), "view")] {
            let screen = Screen { view.shadow(color: .black, radius: 5, x: 1, y: 2) }, all = shadows(screen)
            #expect(all.count == 1 && all[0].attributes["contentBlur"] as? Double == 5.8 && all[0].children.map(\.name) == [name])
            // It lies right under what casts it.
            let siblings = all[0].parent!.children, caster = siblings[siblings.firstIndex { $0 === all[0] }! + 1]
            #expect(caster.name == name && all[0].frame.origin == CGPoint(x: caster.frame.minX + 1, y: caster.frame.minY + 2) && all[0].children[0].place.size == caster.place.size)
        }
        #expect(shadows(Screen { Rectangle().fill(.red).shadow(radius: 5) }).isEmpty)
    }
    @Test func aSecondShadowLiesUnderTheFirst() {
        let screen = Screen { Triangle().fill(.red).frame(width: 40, height: 40).shadow(color: .black, radius: 1).shadow(color: .black, radius: 2).shadow(color: .black, radius: 3) }
        #expect(screen.all.compactMap { $0.attributes["contentBlur"] as? Double }.map { ($0 / 1.16).rounded() } == [3, 2, 1])
        let text = Screen { Text(verbatim: "a").shadow(radius: 1).shadow(radius: 2).accessibilityIdentifier("t") }
        #expect(text.all.filter { $0.name == "label" }.count == 2)
        // The copy is not read, and is not what is named.
        #expect(text.all.filter { $0.attributes["accessibilityId"] as? String == "t" }.map(\.name) == ["label"])
        #expect(text.all.first { $0.attributes["accessibilityId"] as? String == "t" }!.parent!.attributes["accessibilityNavigation"] == nil)
    }
    @Test func aMaskIsNotWhatIsDescribed() {
        let screen = Screen { Text(verbatim: "a").mask { Rectangle() }.accessibilityIdentifier("t") }
        #expect(screen.all.first { $0.attributes["accessibilityId"] as? String == "t" }?.name == "label")
    }
    @Test func whatIsCutToACircleIsNoLayerEither() {
        let screen = Screen { Color.red.frame(width: 60, height: 40).clipShape(Circle()) }, box = screen.all.first { $0.attributes["slowClipping"] as? Bool == true }!
        #expect(box.place == CGRect(x: 80, y: 180, width: 40, height: 40) && box.attributes["borderRadius"] as? Double == 20 && screen.boxes(.red) == [CGRect(x: 70, y: 180, width: 60, height: 40)])
    }
    @Test func aMaskIsLaidOutInItsView() {
        let screen = Screen { Color.red.frame(width: 100, height: 40).mask(alignment: .leading) { Circle().frame(width: 20, height: 20) } }
        let mask = screen.all.first { $0.attributes["blendMode"] as? String == "destinationIn" }!
        #expect(mask.children[0].place == CGRect(x: 50, y: 190, width: 20, height: 20))
        #expect(mask.attributes["accessibilityNavigation"] as? String == "ignored")
    }
    @Test func effectsKeepTheIdentityOfTheirView() {
        final class Model { var amount = 0.0 }
        struct Page: View {
            @State var amount = 0.0
            var body: some View { VStack { Color.red.saturation(amount); Button("go") { amount = 1 } } }
        }
        let screen = Screen { Page() }
        screen.send("onTap", toNamed: "go")
        #expect(screen.backend.created == 0 && matrix(screen) == ColorMatrix.saturation(1).rows)
    }

    // MARK: In space

    private func seen(_ pose: Pose, _ x: Double, _ y: Double) -> CGPoint {
        // As the engine does it: scaled, turned, tilted, seen, moved.
        let sx = x * Double(pose.scale.width), sy = y * Double(pose.scale.height), px = sx * cos(pose.turn) - sy * sin(pose.turn), py = sx * sin(pose.turn) + sy * cos(pose.turn)
        let a = pose.tiltX * .pi / 180, b = pose.tiltY * .pi / 180, w = 1 + (sin(b) * px - sin(a) * cos(b) * py) / 900
        return CGPoint(x: (cos(b) * px + sin(a) * sin(b) * py) / w + Double(pose.shift.width), y: cos(a) * py / w + Double(pose.shift.height))
    }
    @Test func whatIsTurnedInSpaceLiesWhereItShould() {
        let size = CGSize(width: 100, height: 60)
        for (x, y, z, degrees) in [(1, 0, 0, 40), (0, 1, 0, -50), (0, 0, 1, 30), (1, 1, 0, 60), (1, 2, 3, 110), (0, 1, 0, 150), (1, 0, 0, 180)] as [(Double, Double, Double, Double)] {
            let pose = Pose(.degrees(degrees), axis: (CGFloat(x), CGFloat(y), CGFloat(z)), anchor: .center, anchorZ: 0, perspective: 1, size)
            var space = CATransform3DIdentity
            space.m34 = -1 / 900
            let wanted = ProjectionTransform(CATransform3DRotate(space, CGFloat(degrees * .pi / 180), CGFloat(x), CGFloat(y), CGFloat(z)))
            for (px, py) in [(-50, -30), (50, -30), (20, 30)] as [(Double, Double)] {
                let w = Double(wanted.m13) * px + Double(wanted.m23) * py + Double(wanted.m33)
                let point = CGPoint(x: (Double(wanted.m11) * px + Double(wanted.m21) * py) / w, y: (Double(wanted.m12) * px + Double(wanted.m22) * py) / w), at = seen(pose, px, py)
                #expect(hypot(point.x - at.x, point.y - at.y) < 0.01, "\(degrees) about \(x) \(y) \(z): \(at), not \(point)")
            }
        }
        // Without perspective it only gets narrower, and its back is seen.
        for degrees in [60.0, 85, 120] {
            let pose = Pose(.degrees(degrees), axis: (0, 1, 0), anchor: .center, anchorZ: 0, perspective: 0, size)
            #expect(pose.tiltY == 0 && abs(Double(pose.scale.width) - cos(degrees * .pi / 180)) < 1e-9 && pose.scale.height == 1)
        }
        #expect(Pose(.degrees(60), axis: (1, 0, 0), anchor: .center, anchorZ: 0, perspective: 1, size).tiltX != 0)
        #expect(Pose(.degrees(180), axis: (0, 1, 0), anchor: .center, anchorZ: 0, perspective: 1, size).scale == CGSize(width: -1, height: 1))
    }
    @Test func aTransformIsAboutTheCorner() {
        let size = CGSize(width: 100, height: 60), t = CGAffineTransform(translationX: 5, y: 7).rotated(by: 0.4).scaledBy(x: 2, y: 0.5), pose = Pose(ProjectionTransform(t), size)
        for corner in [CGPoint.zero, CGPoint(x: 100, y: 60), CGPoint(x: 100, y: 0)] {
            let wanted = corner.applying(t), at = seen(pose, Double(corner.x - 50), Double(corner.y - 30))
            #expect(hypot(wanted.x - at.x - 50, wanted.y - at.y - 30) < 1e-6)
        }
        let screen = Screen { Color.red.frame(width: 100, height: 60).transformEffect(CGAffineTransform(translationX: 5, y: 7)) }
        #expect(screen.all.contains { $0.attributes["translationX"] as? Double == 5 && $0.attributes["translationY"] as? Double == 7 })
    }
    @Test func matricesAreUndone() {
        var m = ProjectionTransform(CGAffineTransform(a: 2, b: 1, c: 0, d: 3, tx: 4, ty: 5))
        m.m13 = 0.01
        let one = m.concatenating(m.inverted())
        #expect(abs(one.m11 - 1) < 1e-9 && abs(one.m13) < 1e-9 && abs(one.m31) < 1e-9 && abs(one.m33 - 1) < 1e-9 && !m.isAffine)
    }
    @Observable final class Model: @unchecked Sendable { var x: CGFloat = 1 }
    @Test func aVisualEffectFollowsTheStateThatOnlyItReads() {
        let model = Model(), screen = Screen { Color.red.visualEffect { effect, _ in effect.offset(x: model.x) } }
        model.x = 7
        screen.session.update()
        #expect(screen.all.contains { $0.attributes["translationX"] as? Double == 7 })
    }
    @Test func anEffectOnlyMovesWhatIsDrawn() {
        struct Half: GeometryEffect { nonisolated func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: size.width / 2, y: 0)) } }
        let screen = Screen { Color.red.frame(width: 100, height: 60).modifier(Half()) }
        #expect(screen.boxes(.red)[0].minX == 50 && screen.all.contains { $0.attributes["translationX"] as? Double == 50 })
        let visual = Screen { Color.red.frame(width: 100, height: 60).visualEffect { effect, place in effect.offset(x: place.size.width).opacity(0.5) } }
        #expect(visual.all.contains { $0.attributes["translationX"] as? Double == 100 } && visual.all.contains { $0.attributes["opacity"] as? Double == 0.5 })
    }
}
