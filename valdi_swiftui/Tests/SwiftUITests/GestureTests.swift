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
}
