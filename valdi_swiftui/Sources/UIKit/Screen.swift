import CoreGraphics

/// What the app is shown on: on a web page, the page.
@preconcurrency @MainActor public final class UIScreen: NSObject {
    public static let main = UIScreen()
    /// In points.
    public private(set) var bounds = CGRect.zero
    /// Pixels to a point.
    public private(set) var scale: CGFloat = 1
    public var nativeScale: CGFloat { scale }
    /// In pixels.
    public var nativeBounds: CGRect { CGRect(x: 0, y: 0, width: bounds.width * scale, height: bounds.height * scale) }
    public var traitCollection: UITraitCollection { UITraitCollection(traits) }
    fileprivate private(set) var safeArea = UIEdgeInsets.zero
    private var traits = _Traits(style: .light, contrast: .normal, idiom: .phone, scale: 1)

    /// Told by what shows the app.
    public func _become(size: CGSize, scale: CGFloat, safeArea: UIEdgeInsets) {
        (bounds, self.scale, self.safeArea) = (CGRect(origin: .zero, size: size), scale, safeArea)
        traits.scale = scale
        // The shorter side of the smallest tablet, and that of no phone.
        traits.idiom = min(size.width, size.height) >= 600 ? .pad : .phone
        UITraitCollection.current = traitCollection
        for window in UIApplication.shared.windows { window.frame = bounds }
        UIDevice.current._mayHaveChanged()
    }
    public func _become(isDark: Bool, isContrasted: Bool) {
        (traits.style, traits.contrast) = (isDark ? .dark : .light, isContrasted ? .high : .normal)
        UITraitCollection.current = traitCollection
    }
}

/// What the user asked of the whole system, as far as a page is told.
@MainActor public enum UIAccessibility {
    /// Told by what shows the app.
    public static var _settings = _Settings()
    public struct _Settings: Equatable, Sendable {
        public var reducesMotion = false, reducesTransparency = false, darkensColors = false, invertsColors = false, lacksColors = false, isReadAloud = false
        public init() {}
    }
    public static var isReduceMotionEnabled: Bool { _settings.reducesMotion }
    public static var isReduceTransparencyEnabled: Bool { _settings.reducesTransparency }
    public static var isDarkerSystemColorsEnabled: Bool { _settings.darkensColors }
    public static var isInvertColorsEnabled: Bool { _settings.invertsColors }
    public static var shouldDifferentiateWithoutColor: Bool { _settings.lacksColors }
    /// Known from the first control on that is pressed that way.
    public static var isVoiceOverRunning: Bool { _settings.isReadAloud }
}

/// One of the places where the app is shown. A web page has one.
@preconcurrency @MainActor open class UIScene: UIResponder {
    public enum ActivationState: Int, Sendable { case unattached = -1, foregroundActive, foregroundInactive, background }
    nonisolated override init() { super.init() }
    open var session: UISceneSession { .only }
    open weak var delegate: (any UISceneDelegate)?
    /// The one that was made for the app, which nobody else keeps.
    var made: (any UISceneDelegate)?
    open var activationState: ActivationState {
        switch UIApplication.shared.applicationState {
        case .active: .foregroundActive
        case .inactive: .foregroundInactive
        case .background: .background
        }
    }
}
@preconcurrency @MainActor open class UIWindowScene: UIScene {
    open private(set) lazy var windows: [UIWindow] = [UIWindow(self)]
    open var keyWindow: UIWindow? { windows.first { $0.isKeyWindow } }
    open var screen: UIScreen { .main }
    open var traitCollection: UITraitCollection { screen.traitCollection }
}
/// What the app's views stand in, as large as the screen. SwiftUI makes it; an app cannot make another.
@preconcurrency @MainActor open class UIWindow: UIView {
    init(_ scene: UIWindowScene) {
        super.init(frame: UIScreen.main.bounds)
        windowScene = scene
    }
    open private(set) weak var windowScene: UIWindowScene?
    /// The one that hears the keyboard: there is no other.
    open var isKeyWindow: Bool { true }
    /// What the system's own things, such as the bar of a phone, take of each side.
    open override var safeAreaInsets: UIEdgeInsets { UIScreen.main.safeArea }
    /// Stands for the app's own views, which are SwiftUI's, so that another controller can be presented from it.
    open private(set) lazy var rootViewController: UIViewController? = UIViewController()
    /// Ends the typing in whatever field there is. Set by what has the keyboard.
    public static var _endEditing: () -> Void = {}
    @discardableResult open override func endEditing(_ force: Bool) -> Bool {
        Self._endEditing()
        return true
    }
}
extension UIApplication {
    static let scene = UIWindowScene()
    public var connectedScenes: Set<UIScene> { [Self.scene] }
    public var windows: [UIWindow] { Self.scene.windows }
    public var keyWindow: UIWindow? { Self.scene.keyWindow }
}
