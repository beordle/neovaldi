import Foundation
import Testing
@testable import SwiftUI

/// What fingers do, and what views hear of it.
@MainActor struct GestureTests {
    @MainActor private final class Log { var all: [String] = [] }
    private func watched<V: View>(@ViewBuilder _ view: @escaping () -> V) -> Screen {
        let screen = Screen(CGSize(width: 200, height: 400), view)
        screen.clock.isWatched = true
        return screen
    }
    /// Sends to the one element that hears it.
    private func send(_ screen: Screen, _ name: String, _ x: CGFloat, _ y: CGFloat, state: Int, delta: CGPoint = .zero, at time: Double? = nil, fields: String = "", fingers: [CGPoint] = []) {
        let node = screen.all.last { $0.attributes[name] != nil }!, time = time ?? screen.clock.time + 1
        let points = fingers.map { "{\"x\": \($0.x), \"y\": \($0.y)}" }.joined(separator: ", ")
        screen.session.event(element: node.id, name: name, arguments: """
        [{"state": \(state), "x": \(x), "y": \(y), "absoluteX": \(x + node.place.minX), "absoluteY": \(y + node.place.minY), "deltaX": \(delta.x), "deltaY": \(delta.y), "eventTime": \(time), "pointerLocations": [\(points)]\(fields)}]
        """)
        screen.session.update()
    }
    private func heard(_ screen: Screen) -> Set<String> { Set(screen.all.flatMap { $0.attributes.keys }.filter { Element.gestures.contains($0) }) }

    @Test func aDragTellsWhereItCameFromAndGoes() {
        var values: [DragGesture.Value] = [], ended: DragGesture.Value?
        let screen = watched {
            VStack { Color.red.frame(width: 100, height: 100).gesture(DragGesture(coordinateSpace: .named("box")).onChanged { values.append($0) }.onEnded { ended = $0 }) }
                .padding(20).coordinateSpace(.named("box"))
        }
        #expect(heard(screen) == ["onDrag"])
        send(screen, "onDrag", 30, 50, state: 0, delta: CGPoint(x: 12, y: 0), at: 1)
        send(screen, "onDrag", 40, 50, state: 1, delta: CGPoint(x: 22, y: 0), at: 1.05)
        #expect(values.map(\.location) == [CGPoint(x: 50, y: 70), CGPoint(x: 60, y: 70)] && values[1].startLocation == CGPoint(x: 38, y: 70))
        #expect(values[1].translation == CGSize(width: 22, height: 0) && abs(values[1].velocity.width - 200) < 0.1)
        send(screen, "onDrag", 40, 50, state: 2, delta: CGPoint(x: 22, y: 0), at: 1.05)
        #expect(abs(ended!.predictedEndTranslation.width - 72) < 0.1 && ended!.predictedEndLocation.y == 70)
        // Held still before it is let go: it goes nowhere.
        send(screen, "onDrag", 30, 50, state: 0, at: 2)
        for time in [2.02, 2.2, 2.3] { send(screen, "onDrag", 60, 50, state: 1, delta: CGPoint(x: 30, y: 0), at: time) }
        #expect(values.last!.velocity == .zero)
    }

    @Test func aGestureStateGoesBack() {
        struct Page: View {
            @GestureState(resetTransaction: Transaction(animation: .linear)) var way = CGSize.zero
            var body: some View { Text(verbatim: "\(Int(way.width))").offset(way).gesture(DragGesture(minimumDistance: 0).updating($way) { value, state, _ in state = value.translation }) }
        }
        let screen = watched { Page() }
        send(screen, "onTouch", 5, 5, state: 0)
        send(screen, "onTouch", 25, 5, state: 1)
        #expect(screen.texts == ["20"] && screen.backend.animated.isEmpty)
        send(screen, "onTouch", 25, 5, state: 2)
        #expect(screen.texts == ["0"] && !screen.backend.animated.isEmpty)
    }

    @Test func aLongPressIsHeardAfterItsTime() {
        let log = Log()
        let screen = watched { Text(verbatim: "press").onLongPressGesture(minimumDuration: 0.7) { log.all.append("long") } onPressingChanged: { log.all.append("\($0)") } }
        #expect(screen.all.contains { $0.attributes["longPressDuration"] as? Double == 0.7 })
        send(screen, "onTouch", 5, 5, state: 0)
        #expect(log.all == ["true"])
        send(screen, "onLongPress", 5, 5, state: 0)
        send(screen, "onTouch", 5, 5, state: 2)
        #expect(log.all == ["true", "long", "false"])
        log.all = []
        send(screen, "onTouch", 5, 5, state: 0)
        send(screen, "onTouch", 5, 25, state: 1)
        #expect(log.all == ["true", "false"])
        // One that may go further than the engine lets it is timed here.
        log.all = []
        let far = watched { Text(verbatim: "press").onLongPressGesture(maximumDistance: 40) { log.all.append("long") } }
        send(far, "onTouch", 5, 5, state: 0)
        send(far, "onTouch", 5, 25, state: 1)
        far.play(0.4)
        #expect(log.all == [])
        far.play(0.2)
        #expect(log.all == ["long"])
    }

    @Test func aPressThatWentTooFarIsNone() {
        let log = Log()
        let screen = watched { Text(verbatim: "press").onLongPressGesture(maximumDistance: 3) { log.all.append("long") } }
        send(screen, "onTouch", 5, 5, state: 0)
        send(screen, "onTouch", 5, 12, state: 1)
        // The engine lets it go as far as that.
        send(screen, "onLongPress", 5, 12, state: 0)
        screen.play(0.6)
        #expect(log.all == [])
        send(screen, "onTouch", 5, 12, state: 2)
        send(screen, "onTouch", 5, 5, state: 0)
        send(screen, "onTouch", 5, 7, state: 1)
        screen.play(0.6)
        #expect(log.all == ["long"])
    }
    @Test func aTouchAfterARestTakesItsTime() {
        let log = Log()
        let press = watched { Text(verbatim: "press").onLongPressGesture(maximumDistance: 40) { log.all.append("long") } }
        press.clock.time += 5
        send(press, "onTouch", 5, 5, state: 0)
        #expect(log.all == [])
        press.play(0.6)
        #expect(log.all == ["long"])
        log.all = []
        let taps = watched { Color.red.frame(width: 100, height: 100).onTapGesture(count: 3) { log.all.append("three") } }
        taps.clock.time += 5
        for state in [0, 2] { touch(taps, 100, 200, state: state, updates: false) }
        taps.session.update()
        for state in [0, 2, 0, 2] { touch(taps, 100, 200, state: state) }
        #expect(log.all == ["three"])
    }

    /// Whatever a touch came to, the next one is heard as the first on a new screen is.
    @Test func aTouchLeavesNothingToTheNext() {
        struct Page: View {
            @GestureState private var isOn = false
            let gesture: AnyGesture<Void>
            var body: some View { Text(verbatim: isOn ? "on" : "off").gesture(gesture.updating($isOn) { _, isOn, _ in isOn = true }) }
        }
        let log = Log()
        let press = LongPressGesture().onEnded { _ in log.all.append("press") }, tap = TapGesture().onEnded { log.all.append("tap") }
        let pinch = MagnifyGesture(minimumScaleDelta: 0.5).onEnded { _ in log.all.append("pinch") }, turn = RotateGesture().onEnded { _ in log.all.append("turn") }
        let gestures: [AnyGesture<Void>] = [
            AnyGesture(press.exclusively(before: tap).map { _ in () }), AnyGesture(tap.exclusively(before: press).map { _ in () }), AnyGesture(press.simultaneously(with: tap).map { _ in () }),
            AnyGesture(pinch.exclusively(before: turn).map { _ in () }), AnyGesture(pinch.simultaneously(with: turn).map { _ in () }),
        ]
        typealias Event = (name: String, y: CGFloat, state: Int, number: Double)
        // One that slips away, a press, a tap, and two fingers that do too little, go apart, and turn.
        let touches: [[Event]] = [
            [("onTouch", 5, 0, 0), ("onTouch", 30, 1, 0), ("onTouch", 30, 2, 0)],
            [("onTouch", 5, 0, 0), ("onLongPress", 5, 0, 0), ("onTouch", 5, 2, 0), ("onLongPress", 5, 2, 0)],
            [("onTouch", 5, 0, 0), ("onTouch", 5, 2, 0), ("onTap", 5, 2, 0)],
            [("onPinch", 5, 0, 1.1), ("onPinch", 5, 2, 1.1)],
            [("onPinch", 5, 0, 2), ("onPinch", 5, 2, 2)],
            [("onRotate", 5, 0, 1), ("onRotate", 5, 2, 1)],
        ]
        func play(_ events: [Event], on screen: Screen) -> [String] {
            log.all = []
            let names = heard(screen)
            for event in events where names.contains(event.name) {
                send(screen, event.name, 5, event.y, state: event.state, fields: ", \"scale\": \(event.number), \"rotation\": \(event.number)")
            }
            return log.all + screen.texts
        }
        for (index, gesture) in gestures.enumerated() {
            for (before, first) in touches.enumerated() {
                for (after, second) in touches.enumerated() {
                    let used = watched { Page(gesture: gesture) }
                    _ = play(first, on: used)
                    let wanted = play(second, on: watched { Page(gesture: gesture) })
                    #expect(wanted.last == "off" && play(second, on: used) == wanted, "Gesture \(index), touch \(after) after \(before)")
                }
            }
        }
        #expect(play(touches[1], on: watched { Page(gesture: gestures[0]) }) == ["press", "off"] && play(touches[2], on: watched { Page(gesture: gestures[0]) }) == ["tap", "off"])
        #expect(play(touches[4], on: watched { Page(gesture: gestures[4]) }) == ["pinch", "off"] && play(touches[5], on: watched { Page(gesture: gestures[3]) }) == ["turn", "off"])
    }

    @Test func aDragAfterALongPress() {
        let log = Log()
        let screen = watched {
            Color.red.frame(width: 100, height: 100).gesture(LongPressGesture(minimumDuration: 0.3).sequenced(before: DragGesture(minimumDistance: 0)).onChanged { value in
                switch value {
                case .first(let isPressed): log.all.append("press \(isPressed)")
                case .second(_, let drag): log.all.append("drag \(drag.map { Int($0.translation.width) } ?? -1)")
                }
            }.onEnded { _ in log.all.append("end") })
        }
        // The engine is asked for the press, so that a scroll view around it keeps still.
        #expect(heard(screen) == ["onLongPress", "onTouch"])
        send(screen, "onTouch", 5, 5, state: 0)
        screen.play(0.35)
        send(screen, "onTouch", 25, 5, state: 1)
        send(screen, "onTouch", 25, 5, state: 2)
        #expect(log.all == ["press true", "drag 0", "drag 20", "end"])
        log.all = []
        send(screen, "onTouch", 5, 5, state: 0)
        send(screen, "onTouch", 45, 5, state: 1)
        screen.play(0.5)
        send(screen, "onTouch", 45, 5, state: 2)
        #expect(log.all == ["press true"])
    }

    @Test func oneOfTwoOrBoth() {
        let log = Log()
        let either = watched { Text(verbatim: "x").gesture(TapGesture(count: 2).onEnded { log.all.append("two") }.exclusively(before: TapGesture().onEnded { log.all.append("one") })) }
        #expect(heard(either) == ["onTap", "onDoubleTap"])
        send(either, "onTap", 1, 1, state: 2)
        send(either, "onDoubleTap", 1, 1, state: 2)
        send(either, "onTap", 1, 1, state: 2)
        #expect(log.all == ["one", "two", "one"])
        log.all = []
        let both = watched {
            Color.red.frame(width: 100, height: 100).gesture(MagnifyGesture().simultaneously(with: RotateGesture()).onChanged {
                log.all.append("\(Int(($0.first?.magnification ?? 0) * 100)) \(Int(($0.second?.rotation.degrees ?? 0).rounded()))")
            }.onEnded { _ in log.all.append("end") })
        }
        send(both, "onPinch", 50, 50, state: 0, fields: ", \"scale\": 1.5")
        send(both, "onRotate", 50, 50, state: 0, fields: ", \"rotation\": 0.7853981633974483")
        send(both, "onPinch", 50, 50, state: 2, fields: ", \"scale\": 2")
        send(both, "onRotate", 50, 50, state: 2, fields: ", \"rotation\": 0.7853981633974483")
        #expect(log.all == ["150 0", "150 45", "200 45", "end"])
    }
    @Test func tapsAreCounted() {
        let log = Log()
        let screen = watched { Color.red.frame(width: 100, height: 100).onTapGesture(count: 3, coordinateSpace: .global) { log.all.append("three \(Int($0.x))") } }
        func tap() { for state in [0, 2] { send(screen, "onTouch", 5, 5, state: state) } }
        tap(); tap()
        screen.play(0.5)
        tap()
        #expect(log.all == [])
        tap(); tap()
        #expect(log.all == ["three 55"])
    }

    @Test func aGestureStandsBeforeOrBesideOthers() {
        let log = Log()
        func page(_ kind: Int) -> Screen {
            watched {
                let inner = Text(verbatim: "x").onTapGesture { log.all.append("in") }.padding(5), tap = TapGesture().onEnded { log.all.append("out") }
                switch kind {
                case 0: inner.gesture(tap)
                case 1: inner.highPriorityGesture(tap)
                case 2: inner.simultaneousGesture(tap)
                case 3: inner.gesture(tap, including: .subviews)
                case 4: inner.gesture(tap, including: .gesture)
                default: inner.gesture(tap, isEnabled: false)
                }
            }
        }
        #expect((0..<6).map { kind in page(kind).all.filter { $0.attributes["onTap"] != nil }.count } == [2, 1, 1, 1, 1, 1])
        let beside = page(2)
        for state in [0, 2] { send(beside, "onTouch", 5, 5, state: state) }
        send(beside, "onTap", 5, 5, state: 2)
        #expect(log.all == ["out", "in"])
        send(page(1), "onTap", 5, 5, state: 2)
        send(page(5), "onTap", 5, 5, state: 2)
        #expect(log.all == ["out", "in", "out", "in"])
    }

    @Test func aGestureOfAnAppsAndOneOfAnyType() {
        struct Swipe: Gesture {
            @GestureState private var isOn = false
            let action: (Bool) -> Void
            var body: some Gesture<Bool> {
                DragGesture(minimumDistance: 20).updating($isOn) { _, isOn, _ in isOn = true }.map { $0.translation.width > 0 }.onEnded(action)
            }
        }
        let log = Log()
        let screen = watched { Color.red.frame(width: 100, height: 100).gesture(AnyGesture(Swipe { log.all.append("\($0)") })) }
        send(screen, "onDrag", 15, 5, state: 0, delta: CGPoint(x: -12, y: 0))
        send(screen, "onDrag", 15, 5, state: 2, delta: CGPoint(x: -12, y: 0))
        #expect(log.all == [])
        send(screen, "onDrag", 15, 5, state: 0, delta: CGPoint(x: -12, y: 0))
        send(screen, "onDrag", 5, 5, state: 1, delta: CGPoint(x: -22, y: 0))
        send(screen, "onDrag", 5, 5, state: 2, delta: CGPoint(x: -22, y: 0))
        #expect(log.all == ["false"])
    }

    @Test func aShapeSaysWhereAViewIsHit() {
        let log = Log()
        let screen = watched { Color.red.frame(width: 100, height: 100).contentShape(Circle()).onTapGesture { log.all.append("hit") } }
        send(screen, "onTap", 2, 2, state: 2)
        #expect(log.all == [])
        send(screen, "onTap", 50, 50, state: 2)
        #expect(log.all == ["hit"])
        let wide = watched { Color.red.frame(width: 20, height: 20).contentShape(Rectangle().inset(by: -15)).onTapGesture { log.all.append("wide") } }
        #expect(wide.all.contains { $0.attributes["touchAreaExtensionLeft"] as? Double == 15 && $0.attributes["touchAreaExtensionBottom"] as? Double == 15 })
        send(wide, "onTap", -10, 5, state: 2)
        #expect(log.all.last == "wide")
        let off = watched { Text(verbatim: "x").onTapGesture {}.allowsHitTesting(false) }
        #expect(!off.touched(at: CGPoint(x: 100, y: 200)).contains { $0.attributes["onTap"] != nil })
    }

    @Test func everyFingerKeepsItsName() {
        var seen: [SpatialEventCollection] = []
        let screen = watched { Color.red.frame(width: 100, height: 100).gesture(SpatialEventGesture().onChanged { seen.append($0) }.onEnded { seen.append($0) }) }
        send(screen, "onTouch", 10, 10, state: 0, fingers: [CGPoint(x: 10, y: 10)])
        send(screen, "onTouch", 10, 10, state: 1, fingers: [CGPoint(x: 10, y: 10), CGPoint(x: 80, y: 80)])
        // The first leaves: the other is still the second.
        send(screen, "onTouch", 82, 80, state: 1, fingers: [CGPoint(x: 82, y: 80)])
        send(screen, "onTouch", 82, 80, state: 2)
        let second = Array(seen[1]).last!.id
        #expect(seen.map(\.count) == [1, 2, 2, 1] && seen[2][second]?.phase == .active && seen[2][second]?.location.x == 82)
        #expect(seen[2].contains { $0.phase == .ended && $0.id != second } && seen[3].map(\.phase) == [.ended])
    }
    @Test func aPointerComesAndGoes() {
        let log = Log()
        let screen = watched { Text(verbatim: "x").onHover { log.all.append("\($0)") } }
        for hovers in ["true", "false"] { screen.send("onHoverChange", to: "x", "{\"hovered\": \(hovers)}") }
        #expect(log.all == ["true", "false"])
    }

    /// Sends a touch to every element that is under the finger, the outer first, as the engine does.
    private func touch(_ screen: Screen, _ x: CGFloat, _ y: CGFloat, state: Int, updates: Bool = true) {
        for node in screen.touched(at: CGPoint(x: x, y: y)).filter({ $0.attributes["onTouch"] != nil }).sorted(by: { $0.place.width > $1.place.width }) {
            let place = "\"x\": \(x - node.place.minX), \"y\": \(y - node.place.minY), \"absoluteX\": \(x), \"absoluteY\": \(y)"
            screen.session.event(element: node.id, name: "onTouch", arguments: "[{\"state\": \(state), \(place), \"eventTime\": \(screen.clock.time + 1)}]")
        }
        if updates { screen.session.update() }
    }
    @Test func oneGestureHasTheFinger() {
        let log = Log()
        func drag(_ name: String, _ distance: CGFloat = 0) -> some Gesture { DragGesture(minimumDistance: distance).onChanged { _ in log.all.append(name) }.onEnded { _ in log.all.append(name + " end") } }
        func play(_ screen: Screen) -> [String] {
            log.all = []
            touch(screen, 100, 200, state: 0)
            touch(screen, 130, 200, state: 1)
            touch(screen, 130, 200, state: 2)
            return log.all
        }
        let inner = Color.red.frame(width: 100, height: 100).gesture(drag("in")).padding(20)
        #expect(play(watched { inner.gesture(drag("out")) }) == ["in", "in", "in end"])
        #expect(play(watched { inner.highPriorityGesture(drag("out")) }) == ["out", "out", "out end"])
        #expect(Set(play(watched { inner.simultaneousGesture(drag("out")) })) == ["in", "in end", "out", "out end"])
        // Where the inner one is not, the outer one is alone.
        let beside = watched { inner.contentShape(Rectangle()).gesture(drag("out")) }
        log.all = []
        for state in [0, 2] { touch(beside, 45, 200, state: state) }
        #expect(log.all == ["out", "out end"])
        // One that comes to nothing leaves what has happened to the next.
        let taps = Color.red.frame(width: 100, height: 100).gesture(TapGesture(count: 3).onEnded { log.all.append("three") }).padding(20)
        let waits = watched { taps.gesture(drag("out")) }
        log.all = []
        touch(waits, 100, 200, state: 0)
        #expect(log.all == [])
        touch(waits, 130, 200, state: 1)
        #expect(log.all == ["out", "out"])
        touch(waits, 130, 200, state: 2)
        #expect(log.all == ["out", "out", "out end"])
        // A button in it is not pressed.
        let button = watched { Button("b") {}.padding(20).highPriorityGesture(drag("out")) }
        #expect(!button.all.contains { $0.attributes["onTap"] != nil })
    }
    @Test func aFlickGoesOn() {
        struct Page: View {
            @State private var x: CGFloat = 0
            let told: (Bool) -> Void
            var body: some View {
                Color.red.frame(width: 50, height: 50).offset(x: x).gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged {
                    told(Transaction.current.tracksVelocity)
                    x = $0.translation.width
                }.onEnded { _ in withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { x = 150 } })
            }
        }
        var isTracked: [Bool] = []
        let screen = watched { Page { isTracked.append($0) } }
        let css = Color.red.resolved(in: EnvironmentValues()).css
        func place() -> CGFloat { screen.all.first { $0.attributes["background"] as? String == css }!.place.minX }
        let start = place()
        send(screen, "onTouch", 5, 5, state: 0, at: screen.clock.time)
        for step in 1...5 {
            screen.play(0.02)
            send(screen, "onTouch", 5 + CGFloat(step) * 20, 5, state: 1, at: screen.clock.time)
        }
        #expect(!isTracked.isEmpty && isTracked.allSatisfy { $0 } && !Transaction.current.tracksVelocity)
        #expect(place() == start + 100)
        send(screen, "onTouch", 105, 5, state: 2, at: screen.clock.time)
        // From rest it would have gone two points or so by now.
        screen.play(0.02)
        #expect(place() > start + 110)
        screen.play(3)
        #expect(abs(place() - start - 150) < 0.5)
    }
    @Test func aQuickPressIsTold() {
        let log = Log()
        let screen = watched { Text(verbatim: "p").onLongPressGesture {} onPressingChanged: { log.all.append("\($0)") } }
        touch(screen, 100, 200, state: 0, updates: false)
        touch(screen, 100, 200, state: 2, updates: false)
        screen.session.update()
        #expect(log.all == ["true", "false"])
    }
    @Test func aShapeStaysWhereItIsInALayout() {
        let log = Log(), circle = Color.red.frame(width: 50, height: 50).contentShape(Circle())
        func hits<V: View>(_ view: V, _ points: [CGPoint]) -> [Bool] {
            let screen = watched { view.onTapGesture { log.all.append("hit") } }
            return points.map { point in
                log.all = []
                send(screen, "onTap", point.x, point.y, state: 2)
                return !log.all.isEmpty
            }
        }
        let corner = CGPoint(x: 3, y: 3)
        #expect(hits(circle, [CGPoint(x: 1, y: 1), CGPoint(x: 25, y: 25)]) == [false, true])
        #expect(hits(circle.padding(20), [corner, CGPoint(x: 22, y: 22), CGPoint(x: 45, y: 45)]) == [false, false, true])
        #expect(hits(circle.frame(width: 90, height: 90, alignment: .bottomTrailing), [corner, CGPoint(x: 42, y: 42), CGPoint(x: 65, y: 65)]) == [false, false, true])
        #expect(hits(circle.offset(x: 40), [CGPoint(x: 25, y: 25), CGPoint(x: 65, y: 25)]) == [false, true])
        #expect(hits(circle.id("c").layoutPriority(1), [CGPoint(x: 1, y: 1), CGPoint(x: 25, y: 25)]) == [false, true])
        #expect(hits(Color.red.frame(width: 50, height: 50).padding(20), [corner]) == [true])
    }
    /// They can be made anywhere, but for a drag.
    private nonisolated func made() -> (count: Int, tap: AnyGesture<Int>) {
        let tap = TapGesture(count: 2)
        return (tap.count, AnyGesture(tap.onEnded {}.map { 1 }.onChanged { _ in }))
    }
    @Test func gesturesAreMadeAnywhere() {
        #expect(made().count == 2 && LongPressGesture().minimumDuration == 0.5)
    }
}
