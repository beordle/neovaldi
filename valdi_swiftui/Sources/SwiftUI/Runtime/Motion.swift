import Foundation

/// A value on its way: where it is to end, and the animations that have yet to bring it there.
///
/// Each animation covers one change. What it has not covered yet is taken off the target, so that several add up.
@MainActor struct Motion<V: VectorArithmetic> {
    private(set) var target: V
    private struct Run {
        var change: V
        var animation: Animation
        let start: Double
        var context: AnimationContext<V>
        /// Who waits for it, until when if that is known.
        var waits: [(until: Double?, completion: AnimationCompletion)] = []
        var end: Double { start + (animation.plan?.length ?? .infinity) }
    }
    private var runs: [Run] = []

    init(_ target: V) { self.target = target }
    var isMoving: Bool { !runs.isEmpty }
    /// When something is next due where nobody asks for each frame: the end of an animation that is waited for.
    var due: Double? { runs.compactMap { run in run.waits.isEmpty ? nil : run.waits.map { min($0.until ?? .infinity, run.end) }.min() }.min() }
    /// When all of it is over; endless for what repeats for ever.
    var end: Double { runs.map(\.end).max() ?? 0 }
    var isEndless: Bool { runs.contains { $0.animation.plan?.length == .infinity } }

    mutating func move(to new: V, _ transaction: Transaction, _ animation: Animation, _ environment: EnvironmentValues, at now: Double, velocity: V? = nil) {
        let change = new - target
        target = new
        var waits = transaction.completions.map { completion in
            completion.begin()
            return (until: completion.criteria == .removed ? nil : animation.plan.map { now + $0.logicalLength }, completion: completion)
        }
        if var last = runs.last {
            if animation.shouldMerge(previous: last.animation, value: last.change, time: now - last.start, context: &last.context) {
                // One that waits for the logical end does so for its own animation, not for the one that takes over.
                waits = last.waits.map { ($0.until ?? ($0.completion.criteria == .removed ? nil : last.start + (last.animation.plan?.logicalLength ?? 0)), $0.completion) } + waits
                runs[runs.count - 1] = Run(change: last.change + change, animation: animation, start: last.start, context: last.context, waits: waits)
                runs[runs.count - 1].context.isLogicallyComplete = false
                return
            }
        }
        var run = Run(change: change, animation: animation, start: now, context: AnimationContext(environment: environment), waits: waits)
        if let velocity, let spring = animation.base as? SpringAnimation {
            run.context.state[SpringAnimation.Key<V>.self] = SpringAnimation.State(value: .zero, velocity: velocity, time: 0, start: 0, reach: 0)
            _ = spring
        }
        runs.append(run)
    }
    /// Is there at once.
    mutating func jump(to new: V) {
        target = new
        stop()
    }
    mutating func stop() {
        for run in runs { run.waits.forEach { $0.completion.end() } }
        runs = []
    }

    mutating func value(at now: Double) -> V {
        var value = target
        for index in runs.indices.reversed() {
            let done = runs[index].animation.animate(value: runs[index].change, time: now - runs[index].start, context: &runs[index].context)
            value += (done ?? runs[index].change) - runs[index].change
            let isDone = runs[index].context.isLogicallyComplete
            let over = runs[index].waits.filter { done == nil || ($0.completion.criteria != .removed && ($0.until.map { $0 <= now } ?? isDone)) }
            runs[index].waits.removeAll { wait in over.contains { $0.completion === wait.completion } }
            if done == nil { runs.remove(at: index) }
            over.forEach { $0.completion.end() }
        }
        return value
    }
}

/// Something that moves from frame to frame.
@MainActor protocol FrameFollower: AnyObject {
    /// Told the time of a frame. Returns whether it goes on.
    func frame(at time: Double) -> Bool
    /// Whether it comes to an end by itself.
    var isEndless: Bool { get }
}

/// The time that all of a window moves by. Everything that starts in one update starts at the same moment.
@MainActor final class MotionClock {
    private let now: () -> Double
    private let requestUpdate: () -> Void
    private(set) var time: Double
    private var followers: [(id: ObjectIdentifier, follower: any FrameFollower)] = []
    private var waits: [(until: Double, id: ObjectIdentifier, isEndless: Bool, action: () -> Void)] = []
    private var sleep: (until: Double, task: Task<Void, Never>)?

    init(now: @escaping () -> Double, requestUpdate: @escaping () -> Void) {
        self.now = now
        self.requestUpdate = requestUpdate
        time = now()
    }

    func follow(_ follower: any FrameFollower) {
        guard !followers.contains(where: { $0.id == ObjectIdentifier(follower) }) else { return }
        followers.append((ObjectIdentifier(follower), follower))
        requestUpdate()
    }
    func leave(_ follower: AnyObject) {
        followers.removeAll { $0.id == ObjectIdentifier(follower) }
        waits.removeAll { $0.id == ObjectIdentifier(follower) }
    }
    /// Calls once at a time that may be far away. One owner has one such call. An endless one is followed by others for ever.
    func call(_ owner: AnyObject, at time: Double, isEndless: Bool = false, _ action: @escaping () -> Void) {
        waits.removeAll { $0.id == ObjectIdentifier(owner) }
        waits.append((time, ObjectIdentifier(owner), isEndless, action))
    }
    /// Whether something is on its way that will arrive.
    var isMoving: Bool { followers.contains { !$0.follower.isEndless } || waits.contains { !$0.isEndless } }

    /// Looks at the time, for what happens between two frames and counts from then. Nothing moves by it.
    func look() { time = max(now(), time) }
    func tick() {
        look()
        for entry in followers where followers.contains(where: { $0.id == entry.id }) && !entry.follower.frame(at: time) { followers.removeAll { $0.id == entry.id } }
        let due = waits.filter { $0.until <= time }
        waits.removeAll { $0.until <= time }
        due.sorted { $0.until < $1.until }.forEach { $0.action() }
    }
    /// Asks for the next frame, or for one when something is due.
    func plan() {
        if !followers.isEmpty { return requestUpdate() }
        guard let next = waits.map(\.until).min() else { return }
        if next - time < 0.05 { return requestUpdate() }
        if let sleep, sleep.until <= next, sleep.until > time { return }
        sleep?.task.cancel()
        sleep = (next, Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(min(next - (self?.now() ?? next), 86400).magnitude * 1e9))
            guard !Task.isCancelled else { return }
            self?.sleep = nil
            self?.requestUpdate()
        })
    }
}

// MARK: Views that are animated by their data

/// What brings the data of a view, or of the modifier or shape in it, to a new value over time.
@MainActor class ViewMotion<V: View>: FrameFollower {
    var isEndless: Bool { false }
    /// The view that was given last, without what is animated in it.
    fileprivate(set) var wanted: V?
    func frame(at time: Double) -> Bool { false }
    func take(_ view: inout V, after old: V, _ node: _TypedNode<V>) {}
    func stop() {}

    static func make(_ graph: ViewGraph) -> ViewMotion<V>? {
        func data<A: Animatable>(_: A.Type) -> Bool { A.AnimatableData.self != EmptyAnimatableData.self }
        if let type = V.self as? any Animatable.Type, data(type) {
            let itself: AnyKeyPath = \V.self
            func open<A: Animatable>(_: A.Type) -> ViewMotion<V>? { PartMotion<V, A>(graph, itself as! WritableKeyPath<V, A>) }
            return open(type)
        }
        return (V.self as? any AnimatedPartView.Type)?.makeMotion(graph) as? ViewMotion<V>
    }
}
/// A view that is animated by something in it.
@MainActor protocol AnimatedPartView: View { static func makeMotion(_ graph: ViewGraph) -> AnyObject? }
extension ModifiedContent: AnimatedPartView where Content: View, Modifier: ViewModifier {
    static func makeMotion(_ graph: ViewGraph) -> AnyObject? {
        let part: AnyKeyPath = \Self.modifier
        func open<A: Animatable>(_: A.Type) -> AnyObject? {
            A.AnimatableData.self == EmptyAnimatableData.self ? nil : PartMotion<Self, A>(graph, part as! WritableKeyPath<Self, A>)
        }
        return (Modifier.self as? any Animatable.Type).flatMap { open($0) }
    }
}
extension _ShapeView: AnimatedPartView {
    static func makeMotion(_ graph: ViewGraph) -> AnyObject? { Content.AnimatableData.self == EmptyAnimatableData.self ? nil : PartMotion(graph, \Self.shape) }
}
/// A view with changes of its data that the engine can move by itself, as attributes of an element.
protocol MovedByAttributes { func isMovedByAttributes(from old: Self) -> Bool }
extension MovedByAttributes { fileprivate func isMoved(from old: Any) -> Bool { (old as? Self).map(isMovedByAttributes) ?? false } }

@MainActor final class PartMotion<V: View, Part: Animatable>: ViewMotion<V> {
    private unowned let graph: ViewGraph
    private let part: WritableKeyPath<V, Part>
    private weak var node: _TypedNode<V>?
    private var motion: Motion<Part.AnimatableData>?
    init(_ graph: ViewGraph, _ part: WritableKeyPath<V, Part>) {
        self.graph = graph
        self.part = part
    }
    override var isEndless: Bool { motion?.isEndless ?? false }

    override func take(_ view: inout V, after old: V, _ node: _TypedNode<V>) {
        let data = view[keyPath: part].animatableData
        let last = motion?.target ?? old[keyPath: part].animatableData
        if motion != nil { wanted = view }
        guard data != last else {
            if motion != nil { view[keyPath: part].animatableData = motion!.value(at: graph.clock.time) }
            return
        }
        let transaction = graph.transaction(for: node)
        guard let animation = transaction.animation, motion != nil || (view as? any MovedByAttributes)?.isMoved(from: old) != true else {
            stop()
            return
        }
        self.node = node
        wanted = view
        var motion = self.motion ?? Motion(last)
        motion.move(to: data, transaction, animation, node.environment, at: graph.clock.time)
        view[keyPath: part].animatableData = motion.value(at: graph.clock.time)
        self.motion = motion
        graph.clock.follow(self)
    }
    override func frame(at time: Double) -> Bool {
        guard motion != nil, let node, node.isMounted, var view = wanted else { return false }
        let data = motion!.value(at: time), goesOn = motion!.isMoving
        if goesOn { view[keyPath: part].animatableData = data } else { (motion, wanted) = (nil, nil) }
        node.show(view)
        return goesOn
    }
    override func stop() {
        motion?.stop()
        (motion, wanted) = (nil, nil)
        graph.clock.leave(self)
    }
}
