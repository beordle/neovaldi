import CoreGraphics

/// Looks after a view and what happens to it. One is shown by a `UIViewControllerRepresentable`.
@preconcurrency @MainActor open class UIViewController: UIResponder {
    nonisolated public override init() { super.init() }
    open var title: String?
    /// The size that it would like to have where it is shown.
    open var preferredContentSize = CGSize.zero { didSet { if preferredContentSize != oldValue { viewIfLoaded?._changed() } } }

    /// What its view keeps free beside what the bars and the edges of the screen take.
    open var additionalSafeAreaInsets = UIEdgeInsets.zero { didSet { if additionalSafeAreaInsets != oldValue { viewIfLoaded?.safeAreaChanged() } } }

    private var loaded: UIView?
    open var viewIfLoaded: UIView? { loaded }
    open var isViewLoaded: Bool { loaded != nil }
    open var view: UIView! {
        get {
            loadViewIfNeeded()
            return loaded
        }
        set {
            loaded?._controller = nil
            loaded = newValue
            newValue?._controller = self
        }
    }
    open func loadView() { view = UIView(frame: .zero) }
    open func loadViewIfNeeded() {
        guard loaded == nil else { return }
        loadView()
        viewDidLoad()
    }
    open func viewDidLoad() {}
    open func viewWillAppear(_ animated: Bool) {}
    open func viewIsAppearing(_ animated: Bool) {}
    open func viewDidAppear(_ animated: Bool) {}
    open func viewWillDisappear(_ animated: Bool) {}
    open func viewDidDisappear(_ animated: Bool) {}
    open func updateViewConstraints() {}
    open func viewWillLayoutSubviews() {}
    open func viewDidLayoutSubviews() {}

    open private(set) weak var parent: UIViewController?
    open private(set) var children: [UIViewController] = []
    open func addChild(_ childController: UIViewController) {
        guard childController.parent !== self else { return }
        childController.willMove(toParent: self)
        childController.parent?.children.removeAll { $0 === childController }
        childController.parent = self
        children.append(childController)
        if isShown { childController._setShown(true) }
    }
    open func removeFromParent() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        self.parent = nil
        if isShown { _setShown(false) }
        didMove(toParent: nil)
    }
    open func willMove(toParent parent: UIViewController?) {}
    open func didMove(toParent parent: UIViewController?) {}

    /// Takes away what it was presented in. Set by what shows it.
    public var _dismiss: (() -> Void)?
    /// What this one presents goes away, or what it, or one that it is in, was presented in; nothing happens where it was not.
    open func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        if presentedViewController != nil {
            _presented.end()
            completion?()
            return
        }
        guard let _dismiss else {
            parent?.dismiss(animated: flag, completion: completion)
            return
        }
        _dismiss()
        completion?()
    }

    // What is over it: see Presenting.swift.
    public private(set) final lazy var _presented = _Presented(self)
    open var modalPresentationStyle = UIModalPresentationStyle.automatic
    open var modalTransitionStyle = UIModalTransitionStyle.coverVertical
    /// Whether only the app puts it away.
    open var isModalInPresentation = false { didSet { _presented.changes += 1 } }
    final var presentation: UIPresentationController?
    /// The one that stands for what it is in; set while it is presented.
    public final weak var _presenter: UIViewController?

    private var isShown = false
    /// Its view came to the screen or went, and with it those of its children.
    public func _setShown(_ isShown: Bool) {
        guard isShown != self.isShown else { return }
        self.isShown = isShown
        if isShown {
            loadViewIfNeeded()
            viewWillAppear(false)
            viewIsAppearing(false)
        } else { viewWillDisappear(false) }
        children.forEach { $0._setShown(isShown) }
        if isShown { viewDidAppear(false) } else { viewDidDisappear(false) }
    }
}
