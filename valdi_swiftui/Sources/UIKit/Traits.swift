import CoreGraphics

public enum UIUserInterfaceStyle: Int, Sendable { case unspecified, light, dark }
public enum UIAccessibilityContrast: Int, Sendable { case unspecified = -1, normal, high }
public enum UIUserInterfaceIdiom: Int, Sendable { case unspecified = -1, phone, pad, tv, carPlay, mac = 5, vision }

struct _Traits: Equatable {
    var style = UIUserInterfaceStyle.unspecified, contrast = UIAccessibilityContrast.unspecified, idiom = UIUserInterfaceIdiom.unspecified
    /// 0 where it was not said.
    var scale: CGFloat = 0
}
/// What is around a view or a color.
open class UITraitCollection: NSObject, @unchecked Sendable {
    let traits: _Traits
    init(_ traits: _Traits) { self.traits = traits }
    public override init() { traits = _Traits() }
    private convenience init(_ change: (inout _Traits) -> Void) {
        var traits = _Traits()
        change(&traits)
        self.init(traits)
    }
    public convenience init(userInterfaceStyle: UIUserInterfaceStyle) { self.init { $0.style = userInterfaceStyle } }
    public convenience init(accessibilityContrast: UIAccessibilityContrast) { self.init { $0.contrast = accessibilityContrast } }
    public convenience init(userInterfaceIdiom idiom: UIUserInterfaceIdiom) { self.init { $0.idiom = idiom } }
    public convenience init(displayScale scale: CGFloat) { self.init { $0.scale = scale } }
    open var userInterfaceStyle: UIUserInterfaceStyle { traits.style }
    open var accessibilityContrast: UIAccessibilityContrast { traits.contrast }
    open var userInterfaceIdiom: UIUserInterfaceIdiom { traits.idiom }
    open var displayScale: CGFloat { traits.scale }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var now = UITraitCollection(_Traits(style: .light, contrast: .normal, idiom: .phone, scale: 1))
    /// Those of the screen, unless something is being drawn for others.
    public class var current: UITraitCollection {
        get { lock.withLock { now } }
        set { lock.withLock { now = newValue } }
    }
    open func performAsCurrent(_ actions: () -> Void) {
        let before = Self.current
        Self.current = self
        defer { Self.current = before }
        actions()
    }
    open override func isEqual(_ object: Any?) -> Bool { (object as? UITraitCollection)?.traits == traits }
    open override var hash: Int { traits.style.hashValue ^ traits.contrast.hashValue &* 3 ^ traits.idiom.hashValue &* 7 ^ traits.scale.hashValue }
}
