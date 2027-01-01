import CoreGraphics

/// Which way a view goes where the language is read from the right.
public enum UISemanticContentAttribute: Int, Sendable { case unspecified, playback, spatial, forceLeftToRight, forceRightToLeft }
public enum UIUserInterfaceLayoutDirection: Int, Sendable { case leftToRight, rightToLeft }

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
    open var frame: CGRect {
        didSet {
            guard frame != oldValue else { return }
            bounds.size = frame.size
            _layoutRulesChanged()
            changed()
        }
    }
    open var bounds: CGRect {
        didSet {
            guard bounds != oldValue else { return }
            setNeedsDisplay()
            guard bounds.size != oldValue.size else { return }
            if autoresizesSubviews { for view in subviews where view.translatesAutoresizingMaskIntoConstraints { view.resize(from: oldValue.size, to: bounds.size) } }
            _layoutRulesChanged()
            setNeedsLayout()
        }
    }
    open var alpha: CGFloat = 1 { didSet { if alpha != oldValue { changed() } } }
    open var isHidden = false {
        didSet {
            guard isHidden != oldValue else { return }
            // A stack closes up.
            if superview?._hasLayoutRules == true { _layoutRulesChanged() }
            changed()
        }
    }
    open var isOpaque = true
    /// Whether what is in it ends where it does.
    open var clipsToBounds: Bool { get { layer.masksToBounds } set { layer.masksToBounds = newValue } }
    /// The middle of it, in the view that it is in.
    open var center: CGPoint {
        get { CGPoint(x: frame.midX, y: frame.midY) }
        set { frame.origin = CGPoint(x: newValue.x - frame.width / 2, y: newValue.y - frame.height / 2) }
    }
    open var tag = 0
    open func viewWithTag(_ tag: Int) -> UIView? { self.tag == tag ? self : subviews.lazy.compactMap { $0.viewWithTag(tag) }.first }
    /// How what a view shows lies in it where it has another size.
    public enum ContentMode: Int, Sendable { case scaleToFill, scaleAspectFit, scaleAspectFill, redraw, center, top, bottom, left, right, topLeft, topRight, bottomLeft, bottomRight }
    open var contentMode = ContentMode.scaleToFill { didSet { if contentMode != oldValue { changed() } } }

    private var ownTint: UIColor?
    /// The color of what can be used in it. That of the view around it where it was given none.
    open var tintColor: UIColor! {
        get { ownTint ?? superview?.tintColor ?? Self._tint }
        set {
            guard newValue != ownTint else { return }
            ownTint = newValue
            tellOfTint()
            changed()
        }
    }
    private func tellOfTint() {
        tintColorDidChange()
        for view in subviews where view.ownTint == nil { view.tellOfTint() }
    }
    open func tintColorDidChange() {}
    /// That of the app. Told by what shows the views.
    public static var _tint = UIColor.systemBlue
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
    private func changed() { _top._onChange() }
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
    open func addSubview(_ view: UIView) { insertSubview(view, at: view.superview === self ? subviews.count - 1 : subviews.count) }
    open func insertSubview(_ view: UIView, at index: Int) {
        if view.superview === self {
            subviews.removeAll { $0 === view }
            subviews.insert(view, at: min(max(index, 0), subviews.count))
            return changed()
        }
        let before = view.window
        view.willMove(toSuperview: self)
        view.leave()
        view.superview = self
        subviews.insert(view, at: min(max(index, 0), subviews.count))
        view.tellOfWindow(before)
        view.didMoveToSuperview()
        didAddSubview(view)
        if view.ownTint == nil { view.tellOfTint() }
        _layoutRulesChanged()
        setNeedsLayout()
        changed()
    }
    open func insertSubview(_ view: UIView, aboveSubview siblingSubview: UIView) { insert(view, beside: siblingSubview, 1) }
    open func insertSubview(_ view: UIView, belowSubview siblingSubview: UIView) { insert(view, beside: siblingSubview, 0) }
    private func insert(_ view: UIView, beside sibling: UIView, _ step: Int) {
        guard view !== sibling else { return }
        let others = subviews.filter { $0 !== view }
        insertSubview(view, at: others.firstIndex { $0 === sibling }.map { $0 + step } ?? others.count)
    }
    open func exchangeSubview(at index1: Int, withSubviewAt index2: Int) {
        subviews.swapAt(index1, index2)
        changed()
    }
    open func bringSubviewToFront(_ view: UIView) { if view.superview === self { insertSubview(view, at: subviews.count) } }
    open func sendSubviewToBack(_ view: UIView) { if view.superview === self { insertSubview(view, at: 0) } }
    open func removeFromSuperview() {
        guard let above = superview else { return }
        let before = window
        willMove(toSuperview: nil)
        leave()
        tellOfWindow(before)
        didMoveToSuperview()
        above.changed()
    }
    private func leave() {
        guard let above = superview else { return }
        above.willRemoveSubview(self)
        _leaveConstraints()
        above.subviews.removeAll { $0 === self }
        superview = nil
        // What changed in it was noted at the top of the views that it was in, and it has been told nothing of that.
        isLayoutOld = true
        above._layoutRulesChanged()
        above.setNeedsLayout()
    }
    open func didAddSubview(_ subview: UIView) {}
    open func willRemoveSubview(_ subview: UIView) {}
    open func willMove(toSuperview newSuperview: UIView?) {}
    open func didMoveToSuperview() {}
    /// Called when it has come to a window, or gone from one.
    open func didMoveToWindow() {}
    open func willMove(toWindow newWindow: UIWindow?) {}
    /// The window that it is shown in.
    open var window: UIWindow? { self as? UIWindow ?? (_top.isOnScreen ? UIApplication.shared.keyWindow : nil) }
    /// Of the topmost view: whether what shows the views shows it.
    fileprivate var isOnScreen = false {
        didSet {
            guard isOnScreen != oldValue else { return }
            tellOfWindow(oldValue ? UIApplication.shared.keyWindow : nil)
        }
    }
    private func tellOfWindow(_ before: UIWindow?) {
        let now = window
        guard now !== before else { return }
        func tell(_ view: UIView) {
            view.willMove(toWindow: now)
            view.didMoveToWindow()
            view.subviews.forEach(tell)
        }
        tell(self)
    }

    /// Where the window has the zero of its coordinates.
    private var origin: CGPoint {
        let corner = _windowCorner
        return CGPoint(x: corner.x - bounds.minX, y: corner.y - bounds.minY)
    }
    /// With nil, from the coordinates of the window or to them.
    open func convert(_ point: CGPoint, to view: UIView?) -> CGPoint {
        let from = origin, to = view?.origin ?? .zero
        return CGPoint(x: point.x + from.x - to.x, y: point.y + from.y - to.y)
    }
    open func convert(_ point: CGPoint, from view: UIView?) -> CGPoint {
        let from = view?.origin ?? .zero, to = origin
        return CGPoint(x: point.x + from.x - to.x, y: point.y + from.y - to.y)
    }
    open func convert(_ rect: CGRect, to view: UIView?) -> CGRect { CGRect(origin: convert(rect.origin, to: view), size: rect.size) }
    open func convert(_ rect: CGRect, from view: UIView?) -> CGRect { CGRect(origin: convert(rect.origin, from: view), size: rect.size) }

    // MARK: Layout

    /// What of a view gives way when the view that it is in gets another size.
    public struct AutoresizingMask: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let flexibleLeftMargin = AutoresizingMask(rawValue: 1), flexibleWidth = AutoresizingMask(rawValue: 2), flexibleRightMargin = AutoresizingMask(rawValue: 4)
        public static let flexibleTopMargin = AutoresizingMask(rawValue: 8), flexibleHeight = AutoresizingMask(rawValue: 16), flexibleBottomMargin = AutoresizingMask(rawValue: 32)
    }
    open var autoresizingMask: AutoresizingMask = [] { didSet { if autoresizingMask != oldValue { _layoutRulesChanged() } } }
    open var autoresizesSubviews = true
    private func resize(from old: CGSize, to new: CGSize) {
        guard !autoresizingMask.isEmpty else { return }
        frame = resized(from: old, to: new)
    }
    private func resized(from old: CGSize, to new: CGSize) -> CGRect {
        /// The change goes to what may give way, to each as much as it has of the length.
        func share(_ start: CGFloat, _ length: CGFloat, _ old: CGFloat, _ new: CGFloat, _ gives: (Bool, Bool, Bool)) -> (CGFloat, CGFloat) {
            let end = old - start - length, parts = [gives.0 ? start : 0, gives.1 ? length : 0, gives.2 ? end : 0], sum = parts.reduce(0, +)
            let count = CGFloat([gives.0, gives.1, gives.2].count { $0 })
            guard count > 0 else { return (start, length) }
            func part(_ index: Int, _ isFlexible: Bool) -> CGFloat { isFlexible ? (new - old) * (sum > 0 ? parts[index] / sum : 1 / count) : 0 }
            return (start + part(0, gives.0), length + part(1, gives.1))
        }
        let mask = autoresizingMask
        let (x, width) = share(frame.minX, frame.width, old.width, new.width, (mask.contains(.flexibleLeftMargin), mask.contains(.flexibleWidth), mask.contains(.flexibleRightMargin)))
        let (y, height) = share(frame.minY, frame.height, old.height, new.height, (mask.contains(.flexibleTopMargin), mask.contains(.flexibleHeight), mask.contains(.flexibleBottomMargin)))
        return CGRect(x: x, y: y, width: max(0, width), height: max(0, height))
    }
    /// Of each point that the view around grows by, what goes to the place and the size of this one.
    var _autoresizingShares: (left: Double, top: Double, width: Double, height: Double) {
        guard let size = superview?.bounds.size, !autoresizingMask.isEmpty, superview?.autoresizesSubviews == true else { return (0, 0, 0, 0) }
        let grown = resized(from: size, to: CGSize(width: size.width + 1, height: size.height + 1))
        return (Double(grown.minX - frame.minX), Double(grown.minY - frame.minY), Double(grown.width - frame.width), Double(grown.height - frame.height))
    }

    private var needsLayout = true
    /// Has `layoutSubviews()` called before the view is shown the next time.
    open func setNeedsLayout() {
        needsLayout = true
        changed()
    }
    /// Works out the constraints, and has every view here that asked for it lay out what is in it.
    open func layoutIfNeeded() {
        // A layout may change what it goes by, such as the width of a text. That comes to an end soon, or not at all.
        for _ in 0..<8 {
            let top = _top
            top.updateConstraintsIfNeeded()
            top.solve()
            layOut()
            if !top.readings.hold { top.isLayoutOld = true }
            if !top.isLayoutOld { break }
        }
    }
    private func layOut() {
        if needsLayout {
            needsLayout = false
            _controller?.viewWillLayoutSubviews()
            layoutSubviews()
            _controller?.viewDidLayoutSubviews()
        }
        subviews.forEach { $0.layOut() }
    }
    /// Puts the views in it where their constraints say.
    open func layoutSubviews() {
        let isInside = Self.isPlacing
        Self.isPlacing = true
        defer { Self.isPlacing = isInside }
        for view in subviews { if let place = view.solved, !view.translatesAutoresizingMaskIntoConstraints { view.frame = place } }
        for guide in _allLayoutGuides { if let place = solvedGuides[ObjectIdentifier(guide)] { guide.layoutFrame = place } }
    }

    // MARK: Constraints

    var _rules = LayoutRules()
    /// Of the topmost view: whether its places have to be worked out again.
    private var isLayoutOld = false
    /// Of the topmost view: what its last layout was worked out with that may be another once the views have their places.
    private var readings = LayoutReadings()
    /// Where its constraints put it, in the view that it is in.
    private var solved: CGRect?
    private var solvedGuides: [ObjectIdentifier: CGRect] = [:]
    /// While the views are put where they were found to belong, their places are no news.
    private static var isPlacing = false
    func _layoutRulesChanged() {
        guard !Self.isPlacing else { return }
        let top = _top
        guard !top.isLayoutOld else { return }
        top.isLayoutOld = true
        top.changed()
    }
    private func solve() {
        guard isLayoutOld else { return }
        isLayoutOld = false
        readings = LayoutReadings()
        guard LayoutSystem.isNeeded(for: self) else { return }
        let pixels = UIScreen.main.scale
        /// The edges lie on pixels.
        func onPixels(_ place: CGRect) -> CGRect {
            func round(_ value: CGFloat) -> CGFloat { (value * pixels).rounded() / pixels }
            return CGRect(x: round(place.minX), y: round(place.minY), width: round(place.maxX) - round(place.minX), height: round(place.maxY) - round(place.minY))
        }
        let system = _solve { LayoutSystem(self) }
        readings = system.readings
        system.tell { view, place in
            view.solved = onPixels(place)
            if view.solved != view.frame { view.superview?.setNeedsLayout() }
        } _: { guide, place in
            guard let owner = guide.owner else { return }
            owner.solvedGuides[ObjectIdentifier(guide)] = onPixels(place)
            if guide.layoutFrame != onPixels(place) { owner.setNeedsLayout() }
        }
    }
    /// Whether the view has rules of its own for those in it, as a stack does.
    var _hasLayoutRules: Bool { false }
    func _addLayoutRules(to system: LayoutSystem) {}
    /// Whether its frame goes for constraints. A view that is to be placed by constraints has to say no.
    open var translatesAutoresizingMaskIntoConstraints = true {
        didSet {
            guard translatesAutoresizingMaskIntoConstraints != oldValue else { return }
            solved = nil
            _layoutRulesChanged()
        }
    }
    open class var requiresConstraintBasedLayout: Bool { false }

    private var needsConstraints = true
    open func needsUpdateConstraints() -> Bool { needsConstraints }
    open func setNeedsUpdateConstraints() {
        needsConstraints = true
        _layoutRulesChanged()
        changed()
    }
    /// Those in it first.
    open func updateConstraintsIfNeeded() {
        subviews.forEach { $0.updateConstraintsIfNeeded() }
        guard needsConstraints else { return }
        needsConstraints = false
        _controller?.updateViewConstraints()
        updateConstraints()
    }
    open func updateConstraints() {}

    public static let noIntrinsicMetric: CGFloat = -1
    /// How large the view is by what is in it. `noIntrinsicMetric` for a side that it does not care about.
    open var intrinsicContentSize: CGSize { CGSize(width: Self.noIntrinsicMetric, height: Self.noIntrinsicMetric) }
    open func invalidateIntrinsicContentSize() {
        _layoutRulesChanged()
        changed()
    }
    private var hugging = [UILayoutPriority.defaultLow, .defaultLow], resistance = [UILayoutPriority.defaultHigh, .defaultHigh]
    /// How much it minds being larger than what is in it.
    open func contentHuggingPriority(for axis: NSLayoutConstraint.Axis) -> UILayoutPriority { hugging[axis.rawValue] }
    open func setContentHuggingPriority(_ priority: UILayoutPriority, for axis: NSLayoutConstraint.Axis) {
        hugging[axis.rawValue] = priority
        _layoutRulesChanged()
        changed()
    }
    /// How much it minds being smaller than what is in it.
    open func contentCompressionResistancePriority(for axis: NSLayoutConstraint.Axis) -> UILayoutPriority { resistance[axis.rawValue] }
    open func setContentCompressionResistancePriority(_ priority: UILayoutPriority, for axis: NSLayoutConstraint.Axis) {
        resistance[axis.rawValue] = priority
        _layoutRulesChanged()
        changed()
    }
    /// How high it is by what is in it, as far as that is known without a layout.
    var _ownHeight: CGFloat { max(intrinsicContentSize.height, 0) }
    /// The width that its lines have to do with, once it is known. Nil for as wide as they are.
    var _widthOfLines: CGFloat?
    /// Whether its height is by its width.
    var _wrapsWriting: Bool { false }
    /// How far its first baseline is from its top, and its last one from its bottom. Nil for a view without writing.
    var _baselines: (fromTop: CGFloat, fromBottom: CGFloat)? { nil }
    /// From one line of its writing to the next.
    var _lineHeight: CGFloat? { nil }
    /// The view whose baseline is that of this one: a text in it.
    open var forFirstBaselineLayout: UIView { forLastBaselineLayout }
    open var forLastBaselineLayout: UIView { self }

    /// What of the view constraints go by, where it has a shadow or something else around it.
    open var alignmentRectInsets: UIEdgeInsets { .zero }
    open func alignmentRect(forFrame frame: CGRect) -> CGRect { frame.inset(by: alignmentRectInsets) }
    open func frame(forAlignmentRect alignmentRect: CGRect) -> CGRect {
        let insets = alignmentRectInsets
        return alignmentRect.inset(by: UIEdgeInsets(top: -insets.top, left: -insets.left, bottom: -insets.bottom, right: -insets.right))
    }

    public static let layoutFittingCompressedSize = CGSize.zero
    public static let layoutFittingExpandedSize = CGSize(width: 10_000, height: 10_000)
    /// The size that constraints give the view, as near to the target as the priorities say.
    open func systemLayoutSizeFitting(_ targetSize: CGSize, withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority, verticalFittingPriority: UILayoutPriority) -> CGSize {
        updateConstraintsIfNeeded()
        let size = _solve { LayoutSystem(self, fitting: (targetSize, horizontalFittingPriority, verticalFittingPriority)) }.size, pixels = UIScreen.main.scale
        let frame = frame(forAlignmentRect: CGRect(origin: .zero, size: size)).size
        return CGSize(width: (frame.width * pixels - 0.001).rounded(.up) / pixels, height: (frame.height * pixels - 0.001).rounded(.up) / pixels)
    }

    /// How large it is by itself where it may be so wide, and for each side whether that is what is in it, and whether it minds being larger or smaller.
    public typealias _Wish = (length: CGFloat, isOwn: Bool, hugs: Bool, resists: Bool)
    public final func _fit(_ width: CGFloat?) -> (width: _Wish, height: _Wish) {
        if _wrapsWriting { _widthOfLines = width }
        let own = intrinsicContentSize
        let other = own.width >= 0 && own.height >= 0 ? .zero : !LayoutSystem.isNeeded(for: self) ? frame.size
            // As high as it is when it is so wide: the texts in it have more lines in less room.
            : width.map { systemLayoutSizeFitting(CGSize(width: $0, height: 0), withHorizontalFittingPriority: UILayoutPriority(999), verticalFittingPriority: .fittingSizeLevel) }
                ?? systemLayoutSizeFitting(Self.layoutFittingCompressedSize)
        func side(_ own: CGFloat, _ other: CGFloat, _ axis: NSLayoutConstraint.Axis) -> _Wish {
            (own >= 0 ? own : other, own >= 0, contentHuggingPriority(for: axis).rawValue >= UILayoutPriority.defaultHigh.rawValue,
             contentCompressionResistancePriority(for: axis).rawValue >= UILayoutPriority.defaultHigh.rawValue)
        }
        return (side(own.width, other.width, .horizontal), side(own.height, other.height, .vertical))
    }

    // MARK: Margins and direction

    private var margins = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
    /// With what the safe area and the view around it add.
    open var layoutMargins: UIEdgeInsets {
        get {
            let isMirrored = _isRightToLeft
            var insets = UIEdgeInsets(top: margins.top, left: isMirrored ? margins.trailing : margins.leading, bottom: margins.bottom, right: isMirrored ? margins.leading : margins.trailing)
            if insetsLayoutMarginsFromSafeArea {
                let safe = safeAreaInsets
                insets = UIEdgeInsets(top: insets.top + safe.top, left: insets.left + safe.left, bottom: insets.bottom + safe.bottom, right: insets.right + safe.right)
            }
            if preservesSuperviewLayoutMargins, let superview {
                let around = inset(within: superview, superview.layoutMargins)
                insets = UIEdgeInsets(top: max(insets.top, around.top), left: max(insets.left, around.left), bottom: max(insets.bottom, around.bottom), right: max(insets.right, around.right))
            }
            return insets
        }
        set {
            let isMirrored = _isRightToLeft
            directionalLayoutMargins = NSDirectionalEdgeInsets(top: newValue.top, leading: isMirrored ? newValue.right : newValue.left, bottom: newValue.bottom, trailing: isMirrored ? newValue.left : newValue.right)
        }
    }
    open var directionalLayoutMargins: NSDirectionalEdgeInsets {
        get {
            let all = layoutMargins, isMirrored = _isRightToLeft
            return NSDirectionalEdgeInsets(top: all.top, leading: isMirrored ? all.right : all.left, bottom: all.bottom, trailing: isMirrored ? all.left : all.right)
        }
        set {
            guard newValue != margins else { return }
            margins = newValue
            marginsChanged()
        }
    }
    private func marginsChanged() {
        layoutMarginsDidChange()
        _layoutRulesChanged()
        setNeedsLayout()
    }
    open func layoutMarginsDidChange() {}
    open var preservesSuperviewLayoutMargins = false { didSet { if preservesSuperviewLayoutMargins != oldValue { marginsChanged() } } }
    open var insetsLayoutMarginsFromSafeArea = true { didSet { if insetsLayoutMarginsFromSafeArea != oldValue { marginsChanged() } } }
    /// How far insets of the view around reach into this one.
    private func inset(within around: UIView, _ insets: UIEdgeInsets) -> UIEdgeInsets {
        UIEdgeInsets(top: max(0, insets.top - (frame.minY - around.bounds.minY)), left: max(0, insets.left - (frame.minX - around.bounds.minX)),
                     bottom: max(0, insets.bottom - (around.bounds.maxY - frame.maxY)), right: max(0, insets.right - (around.bounds.maxX - frame.maxX)))
    }
    /// Of the topmost view. Told by what shows it.
    public var _safeArea = UIEdgeInsets.zero {
        didSet {
            if _safeArea != oldValue { safeAreaChanged() }
        }
    }
    final func safeAreaChanged() {
        func tell(_ view: UIView) {
            view.safeAreaInsetsDidChange()
            view.subviews.forEach(tell)
        }
        tell(self)
        _layoutRulesChanged()
        setNeedsLayout()
    }
    /// What the bars and the edges of the screen take of it, and what its controller adds to that.
    open var safeAreaInsets: UIEdgeInsets {
        let insets = superview.map { inset(within: $0, $0.safeAreaInsets) } ?? _safeArea
        guard let more = _controller?.additionalSafeAreaInsets, more != .zero else { return insets }
        return UIEdgeInsets(top: insets.top + more.top, left: insets.left + more.left, bottom: insets.bottom + more.bottom, right: insets.right + more.right)
    }
    open func safeAreaInsetsDidChange() {}

    open var semanticContentAttribute = UISemanticContentAttribute.unspecified { didSet { if semanticContentAttribute != oldValue { _layoutRulesChanged(); changed() } } }
    /// The direction of the language of the app. Told by what shows the topmost view.
    public var _languageIsRightToLeft = false { didSet { if _languageIsRightToLeft != oldValue { _layoutRulesChanged() } } }
    open var effectiveUserInterfaceLayoutDirection: UIUserInterfaceLayoutDirection {
        Self.userInterfaceLayoutDirection(for: semanticContentAttribute, relativeTo: _top._languageIsRightToLeft ? .rightToLeft : .leftToRight)
    }
    open class func userInterfaceLayoutDirection(for semanticContentAttribute: UISemanticContentAttribute, relativeTo layoutDirection: UIUserInterfaceLayoutDirection) -> UIUserInterfaceLayoutDirection {
        switch semanticContentAttribute {
        case .unspecified: layoutDirection
        case .playback, .spatial, .forceLeftToRight: .leftToRight
        case .forceRightToLeft: .rightToLeft
        }
    }
    var _isRightToLeft: Bool { effectiveUserInterfaceLayoutDirection == .rightToLeft }

    open func sizeThatFits(_ size: CGSize) -> CGSize { bounds.size }
    open func sizeToFit() { frame.size = sizeThatFits(bounds.size) }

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
        var isWhole = _picture == nil && _contents() == nil && _effect == nil && !(self is UIWindow) && layer.cornerRadius == 0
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

    // MARK: Contents

    /// What SwiftUI draws in the view, and where: the writing of a label, the picture of an image view.
    open func _contents() -> (contents: _ViewContents, place: CGRect)? { nil }
    /// What shows those keeps this here, for as long as the view is there.
    public final var _host: AnyObject?
    /// The view that what the engine draws under it comes from: glass, or a blurred pane.
    open var _effect: UIVisualEffect? { nil }

    // MARK: Corners

    /// How its corners are rounded; a view that has none said is as its layer is.
    open var cornerConfiguration = UICornerConfiguration._none { didSet { if cornerConfiguration != oldValue { changed() } } }
    /// How round a corner of it is where it stands now.
    open func effectiveRadius(corner: UIRectCorner) -> CGFloat {
        switch corner {
        case .topLeft: _radii[0]
        case .topRight: _radii[1]
        case .bottomRight: _radii[2]
        case .bottomLeft: _radii[3]
        // Of several it is that of the roundest.
        default: [UIRectCorner.topLeft, .topRight, .bottomRight, .bottomLeft].enumerated().filter { corner.contains($1) }.map { _radii[$0.offset] }.max() ?? 0
        }
    }
    /// From the top left on, clockwise.
    public final var _radii: [CGFloat] {
        guard cornerConfiguration != ._none else { return Array(repeating: made?.cornerRadius ?? 0, count: 4) }
        return cornerConfiguration.radii(in: bounds.size) { [self] corner in
            // The nearest view around it that is round itself.
            var around = superview, place = frame
            while let here = around {
                if here.cornerConfiguration != ._none || here.layer.cornerRadius > 0 {
                    let (left, top) = (place.minX - here.bounds.minX, place.minY - here.bounds.minY), (right, bottom) = (here.bounds.maxX - place.maxX, here.bounds.maxY - place.maxY)
                    let (across, down) = [(left, top), (right, top), (right, bottom), (left, bottom)][corner]
                    return max(here._radii[corner] - max(across, down, 0), 0)
                }
                place = place.offsetBy(dx: here.frame.minX - here.bounds.minX, dy: here.frame.minY - here.bounds.minY)
                around = here.superview
            }
            return 0
        }
    }

    // MARK: To those who do not see it

    /// Whether it is read as one thing, with all that is in it.
    open var isAccessibilityElement = false { didSet { if isAccessibilityElement != oldValue { changed() } } }
    open var accessibilityLabel: String? { didSet { if accessibilityLabel != oldValue { changed() } } }
    open var accessibilityValue: String? { didSet { if accessibilityValue != oldValue { changed() } } }
    open var accessibilityHint: String? { didSet { if accessibilityHint != oldValue { changed() } } }
    open var accessibilityIdentifier: String? { didSet { if accessibilityIdentifier != oldValue { changed() } } }
    open var accessibilityTraits = UIAccessibilityTraits.none { didSet { if accessibilityTraits != oldValue { changed() } } }
    /// Whether nothing in it is read.
    open var accessibilityElementsHidden = false { didSet { if accessibilityElementsHidden != oldValue { changed() } } }
    /// Does what a tap does. False where it does nothing: then it is tapped.
    open func accessibilityActivate() -> Bool { false }
    /// For one that is adjustable.
    open func accessibilityIncrement() {}
    open func accessibilityDecrement() {}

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
        view.isOnScreen = times > 0
        if isShown { view.setNeedsDisplay() }
    }
    public static func _frame(at time: Double) {
        if let _renderer { _RendererThing.takeDropped().forEach(_renderer.drop) }
        shown.values.forEach { $0.view._display(at: time) }
    }
    /// Tells the pictures that are on the screen how many times larger than laid out they are seen, each by its number.
    public static func _magnify(_ pictures: [UInt32: Double]) {
        func tell(_ view: UIView) {
            if let view = view as? _PixelView, let times = view._picture.flatMap({ pictures[$0] }) { view.magnification = CGFloat(times) }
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
