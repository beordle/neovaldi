import CoreGraphics

public enum UIDeviceOrientation: Int, Sendable {
    case unknown, portrait, portraitUpsideDown, landscapeLeft, landscapeRight, faceUp, faceDown
    public var isPortrait: Bool { self == .portrait || self == .portraitUpsideDown }
    public var isLandscape: Bool { self == .landscapeLeft || self == .landscapeRight }
    public var isFlat: Bool { self == .faceUp || self == .faceDown }
}
/// The device that the app takes itself to be on: by the size of its screen, a phone or a tablet.
@preconcurrency @MainActor open class UIDevice: NSObject {
    public class var current: UIDevice { shared }
    private static let shared = UIDevice()
    open var userInterfaceIdiom: UIUserInterfaceIdiom { UIScreen.main.traitCollection.userInterfaceIdiom }
    /// What a system says that keeps the owner's name for the device to itself.
    open var name: String { model }
    open var model: String { userInterfaceIdiom == .pad ? "iPad" : "iPhone" }
    open var localizedModel: String { model }
    open var systemName: String { userInterfaceIdiom == .pad ? "iPadOS" : "iOS" }
    /// That whose looks and interfaces these are.
    open var systemVersion: String { "26.0" }
    open var orientation: UIDeviceOrientation {
        let size = UIScreen.main.bounds.size
        return size == .zero ? .unknown : size.width > size.height ? .landscapeLeft : .portrait
    }
}
