import Foundation
import Testing
@testable import SwiftUI

/// Views that move by themselves, and views that move as one.
@MainActor struct AnimatorTests {
    @Observable final class Model { var shows = false; var count = 0; var text = "19"; var chosen = "a" }
    private struct Host<V: View>: View { @ViewBuilder let content: () -> V; var body: some View { content() } }
    private func watched<V: View>(@ViewBuilder _ view: @escaping () -> V) -> Screen {
        let screen = Screen(CGSize(width: 200, height: 400)) { Host(content: view) }
        screen.clock.isWatched = true
        return screen
    }
    private func near(_ a: Double, _ b: Double, _ by: Double = 0.01) -> Bool { abs(a - b) < by }

    @Test func keyframesGoThroughTheirValues() {
        struct Values { var angle = Angle.zero, scale = 1.0, name = 0.0 }
        let line = KeyframeTimeline(initialValue: Values()) {
            KeyframeTrack(\.angle) {
                CubicKeyframe(.degrees(10), duration: 0.5)
                CubicKeyframe(.degrees(30), duration: 0.5)
                CubicKeyframe(.degrees(0), duration: 1)
            }
            KeyframeTrack(\.scale) {
                LinearKeyframe(2, duration: 1)
                MoveKeyframe(5)
                if Bool(true) { SpringKeyframe(1, duration: 0.5, spring: .snappy) } else { MoveKeyframe(0) }
                for step in 1...2 { LinearKeyframe(Double(step), duration: 0.1) }
            }
        }
        #expect(near(line.duration, 2) && line.value(time: 0).scale == 1 && line.value(time: 0.5).scale == 1.5)
        #expect(line.value(time: 1).scale == 5 && line.value(progress: 1).scale == 2 && line.value(time: 9).angle == .zero)
        #expect(near(line.value(time: 0.5).angle.degrees, 10) && near(line.value(time: 1).angle.degrees, 30))
        // Smooth through each: the speed before and after it is the same.
        for time in [0.5, 1.0] {
            func at(_ time: Double) -> Double { line.value(time: time).angle.degrees }
            #expect(near((at(time) - at(time - 1e-4)) / 1e-4, (at(time + 1e-4) - at(time)) / 1e-4, 0.1))
        }
        let point = KeyframeTimeline(initialValue: CGPoint.zero) {
            LinearKeyframe(CGPoint(x: 0, y: 100), duration: 0.3)
            LinearKeyframe(.zero, duration: 0.7)
        }
        #expect(near(Double(point.value(time: 0.15).y), 50) && point.duration == 1)
    }

    @Test func aCurveThatStandsUprightIsNotEndlesslyFast() {
        struct Values { var x = 0.0, still = 0.0, smooth = 0.0 }
        let line = KeyframeTimeline(initialValue: Values()) {
            KeyframeTrack(\.x) { LinearKeyframe(100, duration: 0.3, timingCurve: .circularEaseIn); SpringKeyframe(0, duration: 0.5) }
            KeyframeTrack(\.still) { LinearKeyframe(0, duration: 0.3, timingCurve: .circularEaseIn); SpringKeyframe(0, duration: 0.5) }
            KeyframeTrack(\.smooth) { CubicKeyframe(50, duration: 0.3); LinearKeyframe(100, duration: 0.5, timingCurve: .circularEaseOut) }
        }
        for time in stride(from: 0.0, through: 0.8, by: 0.05) {
            let there = line.value(time: time)
            #expect(abs(there.x) < 1000 && there.still == 0 && abs(there.smooth) < 1000, "\(there) at \(time)")
        }
        // Another timeline that takes over at the very beginning goes on as fast.
        let upright = KeyframeTimeline(initialValue: 0.0) { LinearKeyframe(100, duration: 1, timingCurve: .circularEaseOut) }
        let next = KeyframeTimeline(value: 0, velocities: KeyframeTimeline<Double>.Moment(timeline: upright, time: 0), KeyframeTrack { SpringKeyframe(0.0, duration: 1) })
        #expect(next.value(time: 0) == 0 && next.value(time: 0.1).isFinite)
    }

    @Test func aKeyframeAnimatorPlaysWhenTold() {
        let model = Model()
        let screen = watched {
            Text(verbatim: "x").keyframeAnimator(initialValue: 0.0, trigger: model.count) { $0.offset(x: $1).accessibilityIdentifier("\(Int($1.rounded()))") } keyframes: { _ in
                LinearKeyframe(100, duration: 1)
            }
        }
        func value() -> String? { screen.all.compactMap { $0.attributes["accessibilityId"] as? String }.first }
        screen.play(1)
        #expect(value() == "0")
        model.count = 1
        screen.session.update()
        screen.play(0.5)
        #expect(value() == "50")
        screen.play(1)
        #expect(value() == "100" && !screen.session.isMoving)
        let again = watched { KeyframeAnimator(initialValue: 0.0) { Text(verbatim: "\(Int($0.rounded()))") } keyframes: { _ in LinearKeyframe(100, duration: 1) } }
        again.play(2.25)
        #expect(again.texts == ["25"] && !again.session.isMoving)
    }

    @Test func aKeyframeAnimatorRunsWhileItRepeats() {
        let model = Model()
        let screen = watched {
            KeyframeAnimator(initialValue: 0.0, repeating: model.shows) { Text(verbatim: "\(Int($0.rounded()))") } keyframes: { _ in MoveKeyframe(20); LinearKeyframe(120, duration: 1) }
        }
        #expect(screen.texts == ["20"] && !screen.session.isMoving)
        screen.play(1.5)
        #expect(screen.texts == ["20"])
        model.shows = true
        screen.session.update()
        screen.play(0.5)
        #expect(screen.texts == ["70"])
        screen.play(1)
        #expect(screen.texts == ["70"])
        model.shows = false
        screen.session.update()
        screen.play(0.5)
        #expect(screen.texts == ["20"] && !screen.session.isMoving)
    }

    @Test func anAnimatorWithoutPhasesSaysSo() {
        let screen = watched { VStack { PhaseAnimator([Int]()) { Text(verbatim: "\($0)") }; Text(verbatim: "other") } }
        screen.play(0.1)
        #expect(screen.texts == ["动画没有阶段", "other"])
    }

    @Test func phasesFollowEachOther() {
        let model = Model()
        var asked: [Int] = []
        let screen = watched { PhaseAnimator([0, 1, 2], trigger: model.count) { Text(verbatim: "\($0)") } animation: { asked.append($0); return .linear(duration: 1) } }
        screen.play(3)
        #expect(screen.texts == ["0"] && asked == [])
        model.count = 1
        screen.session.update()
        #expect(screen.texts == ["1"])
        screen.play(1.1)
        #expect(screen.texts == ["2"])
        screen.play(1.1)
        #expect(screen.texts == ["0"])
        screen.play(3)
        #expect(screen.texts == ["0"] && asked == [1, 2, 0])
        let loop = watched { Text(verbatim: "x").phaseAnimator([1.0, 0.5]) { $0.opacity($1) } animation: { _ in .easeInOut(duration: 0.5) } }
        #expect(loop.backend.animated == ["view.opacity"])
        loop.play(0.45)
        #expect(loop.all.contains { $0.attributes["opacity"] as? Double == 0.5 })
        loop.play(0.1)
        #expect(loop.all.contains { $0.attributes["opacity"] as? Double == 1 })
    }

    @Test func aTimelineFollowsItsSchedule() {
        var dates: [Date] = []
        let start = Date()
        let screen = watched { TimelineView(.periodic(from: start, by: 1)) { context in let _ = dates.append(context.date); Text(verbatim: "\(Int(context.date.timeIntervalSince(start).rounded()))") } }
        #expect(screen.texts == ["0"])
        screen.play(2.6)
        #expect(screen.texts == ["2"])
        #expect(dates.count < 6)
        screen.pass(60)
        #expect(screen.texts == ["62"])
        let model = Model()
        var frames = 0
        let moving = watched { TimelineView(.animation(paused: model.shows)) { _ in let _ = frames += 1; Color.red } }
        moving.play(0.5)
        #expect(frames > 25)
        model.shows = true
        moving.pass(0.01)
        let count = frames
        moving.play(1)
        #expect(frames <= count + 1)
        #expect(Array(EveryMinuteTimelineSchedule().entries(from: Date(timeIntervalSinceReferenceDate: 90), mode: .normal).prefix(2)).map(\.timeIntervalSinceReferenceDate) == [60, 120])
        // One that has yet to begin shows what it is now, and then nothing new before its start.
        dates = []
        let now = Date(), later = watched { TimelineView(.periodic(from: now.addingTimeInterval(5), by: 1)) { context in let _ = dates.append(context.date); Text(verbatim: "x") } }
        later.play(4)
        #expect(Set(dates.map { $0.timeIntervalSince(now).rounded() }) == [0])
        later.play(2.5)
        #expect(Set(dates.map { $0.timeIntervalSince(now).rounded() }) == [0, 5, 6])
        let past = watched { TimelineView(.explicit([start.addingTimeInterval(-20), start.addingTimeInterval(-10)])) { Text(verbatim: "\(Int($0.date.timeIntervalSince(start).rounded()))") } }
        #expect(past.texts == ["-10"])
    }
    @Test func aWheelTurnsBySpokes() {
        let screen = watched { ProgressView() }
        func turned() -> [Double] { screen.all.compactMap { $0.attributes["rotation"] as? Double } }
        #expect(screen.all.filter { $0.attributes["borderRadius"] != nil }.count == 8)
        var seen: Set<[Double]> = [turned()]
        for _ in 0..<8 {
            screen.play(0.12)
            seen.insert(turned())
        }
        #expect(seen.count == 8)
    }
    @Test func aLongPastIsPassed() {
        let start = Date(), dates = (0..<20_000).map { start.addingTimeInterval(Double($0 - 20_000) * 60) }
        let screen = watched { TimelineView(.explicit(dates + [start.addingTimeInterval(60)])) { Text(verbatim: "\(Int($0.date.timeIntervalSince(start).rounded()))") } }
        #expect(screen.texts == ["-60"])
        screen.pass(70)
        #expect(screen.texts == ["60"])
    }

    @Test func aViewGoesOnFromAnother() {
        struct Page: View {
            let model: Model
            @Namespace private var space
            var body: some View {
                VStack(spacing: 0) {
                    if !model.shows { Color.red.matchedGeometryEffect(id: "box", in: space).frame(width: 20, height: 20) }
                    Spacer()
                    if model.shows { Color.blue.matchedGeometryEffect(id: "box", in: space).frame(width: 100, height: 60) }
                }
            }
        }
        let model = Model()
        let screen = watched { Page(model: model) }
        func box(_ color: Color) -> CGRect? {
            let css = color.resolved(in: EnvironmentValues()).css
            return screen.all.first { $0.attributes["background"] as? String == css }?.frame
        }
        let small = box(.red)!
        withAnimation(.linear(duration: 1)) { model.shows = true }
        screen.session.update()
        // Both on their way to where the new one is; the old one goes.
        let large = box(.blue)!
        #expect(large.size == CGSize(width: 100, height: 60) && box(.red) == large && Set(screen.backend.animated).isSuperset(of: ["view.left", "view.top", "view.width", "view.height"]))
        screen.play(1.2)
        #expect(box(.red) == nil && box(.blue) == large && small != large)
    }
    @Test func aMarkFollowsWhatIsChosen() {
        struct Page: View {
            let model: Model
            @Namespace private var space
            var body: some View {
                HStack(spacing: 0) {
                    ForEach(["a", "bbbb"], id: \.self) { name in Text(verbatim: name).matchedGeometryEffect(id: name, in: space) }
                }.background { Color.red.matchedGeometryEffect(id: model.chosen, in: space, isSource: false) }
            }
        }
        let model = Model()
        let screen = watched { Page(model: model) }
        func mark() -> CGRect { screen.all.first { $0.attributes["background"] as? String == Color.red.resolved(in: EnvironmentValues()).css }!.frame }
        #expect(mark() == screen.text("a"))
        model.chosen = "bbbb"
        screen.session.update()
        #expect(mark() == screen.text("bbbb"))
    }

    @Test func numbersChangeDigitByDigit() {
        let model = Model()
        let screen = watched { Text(verbatim: model.text).contentTransition(.numericText()) }
        func letters() -> [String] { screen.texts.sorted() }
        #expect(letters() == ["1", "9"] && screen.all.contains { $0.attributes["accessibilityLabel"] as? String == "19" })
        withAnimation(.linear(duration: 1)) { model.text = "18" }
        screen.session.update()
        #expect(letters() == ["1", "8", "9"] && screen.backend.animated.contains("label.translationY"))
        screen.play(1.1)
        #expect(letters() == ["1", "8"] && !screen.session.isMoving)
        model.text = "7"
        screen.session.update()
        #expect(letters() == ["7"])
    }
    @Test func contentFadesIntoOther() {
        let model = Model()
        let screen = watched { VStack { Text(verbatim: model.text); Text(verbatim: model.text + "!").contentTransition(.identity) }.contentTransition(.opacity) }
        withAnimation(.linear(duration: 1)) { model.text = "20" }
        screen.session.update()
        #expect(screen.texts.sorted() == ["19", "20", "20!"])
        screen.play(1.1)
        #expect(screen.texts.sorted() == ["20", "20!"])
    }
    @Test func contentFadesAsItsEnvironmentSays() {
        let model = Model()
        let screen = watched { Text(verbatim: model.text).environment(\.contentTransition, .opacity) }
        withAnimation(.linear(duration: 1)) { model.text = "20" }
        screen.session.update()
        #expect(screen.texts.sorted() == ["19", "20"])
        screen.play(1.1)
        #expect(screen.texts == ["20"])
        let symbol = watched { Image(systemName: model.shows ? "star" : "plus").contentTransition(.opacity) }
        func shapes() -> Int { symbol.all.filter { $0.name == "shape" }.count }
        let one = shapes()
        withAnimation(.linear(duration: 1)) { model.shows = true }
        symbol.session.update()
        #expect(shapes() > one)
        symbol.play(1.1)
        #expect(shapes() == one)
    }
    @Test func lettersGrow() {
        struct Page: View {
            let model: Model
            var design = Font.Design.default
            var body: some View {
                Text(verbatim: "ab").foregroundColor(model.shows ? .green : .red).font(.system(size: model.shows ? 45 : 20, design: model.shows ? design : .default)).contentTransition(.interpolate)
            }
        }
        let model = Model(), screen = watched { Page(model: model) }
        func letters() -> [(size: CGFloat, scale: Double)] {
            screen.all.filter { $0.name == "label" }.map { ($0.frame.height, $0.attributes["scaleX"] as? Double ?? 1) }
        }
        let before = letters()
        withAnimation(.linear(duration: 1).delay(0.5)) { model.shows = true }
        screen.session.update()
        // The new letters are as large as the old were, and at their places.
        #expect(letters().count == 2 && letters().allSatisfy { abs($0.scale - 20.0 / 45) < 0.001 })
        screen.play(1)
        #expect(letters().allSatisfy { $0.scale > 0.6 && $0.scale < 0.85 })
        screen.play(1)
        #expect(letters().allSatisfy { $0.scale == 1 && $0.size > before[0].size * 2 })
        // Between two fonts there is nothing.
        let other = Model(), fading = watched { Page(model: other, design: .monospaced) }
        withAnimation(.linear(duration: 1)) { other.shows = true }
        fading.session.update()
        #expect(fading.all.filter { $0.name == "label" }.count == 4)
        fading.play(1.1)
        #expect(fading.all.filter { $0.name == "label" }.count == 2)
    }
    @Test func aViewGoesOnFromWhereItWasScrolledTo() {
        struct Page: View {
            let model: Model
            @Namespace private var space
            var body: some View {
                ZStack(alignment: .topLeading) {
                    ScrollView { VStack(spacing: 0) {
                        Color.clear.frame(height: 500)
                        if !model.shows { Color.red.matchedGeometryEffect(id: "box", in: space).frame(width: 20, height: 20) }
                        Color.clear.frame(height: 900)
                    } }
                    if model.shows { Color.blue.matchedGeometryEffect(id: "box", in: space).frame(width: 100, height: 60) }
                }
            }
        }
        let model = Model(), screen = watched { Page(model: model) }
        let scroll = screen.all.first { $0.name == "scroll" }!
        #expect(scroll.attributes["onScroll"] != nil)
        screen.session.event(element: scroll.id, name: "onScroll", arguments: "[{\"x\": 0, \"y\": 400}]")
        screen.session.update()
        withAnimation(.linear(duration: 1).delay(1)) { model.shows = true }
        screen.session.update()
        let css = Color.blue.resolved(in: EnvironmentValues()).css
        func top() -> CGFloat { screen.all.first { $0.attributes["background"] as? String == css }!.place.minY }
        #expect(top() == 100)
        screen.play(2.2)
        #expect(top() == 0)
    }
}
