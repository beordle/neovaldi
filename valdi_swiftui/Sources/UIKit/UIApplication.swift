import Foundation
import HostServices
#if os(WASI)
import RunLoops
#endif

/// The app as the system sees it: whether it is in front, and the way out of it.
@preconcurrency @MainActor open class UIApplication: UIResponder {
    public static let shared = UIApplication()
    public enum State: Int, Sendable { case active, inactive, background }
    public struct LaunchOptionsKey: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let url = LaunchOptionsKey(rawValue: "UIApplicationLaunchOptionsURLKey")
    }
    public struct OpenURLOptionsKey: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
    }
    public struct OpenExternalURLOptionsKey: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
    }

    public nonisolated static let didFinishLaunchingNotification = NSNotification.Name("UIApplicationDidFinishLaunchingNotification")
    public nonisolated static let didBecomeActiveNotification = NSNotification.Name("UIApplicationDidBecomeActiveNotification")
    public nonisolated static let willResignActiveNotification = NSNotification.Name("UIApplicationWillResignActiveNotification")
    public nonisolated static let didEnterBackgroundNotification = NSNotification.Name("UIApplicationDidEnterBackgroundNotification")
    public nonisolated static let willEnterForegroundNotification = NSNotification.Name("UIApplicationWillEnterForegroundNotification")

    /// Where an app sends the user to change what they let it do. On a page that is in the browser's own menu, which no page can open: `open(_:)` says that it cannot.
    public nonisolated static let openSettingsURLString = "app-settings:"

    open weak var delegate: (any UIApplicationDelegate)?
    open private(set) var applicationState = State.active

    /// Shows a URL outside of the app. Set by what has the screen.
    public var _open: ((URL) -> Void)?
    /// Whether anything can show it is only known once it was tried.
    open func canOpenURL(_ url: URL) -> Bool { _open != nil && url.scheme != nil && url.scheme != "app-settings" }
    open func open(_ url: URL, options: [OpenExternalURLOptionsKey: Any] = [:], completionHandler completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        let canOpen = canOpenURL(url)
        if canOpen { _open?(url) }
        completion?(canOpen)
    }

    private var awake: HostCall?
    /// Keeps the screen on while the app is in front, in browsers that do so.
    open var isIdleTimerDisabled: Bool {
        get { awake != nil }
        set { if newValue != isIdleTimerDisabled { awake = newValue ? HostServices.call("device.stayAwake") { _ in } : nil } }
    }
    /// The number on the app's icon, which only a page has that the user installed as an app.
    @available(*, deprecated, message: "Use -[UNUserNotificationCenter setBadgeCount:withCompletionHandler:] instead.")
    open var applicationIconBadgeNumber: Int {
        get { badge }
        set {
            badge = max(0, newValue)
            HostServices.tell("notifications.badge", ["count": badge])
        }
    }
    private var badge = 0

    private func post(_ name: NSNotification.Name) { NotificationCenter.default.post(name: name, object: self) }
    private let keyboard = KeyboardTeller()
    public func _launch() {
        keyboard.listen()
        applicationState = .inactive
        _ = delegate?.application(self, willFinishLaunchingWithOptions: nil)
        _ = delegate?.application(self, didFinishLaunchingWithOptions: nil)
        post(Self.didFinishLaunchingNotification)
        connectScene()
        applicationState = .active
        sceneBecomes(UIScene.didActivateNotification) { $0.sceneDidBecomeActive($1) }
        delegate?.applicationDidBecomeActive(self)
        post(Self.didBecomeActiveNotification)
    }
    /// The app comes to the front, or goes away from it.
    public func _setActive(_ isActive: Bool) {
        guard isActive != (applicationState == .active) else { return }
        if isActive {
            applicationState = .inactive
            sceneBecomes(UIScene.willEnterForegroundNotification) { $0.sceneWillEnterForeground($1) }
            delegate?.applicationWillEnterForeground(self)
            post(Self.willEnterForegroundNotification)
            applicationState = .active
            sceneBecomes(UIScene.didActivateNotification) { $0.sceneDidBecomeActive($1) }
            delegate?.applicationDidBecomeActive(self)
            post(Self.didBecomeActiveNotification)
        } else {
            sceneBecomes(UIScene.willDeactivateNotification) { $0.sceneWillResignActive($1) }
            delegate?.applicationWillResignActive(self)
            post(Self.willResignActiveNotification)
            applicationState = .background
            sceneBecomes(UIScene.didEnterBackgroundNotification) { $0.sceneDidEnterBackground($1) }
            delegate?.applicationDidEnterBackground(self)
            post(Self.didEnterBackgroundNotification)
        }
    }
}

/// What an app does when it starts, goes and comes back.
@MainActor public protocol UIApplicationDelegate: AnyObject {
    func application(_ application: UIApplication, willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool
    func applicationDidBecomeActive(_ application: UIApplication)
    func applicationWillResignActive(_ application: UIApplication)
    func applicationDidEnterBackground(_ application: UIApplication)
    func applicationWillEnterForeground(_ application: UIApplication)
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any]) -> Bool
}
extension UIApplicationDelegate {
    public func application(_ application: UIApplication, willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { true }
    public func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { true }
    public func applicationDidBecomeActive(_ application: UIApplication) {}
    public func applicationWillResignActive(_ application: UIApplication) {}
    public func applicationDidEnterBackground(_ application: UIApplication) {}
    public func applicationWillEnterForeground(_ application: UIApplication) {}
    public func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        connectingSceneSession.configuration
    }
    public func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any]) -> Bool { false }
}

/// Makes an object of a class that is only known when the app runs. Swift lets only a `required` initializer be called so, which no app writes in its
/// delegate; but a convenience initializer calls `init()` of the class that it was called for. The function below is that initializer, under its name.
extension NSObject {
    @_silgen_name("uikit_makeObject") convenience init(_made: Void) { self.init() }
    @_silgen_name("uikit_makeObject") public static func _make() -> Self
}
