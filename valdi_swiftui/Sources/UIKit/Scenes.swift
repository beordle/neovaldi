import CoreGraphics
import HostServices

/// What is kept of a place where the app is shown.
@preconcurrency @MainActor open class UISceneSession: NSObject {
    public struct Role: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let windowApplication = Role(rawValue: "UIWindowSceneSessionRoleApplication")
    }
    /// The app's one page.
    static let only = UISceneSession()
    private override init() {}
    open var role: Role { .windowApplication }
    open var scene: UIScene? { UIApplication.scene }
    open internal(set) var configuration = UISceneConfiguration(name: nil, sessionRole: .windowApplication)
    open var persistentIdentifier: String { "main" }
}
/// How the app wants a scene to be set up. The views are the SwiftUI app's; a delegate hears what becomes of the scene.
@preconcurrency @MainActor open class UISceneConfiguration: NSObject {
    public init(name: String?, sessionRole: UISceneSession.Role) { (self.name, role) = (name, sessionRole) }
    public let name: String?, role: UISceneSession.Role
    open var delegateClass: AnyClass?
}
/// A URL that the app is to open, and who wants it: a browser does not say who.
@preconcurrency @MainActor open class UIOpenURLContext: NSObject {
    init(_ url: URL) { self.url = url }
    public let url: URL
}
@preconcurrency @MainActor public protocol UISceneDelegate: NSObjectProtocol {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions)
    func sceneDidDisconnect(_ scene: UIScene)
    func sceneDidBecomeActive(_ scene: UIScene)
    func sceneWillResignActive(_ scene: UIScene)
    func sceneWillEnterForeground(_ scene: UIScene)
    func sceneDidEnterBackground(_ scene: UIScene)
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>)
}
// All are optional in Objective-C.
extension UISceneDelegate {
    public func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {}
    public func sceneDidDisconnect(_ scene: UIScene) {}
    public func sceneDidBecomeActive(_ scene: UIScene) {}
    public func sceneWillResignActive(_ scene: UIScene) {}
    public func sceneWillEnterForeground(_ scene: UIScene) {}
    public func sceneDidEnterBackground(_ scene: UIScene) {}
    public func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {}
}
@preconcurrency @MainActor public protocol UIWindowSceneDelegate: UISceneDelegate {
    var window: UIWindow? { get set }
}
extension UIWindowSceneDelegate {
    public var window: UIWindow? { get { UIApplication.scene.keyWindow } set {} }
}
extension UIScene {
    /// What the app was opened with.
    @preconcurrency @MainActor open class ConnectionOptions: NSObject {
        init(_ urls: [URL] = []) { urlContexts = Set(urls.map { UIOpenURLContext($0) }) }
        public let urlContexts: Set<UIOpenURLContext>
    }
    public nonisolated static let willConnectNotification = NSNotification.Name("UISceneWillConnectNotification")
    public nonisolated static let didActivateNotification = NSNotification.Name("UISceneDidActivateNotification"), willDeactivateNotification = NSNotification.Name("UISceneWillDeactivateNotification")
    public nonisolated static let willEnterForegroundNotification = NSNotification.Name("UISceneWillEnterForegroundNotification"), didEnterBackgroundNotification = NSNotification.Name("UISceneDidEnterBackgroundNotification")
}
extension UIApplication {
    /// Asks the app's delegate how its one scene is set up, and makes the delegate that the app wants for it.
    func connectScene() {
        let session = UISceneSession.only, options = UIScene.ConnectionOptions()
        if let configuration = delegate?.application(self, configurationForConnecting: session, options: options) { session.configuration = configuration }
        if let kind = session.configuration.delegateClass as? NSObject.Type, let made = kind._make() as? any UISceneDelegate { (Self.scene.delegate, Self.scene.made) = (made, made) }
        Self.scene.delegate?.scene(Self.scene, willConnectTo: session, options: options)
        NotificationCenter.default.post(name: UIScene.willConnectNotification, object: Self.scene)
    }
    func sceneBecomes(_ name: NSNotification.Name, _ tell: (any UISceneDelegate, UIScene) -> Void) {
        if let delegate = Self.scene.delegate { tell(delegate, Self.scene) }
        NotificationCenter.default.post(name: name, object: Self.scene)
    }
    /// The app is to show what is at a URL.
    public func _opened(_ url: URL) {
        Self.scene.delegate?.scene(Self.scene, openURLContexts: [UIOpenURLContext(url)])
        _ = delegate?.application(self, open: url, options: [:])
    }
}
/// What came of fetching something while the user is elsewhere. A page is never asked to.
public enum UIBackgroundFetchResult: UInt, Sendable { case newData = 0, noData, failed }
