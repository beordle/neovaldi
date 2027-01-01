import CoreGraphics
import Observation

/// Something that the user can choose in an alert.
@preconcurrency @MainActor open class UIAlertAction: NSObject {
    public enum Style: Int, Sendable { case `default` = 0, cancel, destructive }
    public let title: String?, style: Style
    public let _handler: ((UIAlertAction) -> Void)?
    public init(title: String?, style: Style, handler: ((UIAlertAction) -> Void)? = nil) { (self.title, self.style, _handler) = (title, style, handler) }
    open var isEnabled = true { didSet { if isEnabled != oldValue { alert?._presenter?._presented.changes += 1 } } }
    fileprivate weak var alert: UIAlertController?
}

/// Tells the user something, and asks what to do.
@preconcurrency @MainActor open class UIAlertController: UIViewController {
    public enum Style: Int, Sendable { case actionSheet = 0, alert }
    public let preferredStyle: Style
    public init(title: String?, message: String?, preferredStyle: Style) {
        (self.message, self.preferredStyle) = (message, preferredStyle)
        super.init()
        self.title = title
        // On a tablet a sheet of actions stands beside what it is about.
        if preferredStyle == .actionSheet, UIScreen.main.traitCollection.userInterfaceIdiom == .pad { modalPresentationStyle = .popover }
    }
    open override var title: String? { didSet { _presenter?._presented.changes += 1 } }
    open var message: String? { didSet { _presenter?._presented.changes += 1 } }
    open private(set) var actions: [UIAlertAction] = []
    open func addAction(_ action: UIAlertAction) {
        action.alert = self
        actions.append(action)
    }
    /// The one that the return key chooses.
    open var preferredAction: UIAlertAction?
    open private(set) var textFields: [UITextField]?
    /// For an alert that asks for a text.
    open func addTextField(configurationHandler: ((UITextField) -> Void)? = nil) {
        precondition(preferredStyle == .alert, "Text fields can only be added to an alert controller of style UIAlertControllerStyleAlert")
        let field = UITextField(frame: .zero)
        configurationHandler?(field)
        textFields = (textFields ?? []) + [field]
    }
}
