import Foundation

/// What keeps a view going, for as long as it is there.
@MainActor protocol Runner: AnyObject {
    func start(_ graph: ViewGraph)
    /// Told of a new value of its trigger.
    func trigger(_ graph: ViewGraph)
    func stop()
}
struct RunnerModifier: PrimitiveModifier {
    var hasItem: Bool { false }
    let runner: any Runner
    let trigger: (any Equatable)?
    func mounted(_ graph: ViewGraph, _ environment: EnvironmentValues) { graph.afterUpdate { [weak graph] in if let graph { runner.start(graph) } } }
    func changed(from old: Self, _ graph: ViewGraph) {
        func isOther<E: Equatable>(_ last: E) -> Bool { (trigger as? E) != last }
        guard let last = old.trigger, isOther(last) else { return }
        graph.afterUpdate { [weak graph] in if let graph { runner.trigger(graph) } }
    }
    func unmounted(_ graph: ViewGraph, _ environment: EnvironmentValues) { runner.stop() }
}
/// Makes what a view keeps on its first use, on the main actor.
@MainActor final class Kept<Value> {
    private var value: Value?
    nonisolated init() {}
    func callAsFunction(_ make: () -> Value) -> Value {
        if let value { return value }
        let made = make()
        value = made
        return made
    }
}

// MARK: Phases

/// Shows its content in one phase after the other, each with an animation: round and round, or once each time the trigger changes.
public struct PhaseAnimator<Phase: Equatable, Content: View>: View {
    nonisolated(unsafe) private let phases: [Phase]
    nonisolated(unsafe) private let trigger: (any Equatable)?
    nonisolated(unsafe) private let content: (Phase) -> Content
    nonisolated(unsafe) private let animation: (Phase) -> Animation?
    @State private var index = 0
    @State private var runner = Kept<PhaseRunner>()

    nonisolated public init(_ phases: some Sequence<Phase>, trigger: some Equatable, @ViewBuilder content: @escaping (Phase) -> Content,
                            animation: @escaping (Phase) -> Animation? = { _ in .default }) {
        self.init(phases, of: trigger, content, animation)
    }
    nonisolated public init(_ phases: some Sequence<Phase>, @ViewBuilder content: @escaping (Phase) -> Content, animation: @escaping (Phase) -> Animation? = { _ in .default }) {
        self.init(phases, of: nil, content, animation)
    }
    nonisolated private init(_ phases: some Sequence<Phase>, of trigger: (any Equatable)?, _ content: @escaping (Phase) -> Content, _ animation: @escaping (Phase) -> Animation?) {
        self.phases = Array(phases)
        self.trigger = trigger
        self.content = content
        self.animation = animation
    }
    public var body: some View { if phases.isEmpty { NoPhases() } else { running } }
    private var running: some View {
        let runner = runner { PhaseRunner() }
        runner.animations = { [phases, animation] in animation(phases[$0]) }
        (runner.count, runner.isLoop, runner.index) = (phases.count, trigger == nil, $index)
        return content(phases[min(index, phases.count - 1)]).modifier(RunnerModifier(runner: runner, trigger: trigger))
    }
}
/// Stands where an animator without a phase has nothing to show: a mistake of the app's that should be seen, and not end it.
private struct NoPhases: View {
    @Environment(\.locale) private var locale
    @State private var note = Kept<Void>()
    var body: some View {
        note { print("A phase animator needs at least one phase") }
        return Text(verbatim: locale.identifier.hasPrefix("zh") ? "动画没有阶段" : "No phases").font(.footnote).foregroundStyle(Color.black).padding(4).background(Color.yellow)
    }
}
@MainActor private final class PhaseRunner: Runner {
    var animations: (Int) -> Animation? = { _ in nil }
    var count = 1, isLoop = false
    var index = Binding.constant(0)
    private weak var graph: ViewGraph?
    /// Which run it is, for an animation that ends when another has begun.
    private var run = 0

    func start(_ graph: ViewGraph) {
        self.graph = graph
        if isLoop, count > 1 { step(run) }
    }
    func trigger(_ graph: ViewGraph) {
        self.graph = graph
        run += 1
        if count > 1 { step(run) }
    }
    func stop() {
        run += 1
        graph?.clock.leave(self)
    }
    private func step(_ run: Int) {
        guard let graph, run == self.run else { return }
        let next = (index.wrappedValue + 1) % count, animation = animations(next)
        let goesOn = isLoop || next != 0
        // Its length says when the next is due, whether or not anything that it moves is seen.
        if let animation, animation.plan == nil {
            withAnimation(animation) { index.wrappedValue = next } completion: { [weak self, weak graph] in
                guard goesOn, let self, let graph else { return }
                graph.clock.call(self, at: graph.clock.time, isEndless: self.isLoop) { self.step(run) }
            }
            return
        }
        withAnimation(animation) { index.wrappedValue = next }
        if goesOn { graph.clock.call(self, at: graph.clock.time + (animation?.plan?.logicalLength ?? 0), isEndless: isLoop) { [weak self] in self?.step(run) } }
    }
}

// MARK: Keyframes

/// Shows its content with a value that keyframes change over time.
public struct KeyframeAnimator<Value, KeyframePath: Keyframes, Content: View>: View where Value == KeyframePath.Value {
    nonisolated(unsafe) private let initialValue: Value
    private let repeats: Bool
    nonisolated(unsafe) private let trigger: (any Equatable)?
    nonisolated(unsafe) private let content: (Value) -> Content
    nonisolated(unsafe) private let keyframes: (Value) -> KeyframePath
    /// What it shows, once it is not the initial value any more.
    @State private var value: Value?
    @State private var runner = Kept<KeyframeRunner<Value>>()

    nonisolated public init(initialValue: Value, trigger: some Equatable, @ViewBuilder content: @escaping (Value) -> Content,
                            @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath) {
        (self.initialValue, self.trigger, repeats, self.content, self.keyframes) = (initialValue, trigger, false, content, keyframes)
    }
    nonisolated public init(initialValue: Value, repeating: Bool = true, @ViewBuilder content: @escaping (Value) -> Content,
                            @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath) {
        (self.initialValue, trigger, repeats, self.content, self.keyframes) = (initialValue, nil, repeating, content, keyframes)
    }
    public var body: some View {
        let runner = runner { KeyframeRunner<Value>() }
        runner.make = { [keyframes] in KeyframeTimeline(value: $0, velocities: $1, keyframes($0)) }
        (runner.initial, runner.repeats, runner.startsItself, runner.value) = (initialValue, repeats, trigger == nil, $value)
        // At rest it stands where the keyframes begin, which need not be the initial value.
        return content(value ?? (trigger == nil && !repeats ? runner.make(initialValue, nil).value(time: 0) : initialValue)).modifier(RunnerModifier(runner: runner, trigger: trigger ?? repeats))
    }
}
@MainActor private final class KeyframeRunner<Value>: Runner, FrameFollower {
    var make: ((Value, KeyframeTimeline<Value>.Moment?) -> KeyframeTimeline<Value>)!
    var initial: Value!
    var repeats = false, startsItself = true
    var value = Binding<Value?>.constant(nil)
    private weak var graph: ViewGraph?
    private var timeline: KeyframeTimeline<Value>?
    private var began = 0.0
    var isEndless: Bool { repeats }

    func start(_ graph: ViewGraph) { if startsItself, repeats { begin(graph, nil) } }
    func trigger(_ graph: ViewGraph) {
        guard startsItself else { return goOn(graph) }
        // It repeats from now on, or not any more.
        stop()
        value.wrappedValue = nil
        start(graph)
    }
    /// From where it is, as fast as it goes there.
    private func goOn(_ graph: ViewGraph) { begin(graph, timeline.map { KeyframeTimeline.Moment(timeline: $0, time: graph.clock.time - began) }) }
    func stop() {
        graph?.clock.leave(self)
        timeline = nil
    }
    private func begin(_ graph: ViewGraph, _ moment: KeyframeTimeline<Value>.Moment?) {
        self.graph = graph
        timeline = make(value.wrappedValue ?? initial, moment)
        began = graph.clock.time
        graph.clock.follow(self)
    }
    func frame(at time: Double) -> Bool {
        guard let timeline else { return false }
        let passed = time - began
        guard passed >= timeline.duration else {
            value.wrappedValue = timeline.value(time: passed)
            return true
        }
        guard repeats, timeline.duration > 0 else {
            value.wrappedValue = timeline.value(time: timeline.duration)
            self.timeline = nil
            return false
        }
        // Again from the beginning, where the time that is left over puts it.
        began += (passed / timeline.duration).rounded(.down) * timeline.duration
        value.wrappedValue = timeline.value(time: time - began)
        return true
    }
}

extension View {
    nonisolated public func phaseAnimator<Phase: Equatable>(_ phases: some Sequence<Phase>, @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> some View,
                                                             animation: @escaping (Phase) -> Animation? = { _ in .default }) -> some View {
        PhaseAnimator(phases, content: { content(PlaceholderContentView(view: self), $0) }, animation: animation)
    }
    nonisolated public func phaseAnimator<Phase: Equatable>(_ phases: some Sequence<Phase>, trigger: some Equatable, @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> some View,
                                                             animation: @escaping (Phase) -> Animation? = { _ in .default }) -> some View {
        PhaseAnimator(phases, trigger: trigger, content: { content(PlaceholderContentView(view: self), $0) }, animation: animation)
    }
    nonisolated public func keyframeAnimator<Value>(initialValue: Value, repeating: Bool = true, @ViewBuilder content: @escaping @Sendable (PlaceholderContentView<Self>, Value) -> some View,
                                                    @KeyframesBuilder<Value> keyframes: @escaping (Value) -> some Keyframes<Value>) -> some View {
        KeyframeAnimator(initialValue: initialValue, repeating: repeating, content: { content(PlaceholderContentView(view: self), $0) }, keyframes: keyframes)
    }
    nonisolated public func keyframeAnimator<Value>(initialValue: Value, trigger: some Equatable, @ViewBuilder content: @escaping @Sendable (PlaceholderContentView<Self>, Value) -> some View,
                                                    @KeyframesBuilder<Value> keyframes: @escaping (Value) -> some Keyframes<Value>) -> some View {
        KeyframeAnimator(initialValue: initialValue, trigger: trigger, content: { content(PlaceholderContentView(view: self), $0) }, keyframes: keyframes)
    }
}
