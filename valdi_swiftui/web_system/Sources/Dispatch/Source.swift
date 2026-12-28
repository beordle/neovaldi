public protocol DispatchSourceProtocol: AnyObject {
    typealias DispatchSourceHandler = () -> Void
    func setEventHandler(qos: DispatchQoS, flags: DispatchWorkItemFlags, handler: DispatchSourceHandler?)
    func setCancelHandler(qos: DispatchQoS, flags: DispatchWorkItemFlags, handler: DispatchSourceHandler?)
    func resume()
    func suspend()
    func activate()
    func cancel()
    var isCancelled: Bool { get }
}
extension DispatchSourceProtocol {
    public func setEventHandler(handler: DispatchSourceHandler?) { setEventHandler(qos: .unspecified, flags: [], handler: handler) }
    public func setCancelHandler(handler: DispatchSourceHandler?) { setCancelHandler(qos: .unspecified, flags: [], handler: handler) }
    public func setEventHandler(handler: DispatchWorkItem) { setEventHandler { handler.perform() } }
}
public protocol DispatchSourceTimer: DispatchSourceProtocol {
    func schedule(deadline: DispatchTime, repeating interval: DispatchTimeInterval, leeway: DispatchTimeInterval)
}
extension DispatchSourceTimer {
    public func schedule(deadline: DispatchTime, repeating interval: DispatchTimeInterval = .never) { schedule(deadline: deadline, repeating: interval, leeway: .nanoseconds(0)) }
    public func schedule(deadline: DispatchTime, leeway: DispatchTimeInterval) { schedule(deadline: deadline, repeating: .never, leeway: leeway) }
    public func schedule(deadline: DispatchTime, repeating interval: Double, leeway: DispatchTimeInterval = .nanoseconds(0)) {
        schedule(deadline: deadline, repeating: interval.isFinite ? .microseconds(Int(interval * 1e6)) : .never, leeway: leeway)
    }
}

/// Timers. A page has no files or processes to watch.
public class DispatchSource: DispatchObject, DispatchSourceTimer {
    public struct TimerFlags: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let strict = TimerFlags(rawValue: 1)
    }
    private let queue: DispatchQueue
    private var onEvent, onCancel: DispatchSourceHandler?
    private var next: DispatchTime?, every: DispatchTimeInterval = .never
    private var suspensions = 1
    /// Which arrangement a wake-up belongs to: it comes for nothing once the timer was given another.
    private var arrangement = 0
    public private(set) var isCancelled = false

    private init(_ queue: DispatchQueue) { self.queue = queue }
    public class func makeTimerSource(flags: TimerFlags = [], queue: DispatchQueue? = nil) -> any DispatchSourceTimer { DispatchSource(queue ?? .global()) }

    public func setEventHandler(qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [], handler: DispatchSourceHandler?) { onEvent = handler }
    public func setCancelHandler(qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [], handler: DispatchSourceHandler?) { onCancel = handler }
    public func schedule(deadline: DispatchTime, repeating interval: DispatchTimeInterval, leeway: DispatchTimeInterval) {
        (next, every) = (deadline, interval)
        arm()
    }
    override public func suspend() { suspensions += 1; arrangement += 1 }
    override public func resume() { suspensions -= 1; arm() }
    override public func activate() { if suspensions > 0 { suspensions = 0; arm() } }
    public func cancel() {
        guard !isCancelled else { return }
        isCancelled = true
        arrangement += 1
        onEvent = nil
        if let onCancel { queue.async(execute: onCancel) }
        onCancel = nil
    }
    private func arm() {
        arrangement += 1
        guard suspensions <= 0, !isCancelled, let next else { return }
        let arrangement = arrangement
        // As with the system's, a timer that nobody holds is gone.
        queue.asyncAfter(deadline: next) { [weak self] in if let self, self.arrangement == arrangement { self.fire() } }
    }
    private func fire() {
        let now = DispatchTime.now()
        if let step = every.inNanoseconds, step > 0, let due = next {
            // Those that it missed come as one.
            let missed = now > due ? (now.rawValue - due.rawValue) / UInt64(step) : 0
            next = DispatchTime(rawValue: due.rawValue + (missed + 1) * UInt64(step))
        } else {
            next = nil
        }
        onEvent?()
        arm()
    }
}
