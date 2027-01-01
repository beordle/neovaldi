import CoreGraphics

/// Something that an app can do with what is shared.
@preconcurrency @MainActor open class UIActivity: NSObject {
    public enum Category: Int, Sendable { case action = 0, share }
    /// The system's own. On a page there are `copyToPasteboard`, `saveToCameraRoll`, and what the browser has for other apps, which does not say where the user sent it:
    /// that is `_share`. The rest are names that never come.
    public struct ActivityType: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        private static func own(_ name: String) -> ActivityType { ActivityType("com.apple.UIKit.activity." + name) }
        public static let copyToPasteboard = own("CopyToPasteboard"), saveToCameraRoll = own("SaveToCameraRoll"), mail = own("Mail"), message = own("Message"), print = own("Print"), airDrop = own("AirDrop")
        public static let assignToContact = own("AssignToContact"), addToReadingList = own("AddToReadingList"), openInIBooks = own("OpenInIBooks"), markupAsPDF = own("MarkupAsPDF"), sharePlay = own("SharePlay")
        public static let postToFacebook = own("PostToFacebook"), postToTwitter = own("PostToTwitter"), postToWeibo = own("PostToWeibo"), postToVimeo = own("PostToVimeo"), postToFlickr = own("PostToFlickr"), postToTencentWeibo = own("TencentWeibo")
        public static let addToHomeScreen = own("AddToHomeScreen"), collaborationInviteWithLink = own("CollaborationInviteWithLink"), collaborationCopyLink = own("CollaborationCopyLink")
        public static let _share = ActivityType("share"), _save = ActivityType("save")
    }
    public override init() { super.init() }
    open class var activityCategory: Category { .action }
    open var activityType: ActivityType? { nil }
    open var activityTitle: String? { nil }
    open var activityImage: UIImage? { nil }
    open func canPerform(withActivityItems activityItems: [Any]) -> Bool { false }
    open func prepare(withActivityItems activityItems: [Any]) {}
    /// What it shows to do its work, if it shows something: then it is not performed.
    open var activityViewController: UIViewController? { nil }
    open func perform() { activityDidFinish(true) }
    open func activityDidFinish(_ completed: Bool) {
        let finish = _finish
        _finish = nil
        finish?(completed)
    }
    public final var _finish: ((Bool) -> Void)?
}

/// Gives what is shared once it is known what is done with it.
@preconcurrency @MainActor public protocol UIActivityItemSource: NSObjectProtocol {
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any?
    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String
    func activityViewController(_ activityViewController: UIActivityViewController, dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?) -> String
}
extension UIActivityItemSource {
    public func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String { "" }
    public func activityViewController(_ activityViewController: UIActivityViewController, dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?) -> String { "public.data" }
}

/// Shows what the user can do with things: give them to another app, copy them, keep them, or what the app itself has to offer.
open class UIActivityViewController: UIViewController {
    public typealias CompletionWithItemsHandler = (UIActivity.ActivityType?, Bool, [Any]?, (any Error)?) -> Void
    /// What it looks like. Set by the host.
    public static var _makeScreen: ((UIActivityViewController) -> UIViewController)?
    public let _items: [Any], _activities: [UIActivity]
    public init(activityItems: [Any], applicationActivities: [UIActivity]?) {
        (_items, _activities) = (activityItems, applicationActivities ?? [])
        super.init()
        modalPresentationStyle = UIScreen.main.traitCollection.userInterfaceIdiom == .pad ? .popover : .pageSheet
        sheetPresentationController?.detents = [.medium(), .large()]
    }
    /// What became of it: done with which activity, or closed.
    open var completionWithItemsHandler: CompletionWithItemsHandler?
    open var excludedActivityTypes: [UIActivity.ActivityType]?
    open var allowsProminentActivity = true
    open override func loadView() {
        guard let screen = Self._makeScreen?(self) else { return super.loadView() }
        addChild(screen)
        view = screen.view
    }
    private var isDone = false
    public final func _done(_ type: UIActivity.ActivityType?, _ completed: Bool, _ error: (any Error)? = nil) {
        guard !isDone else { return }
        isDone = true
        completionWithItemsHandler?(type, completed, nil, error)
        dismiss(animated: true)
    }
    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // The user put it away.
        if !isDone {
            isDone = true
            completionWithItemsHandler?(nil, false, nil, nil)
        }
    }
}
