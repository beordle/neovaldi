import CoreGraphics

/// Lets the user feel what happened, on a device that can be made to vibrate; on another nothing is felt, as on a tablet.
@preconcurrency @MainActor open class UIFeedbackGenerator: NSObject {
    nonisolated public override init() {}
    /// Where on the screen it is makes no difference to a phone, which is one piece.
    public init(view: UIView) {}
    /// What is felt here comes at once, prepared or not.
    open func prepare() {}
    /// How long to vibrate, to be still, to vibrate and so on, in milliseconds. Set by what has the device.
    public static var _vibrate: ([Int]) -> Void = { _ in }
}
/// That things ran into each other.
@preconcurrency @MainActor open class UIImpactFeedbackGenerator: UIFeedbackGenerator {
    public enum FeedbackStyle: Int, Sendable { case light, medium, heavy, soft, rigid }
    private let style: FeedbackStyle
    nonisolated public override init() {
        style = .medium
        super.init()
    }
    nonisolated public init(style: FeedbackStyle) {
        self.style = style
        super.init()
    }
    public init(style: FeedbackStyle, view: UIView) {
        self.style = style
        super.init(view: view)
    }
    open func impactOccurred() { impactOccurred(intensity: 1) }
    open func impactOccurred(at location: CGPoint) { impactOccurred() }
    open func impactOccurred(intensity: CGFloat, at location: CGPoint) { impactOccurred(intensity: intensity) }
    /// From 0 to 1. A page can only say how long, and shorter is weaker.
    open func impactOccurred(intensity: CGFloat) {
        let whole: CGFloat = switch style { case .light: 10; case .medium: 16; case .heavy: 26; case .soft: 14; case .rigid: 8 }
        let length = Int((whole * min(max(intensity, 0), 1)).rounded())
        if length > 0 { Self._vibrate([length]) }
    }
}
/// That another thing is chosen now.
@preconcurrency @MainActor open class UISelectionFeedbackGenerator: UIFeedbackGenerator {
    open func selectionChanged() { Self._vibrate([5]) }
    open func selectionChanged(at location: CGPoint) { selectionChanged() }
}
/// That something went well, or did not.
@preconcurrency @MainActor open class UINotificationFeedbackGenerator: UIFeedbackGenerator {
    public enum FeedbackType: Int, Sendable { case success, warning, error }
    open func notificationOccurred(_ notificationType: FeedbackType) {
        let pattern = switch notificationType { case .success: [12, 90, 18]; case .warning: [20, 130, 14]; case .error: [14, 60, 14, 60, 24, 60, 12] }
        Self._vibrate(pattern)
    }
    open func notificationOccurred(_ notificationType: FeedbackType, at location: CGPoint) { notificationOccurred(notificationType) }
}
