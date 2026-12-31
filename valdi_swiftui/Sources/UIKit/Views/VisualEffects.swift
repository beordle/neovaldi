import CoreGraphics

/// Something that the engine draws between what is behind a view and what is in it.
@preconcurrency @MainActor open class UIVisualEffect: NSObject, NSCopying {
    nonisolated public override init() {}
    nonisolated open func copy(with zone: NSZone? = nil) -> Any { self }
}
/// What is behind the view is out of focus, under a veil that is more or less dense.
open class UIBlurEffect: UIVisualEffect {
    public enum Style: Int, Sendable {
        case extraLight, light, dark, extraDark, regular, prominent
        case systemUltraThinMaterial, systemThinMaterial, systemMaterial, systemThickMaterial, systemChromeMaterial
        case systemUltraThinMaterialLight, systemThinMaterialLight, systemMaterialLight, systemThickMaterialLight, systemChromeMaterialLight
        case systemUltraThinMaterialDark, systemThinMaterialDark, systemMaterialDark, systemThickMaterialDark, systemChromeMaterialDark
    }
    public let _style: Style
    public init(style: Style) { _style = style }
}
open class UIGlassEffect: UIVisualEffect {
    public enum Style: Int, Sendable { case regular, clear }
    public let _style: Style
    public init(style: Style) { _style = style }
    public override convenience init() { self.init(style: .regular) }
    /// Whether it gives way under a finger.
    open var isInteractive = false
    open var tintColor: UIColor?
    nonisolated open override func copy(with zone: NSZone? = nil) -> Any {
        MainActor.assumeIsolated {
            let copy = UIGlassEffect(style: _style)
            (copy.isInteractive, copy.tintColor) = (isInteractive, tintColor)
            return copy
        }
    }
}
/// The glass of the views in it is one, and flows together where it comes near other glass.
open class UIGlassContainerEffect: UIVisualEffect {
    nonisolated public override init() {}
    /// How near glass comes to other glass before the two begin to merge.
    open var spacing: CGFloat = 0
    nonisolated open override func copy(with zone: NSZone? = nil) -> Any {
        MainActor.assumeIsolated {
            let copy = UIGlassContainerEffect()
            copy.spacing = spacing
            return copy
        }
    }
}

/// Shows an effect, and the views in its `contentView` over that.
open class UIVisualEffectView: UIView {
    public init(effect: UIVisualEffect?) {
        super.init(frame: .zero)
        self.effect = effect
        contentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(contentView)
    }
    public override convenience init(frame: CGRect) {
        self.init(effect: nil)
        self.frame = frame
    }
    private var shown: UIVisualEffect?
    /// What is changed in an effect that a view has is seen once the view is given it again.
    open var effect: UIVisualEffect? {
        get { shown }
        set {
            guard newValue !== shown || newValue != nil else { return }
            shown = newValue?.copy() as? UIVisualEffect
            _changed()
        }
    }
    open private(set) var contentView = UIView()
    open override var _effect: UIVisualEffect? { shown }
    /// While a finger is on it.
    public var _isPressed = false { didSet { if _isPressed != oldValue, (shown as? UIGlassEffect)?.isInteractive == true { _changed() } } }
}
