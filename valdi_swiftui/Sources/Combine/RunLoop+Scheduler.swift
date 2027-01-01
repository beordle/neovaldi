// OpenCombine's own is only on systems that have all of Foundation.
#if os(WASI)
import Foundation
import OpenCombine
import RunLoops

extension RunLoop: @retroactive Scheduler {
    public struct SchedulerTimeType: Strideable, Codable, Hashable, Sendable {
        public var date: Date
        public init(_ date: Date) { self.date = date }
        public func distance(to other: Self) -> Stride { Stride(other.date.timeIntervalSince(date)) }
        public func advanced(by stride: Stride) -> Self { Self(date + stride.magnitude) }

        public struct Stride: SchedulerTimeIntervalConvertible, Comparable, SignedNumeric, ExpressibleByFloatLiteral, Codable, Sendable {
            public var magnitude: TimeInterval
            public var timeInterval: TimeInterval { magnitude }
            public init(_ interval: TimeInterval) { magnitude = interval }
            public init(floatLiteral value: TimeInterval) { magnitude = value }
            public init(integerLiteral value: TimeInterval) { magnitude = value }
            public init?<Source: BinaryInteger>(exactly source: Source) {
                guard let value = TimeInterval(exactly: source) else { return nil }
                magnitude = value
            }
            public static func < (a: Self, b: Self) -> Bool { a.magnitude < b.magnitude }
            public static func + (a: Self, b: Self) -> Self { Self(a.magnitude + b.magnitude) }
            public static func - (a: Self, b: Self) -> Self { Self(a.magnitude - b.magnitude) }
            public static func * (a: Self, b: Self) -> Self { Self(a.magnitude * b.magnitude) }
            public static func += (a: inout Self, b: Self) { a = a + b }
            public static func -= (a: inout Self, b: Self) { a = a - b }
            public static func *= (a: inout Self, b: Self) { a = a * b }
            public static func seconds(_ value: Int) -> Self { Self(Double(value)) }
            public static func seconds(_ value: Double) -> Self { Self(value) }
            public static func milliseconds(_ value: Int) -> Self { Self(Double(value) / 1e3) }
            public static func microseconds(_ value: Int) -> Self { Self(Double(value) / 1e6) }
            public static func nanoseconds(_ value: Int) -> Self { Self(Double(value) / 1e9) }
        }
    }
    public struct SchedulerOptions {}

    public var now: SchedulerTimeType { SchedulerTimeType(Date()) }
    public var minimumTolerance: SchedulerTimeType.Stride { 0 }
    public func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void) {
        schedule(after: now, tolerance: minimumTolerance, options: options, action)
    }
    public func schedule(after date: SchedulerTimeType, tolerance: SchedulerTimeType.Stride, options: SchedulerOptions?, _ action: @escaping () -> Void) {
        _ = schedule(Timer(fire: date.date, interval: 0, repeats: false) { [action = Action(run: action)] _ in action.run() }, tolerance)
    }
    public func schedule(after date: SchedulerTimeType, interval: SchedulerTimeType.Stride, tolerance: SchedulerTimeType.Stride,
                         options: SchedulerOptions?, _ action: @escaping () -> Void) -> any Cancellable {
        schedule(Timer(fire: date.date, interval: interval.timeInterval, repeats: true) { [action = Action(run: action)] _ in action.run() }, tolerance)
    }
    private func schedule(_ timer: Timer, _ tolerance: SchedulerTimeType.Stride) -> any Cancellable {
        timer.tolerance = tolerance.timeInterval
        add(timer, forMode: .default)
        return AnyCancellable { timer.invalidate() }
    }
    /// It runs on the one thread that there is.
    private struct Action: @unchecked Sendable { let run: () -> Void }
}

extension Timer {
    /// Emits the date again and again, once it is connected.
    public final class TimerPublisher: ConnectablePublisher {
        public typealias Output = Date
        public typealias Failure = Never
        public let interval: TimeInterval, tolerance: TimeInterval?, runLoop: RunLoop, mode: RunLoop.Mode, options: RunLoop.SchedulerOptions?
        private let dates = PassthroughSubject<Date, Never>()

        public init(interval: TimeInterval, tolerance: TimeInterval? = nil, runLoop: RunLoop, mode: RunLoop.Mode, options: RunLoop.SchedulerOptions? = nil) {
            (self.interval, self.tolerance, self.runLoop, self.mode, self.options) = (interval, tolerance, runLoop, mode, options)
        }
        public func receive<S: Subscriber>(subscriber: S) where S.Input == Date, S.Failure == Never { dates.receive(subscriber: subscriber) }
        public func connect() -> any Cancellable {
            nonisolated(unsafe) let dates = dates
            let timer = Timer(fire: Date(timeIntervalSinceNow: interval), interval: interval, repeats: true) { _ in dates.send(Date()) }
            timer.tolerance = tolerance ?? 0
            runLoop.add(timer, forMode: mode)
            return AnyCancellable { timer.invalidate() }
        }
    }
    public static func publish(every interval: TimeInterval, tolerance: TimeInterval? = nil, on runLoop: RunLoop, in mode: RunLoop.Mode,
                               options: RunLoop.SchedulerOptions? = nil) -> TimerPublisher {
        TimerPublisher(interval: interval, tolerance: tolerance, runLoop: runLoop, mode: mode, options: options)
    }
}
#endif
