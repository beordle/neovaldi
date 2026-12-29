import Foundation

/// Settles which of several gestures gets a finger, as far as they are told from the fingers here: the engine settles it among its
/// own recognizers, and lets everybody hear a touch.
///
/// A gesture goes before those of the views around it, unless one of these has a high priority: that goes before all in its view.
/// One of lower precedence waits until those before it have failed, then hears all that has happened, and hears nothing any more
/// once one of them has the finger. An engine tells the outer view first. So what may have to wait is kept until all have heard:
/// until the same view hears of something else, or the next update.
@MainActor final class Touches {
    /// Who hears of touches and might be a rival of another.
    private var hearers: [ObjectIdentifier: Hearer] = [:]
    private struct Hearer { weak var it: (any TouchHearer)? }
    private var queue: [(hearer: any TouchHearer, name: String, event: ElementEvent)] = []
    /// Who has heard something since the last update.
    private var heard: Set<ObjectIdentifier> = []
    /// Those that a finger is on, or was until just now.
    private var active: [any TouchHearer] = []
    private let requestUpdate: () -> Void
    init(requestUpdate: @escaping () -> Void) { self.requestUpdate = requestUpdate }

    func join(_ hearer: any TouchHearer) { hearers[ObjectIdentifier(hearer)] = Hearer(it: hearer) }
    func leave(_ hearer: any TouchHearer) {
        hearers[ObjectIdentifier(hearer)] = nil
        queue.removeAll { $0.hearer === hearer }
        let count = active.count
        active.removeAll { $0 === hearer }
        if active.count != count { settle() }
    }

    /// Whether the first goes before the second.
    private func isBefore(_ a: any TouchHearer, _ b: any TouchHearer) -> Bool {
        guard a !== b, a.precedence != .beside else { return false }
        if a.node.isInside(b.node) { return b.precedence == .low }
        return a.precedence == .high && b.node.isInside(a.node)
    }

    func hear(_ hearer: any TouchHearer, _ name: String, _ event: ElementEvent) {
        if !heard.insert(ObjectIdentifier(hearer)).inserted, name == "onTouch" || queue.contains(where: { $0.hearer === hearer }) {
            flush()
            heard = [ObjectIdentifier(hearer)]
        }
        if !active.contains(where: { $0 === hearer }) { active.append(hearer) }
        requestUpdate()
        if hearers.values.contains(where: { $0.it.map { isBefore($0, hearer) } ?? false }) { return queue.append((hearer, name, event)) }
        hearer.hear(name, event)
        settle()
    }
    /// Hands on what was kept, to those first that go before others.
    func flush() {
        var queue = queue
        self.queue = []
        while let index = queue.firstIndex(where: { one in !queue.contains { isBefore($0.hearer, one.hearer) } }) {
            let (hearer, name, event) = queue.remove(at: index)
            hearer.kept.append((name, event))
            settle()
        }
    }
    /// The views are brought up to date: a finger that has left is not there any more.
    func update() {
        flush()
        heard = []
        active.removeAll { hearer in
            hearer.standing.isLetGo = false
            return !hearer.standing.isDown && !hearer.isUndecided && hearer.kept.isEmpty
        }
    }
    /// What one gesture has come to may be what others wait for.
    func settle() {
        var isSettled = false
        while !isSettled {
            isSettled = true
            for hearer in active where !hearer.kept.isEmpty || hearer.isGoing {
                let before = active.filter { isBefore($0, hearer) }
                if before.contains(where: { $0.hasFinger }) {
                    hearer.giveUp()
                } else if !hearer.kept.isEmpty, !before.contains(where: { $0.isUndecided }) {
                    let kept = hearer.kept
                    hearer.kept = []
                    kept.forEach { hearer.hear($0.name, $0.event) }
                    isSettled = false
                }
            }
        }
    }
}

/// A gesture on a view, as the others see it.
@MainActor protocol TouchHearer: AnyObject {
    var node: _ViewNode { get }
    var precedence: GesturePriority { get }
    var standing: TouchStanding { get set }
    /// What it is told once it is clear that nobody before it wants the finger.
    var kept: [(name: String, event: ElementEvent)] { get set }
    /// Whether it still may become something, and whether it has.
    var isUndecided: Bool { get }
    var isGoing: Bool { get }
    var hasFinger: Bool { get }
    func hear(_ name: String, _ event: ElementEvent)
    /// Another has the finger.
    func giveUp()
}
struct TouchStanding {
    var isDown = false
    /// Since the last update.
    var isLetGo = false
}
enum GesturePriority { case low, high, beside }

extension _ViewNode {
    fileprivate func isInside(_ other: _ViewNode) -> Bool {
        var node = parent
        while let there = node, there.depth >= other.depth {
            if there === other { return true }
            node = there.parent
        }
        return false
    }
}
