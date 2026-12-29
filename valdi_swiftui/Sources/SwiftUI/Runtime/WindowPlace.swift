import Foundation

/// How far what is in a scroll view has been scrolled. Only one that is asked for it is told by the engine.
@MainActor final class ScrollOffset {
    var offset = CGPoint.zero
    /// Where the scroll view itself was laid out in the window.
    var frame = CGRect.zero
    var isAsked = false
}
/// Where something lies in the window: where the layout put it, less what the scroll views around it have scrolled since.
@MainActor struct WindowPlace {
    let origin: CGPoint
    let scrolls: [ScrollOffset]
    init(_ frame: CGRect, _ pass: RenderPass) {
        origin = CGPoint(x: pass.origin.x + frame.minX, y: pass.origin.y + frame.minY)
        scrolls = pass.scrolls
        scrolls.forEach { $0.isAsked = true }
    }
    /// Whether a point of the window is inside of all the scroll views around it: what they cut off is not there.
    func isShown(at point: CGPoint) -> Bool {
        var moved = CGPoint.zero
        for scroll in scrolls {
            guard scroll.frame.offsetBy(dx: -moved.x, dy: -moved.y).contains(point) else { return false }
            moved = CGPoint(x: moved.x + scroll.offset.x, y: moved.y + scroll.offset.y)
        }
        return true
    }
    var now: CGPoint { scrolls.reduce(origin) { CGPoint(x: $0.x - $1.offset.x, y: $0.y - $1.offset.y) } }
}
