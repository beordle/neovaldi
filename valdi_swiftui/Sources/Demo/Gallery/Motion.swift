import SwiftUI

/// Everything that moves: animations, transitions, animators and gestures.
struct MotionGallery: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Sample("Curves and springs") { Curves() }
                Sample("Transitions") { Transitions() }
                Sample("Numbers and text") { Numbers() }
                Sample("Matched geometry") { Matched() }
                Sample("Phases and keyframes") { Animators() }
                Sample("With a scroll") { Scrolled() }
                Sample("Timelines") { Timelines() }
                Sample("Shapes") { Shapes() }
                Sample("Drag, with a spring back") { Drags() }
                Sample("Two fingers") { TwoFingers() }
                Sample("Presses and taps") { Presses() }
            }
            .padding()
        }
        .navigationTitle("Motion")
    }
}

/// Cards that come in from the side as they are scrolled, and tilt as they go.
private struct Scrolled: View {
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(0..<8) { index in
                    RoundedRectangle(cornerRadius: 20).fill(Color(hue: Double(index) / 8, saturation: 0.6, brightness: 0.9)).frame(width: 140, height: 100)
                        .scrollTransition { content, phase in content.opacity(1 - abs(phase.value) * 0.6).scaleEffect(1 - abs(phase.value) * 0.2).rotationEffect(.degrees(phase.value * 12)) }
                }
            }
        }
        .scrollClipDisabled()
    }
}

private struct Sample<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: title).font(.headline)
            content
        }
        .padding().frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 20))
    }
}

private struct Curves: View {
    @State private var isThere = false
    @State private var ended = 0
    private let animations: [(String, Animation)] = [
        ("linear", .linear(duration: 0.8)), ("easeInOut", .easeInOut(duration: 0.8)), ("timingCurve", .timingCurve(0.8, 0, 0.2, 1, duration: 0.8)),
        ("smooth", .smooth(duration: 0.8)), ("snappy", .snappy(duration: 0.8)), ("bouncy", .bouncy(duration: 0.8, extraBounce: 0.1)),
        ("delay", .easeOut(duration: 0.4).delay(0.4)), ("repeatCount", .linear(duration: 0.3).repeatCount(3)),
    ]
    var body: some View {
        ForEach(animations, id: \.0) { name, animation in
            HStack {
                Text(verbatim: name).font(.caption).foregroundStyle(.secondary).frame(width: 84, alignment: .leading)
                Capsule().fill(.tint).frame(width: 36, height: 14).frame(maxWidth: .infinity, alignment: isThere ? .trailing : .leading).animation(animation, value: isThere)
            }
        }
        HStack {
            Button("Play") { withAnimation(.default) { isThere.toggle() } completion: { ended += 1 } }.buttonStyle(.borderedProminent)
            Spacer()
            Text(verbatim: "\(ended) completed").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

private struct Turning: ViewModifier {
    let degrees: Double
    func body(content: Content) -> some View { content.rotationEffect(.degrees(degrees), anchor: .bottomLeading).opacity(degrees == 0 ? 1 : 0) }
}
private struct Transitions: View {
    @State private var shows = true
    private let transitions: [(String, AnyTransition)] = [
        ("opacity", .opacity), ("scale", .scale), ("slide", .slide), ("move", .move(edge: .top)), ("push", .push(from: .bottom)),
        ("asymmetric", .asymmetric(insertion: .scale.combined(with: .opacity), removal: .offset(y: 30).combined(with: .opacity))),
        ("modifier", .modifier(active: Turning(degrees: -60), identity: Turning(degrees: 0))),
        ("blur", AnyTransition(.blurReplace(.upUp))),
    ]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
            ForEach(transitions, id: \.0) { name, transition in
                VStack(spacing: 4) {
                    ZStack {
                        Color.clear
                        if shows { RoundedRectangle(cornerRadius: 10).fill(.tint).frame(width: 40, height: 40).transition(transition) }
                    }.frame(height: 48).clipped()
                    Text(verbatim: name).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        Button(shows ? "Remove" : "Insert") { withAnimation(.snappy(duration: 0.5)) { shows.toggle() } }.buttonStyle(.bordered)
    }
}

private struct Numbers: View {
    @State private var number = 128
    @State private var word = "Morning"
    var body: some View {
        HStack {
            Text(verbatim: "\(number)").font(.system(size: 44, weight: .bold)).contentTransition(.numericText(value: Double(number)))
            Spacer()
            Stepper("Number", value: $number.animation(.snappy), in: 0...999).labelsHidden()
        }
        HStack {
            Text(verbatim: word).font(.title2).contentTransition(.interpolate)
            Spacer()
            Button("Next") { withAnimation { word = word == "Morning" ? "Evening" : "Morning" } }.buttonStyle(.bordered)
        }
    }
}

private struct Matched: View {
    @Namespace private var space
    @State private var chosen = "Day"
    @State private var isLarge = false
    var body: some View {
        HStack(spacing: 0) {
            ForEach(["Day", "Week", "Month"], id: \.self) { name in
                Text(verbatim: name).font(.subheadline).frame(maxWidth: .infinity).padding(.vertical, 8)
                    .matchedGeometryEffect(id: name, in: space).contentShape(Rectangle())
                    .onTapGesture { withAnimation(.snappy) { chosen = name } }
                    .accessibilityAddTraits(chosen == name ? [.isButton, .isSelected] : .isButton)
            }
        }
        .background { Capsule().fill(.tint.opacity(0.25)).matchedGeometryEffect(id: chosen, in: space, isSource: false) }
        ZStack(alignment: isLarge ? .center : .leading) {
            Color.clear
            if isLarge { RoundedRectangle(cornerRadius: 24).fill(.orange).matchedGeometryEffect(id: "card", in: space).frame(maxWidth: .infinity, maxHeight: .infinity) } else {
                RoundedRectangle(cornerRadius: 12).fill(.orange).matchedGeometryEffect(id: "card", in: space).frame(width: 60, height: 60)
            }
        }
        .frame(height: 120).contentShape(Rectangle())
        .onTapGesture { withAnimation(.smooth(duration: 0.5)) { isLarge.toggle() } }
        .accessibilityElement().accessibilityLabel("Card").accessibilityAddTraits(.isButton)
    }
}

private struct Pose { var scale = 1.0, lift = 0.0, angle = Angle.zero }
private struct Animators: View {
    @State private var jumps = 0
    var body: some View {
        HStack {
            Image(systemName: "heart.fill").font(.largeTitle).foregroundStyle(.pink)
                .phaseAnimator([1.0, 1.25]) { $0.scaleEffect($1) } animation: { _ in .easeInOut(duration: 0.6) }
            Spacer()
            Image(systemName: "star.fill").font(.largeTitle).foregroundStyle(.yellow)
                .keyframeAnimator(initialValue: Pose(), trigger: jumps) { content, pose in
                    content.rotationEffect(pose.angle).scaleEffect(x: 1, y: pose.scale, anchor: .bottom).offset(y: pose.lift)
                } keyframes: { _ in
                    KeyframeTrack(\.scale) { LinearKeyframe(0.7, duration: 0.15); SpringKeyframe(1.2, duration: 0.3, spring: .bouncy); SpringKeyframe(1, spring: .bouncy) }
                    KeyframeTrack(\.lift) { LinearKeyframe(0, duration: 0.1); SpringKeyframe(-40, duration: 0.35, spring: .snappy); CubicKeyframe(0, duration: 0.25) }
                    KeyframeTrack(\.angle) { CubicKeyframe(.zero, duration: 0.15); CubicKeyframe(.degrees(180), duration: 0.3); CubicKeyframe(.degrees(360), duration: 0.3) }
                }
            Spacer()
            Button("Jump") { jumps += 1 }.buttonStyle(.bordered)
        }.frame(height: 80)
    }
}

private struct Timelines: View {
    var body: some View {
        HStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in Text(context.date, format: .dateTime.hour().minute().second()).monospacedDigit() }
            Spacer()
            TimelineView(.animation) { context in
                let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4
                Circle().trim(to: 0.7).stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round)).frame(width: 32, height: 32).rotationEffect(.degrees(turn * 360))
            }
        }
    }
}

private struct Star: Shape {
    var depth: Double, points: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(depth, points) }
        set { (depth, points) = (newValue.first, newValue.second) }
    }
    func path(in rect: CGRect) -> Path {
        Path { path in
            for step in 0..<120 {
                let angle = Double(step) / 120 * 2 * .pi, radius = Double(min(rect.width, rect.height)) / 2 * (1 - depth * (0.5 + 0.5 * cos(angle * points)))
                let point = CGPoint(x: Double(rect.midX) + radius * sin(angle), y: Double(rect.midY) - radius * cos(angle))
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }
}
private struct Shapes: View {
    @State private var isOther = false
    var body: some View {
        HStack(spacing: 24) {
            Star(depth: isOther ? 0.5 : 0.1, points: isOther ? 5 : 8).fill(.purple).frame(width: 72, height: 72)
            RoundedRectangle(cornerRadius: isOther ? 36 : 8).fill(isOther ? .green : .teal).frame(width: 72, height: 72)
            Circle().trim(from: 0, to: isOther ? 1 : 0.25).stroke(.tint, style: StrokeStyle(lineWidth: isOther ? 10 : 4, lineCap: .round)).frame(width: 60, height: 60)
        }.padding(4)
        Button("Change") { withAnimation(.bouncy(duration: 0.7)) { isOther.toggle() } }.buttonStyle(.bordered)
    }
}

private struct Drags: View {
    @GestureState(resetTransaction: Transaction(animation: .bouncy)) private var way = CGSize.zero
    @State private var held = CGSize.zero
    @GestureState private var isHeld = false
    var body: some View {
        HStack {
            VStack {
                Circle().fill(.blue.gradient).frame(width: 56, height: 56).offset(way)
                    .gesture(DragGesture().updating($way) { value, state, _ in state = value.translation }).accessibilityLabel("Ball")
                Text(verbatim: "drag").font(.caption2).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity)
            VStack {
                RoundedRectangle(cornerRadius: 14).fill(isHeld ? .orange : .indigo).frame(width: 56, height: 56).scaleEffect(isHeld ? 1.15 : 1).animation(.snappy, value: isHeld).offset(held)
                    .gesture(LongPressGesture(minimumDuration: 0.3).sequenced(before: DragGesture(minimumDistance: 0)).updating($isHeld) { value, state, _ in
                        if case .second = value { state = true }
                    }.onChanged { value in
                        if case .second(_, let drag?) = value { held = drag.translation }
                    }.onEnded { _ in withAnimation(.bouncy) { held = .zero } }).accessibilityLabel("Tile")
                Text(verbatim: "hold, then drag").font(.caption2).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity)
        }.frame(height: 100)
    }
}

private struct TwoFingers: View {
    @State private var scale: CGFloat = 1
    @State private var angle = Angle.zero
    var body: some View {
        RoundedRectangle(cornerRadius: 16).fill(LinearGradient(colors: [.mint, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 110, height: 110).scaleEffect(scale).rotationEffect(angle).frame(maxWidth: .infinity).frame(height: 170).contentShape(Rectangle())
            .gesture(MagnifyGesture().simultaneously(with: RotateGesture()).onChanged { value in
                scale = min(max(value.first?.magnification ?? 1, 0.5), 1.5)
                angle = value.second?.rotation ?? .zero
            }.onEnded { _ in withAnimation(.bouncy) { (scale, angle) = (1, .zero) } })
            .accessibilityLabel("Picture")
    }
}

private struct Presses: View {
    @State private var said = "Tap, tap twice, or hold"
    @State private var isPressed = false
    @State private var isHovered = false
    var body: some View {
        Text(verbatim: said).foregroundStyle(.white).padding(.vertical, 18).frame(maxWidth: .infinity)
            .background(isPressed ? .red : isHovered ? .blue : .gray, in: .rect(cornerRadius: 16)).animation(.smooth, value: isPressed)
            .gesture(TapGesture(count: 2).onEnded { said = "Twice" }.exclusively(before: TapGesture().onEnded { said = "Once" }))
            .onLongPressGesture { said = "Held" } onPressingChanged: { isPressed = $0 }
            .onHover { isHovered = $0 }
        SpatialTap()
    }
}
private struct SpatialTap: View {
    @State private var place: CGPoint?
    var body: some View {
        ZStack {
            Circle().fill(.quaternary)
            if let place { Circle().fill(.tint).frame(width: 16, height: 16).position(place).transition(.opacity) }
        }
        .frame(width: 120, height: 120)
        .overlay { Text(verbatim: place == nil ? "Tap in the circle" : "").font(.caption).foregroundStyle(.secondary) }
        .contentShape(Circle())
        .onTapGesture { point in withAnimation(.snappy) { place = point } }
        .frame(maxWidth: .infinity)
    }
}
