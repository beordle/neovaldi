import Foundation
import Testing
@testable import SwiftUI

/// The numbers behind animations: vectors, curves, springs, and animations as functions of time.
@MainActor struct MotionTests {
    private func near(_ a: Double, _ b: Double, _ by: Double = 0.01) -> Bool { abs(a - b) < by }

    @Test func vectorsMix() {
        let a = AnimatablePair(1.0, AnimatablePair(CGFloat(2), Float(3))), b = AnimatablePair(3.0, AnimatablePair(CGFloat(6), Float(-1)))
        #expect(a.interpolated(towards: b, amount: 0.5) == AnimatablePair(2, AnimatablePair(4, 1)))
        #expect(a.magnitudeSquared == 14)
        var many = AnimatableValues(1.0, CGFloat(2), Float(3))
        #expect(many + many == AnimatableValues(2, 4, 6) && many - many == .zero && many.magnitudeSquared == 14)
        many.scale(by: 2)
        let (first, _, last) = many.value
        #expect(first == 2 && last == 6)
        var insets = EdgeInsets()
        insets.animatableData = EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4).animatableData
        #expect(insets == EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4))
        #expect(CGRect(x: 1, y: 2, width: 3, height: 4).animatableData.second.second == 4)
        #expect(Numbers() + Numbers(values: [1, 2]) == Numbers(values: [1, 2]) && (Numbers() - Numbers(values: [1])).values == [-1])
    }

    @Test func curvesStartAndEndWhereTheyShould() {
        for curve in [UnitCurve.linear, .easeIn, .easeOut, .easeInOut, .circularEaseIn, .circularEaseOut, .circularEaseInOut, .circularEaseInOut.inverse] {
            #expect(near(curve.value(at: 0), 0, 1e-6) && near(curve.value(at: 1), 1, 1e-6))
            for x in stride(from: 0.05, to: 1, by: 0.1) {
                #expect(near(curve.inverse.value(at: curve.value(at: x)), x, 1e-3), "\(curve) at \(x)")
                #expect(near(curve.velocity(at: x), (curve.value(at: x + 1e-4) - curve.value(at: x - 1e-4)) / 2e-4, 1e-2), "\(curve) at \(x)")
            }
        }
        #expect(near(UnitCurve.easeInOut.value(at: 0.5), 0.5) && UnitCurve.easeIn.value(at: 0.25) < 0.13 && UnitCurve.easeOut.value(at: 0.25) > 0.37)
        #expect(UnitCurve.linear.value(at: 7) == 1)
    }

    @Test func springsAreTheSameHoweverTheyAreSaid() {
        let one = Spring(duration: 0.5, bounce: 0.3)
        #expect(one.mass == 1 && near(one.stiffness, 157.9, 0.1) && near(one.damping, 17.6, 0.1))
        let other = Spring(mass: 1, stiffness: 100, damping: 10)
        #expect(near(other.duration, 0.63) && near(other.bounce, 0.5) && near(other.dampingRatio, 0.5))
        #expect(Spring(stiffness: 100, damping: 50).dampingRatio == 1 && Spring(stiffness: 100, damping: 50, allowOverDamping: true).dampingRatio == 2.5)
        #expect(near(Spring(settlingDuration: 2, dampingRatio: 0.7).settlingDuration, 2))
        #expect(near(Spring.bouncy.bounce, 0.3) && near(Spring.snappy(extraBounce: 0.1).bounce, 0.25) && near(Spring(duration: 1, bounce: -0.5).bounce, -0.5))
    }
    @Test(arguments: [0.3, 1.0, 1.8]) func aSpringMovesByItsForce(_ ratio: Double) {
        let spring = Spring(response: 0.6, dampingRatio: ratio)
        // Small steps by the force come to where the formula says, whatever the damping.
        var place = 0.0, speed = 3.0, time = 0.0
        while time < 0.4 {
            speed += spring.force(target: 10, position: place, velocity: speed) * 1e-5
            place += speed * 1e-5
            time += 1e-5
        }
        #expect(near(spring.value(target: 10, initialVelocity: 3, time: time), place, 0.01))
        #expect(near(spring.velocity(target: 10, initialVelocity: 3, time: time), speed, 0.05))
        var stepped = 0.0, steppedSpeed = 3.0
        for _ in 0..<40 { spring.update(value: &stepped, velocity: &steppedSpeed, target: 10, deltaTime: 0.01) }
        #expect(near(stepped, place, 0.01))
        #expect(abs(spring.value(target: 1.0, time: spring.settlingDuration) - 1) <= 0.0011)
        #expect(near(spring.value(fromValue: CGPoint(x: 5, y: 0), toValue: CGPoint(x: 15, y: 0), initialVelocity: CGPoint(x: 3, y: 0), time: time).x, 5 + place, 0.01))
    }

    private func at(_ animation: Animation, _ time: Double) -> Double? {
        var context = AnimationContext<Double>(environment: EnvironmentValues())
        return animation.animate(value: 100, time: time, context: &context)
    }
    @Test func animationsAreFunctionsOfTime() {
        #expect(at(.linear(duration: 2), 1) == 50 && at(.linear(duration: 2), 2) == nil)
        #expect(at(.linear(duration: 2).speed(2), 0.5) == 50 && at(.linear(duration: 2).delay(1), 0.5) == 0 && at(.linear(duration: 2).delay(1), 2) == 50)
        let turns = Animation.linear(duration: 1).repeatCount(3)
        #expect(near(at(turns, 0.25)!, 25) && near(at(turns, 1.25)!, 75) && near(at(turns, 2.25)!, 25) && at(turns, 3) == nil)
        #expect(near(at(.linear(duration: 1).repeatForever(autoreverses: false), 7.25)!, 25))
        #expect(near(at(.default, 0.2)!, Spring(response: 0.55, dampingRatio: 1).value(target: 100, time: 0.2)) && at(.default, 5) == nil)
        #expect(near(at(.timingCurve(0.42, 0, 0.58, 1, duration: 1), 0.5)!, 50))
        #expect(Animation.default != .spring(response: 0.55, dampingFraction: 1) && Animation.default == .default && Animation.easeIn == .easeIn(duration: 0.35))
        #expect(Animation.linear.delay(1) != .linear.delay(2) && Set([Animation.linear, .linear, .easeIn]).count == 2)
        #expect(Animation.linear(duration: 2).speed(2).plan?.engineForm == Animation.linear(duration: 1).plan?.engineForm)
    }

    /// One of an app's own, that keeps something.
    private struct Steps: CustomAnimation {
        let count: Int
        enum Calls: AnimationStateKey { static let defaultValue = 0 }
        func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
            context.state[Calls.self] += 1
            return context.state[Calls.self] > count ? nil : value.scaled(by: Double(context.state[Calls.self]) / Double(count))
        }
    }
    @Test func anAppsOwnAnimationKeepsItsState() {
        var motion = Motion(0.0), transaction = Transaction()
        var ended = 0
        transaction.addAnimationCompletion(criteria: .removed) { ended += 1 }
        motion.move(to: 10, transaction, Animation(Steps(count: 4)), EnvironmentValues(), at: 0)
        transaction.completions[0].close()
        #expect((0..<3).map { _ in motion.value(at: 0) } == [2.5, 5, 7.5] && ended == 0)
        #expect(motion.value(at: 0) == 10 && motion.isMoving)
        #expect(motion.value(at: 0) == 10 && !motion.isMoving && ended == 1)
    }

    @Test func aSpringTakesOverWithItsSpeedAndCurvesAddUp() {
        var spring = Motion(0.0)
        spring.move(to: 100, Transaction(), .spring(duration: 1), EnvironmentValues(), at: 0)
        let before = spring.value(at: 0.2), speed = (before - spring.value(at: 0.2)) // the same moment, the same place
        #expect(speed == 0)
        spring.move(to: 0, Transaction(), .spring(duration: 1), EnvironmentValues(), at: 0.2)
        // It goes on where it went for a moment before it turns.
        #expect(spring.value(at: 0.21) > before)
        #expect(spring.value(at: 9) == 0 && !spring.isMoving)

        var curve = Motion(0.0)
        curve.move(to: 100, Transaction(), .linear(duration: 1), EnvironmentValues(), at: 0)
        curve.move(to: 200, Transaction(), .linear(duration: 1), EnvironmentValues(), at: 0.5)
        #expect(near(curve.value(at: 0.75), 75 + 25) && near(curve.value(at: 1.25), 100 + 75) && curve.value(at: 2) == 200)
    }
}
