import SwiftUI

/// What a `PHPickerViewController` lets the user pick.
public struct PHPickerConfiguration: Sendable {
    public enum AssetRepresentationMode: Int, Sendable { case automatic, current, compatible }
    public enum Selection: Int, Sendable { case `default`, ordered, continuous, continuousAndOrdered }
    public var filter: PHPickerFilter?
    public var preferredAssetRepresentationMode = AssetRepresentationMode.automatic
    public var selection = Selection.default
    /// 0 for as many as the user likes.
    public var selectionLimit = 1
    private let knowsLibrary: Bool
    public init() { knowsLibrary = false }
    public init(photoLibrary: PHPhotoLibrary) { knowsLibrary = true }

    var request: PickerRequest {
        let behavior: PhotosPickerSelectionBehavior = switch selection { case .default: .default; case .ordered: .ordered; case .continuous: .continuous; case .continuousAndOrdered: .continuousAndOrdered }
        return PickerRequest(filter: filter, counts: 1...(selectionLimit > 0 ? selectionLimit : .max), allowsMultiple: selectionLimit != 1, behavior: behavior,
                             isCompatible: preferredAssetRepresentationMode == .compatible, knowsLibrary: knowsLibrary)
    }
}
public struct PHPickerResult: Equatable, Hashable {
    public let itemProvider: NSItemProvider
    /// Nil if the picker was configured without a photo library.
    public let assetIdentifier: String?
    init(_ photo: GivenPhoto, knowsLibrary: Bool) {
        assetIdentifier = knowsLibrary ? photo.identifier : nil
        itemProvider = NSItemProvider()
        itemProvider.suggestedName = photo.name
        for type in photo.supportedContentTypes { itemProvider._registerFile(for: type) { try await photo.load(type) } }
    }
}
@MainActor @preconcurrency public protocol PHPickerViewControllerDelegate: AnyObject {
    /// `results` is empty if the user changed their mind. The app takes the picker away.
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult])
}
/// Lets the user pick photos and videos, for apps that show it as a controller.
@MainActor @preconcurrency public final class PHPickerViewController: UIViewController {
    public let configuration: PHPickerConfiguration
    public weak var delegate: (any PHPickerViewControllerDelegate)?
    private let picking = Picking()
    private var hasStarted = false
    public init(configuration: PHPickerConfiguration) {
        self.configuration = configuration
        super.init()
    }
    public override func loadView() {
        let screen = UIHostingController(rootView: PickerScreen(picking: picking))
        addChild(screen)
        view = screen.view
    }
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasStarted else { return }
        hasStarted = true
        let request = configuration.request
        let tell = { [weak self] (photos: [GivenPhoto]) in
            guard let self else { return }
            delegate?.picker(self, didFinishPicking: photos.map { PHPickerResult($0, knowsLibrary: request.knowsLibrary) })
        }
        picking.start(request, changed: tell) { tell($0 ?? []) }
    }
}
