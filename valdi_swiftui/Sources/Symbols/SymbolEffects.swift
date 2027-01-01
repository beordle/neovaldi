import Foundation

public struct BounceSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect {
    private var isDown = false, order = SymbolEffectConfiguration.Order.whole
    public var up: BounceSymbolEffect { with { $0.isDown = false } }
    public var down: BounceSymbolEffect { with { $0.isDown = true } }
    public var byLayer: BounceSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: BounceSymbolEffect { with { $0.order = .whole } }
    public var configuration: SymbolEffectConfiguration {
        let (far, back) = isDown ? (0.8, 1.06) : (1.2, 0.95)
        return .init(.steps([.init(SymbolPose(scale: far), 0.16), .init(SymbolPose(scale: back), 0.18), .init(.rest, 0.16)]), order)
    }
}
public struct PulseSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect {
    private var order = SymbolEffectConfiguration.Order.whole
    public var byLayer: PulseSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: PulseSymbolEffect { with { $0.order = .whole } }
    public var configuration: SymbolEffectConfiguration { .init(.steps([.init(SymbolPose(opacity: 0.35), 0.8), .init(.rest, 0.8)]), order) }
}
public struct BreatheSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect {
    private var isPulse = false, order = SymbolEffectConfiguration.Order.whole
    public var plain: BreatheSymbolEffect { with { $0.isPulse = false } }
    /// It gets fainter, too.
    public var pulse: BreatheSymbolEffect { with { $0.isPulse = true } }
    public var byLayer: BreatheSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: BreatheSymbolEffect { with { $0.order = .whole } }
    public var configuration: SymbolEffectConfiguration {
        .init(.steps([.init(SymbolPose(scale: 1.12), 1.2), .init(SymbolPose(opacity: isPulse ? 0.5 : 1, scale: 0.98), 1.2), .init(.rest, 0.3)]), order)
    }
}
public struct RotateSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect {
    private var direction = 1.0, order = SymbolEffectConfiguration.Order.whole
    public var clockwise: RotateSymbolEffect { with { $0.direction = 1 } }
    public var counterClockwise: RotateSymbolEffect { with { $0.direction = -1 } }
    /// What the sign stands on stays as it is.
    public var byLayer: RotateSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: RotateSymbolEffect { with { $0.order = .whole } }
    public var configuration: SymbolEffectConfiguration {
        // A whole turn, in parts: after the last it stands as it did, and starts anew from there.
        .init(.steps((1...4).map { .init(SymbolPose(turn: direction * Double($0) * .pi / 2), 0.45) } + [.init(.rest, 0, jumps: true)]), order, isOfSign: true)
    }
}
public struct WiggleSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect {
    /// Turned to a side first, or moved: along an angle, or the way the language is read.
    private var turn = 1.0, angle: Double?, ahead: Double?, order = SymbolEffectConfiguration.Order.whole
    private func moved(_ degrees: Double) -> WiggleSymbolEffect { with { ($0.turn, $0.angle, $0.ahead) = (0, degrees * .pi / 180, nil) } }
    private func turned(_ way: Double) -> WiggleSymbolEffect { with { ($0.turn, $0.angle, $0.ahead) = (way, nil, nil) } }
    private func going(_ way: Double) -> WiggleSymbolEffect { with { ($0.turn, $0.angle, $0.ahead) = (0, nil, way) } }
    public var clockwise: WiggleSymbolEffect { turned(1) }
    public var counterClockwise: WiggleSymbolEffect { turned(-1) }
    public var left: WiggleSymbolEffect { moved(180) }
    public var right: WiggleSymbolEffect { moved(0) }
    public var up: WiggleSymbolEffect { moved(270) }
    public var down: WiggleSymbolEffect { moved(90) }
    public var forward: WiggleSymbolEffect { going(1) }
    public var backward: WiggleSymbolEffect { going(-1) }
    /// In degrees, clockwise from the right.
    public func custom(angle: Double) -> WiggleSymbolEffect { moved(angle) }
    public var byLayer: WiggleSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: WiggleSymbolEffect { with { $0.order = .whole } }
    public var configuration: SymbolEffectConfiguration {
        .init(.steps([1, -0.8, 0.5, -0.25, 0].map { far in
            let shift = 0.16 * far
            return .init(angle.map { SymbolPose(x: cos($0) * shift, y: sin($0) * shift) } ?? ahead.map { SymbolPose(ahead: $0 * shift) } ?? SymbolPose(turn: turn * far * 0.24), 0.12)
        }), order)
    }
}
/// Lights the layers of a symbol that show a value, one after another; others stay as they are.
public struct VariableColorSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect {
    private var lights = SymbolEffectConfiguration.Lights()
    /// Each layer stays on once it is.
    public var cumulative: VariableColorSymbolEffect { with { $0.lights.isIterative = false } }
    /// Each layer is on for a moment.
    public var iterative: VariableColorSymbolEffect { with { $0.lights.isIterative = true } }
    public var reversing: VariableColorSymbolEffect { with { $0.lights.isReversing = true } }
    public var nonReversing: VariableColorSymbolEffect { with { $0.lights.isReversing = false } }
    public var dimInactiveLayers: VariableColorSymbolEffect { with { $0.lights.hidesOthers = false } }
    public var hideInactiveLayers: VariableColorSymbolEffect { with { $0.lights.hidesOthers = true } }
    public var configuration: SymbolEffectConfiguration { .init(.lights(lights)) }
}
public struct ScaleSymbolEffect: SymbolEffect, IndefiniteSymbolEffect {
    private var scale = 1.0, order = SymbolEffectConfiguration.Order.whole
    public var up: ScaleSymbolEffect { with { $0.scale = 1.25 } }
    public var down: ScaleSymbolEffect { with { $0.scale = 0.8 } }
    public var byLayer: ScaleSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: ScaleSymbolEffect { with { $0.order = .whole } }
    public var configuration: SymbolEffectConfiguration { .init(.rest(SymbolPose(scale: scale)), order) }
}
/// It is there while the effect is off, and gone while it is on, however it goes; so are those that follow.
public struct DisappearSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect {
    private var scale = 0.6, order = SymbolEffectConfiguration.Order.whole
    public var up: DisappearSymbolEffect { with { $0.scale = 1.5 } }
    public var down: DisappearSymbolEffect { with { $0.scale = 0.6 } }
    public var byLayer: DisappearSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: DisappearSymbolEffect { with { $0.order = .whole } }
    public var configuration: SymbolEffectConfiguration { .init(.rest(SymbolPose(opacity: 0, scale: scale)), order) }
}
public struct AppearSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect {
    private var scale = 0.6, order = SymbolEffectConfiguration.Order.whole
    public var up: AppearSymbolEffect { with { $0.scale = 0.6 } }
    public var down: AppearSymbolEffect { with { $0.scale = 1.5 } }
    public var byLayer: AppearSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: AppearSymbolEffect { with { $0.order = .whole } }
    public var configuration: SymbolEffectConfiguration { .init(.rest(SymbolPose(opacity: 0, scale: scale)), order) }
}
public struct DrawOnSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect {
    private var order = SymbolEffectConfiguration.Order.whole
    public var byLayer: DrawOnSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: DrawOnSymbolEffect { with { $0.order = .whole } }
    public var individually: DrawOnSymbolEffect { with { $0.order = .individually } }
    public var configuration: SymbolEffectConfiguration { .init(.rest(SymbolPose(drawn: 0)), order) }
}
public struct DrawOffSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, TransitionSymbolEffect {
    private var order = SymbolEffectConfiguration.Order.whole, isReversed = true
    public var byLayer: DrawOffSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: DrawOffSymbolEffect { with { $0.order = .whole } }
    public var individually: DrawOffSymbolEffect { with { $0.order = .individually } }
    /// What was drawn last goes first.
    public var reversed: DrawOffSymbolEffect { with { $0.isReversed = true } }
    /// It goes from where it was begun.
    public var nonReversed: DrawOffSymbolEffect { with { $0.isReversed = false } }
    public var configuration: SymbolEffectConfiguration { .init(.rest(isReversed ? SymbolPose(drawn: 0) : SymbolPose(begun: 1)), order, isReversed: isReversed) }
}
/// What is usual where it is used: a symbol fades and grows into its place, and what two symbols have in common stays.
public struct AutomaticSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect, TransitionSymbolEffect {
    public var configuration: SymbolEffectConfiguration { .init(.usual) }
}
/// Another symbol takes the place of one.
public struct ReplaceSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect {
    private enum Way { case downUp, upUp, offUp }
    /// None was asked for: then what the two have in common stays.
    private var way: Way?, order = SymbolEffectConfiguration.Order.whole
    public static var downUp: ReplaceSymbolEffect { ReplaceSymbolEffect().downUp }
    public static var upUp: ReplaceSymbolEffect { ReplaceSymbolEffect().upUp }
    public static var offUp: ReplaceSymbolEffect { ReplaceSymbolEffect().offUp }
    /// The old gets smaller, and the new larger.
    public var downUp: ReplaceSymbolEffect { with { $0.way = .downUp } }
    /// Both get larger.
    public var upUp: ReplaceSymbolEffect { with { $0.way = .upUp } }
    /// The old is gone at once, and the new gets larger.
    public var offUp: ReplaceSymbolEffect { with { $0.way = .offUp } }
    public var byLayer: ReplaceSymbolEffect { with { $0.order = .byLayer } }
    public var wholeSymbol: ReplaceSymbolEffect { with { $0.order = .whole } }
    public func magic(fallback: ReplaceSymbolEffect) -> MagicReplace { MagicReplace(fallback: fallback) }
    private var replacement: SymbolEffectConfiguration.Replacement {
        switch way {
        case nil: .init(goes: 0.6, comes: 0.6, keepsShared: true)
        case .downUp: .init(goes: 0.6, comes: 0.6)
        case .upUp: .init(goes: 1.4, comes: 0.6)
        case .offUp: .init(goes: nil, comes: 0.6)
        }
    }
    public var configuration: SymbolEffectConfiguration { .init(.replacement(replacement), order) }

    /// What the two symbols have in common stays, a stroke through them is drawn or taken away, and the rest is replaced by `fallback`.
    public struct MagicReplace: SymbolEffect, ContentTransitionSymbolEffect {
        fileprivate let fallback: ReplaceSymbolEffect
        public var configuration: SymbolEffectConfiguration {
            var replacement = fallback.replacement
            replacement.keepsShared = true
            return .init(.replacement(replacement), fallback.order)
        }
    }
}

extension SymbolEffect {
    fileprivate func with(_ change: (inout Self) -> Void) -> Self {
        var other = self
        change(&other)
        return other
    }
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
extension SymbolEffect where Self == AutomaticSymbolEffect { public static var automatic: AutomaticSymbolEffect { AutomaticSymbolEffect() } }
extension SymbolEffect where Self == ReplaceSymbolEffect { public static var replace: ReplaceSymbolEffect { ReplaceSymbolEffect() } }
