import Foundation

/// A finger that rested on something and is followed from then on. The engine tells only that the long touch has begun; where the
/// finger goes after that, and when it is lifted, the touch itself tells.
@MainActor final class Hold {
    private var isOn = false
    /// `told` hears the state of a touch: 0 begins, 1 moves, 2 ends.
    func handlers(_ told: @escaping Element.Handler) -> [String: Element.Handler] {
        ["onLongPress": { [weak self] event in
            guard event.state == 0 else { return }
            self?.isOn = true
            told(event)
        }, "onTouch": { [weak self] event in
            guard let self, isOn, event.state != 0 else { return }
            if event.state != 1 { isOn = false }
            told(event)
        }]
    }
}
