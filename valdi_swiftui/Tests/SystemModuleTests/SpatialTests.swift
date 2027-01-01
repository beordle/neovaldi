import Foundation
import Spatial
import SwiftUI
import Testing

/// Angles, turns and places in space.
struct SpatialTests {
    private func near(_ a: Vector3D, _ b: Vector3D) -> Bool { (a - b).length < 1e-9 }

    @Test func angles() {
        #expect(abs(Angle2D(degrees: 180).radians - .pi) < 1e-12 && Angle2D.degrees(90) > .radians(1) && Angle2D(degrees: 90) + .degrees(45) == Angle2D(degrees: 135))
        for (given, wanted) in [(370.0, 10.0), (-190, 170), (540, 180), (90, 90)] { #expect(abs(abs(Angle2D(degrees: given).normalized.degrees) - abs(wanted)) < 1e-9) }
        #expect(abs(Angle2D(degrees: -190).normalized.degrees - 170) < 1e-9)
        #expect(abs(sin(Angle2D(degrees: 30)) - 0.5) < 1e-12 && abs(Angle2D.atan2(y: 1, x: -1).degrees - 135) < 1e-9)
        #expect(Angle(Angle2D(degrees: 20)).degrees == Angle2D(degrees: 20).degrees && Angle2D(Angle(radians: 2)).radians == 2)
    }
    @Test func turns() {
        let quarter = Rotation3D(angle: .degrees(90), axis: .y)
        #expect(near(Vector3D.right.rotated(by: quarter), Vector3D(x: 0, y: 0, z: -1)))
        #expect(abs(quarter.angle.degrees - 90) < 1e-9 && near(Vector3D(quarter.axis), .up) && (quarter * quarter.inverse).isApproximatelyEqual(to: .identity))
        // The one on the right comes first.
        let tilt = Rotation3D(angle: .degrees(90), axis: .x)
        #expect(near(Vector3D.up.rotated(by: quarter * tilt), Vector3D.up.rotated(by: tilt).rotated(by: quarter)))
        #expect(Rotation3D(angle: .degrees(90), axis: .zero).isIdentity)
        for angle in stride(from: 0.0, through: 350, by: 25) {
            for axis in [RotationAxis3D.x, .xy, .xyz, RotationAxis3D(x: -1, y: 2, z: 0.3)] {
                let turn = Rotation3D(angle: .degrees(angle), axis: axis), front = Vector3D.forward.rotated(by: turn), up = Vector3D.up.rotated(by: turn)
                #expect(Rotation3D(forward: front, up: up).isApproximatelyEqual(to: turn))
                let (swing, twist) = turn.swingTwist(twistAxis: .z)
                #expect((swing * twist).isApproximatelyEqual(to: turn) && abs(swing.vector.z) < 1e-9)
            }
        }
        for (a, b) in [(Vector3D.up, Vector3D.right), (.up, -.up), (.right, -.right), (.up, .up), (Vector3D(x: 1, y: 2, z: 3), Vector3D(x: -3, y: 1, z: 0))] {
            #expect(near(a.normalized.rotated(by: a.rotation(to: b)), b.normalized))
        }
    }
    @Test func theWayBetweenTwoTurns() {
        let from = Rotation3D.identity, to = Rotation3D(angle: .degrees(80), axis: .z)
        #expect(abs(Rotation3D.slerp(from: from, to: to, t: 0.25).angle.degrees - 20) < 1e-9)
        #expect(abs((to * 0.5).angle.degrees - 40) < 1e-9)
        let long = Rotation3D.slerp(from: from, to: to, t: 0.5, along: .longest)
        #expect(near(Vector3D.right.rotated(by: long), Vector3D.right.rotated(by: Rotation3D(angle: .degrees(-140), axis: .z))))
    }
    @Test func placesAndSizes() {
        let point = Point3D(x: 1, y: 2, z: 2), pivot = Point3D(x: 1, y: 0, z: 2)
        #expect(point.distance(to: .zero) == 3 && point - pivot == Vector3D(x: 0, y: 2, z: 0))
        #expect(point.rotated(by: Rotation3D(angle: .degrees(90), axis: .z), around: pivot).isApproximatelyEqual(to: Point3D(x: -1, y: 0, z: 2)))
        #expect(Vector3D.right.cross(.up) == .forward && Vector3D(x: 3, y: 4, z: 0).projected(.right) == Vector3D(x: 3, y: 0, z: 0))
        #expect(Vector3D(x: 1, y: -1, z: 0).reflected(.up) == Vector3D(x: 1, y: 1, z: 0) && Size3D.one * 2 == Size3D(width: 2, height: 2, depth: 2))
        #expect(Vector3D.zero.normalized == .zero)
    }
}
