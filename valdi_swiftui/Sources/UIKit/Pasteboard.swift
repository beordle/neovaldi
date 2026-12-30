import CoreGraphics

/// What was copied, for this app and others.
open class UIPasteboard: NSObject, @unchecked Sendable {
    public static let general = UIPasteboard()
    /// Hands a text to the system. Set by what has its clipboard.
    @MainActor public static var _copy: (String) -> Void = { _ in }
    private var own: String?
    /// A page may not look at what others copied unless the user pastes it. So this is what the app put there, for as long as nothing else can
    /// have taken its place, and otherwise nil, as where the user does not allow an app to paste.
    open var string: String? {
        get { own }
        set {
            own = newValue
            let text = newValue ?? ""
            MainActor.assumeIsolated { Self._copy(text) }
        }
    }
    /// Something else may be there now.
    public func _wasLeft() { own = nil }
}
