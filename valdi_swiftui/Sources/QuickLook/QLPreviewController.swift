import SwiftUI

/// A file to look at, and what it is called.
public protocol QLPreviewItem: NSObjectProtocol {
    var previewItemURL: URL? { get }
    var previewItemTitle: String? { get }
}
extension QLPreviewItem { public var previewItemTitle: String? { nil } }
extension NSURL: QLPreviewItem { public var previewItemURL: URL? { self as URL } }

@MainActor public protocol QLPreviewControllerDataSource: AnyObject {
    func numberOfPreviewItems(in controller: QLPreviewController) -> Int
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem
}
@preconcurrency @MainActor public protocol QLPreviewControllerDelegate: NSObjectProtocol {
    func previewControllerWillDismiss(_ controller: QLPreviewController)
    func previewControllerDidDismiss(_ controller: QLPreviewController)
}
extension QLPreviewControllerDelegate {
    public func previewControllerWillDismiss(_ controller: QLPreviewController) {}
    public func previewControllerDidDismiss(_ controller: QLPreviewController) {}
}

/// Shows files: pictures, videos, sounds, texts, web pages, and PDF files in browsers that have a viewer for them.
@preconcurrency @MainActor open class QLPreviewController: UIViewController {
    @Observable fileprivate final class Model {
        var files: [PreviewFile] = []
        var index = 0
        /// Goes up when a file is another than it was.
        var changes = 0
    }
    private let model = Model()
    private var items: [any QLPreviewItem] = []
    nonisolated public override init() { super.init() }
    /// Whether there is more to be seen of it than what it is.
    open class func canPreview(_ item: any QLPreviewItem) -> Bool { PreviewFile.kind(item.previewItemURL) != .other }

    open weak var dataSource: (any QLPreviewControllerDataSource)? { didSet { reloadData() } }
    open weak var delegate: (any QLPreviewControllerDelegate)?
    open var currentPreviewItemIndex: Int { get { model.index } set { model.index = newValue } }
    open var currentPreviewItem: (any QLPreviewItem)? { items.indices.contains(model.index) ? items[model.index] : nil }
    open func reloadData() {
        items = dataSource.map { source in (0..<source.numberOfPreviewItems(in: self)).map { source.previewController(self, previewItemAt: $0) } } ?? []
        model.files = items.map { PreviewFile(url: $0.previewItemURL, title: $0.previewItemTitle) }
        model.index = min(model.index, max(0, items.count - 1))
        model.changes += 1
    }
    open func refreshCurrentPreviewItem() { model.changes += 1 }

    open override func loadView() {
        let screen = UIHostingController(rootView: Screen(model: model) { [weak self] in
            guard let self else { return }
            delegate?.previewControllerWillDismiss(self)
            dismiss(animated: true)
            delegate?.previewControllerDidDismiss(self)
        })
        addChild(screen)
        view = screen.view
    }
    private struct Screen: View {
        @Bindable var model: Model
        let done: () -> Void
        @Environment(\.isPresented) private var isPresented
        var body: some View { PreviewScreen(files: model.files, index: $model.index, changes: model.changes, done: isPresented ? done : nil) }
    }
}
