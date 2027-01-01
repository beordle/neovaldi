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

    private struct Live<Content: View>: View {
        let content: () -> Content
        init(@ViewBuilder _ content: @escaping () -> Content) { self.content = content }
        var body: some View { content() }
    }
    /// SwiftUI views in a `UIView`, whatever that shows itself.
    private struct Holder: UIViewRepresentable {
        let root: UIView, holder: UIView, controller: UIHostingController<AnyView>
        init(_ root: UIView, isDeep: Bool, _ content: AnyView) {
            (self.root, controller) = (root, UIHostingController(rootView: content))
            holder = isDeep ? UILabel() : root
            if isDeep { root.addSubview(holder) }
            controller.view.frame = CGRect(x: 0, y: 0, width: 50, height: 20)
            holder.addSubview(controller.view)
        }
        func makeUIView(context: Context) -> UIView { root }
        func updateUIView(_ view: UIView, context: Context) {}
    }
    private static func roots() -> [(String, UIView)] {
        let label = UILabel(), picture = UIImageView(image: UIImage(systemName: "star"))
        label.text = "words"
        return [("view", UIView()), ("label", label), ("picture", picture), ("empty label", UILabel())]
    }
    @Test func whatStandsInAViewGoesWithIt() async {
        for isDeep in [false, true] {
            for (name, root) in Self.roots() {
                let model = Model()
                var log: [String] = []
                let holder = Holder(root, isDeep: isDeep, AnyView(Text("inside").onAppear { log.append("came") }.onDisappear { log.append("went") }.task { try? await Task.sleep(for: .seconds(1_000_000)); log.append("ended") }))
                let screen = Screen { Live { VStack { if model.isShown { holder } } } }
                for _ in 0..<5 { await Task.yield() }
                #expect(log == ["came"] && screen.texts.contains("inside"), "\(name)")
                model.isShown = false
                screen.session.update(); screen.settle()
                for _ in 0..<20 where log.count < 3 { try? await Task.sleep(for: .milliseconds(5)) }
                #expect(log == ["came", "went", "ended"], "\(name) \(isDeep)")
            }
        }
    }
    private final class Whole { let count: () -> Void; init(_ count: @escaping () -> Void) { self.count = count }; deinit { count() } }
    private final class HeldObject: ObservableObject { let whole: Whole; init(_ whole: Whole) { self.whole = whole } }
    /// The app may keep a view for the next time. The page that it was on, and all that this knew, is not kept with it.
    @Test func aViewThatIsKeptHoldsNothingOfItsPage() async {
        for (name, root) in Self.roots() {
            for isMoved in [false, true] {
                var ended = 0
                let controller = UIHostingController(rootView: Text("inside"))
                root.addSubview(controller.view)
                // One that is only asked how large it is, and never shown.
                let measured = UILabel()
                measured.text = "measured"
                struct Shown: UIViewRepresentable {
                    let root: UIView, measured: UILabel
                    func makeUIView(context: Context) -> UIView { _ = measured.intrinsicContentSize; return root }
                    func updateUIView(_ view: UIView, context: Context) {}
                }
                do {
                    let model = Model(), object = HeldObject(Whole { ended += 1 })
                    let screen = Screen { Live { VStack { if model.isShown { Shown(root: root, measured: measured) } }.environmentObject(object) } }
                    screen.settle()
                    if isMoved { controller.view.removeFromSuperview(); screen.session.update() }
                    model.isShown = name != "view"
                    screen.session.update()
                }
                for _ in 0..<5 { await Task.yield() }
                #expect(ended == 1, "\(name)")
                controller.view.removeFromSuperview()
            }
        }
    }

    /// What a controller adds to the safe area is that of the SwiftUI view that it shows.
    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft]) func aHostingControllerAddsToTheSafeArea(_ direction: LayoutDirection) {
        struct Shown: UIViewControllerRepresentable {
            let controller: UIHostingController<Color>
            func makeUIViewController(context: Context) -> UIHostingController<Color> { controller }
            func updateUIViewController(_ controller: UIHostingController<Color>, context: Context) {}
        }
        let controller = UIHostingController(rootView: Color.red)
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 10, left: 30, bottom: 0, right: 0)
        let screen = Screen(CGSize(width: 300, height: 400)) { Shown(controller: controller).environment(\.layoutDirection, direction) }
        #expect(screen.boxes(.red) == [CGRect(x: 30, y: 10, width: 270, height: 390)])
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 50, right: 0)
        screen.session.update()
        #expect(screen.boxes(.red) == [CGRect(x: 0, y: 0, width: 300, height: 350)])
    }

    private struct Moving: UIViewRepresentable {
        enum Way: CaseIterable { case frame, constraint, nested, duringLayout }
        final class Laying: UIView {
            var isOn = false, wasOn = false
            override func layoutSubviews() {
                super.layoutSubviews()
                guard isOn != wasOn else { return }
                wasOn = isOn
                UIView.animate(withDuration: 1) { self.subviews[0].frame.origin.x = self.isOn ? 100 : 0 }
            }
        }
        let way: Way, isOn: Bool, isAnimated: Bool, done: () -> Void
        func makeCoordinator() -> [NSLayoutConstraint] { [] }
        func makeUIView(context: Context) -> UIView {
            let view = way == .duringLayout ? Laying() : UIView(), dot = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
            dot.backgroundColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
            view.addSubview(dot)
            if way == .constraint {
                dot.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([dot.leftAnchor.constraint(equalTo: view.leftAnchor), dot.topAnchor.constraint(equalTo: view.topAnchor), dot.widthAnchor.constraint(equalToConstant: 10), dot.heightAnchor.constraint(equalToConstant: 10)])
            }
            return view
        }
        func updateUIView(_ view: UIView, context: Context) {
            let dot = view.subviews[0], x: CGFloat = isOn ? 100 : 0
            func change() {
                switch way {
                case .frame, .nested: dot.frame.origin.x = x
                case .constraint: view.layoutIfNeeded()
                case .duringLayout: break
                }
            }
            if way == .constraint { view.constraints.first { $0.firstAttribute == .left }!.constant = x }
            if let view = view as? Laying { view.isOn = isOn; view.setNeedsLayout(); return }
            guard isAnimated else { return change() }
            if way == .nested { UIView.animate(withDuration: 3) { UIView.animate(withDuration: 1, animations: change) { _ in done() } } } else { UIView.animate(withDuration: 1, animations: change) { _ in done() } }
        }
    }
    @Observable final class Switch { var isOn = false; var isAnimated = true }
    /// The usual place to animate views of UIKit from the state of SwiftUI.
    @Test func whatIsAnimatedInAnUpdateMoves() {
        for way in Moving.Way.allCases {
            let state = Switch()
            var done = 0
            let screen = Screen { Live { VStack(alignment: .leading, spacing: 0) { Color.blue.frame(width: state.isOn ? 40 : 20, height: 20); Moving(way: way, isOn: state.isOn, isAnimated: state.isAnimated) { done += 1 } } } }
            screen.settle()
            screen.clock.isWatched = true
            done = 0
            for isOn in [true, false, true] {
                let moved = screen.animates { state.isOn = isOn }
                #expect(moved == ["view.left"], "\(way)")
                #expect(screen.boxes(Color(red: 1, green: 0, blue: 0))[0].minX == (isOn ? 100 : 0))
                screen.pass(0.5)
                #expect(done == 0, "\(way)")
                screen.settle()
                if way != .duringLayout { #expect(done == 1, "\(way)") }
                done = 0
            }
            guard way != .duringLayout else { continue }
            // Without one it is there at once, also after one that was animated.
            state.isAnimated = false
            screen.session.update(); screen.settle()
            #expect(screen.animates { state.isOn = false }.isEmpty && screen.boxes(Color(red: 1, green: 0, blue: 0))[0].minX == 0, "\(way)")
        }
    }
}
