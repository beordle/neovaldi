import Foundation

/// How far what is in a scroll view has been scrolled. Only one that is asked for it is told by the engine.
@MainActor final class ScrollOffset {
    var offset = CGPoint.zero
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
    var now: CGPoint { scrolls.reduce(origin) { CGPoint(x: $0.x - $1.offset.x, y: $0.y - $1.offset.y) } }
}
