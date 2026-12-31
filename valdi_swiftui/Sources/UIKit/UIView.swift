import CoreGraphics

@preconcurrency @MainActor open class UIResponder: NSObject {
    nonisolated public override init() {}
}

/// A view that a `UIViewRepresentable` brings in. It takes touches and shows its color, its subviews, and
/// what a subclass draws into a picture of its own.
@preconcurrency @MainActor open class UIView: UIResponder {
    public convenience override init() { self.init(frame: .zero) }
    public init(frame: CGRect) {
        self.frame = frame
        bounds = CGRect(origin: .zero, size: frame.size)
    }
    open var frame: CGRect { didSet { if frame != oldValue { bounds.size = frame.size; changed() } } }
    open var bounds: CGRect {
        didSet {
            guard bounds != oldValue else { return }
            setNeedsDisplay()
            guard bounds.size != oldValue.size else { return }
            for view in subviews { view.resize(from: oldValue.size, to: bounds.size) }
            setNeedsLayout()
        }
    }
    open var alpha: CGFloat = 1 { didSet { if alpha != oldValue { changed() } } }
    open var isHidden = false { didSet { if isHidden != oldValue { changed() } } }
    open var isOpaque = true
    open var backgroundColor: UIColor? {
        get { made?.color }
        set { layer.color = newValue }
    }
    /// The class of the layer that shows the view, for a view that is there to show one of its own kind.
    open class var layerClass: AnyClass { CALayer.self }
    open var layer: CALayer {
        if let made { return made }
        guard let kind = Self.layerClass as? CALayer.Type else { preconditionFailure("\(Self.layerClass) is no layer") }
        let layer = kind.init()
        layer.view = self
        made = layer
        return layer
    }
    private var made: CALayer?
    /// Those in its layer, which are shown under its subviews.
    public var _sublayers: [CALayer] { made?.sublayers ?? [] }
    /// What its layer shows by itself.
    public var _layerPicture: (id: UInt32, frame: CGRect, isMirrored: Bool)? { made?._picture }

    /// What shows the topmost view is told here that a view is another than it was shown as.
    public var _onChange: () -> Void = {}
    /// Whose view it is, if it is a controller's.
    public internal(set) weak var _controller: UIViewController?
    func _changed() { changed() }
    private func changed() {
        var top = self
        while let above = top.superview { top = above }
        top._onChange()
    }
    open var isUserInteractionEnabled = true

    public private(set) weak var superview: UIView?
    /// Where the window has the corner of a view that is in no other: what shows it says so.
    public var _windowPlace: () -> CGPoint = { .zero }
    /// Where the window has the corner of the view.
    public var _windowCorner: CGPoint {
        guard let superview else { return _windowPlace() }
        let above = superview._windowCorner
        return CGPoint(x: above.x + frame.minX - superview.bounds.minX, y: above.y + frame.minY - superview.bounds.minY)
    }
    public private(set) var subviews: [UIView] = []
    open func addSubview(_ view: UIView) {
        view.removeFromSuperview()
        view.superview = self
        subviews.append(view)
        setNeedsLayout()
        changed()
    }
    open func insertSubview(_ view: UIView, at index: Int) {
        view.removeFromSuperview()
        view.superview = self
        subviews.insert(view, at: min(max(index, 0), subviews.count))
        setNeedsLayout()
        changed()
    }
    open func bringSubviewToFront(_ view: UIView) { if view.superview === self { insertSubview(view, at: subviews.count) } }
    open func sendSubviewToBack(_ view: UIView) { if view.superview === self { insertSubview(view, at: 0) } }

    // MARK: Layout

    /// What of a view gives way when the view that it is in gets another size.
    public struct AutoresizingMask: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let flexibleLeftMargin = AutoresizingMask(rawValue: 1), flexibleWidth = AutoresizingMask(rawValue: 2), flexibleRightMargin = AutoresizingMask(rawValue: 4)
        public static let flexibleTopMargin = AutoresizingMask(rawValue: 8), flexibleHeight = AutoresizingMask(rawValue: 16), flexibleBottomMargin = AutoresizingMask(rawValue: 32)
    }
    open var autoresizingMask: AutoresizingMask = []
    private func resize(from old: CGSize, to new: CGSize) {
        guard !autoresizingMask.isEmpty else { return }
        /// The change goes to what may give way, to each as much as it has of the length.
        func share(_ start: CGFloat, _ length: CGFloat, _ old: CGFloat, _ new: CGFloat, _ gives: (Bool, Bool, Bool)) -> (CGFloat, CGFloat) {
            let end = old - start - length, parts = [gives.0 ? start : 0, gives.1 ? length : 0, gives.2 ? end : 0], sum = parts.reduce(0, +)
            let count = CGFloat([gives.0, gives.1, gives.2].count { $0 })
            guard count > 0 else { return (start, length) }
            func part(_ index: Int, _ isFlexible: Bool) -> CGFloat { isFlexible ? (new - old) * (sum > 0 ? parts[index] / sum : 1 / count) : 0 }
            return (start + part(0, gives.0), max(0, length + part(1, gives.1)))
        }
        let mask = autoresizingMask
        let (x, width) = share(frame.minX, frame.width, old.width, new.width, (mask.contains(.flexibleLeftMargin), mask.contains(.flexibleWidth), mask.contains(.flexibleRightMargin)))
        let (y, height) = share(frame.minY, frame.height, old.height, new.height, (mask.contains(.flexibleTopMargin), mask.contains(.flexibleHeight), mask.contains(.flexibleBottomMargin)))
        frame = CGRect(x: x, y: y, width: width, height: height)
    }

    private var needsLayout = true
    /// Has `layoutSubviews()` called before the view is shown the next time.
    open func setNeedsLayout() {
        needsLayout = true
        changed()
    }
    open func layoutIfNeeded() {
        if needsLayout {
            needsLayout = false
            _controller?.viewWillLayoutSubviews()
            layoutSubviews()
            _controller?.viewDidLayoutSubviews()
        }
        subviews.forEach { $0.layoutIfNeeded() }
    }
    open func layoutSubviews() {}
    open func sizeThatFits(_ size: CGSize) -> CGSize { bounds.size }
    open func sizeToFit() { frame.size = sizeThatFits(bounds.size) }
    open func removeFromSuperview() {
        guard let above = superview else { return }
        above.subviews.removeAll { $0 === self }
        superview = nil
        above.changed()
    }

    /// Puts the keyboard away. Only a window has text fields in it, those of SwiftUI: false for any other view.
    @discardableResult open func endEditing(_ force: Bool) -> Bool { false }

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

    /// Draws the view and those in it into the picture that is being made, as large as `rect`. False where something is missing in it: of what lies in
    /// a window or in a picture of its own only the engine knows the pixels.
    @discardableResult open func drawHierarchy(in rect: CGRect, afterScreenUpdates afterUpdates: Bool) -> Bool {
        guard let context = UIGraphicsImageRenderer.current.last, bounds.width > 0, bounds.height > 0 else { return false }
        if afterUpdates { layoutIfNeeded() }
        let (across, down) = (rect.width / bounds.width, rect.height / bounds.height)
        if let color = backgroundColor?.cgColor {
            context.setFillColor(CGColor(red: color.components![0], green: color.components![1], blue: color.components![2], alpha: color.alpha * alpha))
            context.fill(rect)
        }
        var isWhole = _picture == nil && !(self is UIWindow) && layer.cornerRadius == 0
        for view in subviews where !view.isHidden {
            let place = CGRect(x: rect.minX + (view.frame.minX - bounds.minX) * across, y: rect.minY + (view.frame.minY - bounds.minY) * down, width: view.frame.width * across, height: view.frame.height * down)
            if !view.drawHierarchy(in: place, afterScreenUpdates: false) { isWhole = false }
        }
        return isWhole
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
        made?.display()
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
    /// Tells the pictures that are on the screen how many times larger than laid out they are seen, each by its number.
    public static func _magnify(_ pictures: [UInt32: Double]) {
        func tell(_ view: UIView) {
            if let view = view as? UIImageView, let times = view._picture.flatMap({ pictures[$0] }) { view.magnification = CGFloat(times) }
            view.subviews.forEach(tell)
        }
        shown.values.forEach { tell($0.view) }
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
