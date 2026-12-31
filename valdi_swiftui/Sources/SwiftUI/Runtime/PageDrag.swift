import Foundation

/// Whether a finger that moves over a whole page moves that page. The engine counts from where it knew that it is a drag, so its first event is of no way at all:
/// which way the finger goes is only seen after that, and what it is then stays until it is up.
struct PageDrag {
    /// How far a finger goes before its way is one: less can be any.
    private static let least: CGFloat = 4
    /// What lifts after this long is no longer thrown.
    private static let pause = 0.1
    private var isOurs: Bool?
    private var last: (speed: CGSize, time: Double)?
    /// How far the finger is, and where it would come to with its speed.
    typealias Way = (x: CGFloat, y: CGFloat, endX: CGFloat, endY: CGFloat)

    /// The page has gone from under the finger: the rest of its way is nobody's.
    mutating func stop() { isOurs = false }
    /// Nil for one that is not the page's, or not yet known to be.
    mutating func follow(_ event: ElementEvent, isWanted: (_ x: CGFloat, _ y: CGFloat) -> Bool) -> Way? {
        let x = CGFloat(event.number("deltaX")), y = CGFloat(event.number("deltaY")), time = event.number("eventTime")
        if event.state == 0 { (isOurs, last) = (nil, nil) }
        if isOurs == nil, event.state != 2, hypot(x, y) >= Self.least { isOurs = isWanted(x, y) }
        guard isOurs == true else { return nil }
        var speed = CGSize(width: event.number("velocityX"), height: event.number("velocityY"))
        if event.state == 2 {
            // It lifts where it was last, which has no speed of its own.
            if speed == .zero, let last, time - last.time < Self.pause { speed = last.speed }
            (isOurs, last) = (nil, nil)
        } else { last = (speed, time) }
        return (x, y, x + speed.width * 0.15, y + speed.height * 0.15)
    }
}
