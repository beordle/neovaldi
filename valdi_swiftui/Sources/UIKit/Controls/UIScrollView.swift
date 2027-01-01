import CoreGraphics

/// Shows a part of what is larger than it. The finger and the wheel move that as they move every page of the app, and the app can.
open class UIScrollView: UIView {
    public override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
    }
    open weak var delegate: (any UIScrollViewDelegate)?
    /// How large what it shows is.
    open var contentSize = CGSize.zero { didSet { if contentSize != oldValue { _changed() } } }
    /// Room around that.
    open var contentInset = UIEdgeInsets.zero { didSet { if contentInset != oldValue { _changed() } } }
    open var adjustedContentInset: UIEdgeInsets { contentInset }
    open var isScrollEnabled = true { didSet { if isScrollEnabled != oldValue { _changed() } } }
    open var isPagingEnabled = false { didSet { if isPagingEnabled != oldValue { _changed() } } }
    open var bounces = true { didSet { if bounces != oldValue { _changed() } } }
    open var alwaysBounceVertical = false { didSet { if alwaysBounceVertical != oldValue { _changed() } } }
    open var alwaysBounceHorizontal = false { didSet { if alwaysBounceHorizontal != oldValue { _changed() } } }
    open var showsVerticalScrollIndicator = true { didSet { if showsVerticalScrollIndicator != oldValue { _changed() } } }
    open var showsHorizontalScrollIndicator = true { didSet { if showsHorizontalScrollIndicator != oldValue { _changed() } } }
    public enum KeyboardDismissMode: Int, Sendable { case none = 0, onDrag, interactive, onDragWithAccessory, interactiveWithAccessory }
    open var keyboardDismissMode = KeyboardDismissMode.none { didSet { if keyboardDismissMode != oldValue { _changed() } } }

    /// Which part is seen: the corner of its bounds.
    open var contentOffset: CGPoint { get { bounds.origin } set { setContentOffset(newValue, animated: false) } }
    /// Where the app sent it last, for what shows it: the number is another each time.
    public private(set) final var _wish: (offset: CGPoint, isAnimated: Bool, number: Int)?
    open func setContentOffset(_ contentOffset: CGPoint, animated: Bool) {
        guard contentOffset != bounds.origin else { return }
        _wish = (contentOffset, animated, (_wish?.number ?? 0) + 1)
        // One that goes there on its way is told of by what moves it.
        if !animated { move(to: contentOffset) }
        _changed()
    }
    /// As little as is needed to see all of that.
    open func scrollRectToVisible(_ rect: CGRect, animated: Bool) {
        func nearest(_ start: CGFloat, _ length: CGFloat, _ from: CGFloat, _ to: CGFloat, _ most: CGFloat) -> CGFloat {
            let wanted = from < start ? from : to > start + length ? to - length : start
            return min(max(wanted, 0), max(most - length, 0))
        }
        setContentOffset(CGPoint(x: nearest(bounds.minX, bounds.width, rect.minX, rect.maxX, contentSize.width), y: nearest(bounds.minY, bounds.height, rect.minY, rect.maxY, contentSize.height)), animated: animated)
    }
    /// The bars show for a moment by themselves whenever it moves; nothing else makes them.
    open private(set) var isTracking = false, isDragging = false, isDecelerating = false
    private var isSent = false
    private func move(to offset: CGPoint) {
        guard offset != bounds.origin else { return }
        bounds.origin = offset
        delegate?.scrollViewDidScroll(self)
    }

    // What shows it tells what happens.
    public final func _scrolled(to offset: CGPoint) { move(to: offset) }
    public final func _dragBegan() {
        (isTracking, isDragging, isDecelerating, isSent) = (true, true, false, false)
        delegate?.scrollViewWillBeginDragging(self)
    }
    public final func _dragEnded(velocity: CGPoint) {
        let goesOn = velocity != .zero
        (isTracking, isDragging) = (false, false)
        isDecelerating = goesOn
        delegate?.scrollViewDidEndDragging(self, willDecelerate: goesOn)
        if goesOn { delegate?.scrollViewWillBeginDecelerating(self) }
    }
    public final func _rested() {
        if isDecelerating {
            isDecelerating = false
            delegate?.scrollViewDidEndDecelerating(self)
        } else if _wish?.isAnimated == true, isSent { delegate?.scrollViewDidEndScrollingAnimation(self) }
        isSent = false
    }
    public final func _wasSent() { isSent = true }
}
@preconcurrency @MainActor public protocol UIScrollViewDelegate: NSObjectProtocol {
    func scrollViewDidScroll(_ scrollView: UIScrollView)
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView)
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool)
    func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView)
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView)
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView)
}
// All are optional in Objective-C.
extension UIScrollViewDelegate {
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {}
    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {}
    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {}
    public func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {}
    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {}
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {}
}
