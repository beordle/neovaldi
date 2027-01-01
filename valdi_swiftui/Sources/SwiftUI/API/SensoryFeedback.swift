import Foundation

/// What the user feels when something happens, on a device that can be made to vibrate; elsewhere nothing, as on a tablet.
public struct SensoryFeedback: Equatable, Sendable {
    fileprivate enum Kind: Equatable, Sendable {
        case none, selection, success, warning, error
        case weight(Weight, Double), flexibility(Flexibility, Double)
    }
    private let kind: Kind
    /// Felt only on a watch, and only by a trackpad.
    public static let start = Self(kind: .none), stop = Self(kind: .none), increase = Self(kind: .none), decrease = Self(kind: .none), levelChange = Self(kind: .none)
    public static let alignment = Self(kind: .flexibility(.rigid, 0.7)), pathComplete = Self(kind: .flexibility(.rigid, 1))
    public static let selection = Self(kind: .selection)
    public static let success = Self(kind: .success), warning = Self(kind: .warning), error = Self(kind: .error)

    /// How heavy the things are that run into each other, or how soft.
    public struct Weight: Equatable, Sendable {
        fileprivate let style: UIImpactFeedbackGenerator.FeedbackStyle
        public static let light = Self(style: .light), medium = Self(style: .medium), heavy = Self(style: .heavy)
    }
    public struct Flexibility: Equatable, Sendable {
        fileprivate let style: UIImpactFeedbackGenerator.FeedbackStyle
        public static let rigid = Self(style: .rigid), solid = Self(style: .medium), soft = Self(style: .soft)
    }
    public static let impact = impact()
    public static func impact(weight: Weight = .medium, intensity: Double = 1) -> Self { Self(kind: .weight(weight, intensity)) }
    public static func impact(flexibility: Flexibility, intensity: Double = 1) -> Self { Self(kind: .flexibility(flexibility, intensity)) }

    /// What a control of the app's own feels like: when it is pressed, let go, and when its value changes.
    public struct PressFeedback: Equatable, Sendable {
        fileprivate let strength: Double
        public static let button = Self(strength: 0.6), buttonIconOnly = Self(strength: 0.5), slider = Self(strength: 0.5), tab = Self(strength: 0.6), toggle = Self(strength: 0.6)
    }
    public struct ReleaseFeedback: Equatable, Sendable {
        fileprivate let strength: Double
        public static let slider = Self(strength: 0.4)
    }
    public struct SelectionFeedback: Equatable, Sendable {
        fileprivate let feedback: Kind
        public static let on = Self(feedback: .weight(.light, 1)), off = Self(feedback: .weight(.light, 0.7)), minimum = Self(feedback: .flexibility(.rigid, 0.8)), maximum = Self(feedback: .flexibility(.rigid, 1))
    }
    public static func press(_ feedback: PressFeedback) -> Self { Self(kind: .weight(.light, feedback.strength)) }
    public static func release(_ feedback: ReleaseFeedback) -> Self { Self(kind: .weight(.light, feedback.strength)) }
    public static func selection(_ feedback: SelectionFeedback) -> Self { Self(kind: feedback.feedback) }

    @MainActor func play() {
        switch kind {
        case .none: break
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .weight(let weight, let intensity): UIImpactFeedbackGenerator(style: weight.style).impactOccurred(intensity: intensity)
        case .flexibility(let flexibility, let intensity): UIImpactFeedbackGenerator(style: flexibility.style).impactOccurred(intensity: intensity)
        }
    }
}
extension View {
    nonisolated public func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View { sensoryFeedback(trigger: trigger) { _, _ in feedback } }
    nonisolated public func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T, condition: @escaping (_ oldValue: T, _ newValue: T) -> Bool) -> some View {
        sensoryFeedback(trigger: trigger) { condition($0, $1) ? feedback : nil }
    }
    nonisolated public func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping (_ oldValue: T, _ newValue: T) -> SensoryFeedback?) -> some View {
        onChange(of: trigger) { old, new in MainActor.assumeIsolated { feedback(old, new)?.play() } }
    }
    nonisolated public func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping () -> SensoryFeedback?) -> some View { sensoryFeedback(trigger: trigger) { _, _ in feedback() } }
}
