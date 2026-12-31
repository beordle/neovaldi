@_exported import UIKit
import HostServices
import SwiftUI

/// Shows a web page in a tab of the browser that the app is in, and stands in the app for as long as the user is there. Within the app no other site can be
/// shown: most do not let a page have them in a frame, and none says that it did not.
@preconcurrency @MainActor open class SFSafariViewController: UIViewController {
    /// What there is to say of the bars of a browser in the app is not here.
    open class Configuration: NSObject, @unchecked Sendable {
        public override init() { super.init() }
    }
    public enum DismissButtonStyle: Int, Sendable { case done = 0, close, cancel }
    private let url: URL
    public let configuration: Configuration
    private let look = Look()
    @Observable fileprivate final class Look {
        var dismissal = DismissButtonStyle.done
        /// Whether the browser opened it; nil while it is not known.
        var isOpen: Bool?
    }
    public init(url URL: URL, configuration: Configuration) {
        precondition(["http", "https"].contains(URL.scheme?.lowercased()), "The specified URL has an unsupported scheme. Only HTTP and HTTPS URLs are supported.")
        (url, self.configuration) = (URL, configuration)
        super.init()
    }
    public convenience init(url URL: URL) { self.init(url: URL, configuration: Configuration()) }
    open weak var delegate: (any SFSafariViewControllerDelegate)?
    open var dismissButtonStyle: DismissButtonStyle { get { look.dismissal } set { look.dismissal = newValue } }

    open override func loadView() {
        let screen = UIHostingController(rootView: Screen(url: url, look: look, open: { [weak self] in self?.visit() }) { [weak self] in
            guard let self else { return }
            dismiss(animated: true)
            delegate?.safariViewControllerDidFinish(self)
        })
        addChild(screen)
        view = screen.view
    }
    private var wasVisited = false
    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !wasVisited { visit() }
    }
    private func visit() {
        wasVisited = true
        HostServices.call("site.open", ["url": url.absoluteString]) { [look] result in look.isOpen = (try? result.get().read(Bool.self)) ?? false }
    }

    private struct Screen: View {
        let url: URL, look: Look
        let open, done: () -> Void
        @Environment(\.locale) private var locale
        private var isChinese: Bool { locale.language.languageCode?.identifier == "zh" }
        private var word: String {
            switch look.dismissal { case .done: isChinese ? "完成" : "Done"; case .close: isChinese ? "关闭" : "Close"; case .cancel: isChinese ? "取消" : "Cancel" }
        }
        var body: some View {
            NavigationStack {
                ContentUnavailableView {
                    Label(url.host ?? url.absoluteString, systemImage: "safari")
                } description: {
                    if let isOpen = look.isOpen {
                        Text(isOpen ? (isChinese ? "已在浏览器的新标签页里打开" : "Opened in a new tab of the browser") : (isChinese ? "浏览器没有让它自己打开，请点下面的按钮" : "The browser did not let it open by itself. Use the button below."))
                    }
                } actions: { Button(look.isOpen == true ? (isChinese ? "再次打开" : "Open Again") : (isChinese ? "打开" : "Open"), action: open).buttonStyle(.borderedProminent) }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(word, action: done) } }
            }
        }
    }
}
/// What a page of another site does is not told, so only this is.
@preconcurrency @MainActor public protocol SFSafariViewControllerDelegate: NSObjectProtocol {
    /// The user came back and is done with it.
    func safariViewControllerDidFinish(_ controller: SFSafariViewController)
}
extension SFSafariViewControllerDelegate { public func safariViewControllerDidFinish(_ controller: SFSafariViewController) {} }
