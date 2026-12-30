@testable import SwiftUI
import Testing

/// Counts what is asked of it.
private struct Plate: UIViewRepresentable {
    @MainActor final class Log { var made = 0, updated = [Int](), dismantled = 0, touches = [CGPoint]() }
    final class Coordinator {
        let log: Log
        init(_ log: Log) { self.log = log }
        @MainActor func panned(_ pan: UIPanGestureRecognizer) { log.touches.append(pan.translation(in: pan.view)) }
    }
    let log: Log
    let value: Int
    func makeCoordinator() -> Coordinator { Coordinator(log) }
    func makeUIView(context: Context) -> UIView {
        log.made += 1
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 40)), dot = UIView(frame: CGRect(x: 5, y: 6, width: 7, height: 8))
        view.backgroundColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
        dot.backgroundColor = UIColor(red: 0, green: 1, blue: 0, alpha: 1)
        dot.layer.cornerRadius = 3
        view.addSubview(dot)
        view.addGestureRecognizer(UIPanGestureRecognizer(target: context.coordinator, action: Selector(Coordinator.panned(_:))))
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {
        log.updated.append(value)
        view.subviews[0].isHidden = value > 1
    }
    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.log.dismantled += 1 }
}

@Observable private final class Model { var value = 0; var isShown = true }

@MainActor @Suite struct UIViewTests {
    @Test func aViewIsMadeOnceAndToldOfChanges() {
        let log = Plate.Log(), model = Model()
        struct Page: View {
            let log: Plate.Log, model: Model
            var body: some View { VStack(spacing: 0) { Color.blue.frame(height: 100); if model.isShown { Plate(log: log, value: model.value) } } }
        }
        let screen = Screen { Page(log: log, model: model) }
        #expect(log.made == 1 && log.updated == [0])
        // It takes the room that is left, and what is in it stands where it says.
        #expect(screen.boxes(Color(red: 1, green: 0, blue: 0)) == [CGRect(x: 0, y: 100, width: 200, height: 300)])
        #expect(screen.boxes(Color(red: 0, green: 1, blue: 0)) == [CGRect(x: 5, y: 106, width: 7, height: 8)])
        model.value = 1
        screen.session.update()
        #expect(log.made == 1 && log.updated == [0, 1])
        model.value = 2
        screen.session.update()
        screen.session.update()
        #expect(screen.boxes(Color(red: 0, green: 1, blue: 0)).isEmpty)
        model.isShown = false
        screen.session.update()
        #expect(log.dismantled == 1 && screen.boxes(Color(red: 1, green: 0, blue: 0)).isEmpty)
        model.isShown = true
        screen.session.update()
        #expect(log.made == 2)
    }

    @Test func itsBackgroundGoesWithTheDarkUnlessTheLayerHasItsOwn() {
        func white(_ view: UIView, _ style: UIUserInterfaceStyle) -> CGFloat {
            var white: CGFloat = -1
            view.backgroundColor?.resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&white, green: nil, blue: nil, alpha: nil)
            return white
        }
        let view = UIView()
        var changes = 0
        view._onChange = { changes += 1 }
        view.backgroundColor = .systemBackground
        view.layer.cornerRadius = 8
        #expect(white(view, .light) == 1 && white(view, .dark) == 0 && changes == 2)
        view.backgroundColor = .systemBackground
        #expect(changes == 2)
        // A `CGColor` is one color.
        view.layer.backgroundColor = UIColor.white.cgColor
        #expect(white(view, .light) == 1 && white(view, .dark) == 1 && changes == 3)
        view.backgroundColor = nil
        #expect(view.layer.backgroundColor == nil)
    }

    @Test func itsRecognizersHearFingers() {
        let log = Plate.Log(), screen = Screen { Plate(log: log, value: 0) }
        let plate = screen.all.first { $0.attributes["onTouch"] != nil }!
        for (state, x) in [(0, 50.0), (1, 80), (1, 90), (2, 90)] {
            screen.session.event(element: plate.id, name: "onTouch", arguments: """
                [{"state":\(state),"x":\(x),"y":60,"eventTime":\(x / 100),"pointerCount":1,"pointerLocations":[{"pointerId":0,"x":\(x),"y":60}]}]
                """)
        }
        #expect(log.touches.last == CGPoint(x: 40, y: 0) || log.touches.last == CGPoint(x: 10, y: 0))
        #expect(!log.touches.isEmpty)
    }
}
