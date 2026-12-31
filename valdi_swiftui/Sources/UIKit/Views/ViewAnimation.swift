import Foundation

extension UIView {
    /// What the block changes gets to its new place, size, color and opacity in that time, slowly at its beginning and its end. Without any time, or with a negative one, it is there at once.
    public class func animate(withDuration duration: TimeInterval, animations: () -> Void, completion: ((Bool) -> Void)? = nil) {
        UIDisplay._animate(duration, animations) { completion?(true) }
    }
    public class func animate(withDuration duration: TimeInterval, animations: () -> Void) { UIDisplay._animate(duration, animations) {} }
    /// What the block changes is there at once, also in the middle of an animation.
    public class func performWithoutAnimation(_ actionsWithoutAnimation: () -> Void) { UIDisplay._animate(0, actionsWithoutAnimation, nil) }
}
extension UIDisplay {
    /// Has what a block changes animated in that time, and tells when it is there. Set by what shows the views.
    public static var _animate: (_ duration: TimeInterval, _ changes: () -> Void, _ completion: (() -> Void)?) -> Void = { _, changes, completion in
        changes()
        completion?()
    }
}
