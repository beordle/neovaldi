import CoreGraphics
import UniformTypeIdentifiers

/// Here it is what a `UIImagePickerController` is one of.
open class UINavigationController: UIViewController {
    nonisolated override init() { super.init() }
}
@preconcurrency @MainActor public protocol UINavigationControllerDelegate: NSObjectProtocol {}

/// Lets the user take a photo, or choose a photo or a video.
@preconcurrency @MainActor open class UIImagePickerController: UINavigationController {
    public enum SourceType: Int, Sendable { case photoLibrary, camera, savedPhotosAlbum }
    public enum CameraDevice: Int, Sendable { case rear, front }
    public enum CameraFlashMode: Int, Sendable { case off = -1, auto, on }
    public enum CameraCaptureMode: Int, Sendable { case photo, video }
    /// What the delegate is told of the choice.
    public struct InfoKey: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let mediaType = Self(rawValue: "UIImagePickerControllerMediaType"), originalImage = Self(rawValue: "UIImagePickerControllerOriginalImage")
        public static let editedImage = Self(rawValue: "UIImagePickerControllerEditedImage"), cropRect = Self(rawValue: "UIImagePickerControllerCropRect")
        public static let mediaURL = Self(rawValue: "UIImagePickerControllerMediaURL"), imageURL = Self(rawValue: "UIImagePickerControllerImageURL")
    }

    /// What there is, and what it looks like. Set by the host.
    public static var _system: (any _ImagePickerSystem.Type)?
    nonisolated public override init() { super.init() }

    /// A camera is there if the browser has one and the user has not refused it. The photos of the user are always there: they give them one by one.
    open class func isSourceTypeAvailable(_ sourceType: SourceType) -> Bool { _system.map { sourceType != .camera || $0.hasCamera(nil) } ?? false }
    /// Only photos are taken.
    open class func availableMediaTypes(for sourceType: SourceType) -> [String]? {
        guard isSourceTypeAvailable(sourceType) else { return nil }
        return sourceType == .camera ? ["public.image"] : ["public.image", "public.movie"]
    }
    open class func isCameraDeviceAvailable(_ cameraDevice: CameraDevice) -> Bool { _system?.hasCamera(cameraDevice) == true }
    open class func isFlashAvailable(for cameraDevice: CameraDevice) -> Bool { _system?.hasFlash(cameraDevice) == true }
    open class func availableCaptureModes(for cameraDevice: CameraDevice) -> [NSNumber]? { isCameraDeviceAvailable(cameraDevice) ? [NSNumber(value: CameraCaptureMode.photo.rawValue)] : nil }

    open weak var delegate: (any UIImagePickerControllerDelegate & UINavigationControllerDelegate)?
    open var sourceType = SourceType.photoLibrary {
        didSet { if !Self.isSourceTypeAvailable(sourceType) { preconditionFailure("Source type \(sourceType.rawValue) not available; ask isSourceTypeAvailable(_:)") } }
    }
    /// Ask `availableMediaTypes(for:)` first: nothing is shown for a picker that could give none of them.
    open var mediaTypes = ["public.image"] { didSet { _ = _kinds } }
    /// What the user is offered: what there is of the types that the app wants, or of the kinds that these are.
    public var _kinds: [String] {
        let kinds = (Self.availableMediaTypes(for: sourceType) ?? mediaTypes).filter { kind in mediaTypes.contains { $0 == kind || UTType($0).map { UTType(kind)!.conforms(to: $0) } == true } }
        guard !kinds.isEmpty else { preconditionFailure("No available types for source \(sourceType.rawValue) in \(mediaTypes); ask availableMediaTypes(for:)") }
        return kinds
    }
    /// Whether the user cuts a square out of the photo.
    open var allowsEditing = false
    open var cameraDevice = CameraDevice.rear { didSet { if cameraDevice != oldValue { system?.changed() } } }
    open var cameraFlashMode = CameraFlashMode.auto { didSet { if cameraFlashMode != oldValue { system?.changed() } } }
    /// Without them the app shows its own over the picture, and calls `takePicture()`.
    open var showsCameraControls = true { didSet { system?.changed() } }
    open var cameraOverlayView: UIView? { didSet { if cameraOverlayView !== oldValue { system?.changed() } } }
    open func takePicture() { system?.takePicture() }

    private var system: (any _ImagePickerSystem)?
    open override func loadView() {
        // The source may have been changed after the types.
        guard !_kinds.isEmpty, let made = Self._system?.init(self) else { return super.loadView() }
        system = made
        let screen = made.makeScreen()
        addChild(screen)
        view = screen.view
    }
}
@preconcurrency @MainActor public protocol UIImagePickerControllerDelegate: NSObjectProtocol {
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any])
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController)
}
extension UIImagePickerControllerDelegate {
    /// Who does not listen has the picker go.
    public func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { picker.dismiss(animated: true) }
    public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { picker.dismiss(animated: true) }
}
/// Shows a picker, with modules that are above this one.
@MainActor public protocol _ImagePickerSystem: AnyObject {
    /// Nil for any.
    static func hasCamera(_ device: UIImagePickerController.CameraDevice?) -> Bool
    static func hasFlash(_ device: UIImagePickerController.CameraDevice) -> Bool
    init(_ picker: UIImagePickerController)
    /// What the picker holds and shows. Whoever makes it does not hold it: what is in it holds them.
    func makeScreen() -> UIViewController
    func changed()
    func takePicture()
}
