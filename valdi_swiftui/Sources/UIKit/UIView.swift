import CoreGraphics

@MainActor open class UIResponder: NSObject {
    nonisolated public override init() {}
}

/// What shows a view.
open class CALayer: NSObject {
    var changed: () -> Void = {}
    open var backgroundColor: CGColor? { didSet { if backgroundColor != oldValue { changed() } } }
    open var cornerRadius: CGFloat = 0 { didSet { if cornerRadius != oldValue { changed() } } }
}

/// A view that a `UIViewRepresentable` brings in. It takes touches and shows its color, its subviews, and
/// what a subclass draws into a picture of its own.
@MainActor open class UIView: UIResponder {
    public init(frame: CGRect) {
        self.frame = frame
        bounds = CGRect(origin: .zero, size: frame.size)
    }
    open var frame: CGRect { didSet { if frame != oldValue { bounds.size = frame.size; changed() } } }
    open var bounds: CGRect { didSet { if bounds != oldValue { setNeedsDisplay() } } }
    open var alpha: CGFloat = 1 { didSet { if alpha != oldValue { changed() } } }
    open var isHidden = false { didSet { if isHidden != oldValue { changed() } } }
    open var isOpaque = true
    open var backgroundColor: UIColor? {
        get { layer.backgroundColor.map(UIColor.init(cgColor:)) }
        set { layer.backgroundColor = newValue?.cgColor }
    }
    public private(set) lazy var layer: CALayer = {
        let layer = CALayer()
        layer.changed = { [weak self] in MainActor.assumeIsolated { self?.changed() } }
        return layer
    }()

    /// What shows the topmost view is told here that a view is another than it was shown as.
    public var _onChange: () -> Void = {}
    private func changed() {
        var top = self
        while let above = top.superview { top = above }
        top._onChange()
    }
    open var isUserInteractionEnabled = true

    public private(set) weak var superview: UIView?
    public private(set) var subviews: [UIView] = []
    open func addSubview(_ view: UIView) {
        view.removeFromSuperview()
        view.superview = self
        subviews.append(view)
        changed()
    }
    open func removeFromSuperview() {
        guard let above = superview else { return }
        above.subviews.removeAll { $0 === self }
        superview = nil
        above.changed()
    }

    open var gestureRecognizers: [UIGestureRecognizer]? = []
    open func addGestureRecognizer(_ gestureRecognizer: UIGestureRecognizer) {
        gestureRecognizer.view?.removeGestureRecognizer(gestureRecognizer)
        gestureRecognizer.view = self
        gestureRecognizers = (gestureRecognizers ?? []) + [gestureRecognizer]
    }
    open func removeGestureRecognizer(_ gestureRecognizer: UIGestureRecognizer) {
        gestureRecognizers?.removeAll { $0 === gestureRecognizer }
        gestureRecognizer.view = nil
    }

    open func setNeedsDisplay() {
        needsDisplay = true
        UIDisplay._request()
    }
    private var needsDisplay = true

    /// The number of the picture that the view draws itself, for an `ExternalTextureView`; nil if it draws none.
    open var _picture: UInt32? { nil }
    /// Draws that picture. `time` is in seconds.
    open func _draw(at time: Double) {}

    /// Called for each frame while the view is on the screen.
    open func _display(at time: Double) {
        guard !isHidden else { return }
        if needsDisplay {
            needsDisplay = false
            _draw(at: time)
        }
        subviews.forEach { $0._display(at: time) }
    }
}

/// The frames of the screen: a view that changes asks for one, and is drawn in it.
@MainActor public enum UIDisplay {
    /// What asks the system for a frame. Set by what shows the views.
    public static var _request: () -> Void = {}
    /// Nil where there is none: what is drawn with it is not there then.
    public static var _renderer: (any _MeshRenderer)?
    private static var shown: [ObjectIdentifier: (view: UIView, times: Int)] = [:]

    /// Whether a view, with its subviews, is on the screen.
    public static func _setShown(_ view: UIView, _ isShown: Bool) {
        // The same view may be shown in a new place before the old one is gone.
        let times = (shown[ObjectIdentifier(view)]?.times ?? 0) + (isShown ? 1 : -1)
        shown[ObjectIdentifier(view)] = times > 0 ? (view, times) : nil
        if isShown { view.setNeedsDisplay() }
    }
    public static func _frame(at time: Double) {
        if let _renderer { _RendererThing.takeDropped().forEach(_renderer.drop) }
        shown.values.forEach { $0.view._display(at: time) }
    }
    /// Counts how often the renderer lost what it had been given.
    public private(set) static var _generation = 1
    /// The renderer has nothing any more, as when the GPU was taken away.
    public static func _rendererWasReset() {
        _generation += 1
        _redraw()
    }
    /// The screen has other pixels than before.
    public static func _redraw() { shown.values.forEach { $0.view.setNeedsDisplay() } }
}
