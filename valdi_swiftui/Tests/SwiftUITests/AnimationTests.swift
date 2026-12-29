import Foundation
import Testing
@testable import SwiftUI

/// What is seen of animations and transitions, frame by frame.
@MainActor struct AnimationTests {
    @Observable final class Model {
        var x: CGFloat = 0; var shows = false; var opacity = 1.0; var other = 0; var ended: [String] = []
    }
    /// Its body is what reads the model.
    private struct Host<V: View>: View { @ViewBuilder let content: () -> V; var body: some View { content() } }
    private func watched<V: View>(_ size: CGSize = CGSize(width: 200, height: 400), @ViewBuilder _ view: @escaping () -> V) -> Screen {
        let screen = Screen(size) { Host(content: view) }
        screen.clock.isWatched = true
        return screen
    }
    private func number(_ screen: Screen, _ name: String) -> Double? { screen.all.compactMap { $0.attributes[name] as? Double }.first }

    @Test func theEngineRunsWhatItKnowsAndTheRestIsRunHere() {
        let model = Model()
        let screen = watched { Text(verbatim: "x").opacity(model.opacity) }
        withAnimation(.easeIn(duration: 1)) { model.opacity = 0 }
        screen.session.update()
        #expect(screen.backend.animated == ["view.opacity"] && number(screen, "opacity") == 0)
        withAnimation(.linear(duration: 1).delay(1)) { model.opacity = 1 }
        // Taken over from the engine in the middle of its way.
        screen.pass(0.5)
        #expect(screen.backend.animated == [] && abs(number(screen, "opacity")! - (1 - UnitCurve.easeIn.value(at: 0.5))) < 0.01)
        screen.pass(5)
        #expect(number(screen, "opacity") == 1)
        let batches = screen.backend.batches
        screen.pass(1)
        #expect(screen.backend.batches == batches)
    }

    @Test func aCustomViewIsEvaluatedForEachFrame() {
        struct Counter: View, Animatable {
            var number: Double
            nonisolated var animatableData: Double { get { MainActor.assumeIsolated { number } } set { MainActor.assumeIsolated { number = newValue } } }
            var body: some View { Text(verbatim: "\(Int(number))") }
        }
        let model = Model()
        let screen = watched { Counter(number: Double(model.x)) }
        withAnimation(.linear(duration: 1)) { model.x = 100 }
        screen.session.update()
        #expect(screen.texts == ["0"])
        screen.pass(0.25)
        #expect(screen.texts == ["25"])
        // Another change on the way, one that is not animated, and one that is.
        model.other += 1
        screen.pass(0.25)
        #expect(screen.texts == ["50"])
        model.x = 7
        screen.session.update()
        #expect(screen.texts == ["7"])
        withAnimation(.linear(duration: 1)) { model.x = 107 }
        screen.pass(0)
        screen.pass(2)
        #expect(screen.texts == ["107"] && !screen.session.isMoving)
    }

    @Test func aShapeOfAnAppsMovesByItsData() {
        struct Wedge: Shape {
            var part: Double
            var animatableData: Double { get { part } set { part = newValue } }
            func path(in rect: CGRect) -> Path { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: rect.width * part, y: 0)) } }
        }
        let model = Model()
        let screen = watched { Wedge(part: Double(model.x)).stroke(.red).frame(width: 100, height: 100) }
        func end() -> Double { (screen.all.last!.attributes["path"] as! [Double])[7] }
        withAnimation(.linear(duration: 1)) { model.x = 1 }
        screen.session.update()
        #expect(end() == 0)
        screen.pass(0.5)
        #expect(end() == 50)
        screen.pass(1)
        #expect(end() == 100)
    }

    @Test func whatHasNothingInBetweenEndsTheMove() {
        struct Line: Shape {
            let x: CGFloat, isBent: Bool
            func path(in rect: CGRect) -> Path { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: x, y: 0)); if isBent { $0.addLine(to: CGPoint(x: 5, y: 5)) } } }
        }
        let model = Model()
        let screen = watched { Line(x: model.x, isBent: model.shows).fill(.red).frame(width: 100, height: 100) }
        func path() -> [Double] { screen.all.compactMap { $0.attributes["path"] as? [Double] }.last! }
        withAnimation(.linear(duration: 1).repeatForever()) { model.x = 50 } completion: { model.ended.append("move") }
        screen.session.update()
        screen.pass(0.5)
        #expect(path().count == 9 && path()[7] == 25)
        withAnimation(.linear(duration: 1)) { model.shows = true }
        screen.session.update()
        let bent = path()
        #expect(bent.count == 12 && model.ended == ["move"])
        screen.pass(0.3)
        #expect(path() == bent && !screen.session.isMoving)
    }

    @Test func aScopeAnimatesOnlyWhatIsInIt() {
        let model = Model()
        let screen = watched {
            HStack(spacing: 0) {
                Text(verbatim: "in").opacity(model.opacity).animation(.easeIn, value: model.opacity)
                Text(verbatim: "out").offset(y: model.x)
                Text(verbatim: "body").scaleEffect(model.x + 1).animation(.easeOut) { $0.opacity(model.opacity) }
            }
        }
        model.opacity = 0.5
        model.x = 10
        screen.session.update()
        #expect(screen.backend.animated == ["view.opacity", "view.opacity"])
        // Its value stays, so its animation is not for this one.
        model.x = 20
        screen.session.update()
        #expect(screen.backend.animated == [])
        var transaction = Transaction(animation: .linear)
        transaction.disablesAnimations = true
        transaction.animation = nil
        withTransaction(transaction) { model.opacity = 1 }
        screen.session.update()
        #expect(screen.backend.animated == [])
    }

    private enum Own: TransactionKey { static let defaultValue = "" }
    @Test func aTransactionCarriesWhatAnAppPutsInIt() {
        let model = Model()
        var seen: [String] = []
        let screen = watched { Text(verbatim: "x").opacity(model.opacity).transaction { seen.append($0[Own.self]); if $0[Own.self] == "slow" { $0.animation = nil } } }
        var slow = Transaction(animation: .linear)
        slow[Own.self] = "slow"
        withTransaction(slow) { model.opacity = 0 }
        screen.session.update()
        #expect(seen.last == "slow" && screen.backend.animated == [])
    }

    @Test func aCompletionRunsOnceAfterTheAnimation() {
        let model = Model()
        let screen = watched { Text(verbatim: "x").opacity(model.opacity) }
        withAnimation(.linear(duration: 1)) {} completion: { model.ended.append("nothing") }
        withAnimation(.linear(duration: 1)) { model.opacity = 0 } completion: { model.ended.append("logical") }
        withAnimation(.default) { model.opacity = 0.5 } completion: { model.ended.append("spring") }
        #expect(model.ended == ["nothing"])
        screen.session.update()
        #expect(model.ended == ["nothing"])
        screen.play(3)
        #expect(Set(model.ended) == ["nothing", "logical", "spring"] && model.ended.count == 3)
        // Where the views show nothing of the change.
        withAnimation { model.x = 1 } completion: { model.ended.append("unseen") }
        #expect(model.ended.last == "unseen")
    }
    /// Observation tells of the first change only.
    @Test func anAnimationHoldsForAViewThatHadChangedAlready() {
        let model = Model()
        let screen = watched { Text(verbatim: "\(model.other)").opacity(model.opacity) }
        model.other = 1
        withAnimation { model.opacity = 0 }
        screen.session.update()
        #expect(screen.backend.animated.contains("view.opacity"))
    }
    @Test func theLogicalEndComesBeforeTheTail() {
        let model = Model()
        let screen = watched { Text(verbatim: "x").opacity(model.opacity) }
        withAnimation(.bouncy(duration: 0.5)) { model.opacity = 0 } completion: { model.ended.append("logical \(Int(screen.clock.time * 10))") }
        screen.session.update()
        screen.play(1)
        withAnimation(.bouncy(duration: 0.5), completionCriteria: .removed) { model.opacity = 1 } completion: { model.ended.append("removed") }
        screen.session.update()
        screen.play(0.5)
        #expect(model.ended == ["logical 5"])
        screen.play(1)
        #expect(model.ended == ["logical 5", "removed"])
    }

    @Test func whatRepeatsForEverGoesOnAndEndsWithItsView() {
        let model = Model()
        let screen = watched { if !model.shows { Circle().rotationEffect(.degrees(model.x)) } }
        withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { model.x = 360 }
        screen.session.update()
        screen.pass(10.25)
        #expect(abs(number(screen, "rotation")! - .pi / 2) < 0.01 && !screen.session.isMoving)
        model.shows = true
        screen.session.update()
        #expect(number(screen, "rotation") == nil)
        let batches = screen.backend.batches
        screen.pass(1)
        #expect(screen.backend.batches == batches)
    }

    @Test func aViewComesAndGoesWithItsTransition() {
        let model = Model()
        struct Turn: Transition {
            func body(content: Content, phase: TransitionPhase) -> some View { content.rotationEffect(.degrees(phase.value * 90)).scaleEffect(phase.isIdentity ? 1 : 0.5) }
        }
        let screen = watched {
            VStack(spacing: 0) {
                if model.shows { Text(verbatim: "turns").transition(Turn()) }
                Text(verbatim: "stays")
            }
        }
        withAnimation(.linear(duration: 1)) { model.shows = true }
        screen.session.update()
        // First as before, then on its way.
        #expect(screen.texts.contains("turns") && Set(screen.backend.animated) == ["view.rotation", "view.scaleX", "view.scaleY"] && number(screen, "rotation") == 0)
        screen.pass(2)
        let place = screen.text("turns"), below = screen.text("stays")
        withAnimation(.linear(duration: 1)) { model.shows = false }
        screen.session.update()
        #expect(screen.texts.contains("turns") && number(screen, "rotation") == .pi / 2)
        // It keeps its place, though the others do no longer make room for it.
        #expect(screen.text("turns").origin == place.origin && screen.text("stays").minY < below.minY)
        #expect(screen.all.first { $0.attributes["rotation"] != nil }!.parent!.attributes["touchEnabled"] as? Bool == false || screen.all.contains { $0.attributes["touchEnabled"] as? Bool == false })
        screen.play(1.1)
        #expect(screen.texts == ["stays"] && !screen.session.isMoving)
    }
    @Test func aViewWithoutATransitionFades() {
        let model = Model()
        var gone = 0
        let screen = watched { VStack { if model.shows { Text(verbatim: "fades").onDisappear { gone += 1 } } } }
        withAnimation(.linear(duration: 1)) { model.shows = true }
        screen.session.update()
        #expect(screen.backend.animated == ["label.opacity"])
        screen.pass(2)
        withAnimation(.linear(duration: 1)) { model.shows = false }
        screen.session.update()
        #expect(number(screen, "opacity") == 0 && screen.texts == ["fades"] && gone == 0)
        // Turned round on its way.
        screen.pass(0.5)
        withAnimation(.linear(duration: 1)) { model.shows = true }
        screen.session.update()
        #expect(number(screen, "opacity") == nil && screen.texts == ["fades"])
        screen.play(3)
        #expect(screen.texts == ["fades"] && gone == 0)
        model.shows = false
        screen.session.update()
        #expect(screen.texts == [] && gone == 1)
    }
    @Test func transitionsAreCombined() {
        let model = Model()
        let screen = watched {
            ZStack {
                if model.shows {
                    Color.red.frame(width: 50, height: 20).transition(.asymmetric(insertion: .push(from: .leading), removal: .move(edge: .bottom).combined(with: .opacity)))
                    Color.blue.transition(.scale(scale: 0.5).animation(.linear(duration: 2)))
                }
            }
        }
        // The blue one brings its animation along.
        model.shows = true
        screen.session.update()
        #expect(Set(screen.backend.animated) == ["view.scaleX", "view.scaleY"])
        screen.pass(3)
        withAnimation(.linear(duration: 1)) { model.shows = false }
        screen.session.update()
        #expect(screen.all.contains { $0.attributes["translationY"] as? Double == 20 } && screen.all.contains { $0.attributes["scaleX"] as? Double == 0.5 })
        #expect(screen.all.filter { $0.attributes["opacity"] as? Double == 0 }.count == 1)
        screen.play(1.1)
        #expect(screen.all.contains { $0.attributes["scaleX"] as? Double == 0.5 })
        screen.play(1)
        #expect(screen.all.count == 1)
    }
    @MainActor @Observable final class Names { var names = ["a", "b", "c"]; var suffix = "" }
    /// The state of what goes may be gone: it is not asked again.
    @Test func whatGoesIsNotEvaluatedAgain() {
        struct Row: View { let list: Names; let index: Int; var body: some View { Text(verbatim: list.names[index] + list.suffix) } }
        let list = Names()
        let screen = watched { VStack { ForEach(Array(list.names.indices), id: \.self) { Row(list: list, index: $0) } } }
        withAnimation(.linear(duration: 1)) { list.names.removeLast(2) }
        screen.session.update()
        #expect(Set(screen.texts) == ["a", "b", "c"])
        list.suffix = "!"
        screen.pass(0.5)
        #expect(Set(screen.texts) == ["a!", "b", "c"])
        screen.play(1)
        #expect(screen.texts == ["a!"])
    }

    @Test func aFingersSpeedGoesIntoTheSpring() {
        let model = Model()
        let screen = watched { Color.red.frame(width: 10, height: 10).offset(x: model.x) }
        var follows = Transaction()
        follows.tracksVelocity = true
        for step in 1...5 {
            withTransaction(follows) { model.x = CGFloat(step * 10) }
            screen.pass(0.01)
        }
        let there = screen.all.last!.frame.minX
        withAnimation(.spring) { model.x = 0 }
        screen.session.update()
        screen.pass(0.02)
        #expect(screen.all.last!.frame.minX > there + 5)
        screen.play(3)
        #expect(abs(screen.all.last!.frame.minX - (there - 50)) < 0.01)
    }
}
