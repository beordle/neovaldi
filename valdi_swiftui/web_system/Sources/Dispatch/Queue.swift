// Dispatch on the one thread that a Wasm module has. What a queue is given runs there in a turn of its own, in the order
// it came in: that is what a serial queue promises, and all that a concurrent one can do here. Who waits for a queue (`sync`)
// has what came before run there and then. Nothing else can wait for what is still to run, since that would never get its turn: such
// a wait stops the app with a word on why.

public struct DispatchQoS: Equatable, Sendable {
    public enum QoSClass: Sendable { case background, utility, `default`, userInitiated, userInteractive, unspecified }
    public let qosClass: QoSClass, relativePriority: Int
    public init(qosClass: QoSClass, relativePriority: Int) { (self.qosClass, self.relativePriority) = (qosClass, relativePriority) }
    public static let background = DispatchQoS(qosClass: .background, relativePriority: 0)
    public static let utility = DispatchQoS(qosClass: .utility, relativePriority: 0)
    public static let `default` = DispatchQoS(qosClass: .default, relativePriority: 0)
    public static let userInitiated = DispatchQoS(qosClass: .userInitiated, relativePriority: 0)
    public static let userInteractive = DispatchQoS(qosClass: .userInteractive, relativePriority: 0)
    public static let unspecified = DispatchQoS(qosClass: .unspecified, relativePriority: 0)
}

public struct DispatchWorkItemFlags: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let barrier = DispatchWorkItemFlags(rawValue: 1)
    public static let detached = DispatchWorkItemFlags(rawValue: 2)
    public static let assignCurrentContext = DispatchWorkItemFlags(rawValue: 4)
    public static let noQoS = DispatchWorkItemFlags(rawValue: 8)
    public static let inheritQoS = DispatchWorkItemFlags(rawValue: 16)
    public static let enforceQoS = DispatchWorkItemFlags(rawValue: 32)
}

public enum DispatchTimeoutResult: Sendable { case success, timedOut }

open class DispatchObject {
    init() {}
    open func resume() {}
    open func suspend() {}
    open func activate() {}
}

public final class DispatchSpecificKey<T> { public init() {} }

public class DispatchWorkItem: @unchecked Sendable {
    private let work: () -> Void
    private var waiting: [() -> Void] = []
    private var isDone = false
    public private(set) var isCancelled = false
    let isBarrier: Bool
    public init(qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [], block: @escaping () -> Void) { (work, isBarrier) = (block, flags.contains(.barrier)) }
    public func perform() {
        guard !isCancelled else { return finish() }
        work()
        finish()
    }
    private func finish() {
        isDone = true
        let waiting = waiting
        self.waiting = []
        waiting.forEach { $0() }
    }
    public func cancel() { isCancelled = true }
    public func notify(qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [], queue: DispatchQueue, execute: @escaping () -> Void) {
        if isDone { queue.async(execute: execute) } else { waiting.append { queue.async(execute: execute) } }
    }
    public func wait() { precondition(isDone, "A wait for work that has yet to run never ends on one thread") }
}

public class DispatchQueue: DispatchObject, @unchecked Sendable {
    public struct Attributes: OptionSet, Sendable {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }
        public static let concurrent = Attributes(rawValue: 1)
        public static let initiallyInactive = Attributes(rawValue: 2)
    }
    public enum AutoreleaseFrequency: Sendable { case inherit, workItem, never }
    public enum GlobalQueuePriority: Sendable { case high, `default`, low, background }

    public static let main = DispatchQueue(label: "com.apple.main-thread")
    private static let shared = DispatchQueue(label: "global", attributes: .concurrent)
    public class func global(qos: DispatchQoS.QoSClass = .default) -> DispatchQueue { shared }
    nonisolated(unsafe) private static var current = main

    public let label: String, qos: DispatchQoS
    private let target: DispatchQueue?
    private let isConcurrent: Bool
    private var specifics: [ObjectIdentifier: Any] = [:]
    /// What it was given and has not begun, and how many of `Turns` are its own. Those that found their work done already are more.
    private var line = Line<(work: () -> Void, isBarrier: Bool)>(), turns = 0
    private var suspensions: Int, isBusy = false

    public init(label: String, qos: DispatchQoS = .unspecified, attributes: Attributes = [],
                autoreleaseFrequency: AutoreleaseFrequency = .inherit, target: DispatchQueue? = nil) {
        (self.label, self.qos, self.target) = (label, qos, target)
        suspensions = attributes.contains(.initiallyInactive) ? 1 : 0
        isConcurrent = attributes.contains(.concurrent)
    }

    override public func suspend() { suspensions += 1 }
    override public func resume() {
        suspensions -= 1
        guard suspensions == 0 else { return }
        while turns < line.count { takeTurn() }
    }
    override public func activate() { if suspensions > 0 { resume() } }

    private func run<T>(_ work: () throws -> T) rethrows -> T {
        let before = (Self.current, isBusy)
        (Self.current, isBusy) = (self, true)
        defer { (Self.current, isBusy) = before }
        return try work()
    }
    private func submit(isBarrier: Bool = false, _ work: @escaping () -> Void) {
        line.append((work, isBarrier && self !== Self.shared))
        if suspensions == 0 { takeTurn() }
    }
    private func takeTurn() {
        turns += 1
        Turns.waiting.append(self)
        Task { @MainActor in Turns.waiting.next().turn() }
    }
    private func turn() {
        let isDone = turns > line.count
        turns -= 1
        if !isDone, suspensions == 0 { run(line.next().work) }
    }
    /// Runs what came before work that is waited for, and then that. A concurrent queue only promises that of a barrier, and one of the
    /// system's not even then. Work that waits for its own queue would wait forever on a device, and runs at once here.
    private func wait<T>(isBarrier: Bool = false, for work: () throws -> T) rethrows -> T {
        precondition(suspensions == 0, "A wait for the queue \(label), which is suspended, never ends on one thread")
        if !isBusy, !isCurrent() {
            for _ in 0..<(isConcurrent && (!isBarrier || self === Self.shared) ? (line.lastIndex { $0.isBarrier }.map { $0 + 1 } ?? 0) : line.count) { run(line.next().work) }
        }
        return try run(work)
    }

    public func async(group: DispatchGroup? = nil, qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [],
                      execute work: @escaping () -> Void) {
        group?.enter()
        submit(isBarrier: flags.contains(.barrier)) { work(); group?.leave() }
    }
    public func async(execute item: DispatchWorkItem) { submit(isBarrier: item.isBarrier, item.perform) }
    public func async(group: DispatchGroup, execute item: DispatchWorkItem) { async(group: group) { item.perform() } }

    public func asyncAfter(deadline: DispatchTime, qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [],
                           execute work: @escaping () -> Void) {
        guard deadline != .distantFuture else { return }
        let work = Unchecked(work), now = DispatchTime.now()
        Task { @MainActor in
            if deadline > now { try? await Task.sleep(nanoseconds: deadline.rawValue - now.rawValue) }
            self.async(flags: flags, execute: work.value)
        }
    }
    public func asyncAfter(wallDeadline: DispatchWallTime, qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [],
                           execute work: @escaping () -> Void) { asyncAfter(deadline: wallDeadline.uptime, execute: work) }
    public func asyncAfter(deadline: DispatchTime, execute item: DispatchWorkItem) { asyncAfter(deadline: deadline, flags: item.isBarrier ? .barrier : []) { item.perform() } }
    public func asyncAfter(wallDeadline: DispatchWallTime, execute item: DispatchWorkItem) { asyncAfter(deadline: wallDeadline.uptime, execute: item) }

    /// What the queue was given before runs first, here and now, for there is no other thread to do it.
    public func sync<T>(execute work: () throws -> T) rethrows -> T { try wait(for: work) }
    public func sync<T>(flags: DispatchWorkItemFlags, execute work: () throws -> T) rethrows -> T { try wait(isBarrier: flags.contains(.barrier), for: work) }
    public func sync(execute item: DispatchWorkItem) { wait(isBarrier: item.isBarrier, for: item.perform) }

    public class func concurrentPerform(iterations: Int, execute work: (Int) -> Void) { for i in 0..<iterations { work(i) } }

    public func setSpecific<T>(key: DispatchSpecificKey<T>, value: T?) { specifics[ObjectIdentifier(key)] = value }
    public func getSpecific<T>(key: DispatchSpecificKey<T>) -> T? { (specifics[ObjectIdentifier(key)] as? T) ?? target?.getSpecific(key: key) }
    public class func getSpecific<T>(key: DispatchSpecificKey<T>) -> T? { current.getSpecific(key: key) }
    func isCurrent() -> Bool {
        var queue = Optional(Self.current)
        while let there = queue { if there === self { return true }; queue = there.target }
        return false
    }
}

/// The order that queues were given work in. Tasks need not run in the order that they were made, so each takes whatever is first here.
private enum Turns { nonisolated(unsafe) static var waiting = Line<DispatchQueue>() }

/// First come, first served.
private struct Line<Element> {
    private var all: [Element?] = [], done = 0
    var count: Int { all.count - done }
    mutating func append(_ element: Element) { all.append(element) }
    /// There must be one.
    mutating func next() -> Element {
        defer {
            all[done] = nil
            done += 1
            // Now and then, so that a long line costs no more for each.
            if done == all.count || done > 500 { all.removeFirst(done); done = 0 }
        }
        return all[done]!
    }
    func lastIndex(where fits: (Element) -> Bool) -> Int? { all.lastIndex { $0.map(fits) == true }.map { $0 - done } }
}

/// There is one thread, which nothing is sent away from.
struct Unchecked<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

public enum DispatchPredicate { case onQueue(DispatchQueue), onQueueAsBarrier(DispatchQueue), notOnQueue(DispatchQueue) }
public func dispatchPrecondition(condition: @autoclosure () -> DispatchPredicate) {
    switch condition() {
    case let .onQueue(queue), let .onQueueAsBarrier(queue): precondition(queue.isCurrent(), "Not on the queue \(queue.label)")
    case let .notOnQueue(queue): precondition(!queue.isCurrent(), "On the queue \(queue.label)")
    }
}

public class DispatchGroup: DispatchObject, @unchecked Sendable {
    private var inside = 0
    private var waiting: [() -> Void] = []
    override public init() {}
    public func enter() { inside += 1 }
    public func leave() {
        inside -= 1
        precondition(inside >= 0, "Left more often than entered")
        guard inside == 0 else { return }
        let waiting = waiting
        self.waiting = []
        waiting.forEach { $0() }
    }
    public func notify(qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [], queue: DispatchQueue, execute work: @escaping () -> Void) {
        if inside == 0 { queue.async(execute: work) } else { waiting.append { queue.async(execute: work) } }
    }
    public func notify(queue: DispatchQueue, work: DispatchWorkItem) { notify(queue: queue) { work.perform() } }
    public func wait() { precondition(inside == 0, "A wait for work that has yet to run never ends on one thread") }
    public func wait(timeout: DispatchTime) -> DispatchTimeoutResult { inside == 0 ? .success : .timedOut }
}

public class DispatchSemaphore: DispatchObject, @unchecked Sendable {
    private var value: Int
    public init(value: Int) { self.value = value }
    @discardableResult public func signal() -> Int { value += 1; return 0 }
    public func wait() { precondition(wait(timeout: .now()) == .success, "A wait for a signal that has yet to come never ends on one thread") }
    public func wait(timeout: DispatchTime) -> DispatchTimeoutResult {
        guard value > 0 else { return .timedOut }
        value -= 1
        return .success
    }
}
