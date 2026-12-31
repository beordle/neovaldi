import Foundation

/// How a symbol is moved, and how much of it is drawn.
struct SymbolPose: Hashable, Sendable {
    var opacity = 1.0, scale = 1.0, turn = 0.0
    /// Of its own height.
    var x = 0.0, y = 0.0
    /// How much of its layers is on; nil for all.
    var value: Double?
    /// How far its lines are drawn.
    var drawn = 1.0
    func joined(with other: SymbolPose) -> SymbolPose {
        SymbolPose(opacity: opacity * other.opacity, scale: scale * other.scale, turn: turn + other.turn, x: x + other.x, y: y + other.y, value: value ?? other.value, drawn: min(drawn, other.drawn))
    }
}
/// What an effect comes to.
public struct SymbolEffectConfiguration: Hashable, Sendable {
    struct Step: Hashable, Sendable {
        var pose: SymbolPose
        var duration: Double
        /// It is there at once, and waits.
        var jumps = false
    }
    /// Where the symbol goes, one after another, from how it is and back there.
    var steps: [Step] = []
    /// How it is for as long as the effect is on, where that does not go on moving.
    var rest: SymbolPose?
}
public protocol SymbolEffect { var configuration: SymbolEffectConfiguration { get } }
/// Done once for each change of a value.
public protocol DiscreteSymbolEffect {}
/// Done for as long as it is on.
public protocol IndefiniteSymbolEffect {}
/// Done as a symbol comes or goes.
public protocol TransitionSymbolEffect {}

public struct BounceSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect, Hashable, Sendable {
    private var isDown = false
    public var up: BounceSymbolEffect { BounceSymbolEffect(isDown: false) }
    public var down: BounceSymbolEffect { BounceSymbolEffect(isDown: true) }
    public var wholeSymbol: BounceSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration {
        let (far, back) = isDown ? (0.8, 1.06) : (1.2, 0.95)
        return .init(steps: [.init(pose: SymbolPose(scale: far), duration: 0.16), .init(pose: SymbolPose(scale: back), duration: 0.18), .init(pose: SymbolPose(), duration: 0.16)])
    }
}
public struct PulseSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect, Hashable, Sendable {
    public var wholeSymbol: PulseSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration { .init(steps: [.init(pose: SymbolPose(opacity: 0.35), duration: 0.8), .init(pose: SymbolPose(), duration: 0.8)]) }
}
public struct BreatheSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect, Hashable, Sendable {
    private var isPulse = false
    public var plain: BreatheSymbolEffect { BreatheSymbolEffect(isPulse: false) }
    /// It gets fainter, too.
    public var pulse: BreatheSymbolEffect { BreatheSymbolEffect(isPulse: true) }
    public var wholeSymbol: BreatheSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration {
        .init(steps: [.init(pose: SymbolPose(scale: 1.12), duration: 1.2), .init(pose: SymbolPose(opacity: isPulse ? 0.5 : 1, scale: 0.98), duration: 1.2), .init(pose: SymbolPose(), duration: 0.3)])
    }
}
public struct RotateSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect, Hashable, Sendable {
    private var direction = 1.0
    public var clockwise: RotateSymbolEffect { RotateSymbolEffect(direction: 1) }
    public var counterClockwise: RotateSymbolEffect { RotateSymbolEffect(direction: -1) }
    public var wholeSymbol: RotateSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration {
        // A whole turn, in parts: after the last it stands as it did, and starts anew from there.
        .init(steps: (1...4).map { .init(pose: SymbolPose(turn: direction * Double($0) * .pi / 2), duration: 0.45) } + [.init(pose: SymbolPose(), duration: 0, jumps: true)])
    }
}
public struct WiggleSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect, Hashable, Sendable {
    /// Turned to a side first, or moved along an angle.
    private var turn = 1.0, angle: Double?
    private func moved(_ degrees: Double) -> WiggleSymbolEffect { WiggleSymbolEffect(turn: 0, angle: degrees * .pi / 180) }
    public var clockwise: WiggleSymbolEffect { WiggleSymbolEffect(turn: 1) }
    public var counterClockwise: WiggleSymbolEffect { WiggleSymbolEffect(turn: -1) }
    public var left: WiggleSymbolEffect { moved(180) }
    public var right: WiggleSymbolEffect { moved(0) }
    public var up: WiggleSymbolEffect { moved(270) }
    public var down: WiggleSymbolEffect { moved(90) }
    public var forward: WiggleSymbolEffect { right }
    public var backward: WiggleSymbolEffect { left }
    public func custom(angle: Angle) -> WiggleSymbolEffect { moved(angle.degrees) }
    public func custom(angle: Double) -> WiggleSymbolEffect { moved(angle) }
    public var wholeSymbol: WiggleSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration {
        .init(steps: [1, -0.8, 0.5, -0.25, 0].map { far in
            let shift = 0.16 * far
            return .init(pose: angle.map { SymbolPose(x: cos($0) * shift, y: sin($0) * shift) } ?? SymbolPose(turn: turn * far * 0.24), duration: 0.12)
        })
    }
}
public struct VariableColorSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect, Hashable, Sendable {
    private var isReversing = false
    /// Each layer stays on once it is.
    public var cumulative: VariableColorSymbolEffect { self }
    public var reversing: VariableColorSymbolEffect { VariableColorSymbolEffect(isReversing: true) }
    public var nonReversing: VariableColorSymbolEffect { VariableColorSymbolEffect(isReversing: false) }
    public var configuration: SymbolEffectConfiguration {
        let up = [0.01, 0.34, 0.67, 1], all = isReversing ? up + [0.67, 0.34] : up
        return .init(steps: all.map { .init(pose: SymbolPose(value: $0), duration: 0.28, jumps: true) } + [.init(pose: SymbolPose(), duration: isReversing ? 0 : 0.28, jumps: true)])
    }
}
public struct ScaleSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, Hashable, Sendable {
    private var scale = 1.0
    public var up: ScaleSymbolEffect { ScaleSymbolEffect(scale: 1.25) }
    public var down: ScaleSymbolEffect { ScaleSymbolEffect(scale: 0.8) }
    public var wholeSymbol: ScaleSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration { .init(rest: SymbolPose(scale: scale)) }
}
/// It is there while the effect is off, and gone while it is on, however it goes; so are those that follow.
public struct DisappearSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect, Hashable, Sendable {
    private var scale = 0.6
    public var up: DisappearSymbolEffect { DisappearSymbolEffect(scale: 1.5) }
    public var down: DisappearSymbolEffect { DisappearSymbolEffect(scale: 0.6) }
    public var wholeSymbol: DisappearSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration { .init(rest: SymbolPose(opacity: 0, scale: scale)) }
}
public struct AppearSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect, Hashable, Sendable {
    private var scale = 0.6
    public var up: AppearSymbolEffect { AppearSymbolEffect(scale: 0.6) }
    public var down: AppearSymbolEffect { AppearSymbolEffect(scale: 1.5) }
    public var wholeSymbol: AppearSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration { .init(rest: SymbolPose(opacity: 0, scale: scale)) }
}
public struct DrawOnSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect, Hashable, Sendable {
    public var wholeSymbol: DrawOnSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration { .init(rest: SymbolPose(drawn: 0)) }
}
public struct DrawOffSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect, Hashable, Sendable {
    public var wholeSymbol: DrawOffSymbolEffect { self }
    public var configuration: SymbolEffectConfiguration { .init(rest: SymbolPose(drawn: 0)) }
}
extension SymbolEffect where Self == BounceSymbolEffect { public static var bounce: BounceSymbolEffect { BounceSymbolEffect() } }
extension SymbolEffect where Self == PulseSymbolEffect { public static var pulse: PulseSymbolEffect { PulseSymbolEffect() } }
extension SymbolEffect where Self == BreatheSymbolEffect { public static var breathe: BreatheSymbolEffect { BreatheSymbolEffect() } }
extension SymbolEffect where Self == RotateSymbolEffect { public static var rotate: RotateSymbolEffect { RotateSymbolEffect() } }
extension SymbolEffect where Self == WiggleSymbolEffect { public static var wiggle: WiggleSymbolEffect { WiggleSymbolEffect() } }
extension SymbolEffect where Self == VariableColorSymbolEffect { public static var variableColor: VariableColorSymbolEffect { VariableColorSymbolEffect() } }
extension SymbolEffect where Self == ScaleSymbolEffect { public static var scale: ScaleSymbolEffect { ScaleSymbolEffect() } }
extension SymbolEffect where Self == AppearSymbolEffect { public static var appear: AppearSymbolEffect { AppearSymbolEffect() } }
extension SymbolEffect where Self == DisappearSymbolEffect { public static var disappear: DisappearSymbolEffect { DisappearSymbolEffect() } }
extension SymbolEffect where Self == DrawOnSymbolEffect { public static var drawOn: DrawOnSymbolEffect { DrawOnSymbolEffect() } }
extension SymbolEffect where Self == DrawOffSymbolEffect { public static var drawOff: DrawOffSymbolEffect { DrawOffSymbolEffect() } }

public struct SymbolEffectOptions: Hashable, Sendable {
    public struct RepeatBehavior: Hashable, Sendable {
        var count: Int?
        var delay: Double?
        public static var continuous: RepeatBehavior { RepeatBehavior(delay: 0) }
        public static var periodic: RepeatBehavior { RepeatBehavior() }
        public static func periodic(_ count: Int? = nil, delay: Double? = nil) -> RepeatBehavior { RepeatBehavior(count: count, delay: delay) }
    }
    /// How often; nil for as an effect does it by itself.
    enum Times: Hashable, Sendable { case once, times(Int), always }
    var times: Times?
    var rate = 1.0, delay = 0.0
    public static var `default`: SymbolEffectOptions { SymbolEffectOptions() }
    public static var repeating: SymbolEffectOptions { SymbolEffectOptions().repeating }
    public static var nonRepeating: SymbolEffectOptions { SymbolEffectOptions().nonRepeating }
    public static func `repeat`(_ count: Int?) -> SymbolEffectOptions { SymbolEffectOptions().repeat(count) }
    public static func `repeat`(_ behavior: RepeatBehavior) -> SymbolEffectOptions { SymbolEffectOptions().repeat(behavior) }
    public static func speed(_ speed: Double) -> SymbolEffectOptions { SymbolEffectOptions().speed(speed) }
    public var repeating: SymbolEffectOptions { var options = self; options.times = .always; return options }
    public var nonRepeating: SymbolEffectOptions { var options = self; options.times = .once; return options }
    public func `repeat`(_ count: Int?) -> SymbolEffectOptions { var options = self; options.times = count.map { .times($0) } ?? .always; return options }
    public func `repeat`(_ behavior: RepeatBehavior) -> SymbolEffectOptions {
        var options = `repeat`(behavior.count)
        options.delay = behavior.delay ?? 0.6
        return options
    }
    public func speed(_ speed: Double) -> SymbolEffectOptions { var options = self; options.rate = speed; return options }
}

private enum SymbolPoseKey: EnvironmentKey { static let defaultValue: SymbolPose? = nil }
extension EnvironmentValues { var symbolPose: SymbolPose? { get { self[SymbolPoseKey.self] } set { self[SymbolPoseKey.self] = newValue } } }

private struct SymbolEffectModifier: ViewModifier {
    let configuration: SymbolEffectConfiguration
    let options: SymbolEffectOptions
    /// Counted up for each time it is to be done; nil for one that is done while it is on.
    let trigger: Int?
    let isOn: Bool
    @State private var pose = SymbolPose()
    @Environment(\.symbolPose) private var around
    private struct Run: Equatable { let configuration: SymbolEffectConfiguration, options: SymbolEffectOptions, trigger: Int?, isOn: Bool }

    func body(content: Content) -> some View {
        let shown = configuration.rest.map { isOn ? $0 : SymbolPose() } ?? pose
        content.environment(\.symbolPose, around.map { $0.joined(with: shown) } ?? shown)
            .animation(.smooth(duration: 0.35 / max(options.rate, 0.01)), value: isOn && configuration.rest != nil)
            .task(id: Run(configuration: configuration, options: options, trigger: trigger, isOn: isOn)) { await run() }
    }
    private func run() async {
        guard configuration.rest == nil else { return }
        guard isOn, trigger != 0 else {
            if pose != SymbolPose() { withAnimation(.easeOut(duration: 0.2)) { pose = SymbolPose() } }
            return
        }
        let count: Int? = switch options.times ?? (trigger == nil ? .always : .once) { case .once: 1; case .times(let count): count; case .always: nil }
        var done = 0
        while count.map({ done < $0 }) ?? true {
            for step in configuration.steps {
                let duration = step.duration / max(options.rate, 0.01)
                if step.jumps { pose = step.pose } else { withAnimation(configuration.steps.count > 4 ? .linear(duration: duration) : .easeInOut(duration: duration)) { pose = step.pose } }
                if duration > 0 { try? await Task.sleep(for: .seconds(duration)) }
                if Task.isCancelled { return }
            }
            done += 1
            if options.delay > 0 { try? await Task.sleep(for: .seconds(options.delay)) }
            if Task.isCancelled { return }
        }
    }
}
/// Brings and takes the symbols in a view by an effect. What else is in it is there at once.
public struct SymbolEffectTransition: Transition {
    private let pose: SymbolPose, options: SymbolEffectOptions
    nonisolated public init<T: SymbolEffect & TransitionSymbolEffect>(effect: T, options: SymbolEffectOptions = .default) {
        (pose, self.options) = (effect.configuration.rest ?? SymbolPose(), options)
    }
    nonisolated public func _animation(isInsertion: Bool) -> Animation? { .smooth(duration: 0.35 / max(options.rate, 0.01)) }
    @MainActor @preconcurrency public func body(content: Content, phase: TransitionPhase) -> some View { content.modifier(SymbolPoseModifier(pose: phase.isIdentity ? SymbolPose() : pose)) }
}
private struct SymbolPoseModifier: ViewModifier {
    let pose: SymbolPose
    @Environment(\.symbolPose) private var around
    func body(content: Content) -> some View { content.environment(\.symbolPose, around.map { $0.joined(with: pose) } ?? pose) }
}
extension Transition where Self == SymbolEffectTransition {
    @MainActor @preconcurrency public static var symbolEffect: SymbolEffectTransition { SymbolEffectTransition(effect: .appear) }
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
    func body(content: Content) -> some View { content.environment(\.symbolPose, nil) }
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
