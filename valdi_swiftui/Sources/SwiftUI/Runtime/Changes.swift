import Foundation

/// The changes that are not shown yet, a step for each transaction that some were made with, in their order.
///
/// Each step is evaluated and laid out by itself, with its own transaction: what a change without an animation does is there at
/// once, whatever else is animated in the same action. The views are only evaluated when a frame is due, never in the middle of
/// an action, where a model may not hold together. So `State` remembers what it was in each step (see `Location`). An object
/// does not: it always says what it holds by now, and a view that reads it is evaluated once for all of its changes.
@MainActor struct PendingChanges {
    struct Step {
        var transaction: Transaction
        /// The latest moment that it has changes of.
        var moment: Int
        var nodes: [ObjectIdentifier: _ViewNode] = [:]
        /// Those that read an object that changed: they are not to be evaluated any earlier.
        var live: Set<ObjectIdentifier> = []
        /// Whether to lay out again, whichever views change.
        var movesLayout = false, movesLiveLayout = false
    }
    private(set) var steps: [Step] = []
    var isEmpty: Bool { steps.isEmpty }

    /// Counts the transactions that begin and end. Two changes of one moment have the same.
    private(set) static var moment = 0
    static func beginMoment() { moment += 1 }

    /// The step of what changes now, or changed at an earlier moment that nobody had asked for then.
    mutating func index(of transaction: Transaction, at moment: Int) -> Int {
        guard let later = steps.firstIndex(where: { $0.moment >= moment }) else {
            if let last = steps.indices.last, steps[last].transaction.isLike(transaction) {
                steps[last].moment = moment
                return last
            }
            steps.append(Step(transaction: transaction, moment: moment))
            // A window that is not seen gets no frames: what happened there long ago is shown together.
            if steps.count > 64 {
                let first = steps.removeFirst()
                steps[0].nodes.merge(first.nodes) { $1 }
                steps[0].live.formUnion(first.live)
                steps[0].movesLayout = steps[0].movesLayout || first.movesLayout
                steps[0].movesLiveLayout = steps[0].movesLiveLayout || first.movesLiveLayout
                steps[0].transaction.completions += first.transaction.completions
            }
            return steps.count - 1
        }
        if steps[later].moment == moment || steps[later].transaction.isLike(transaction) { return later }
        steps.insert(Step(transaction: transaction, moment: moment), at: later)
        return later
    }
    mutating func add(_ node: _ViewNode, _ transaction: Transaction, at moment: Int) {
        let step = index(of: transaction, at: moment)
        steps[step].nodes[ObjectIdentifier(node)] = node
    }
    /// For a node that read an object. It goes with the last of its changes that is animated: it cannot be told which does what.
    mutating func addLive(_ node: _ViewNode, _ transaction: Transaction, at moment: Int) {
        let step = index(of: transaction, at: moment), id = ObjectIdentifier(node)
        if transaction.animation == nil, steps[..<step].contains(where: { $0.live.contains(id) && $0.transaction.animation != nil }) { return }
        for index in steps.indices where index != step {
            guard steps[index].live.remove(id) != nil else { continue }
            // What waits for the animations of the earlier change waits for this one, which shows both.
            steps[step].transaction.completions += steps[index].transaction.completions.filter { new in !steps[step].transaction.completions.contains { $0 === new } }
            steps[index].nodes[id] = nil
            // Those in it that the same change concerns go with it: they were given what the object held before, and would read what it holds by now.
            for (other, inside) in steps[index].nodes where steps[index].live.contains(other) && inside.isInside(node) {
                steps[index].live.remove(other)
                steps[index].nodes[other] = nil
                steps[step].live.insert(other)
                steps[step].nodes[other] = inside
            }
        }
        for index in 0..<step { steps[index].nodes[id] = nil }
        steps[step].live.insert(id)
        steps[step].nodes[id] = node
    }
    mutating func addLayout(_ transaction: Transaction, at moment: Int) { steps[index(of: transaction, at: moment)].movesLayout = true }
    /// For views that are what they are by now, whenever they are asked, such as those of UIKit: they go with the last of their changes that is animated.
    mutating func addLiveLayout(_ transaction: Transaction, at moment: Int) {
        if transaction.animation == nil, steps.contains(where: { $0.movesLiveLayout && $0.transaction.animation != nil }) { return }
        let step = index(of: transaction, at: moment)
        for index in steps.indices where index != step && steps[index].movesLiveLayout {
            steps[index].movesLiveLayout = false
            steps[step].transaction.completions += steps[index].transaction.completions.filter { new in !steps[step].transaction.completions.contains { $0 === new } }
        }
        steps[step].movesLiveLayout = true
    }
    /// Whether a node has to wait for a later step.
    func isLive(_ node: _ViewNode) -> Bool { laterStep(of: node) != nil }
    private func laterStep(of node: _ViewNode) -> Int? {
        let id = ObjectIdentifier(node)
        return steps.firstIndex { $0.live.contains(id) }
    }
    /// Has a node wait for the one around it that waits itself, with a new view for this one: it would go by its old one.
    mutating func postpone(_ node: _ViewNode, behind waiting: Set<ObjectIdentifier>) -> Bool {
        guard !waiting.isEmpty else { return false }
        var around = node.parent
        while let here = around {
            if waiting.contains(ObjectIdentifier(here)), let step = laterStep(of: here) {
                steps[step].nodes[ObjectIdentifier(node)] = node
                return true
            }
            around = here.parent
        }
        return false
    }
    mutating func takeFirst() -> Step? { steps.isEmpty ? nil : steps.removeFirst() }
}

/// What state was, in the steps that are not shown yet. It is forgotten when no window has any left.
@MainActor enum PastValues {
    private static var forget: [() -> Void] = []
    private static var windows: [ObjectIdentifier: Window] = [:]
    private struct Window { weak var graph: ViewGraph? }

    static func remember(_ forget: @escaping () -> Void) { Self.forget.append(forget) }
    static func wait(for graph: ViewGraph) { windows[ObjectIdentifier(graph)] = Window(graph: graph) }
    static func isShown(in graph: ViewGraph) {
        windows[ObjectIdentifier(graph)] = nil
        windows = windows.filter { $0.value.graph != nil }
        guard windows.isEmpty else { return }
        let all = forget
        forget = []
        all.forEach { $0() }
    }
}
