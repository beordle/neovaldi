import Foundation

/// Whether a finger that moves over a whole page moves that page. The engine counts from where it knew that it is a drag, so its first event is of no way at all:
/// which way the finger goes is only seen after that, and what it is then stays until it is up.
struct PageDrag {
    /// How far a finger goes before its way is one: less can be any.
    private static let least: CGFloat = 4
    private var isOurs: Bool?
    /// How far the finger is, and where it would come to with its speed.
    typealias Way = (x: CGFloat, y: CGFloat, endX: CGFloat, endY: CGFloat)

    /// The page has gone from under the finger: the rest of its way is nobody's.
    mutating func stop() { isOurs = false }
    /// Nil for one that is not the page's, or not yet known to be.
    mutating func follow(_ event: ElementEvent, isWanted: (_ x: CGFloat, _ y: CGFloat) -> Bool) -> Way? {
        let x = CGFloat(event.number("deltaX")), y = CGFloat(event.number("deltaY"))
        if event.state == 0 { isOurs = nil }
        if isOurs == nil, event.state != 2, hypot(x, y) >= Self.least { isOurs = isWanted(x, y) }
        guard isOurs == true else { return nil }
        if event.state == 2 { isOurs = nil }
        return (x, y, x + CGFloat(event.number("velocityX")) * 0.15, y + CGFloat(event.number("velocityY")) * 0.15)
    }
}
