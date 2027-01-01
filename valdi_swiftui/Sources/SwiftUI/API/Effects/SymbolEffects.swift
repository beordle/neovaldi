import Foundation

/// What the effects around a symbol do to it at a moment.
struct SymbolMotion: Hashable, Sendable {
    /// What a row of steps has come to in each layer. Those after the last are at rest.
    struct Steps: Hashable, Sendable { var poses: [SymbolPose], isOfSign: Bool }
    /// The layers that are lit, of those that show a value.
    struct Lights: Hashable, Sendable { var layers: Range<Int>, hidesOthers: Bool }
    var whole = SymbolPose.rest
    /// Whether its layers are moved apart from each other.
    var isLayered = false
    var steps: [Steps] = []
    /// Where all layers go, each so many seconds after the one before.
    var goal = SymbolPose.rest
    var stagger = 0.0, isReversed = false
    var lights: Lights?

    init() {}
    /// What an effect does while it is on, or before what it brings is there.
    init(_ pose: SymbolPose, _ configuration: SymbolEffectConfiguration, rate: Double) {
        guard configuration.order != .whole else { whole = pose; return }
        (isLayered, goal, isReversed) = (true, pose, configuration.isReversed)
        stagger = SymbolMotion.stagger(configuration.order) / rate
    }
    /// How long an effect takes that goes from one state to another, and how much later the next layer begins.
    static let way = 0.35
    static func stagger(_ order: SymbolEffectConfiguration.Order) -> Double { switch order { case .whole: 0; case .byLayer: 0.1; case .individually: way } }

    func joined(with other: SymbolMotion) -> SymbolMotion {
        var both = self
        both.whole = whole.joined(with: other.whole)
        both.isLayered = isLayered || other.isLayered
        both.steps += other.steps
        both.goal = goal.joined(with: other.goal)
        if other.stagger > stagger { (both.stagger, both.isReversed) = (other.stagger, other.isReversed) }
        both.lights = lights ?? other.lights
        return both
    }
    /// What becomes of a layer; `sign` counts only those that are of the sign itself.
    func pose(of layer: Int, sign: Int?) -> SymbolPose {
        steps.reduce(goal) { pose, steps in
            guard let index = steps.isOfSign ? sign : layer, steps.poses.indices.contains(index) else { return pose }
            return pose.joined(with: steps.poses[index])
        }
    }
}
extension SymbolEffectOptions { var pace: Double { max(rate, 0.01) } }

private enum SymbolMotionKey: EnvironmentKey { static let defaultValue: SymbolMotion? = nil }
extension EnvironmentValues { var symbolMotion: SymbolMotion? { get { self[SymbolMotionKey.self] } set { self[SymbolMotionKey.self] = newValue } } }

/// How many layers the symbols in a view have at the most: of all, of the sign itself, and of those that show a value.
struct SymbolCount: PreferenceKey, Hashable {
    var layers = 0, signs = 0, lights = 0
    static var defaultValue: SymbolCount { SymbolCount() }
    static func reduce(value: inout SymbolCount, nextValue: () -> SymbolCount) {
        let next = nextValue()
        value = SymbolCount(layers: max(value.layers, next.layers), signs: max(value.signs, next.signs), lights: max(value.lights, next.lights))
    }
}

private struct SymbolEffectModifier: ViewModifier {
    let configuration: SymbolEffectConfiguration
    let options: SymbolEffectOptions
    /// Counted up for each time it is to be done; nil for one that is done while it is on.
    let trigger: Int?
    let isOn: Bool
    @State private var poses: [SymbolPose] = []
    @State private var lights: SymbolMotion.Lights?
    @State private var count = SymbolCount()
    /// The last trigger that was followed.
    @State private var followed = 0
    private struct Run: Equatable { let configuration: SymbolEffectConfiguration?, options: SymbolEffectOptions?, trigger: Int?, isOn: Bool, count: SymbolCount? }
    private var rests: Bool { if case .rest = configuration.kind { true } else { false } }

    private var motion: SymbolMotion {
        if case .rest(let pose) = configuration.kind { return SymbolMotion(isOn ? pose : .rest, configuration, rate: options.pace) }
        var motion = SymbolMotion()
        motion.lights = lights
        guard configuration.order != .whole else {
            motion.whole = poses.first ?? .rest
            return motion
        }
        (motion.isLayered, motion.steps) = (true, [.init(poses: poses, isOfSign: configuration.isOfSign)])
        return motion
    }
    func body(content: Content) -> some View {
        // Another symbol has other layers. What is done for a change is not done again for that, nor for other options.
        let isLasting = trigger == nil, count = isLasting && !rests ? count : nil
        content.modifier(SymbolMotionModifier(motion: motion))
            .onPreferenceChange(SymbolCount.self) { self.count = $0 }
            .animation(.smooth(duration: SymbolMotion.way / options.pace), value: isOn && rests)
            .task(id: Run(configuration: isLasting ? configuration : nil, options: isLasting ? options : nil, trigger: trigger, isOn: isOn, count: count)) { await run() }
    }

    /// Something that happens at a time of one round.
    private struct Moment {
        var time: Double
        var animation: Animation?
        var poses: [Int: SymbolPose] = [:]
        var lights: SymbolMotion.Lights?
    }
    /// The moments of a round, and when it is over.
    private func round(_ number: Int) -> (moments: [Moment], end: Double) {
        switch configuration.kind {
        case .rest, .replacement, .usual: return ([], 0)
        case .steps(let steps):
            let layers = configuration.order == .whole ? 1 : max(configuration.isOfSign ? count.signs : count.layers, 1)
            var moments: [Moment] = [], end = 0.0
            for layer in 0..<layers {
                var time = Double(layer) * SymbolMotion.stagger(configuration.order) / options.pace
                for step in steps {
                    let duration = step.duration / options.pace
                    moments.append(Moment(time: time, animation: step.jumps ? nil : steps.count > 4 ? .linear(duration: duration) : .easeInOut(duration: duration), poses: [layer: step.pose]))
                    time += duration
                }
                end = max(end, time)
            }
            return (moments.sorted { $0.time < $1.time }, end)
        case .lights(let lights):
            let step = 0.28 / options.pace, isBack = lights.isReversing && count.lights > 1 && number % 2 == 1
            guard count.lights > 0 else { return ([], 0) }
            // Where it turns, the layer at the end is not lit twice.
            let lit = isBack ? (1..<count.lights).reversed() : Array((lights.isReversing && count.lights > 1 && number > 0 ? 2 : 1)...count.lights)
            var moments = lit.enumerated().map { index, layer in
                Moment(time: Double(index) * step, lights: .init(layers: (lights.isIterative ? layer - 1 : 0)..<layer, hidesOthers: lights.hidesOthers))
            }
            // All of them on is how it is without the effect, which is seen for a moment, too.
            if !lights.isReversing, !lights.isIterative { moments.append(Moment(time: Double(moments.count) * step)) }
            return (moments, Double(moments.count) * step)
        }
    }
    private func run() async {
        guard !rests else { return }
        // A view that comes back starts its tasks again, and nothing has changed for that.
        let isDue = trigger != followed
        if let trigger { followed = trigger }
        if isOn, isDue {
            let times: Int? = switch options.times ?? (trigger == nil ? .always : .once) { case .once: 1; case .times(let count): count; case .always: nil }
            var done = 0
            while times.map({ done < $0 }) ?? true {
                let (moments, end) = round(done)
                guard end > 0 else { break }
                var time = 0.0
                func wait(until next: Double) async -> Bool {
                    if next - time > 0.0001 { try? await Task.sleep(for: .seconds(next - time)) }
                    time = max(time, next)
                    return !Task.isCancelled
                }
                for moment in moments {
                    guard await wait(until: moment.time) else { return }
                    lights = moment.lights
                    guard !moment.poses.isEmpty else { continue }
                    var next = poses
                    for (layer, pose) in moment.poses {
                        while next.count <= layer { next.append(.rest) }
                        next[layer] = pose
                    }
                    if let animation = moment.animation { withAnimation(animation) { poses = next } } else { poses = next }
                }
                done += 1
                guard await wait(until: end + options.delay) else { return }
            }
        }
        if lights != nil { lights = nil }
        if poses.contains(where: { $0 != .rest }) { withAnimation(.easeOut(duration: 0.2)) { poses = [] } }
    }
}
/// Brings and takes the symbols in a view by an effect. What else is in it is there at once.
public struct SymbolEffectTransition: Transition {
    let motion: SymbolMotion, options: SymbolEffectOptions
    nonisolated public init<T: SymbolEffect & TransitionSymbolEffect>(effect: T, options: SymbolEffectOptions) {
        var configuration = effect.configuration
        if case .usual = configuration.kind { configuration = AppearSymbolEffect.appear.configuration }
        guard case .rest(let pose) = configuration.kind else { (motion, self.options) = (SymbolMotion(), options); return }
        (motion, self.options) = (SymbolMotion(pose, configuration, rate: options.pace), options)
    }
    nonisolated public func _animation(isInsertion: Bool) -> Animation? { .smooth(duration: SymbolMotion.way / options.pace) }
    @MainActor @preconcurrency public func body(content: Content, phase: TransitionPhase) -> some View {
        var shown = motion
        if phase.isIdentity { (shown.whole, shown.goal) = (.rest, .rest) }
        return content.modifier(SymbolMotionModifier(motion: shown))
    }
}
private struct SymbolMotionModifier: ViewModifier {
    let motion: SymbolMotion
    @Environment(\.symbolMotion) private var around
    func body(content: Content) -> some View { content.environment(\.symbolMotion, around.map { $0.joined(with: motion) } ?? motion) }
}
extension Transition where Self == SymbolEffectTransition {
    @MainActor @preconcurrency public static var symbolEffect: SymbolEffectTransition { symbolEffect(.automatic) }
    @MainActor @preconcurrency public static func symbolEffect<T: SymbolEffect & TransitionSymbolEffect>(_ effect: T, options: SymbolEffectOptions = .default) -> SymbolEffectTransition {
        SymbolEffectTransition(effect: effect, options: options)
    }
}
private struct SymbolTriggerModifier<U: Equatable>: ViewModifier {
    let configuration: SymbolEffectConfiguration
    let options: SymbolEffectOptions
    nonisolated(unsafe) let value: U
    @State private var count = 0
    func body(content: Content) -> some View {
        content.modifier(SymbolEffectModifier(configuration: configuration, options: options, trigger: count, isOn: true)).onChange(of: value) { count += 1 }
    }
}
private struct NoSymbolEffectsModifier: ViewModifier {
    nonisolated init() {}
    func body(content: Content) -> some View { content.environment(\.symbolMotion, nil) }
}
extension View {
    nonisolated public func symbolEffect<T: IndefiniteSymbolEffect & SymbolEffect>(_ effect: T, options: SymbolEffectOptions = .default, isActive: Bool = true) -> some View {
        modifier(SymbolEffectModifier(configuration: effect.configuration, options: options, trigger: nil, isOn: isActive))
    }
    nonisolated public func symbolEffect<T: DiscreteSymbolEffect & SymbolEffect, U: Equatable>(_ effect: T, options: SymbolEffectOptions = .default, value: U) -> some View {
        modifier(SymbolTriggerModifier(configuration: effect.configuration, options: options, value: value))
    }
    @ViewBuilder nonisolated public func symbolEffectsRemoved(_ isEnabled: Bool = true) -> some View {
        if isEnabled { modifier(NoSymbolEffectsModifier()) } else { self }
    }
}
extension WiggleSymbolEffect { public func custom(angle: Angle) -> WiggleSymbolEffect { custom(angle: angle.degrees) } }
