// Apple's own Combine has it on Apple's systems.
#if !canImport(Darwin)
import Dispatch
import OpenCombine

/// As Combine has it. OpenCombine's own goes by another name beside Apple's, and counts in `Int`, which holds two seconds of
/// nanoseconds in a Wasm module.
extension DispatchQueue: Scheduler {
    public struct SchedulerTimeType: Strideable, Hashable, Sendable {
        public var dispatchTime: DispatchTime
        public init(_ time: DispatchTime) { dispatchTime = time }
        public func hash(into hasher: inout Hasher) { hasher.combine(dispatchTime.rawValue) }
        public func distance(to other: Self) -> Stride { Stride(nanoseconds: Int64(bitPattern: other.dispatchTime.rawValue &- dispatchTime.rawValue)) }
        public func advanced(by stride: Stride) -> Self {
            guard dispatchTime != .distantFuture, stride.magnitude != .max else { return Self(.distantFuture) }
            let (time, passes) = dispatchTime.rawValue.addingReportingOverflow(UInt64(bitPattern: stride.magnitude))
            return Self(stride.magnitude >= 0 && passes ? .distantFuture : DispatchTime(uptimeNanoseconds: time))
        }

        /// `magnitude` is in nanoseconds.
        public struct Stride: SchedulerTimeIntervalConvertible, Comparable, SignedNumeric, ExpressibleByFloatLiteral, Hashable, Sendable {
            public var magnitude: Int64
            init(nanoseconds: Int64) { magnitude = nanoseconds }
            public init(_ interval: DispatchTimeInterval) {
                switch interval {
                case let .seconds(count): self = .seconds(count)
                case let .milliseconds(count): self = .milliseconds(count)
                case let .microseconds(count): self = .microseconds(count)
                case let .nanoseconds(count): self = .nanoseconds(count)
                case .never: magnitude = .max
                }
            }
            public var timeInterval: DispatchTimeInterval {
                if magnitude == .max { return .never }
                return Int(exactly: magnitude).map(DispatchTimeInterval.nanoseconds) ?? .milliseconds(Int(clamping: magnitude / 1_000_000))
            }
            public init(floatLiteral value: Double) { self = .seconds(value) }
            public init(integerLiteral value: Int) { self = .seconds(value) }
            public init?<Source: BinaryInteger>(exactly source: Source) {
                guard let value = Int(exactly: source) else { return nil }
                self = .seconds(value)
            }
            public static func < (a: Self, b: Self) -> Bool { a.magnitude < b.magnitude }
            public static func + (a: Self, b: Self) -> Self { Self(nanoseconds: a.magnitude + b.magnitude) }
            public static func - (a: Self, b: Self) -> Self { Self(nanoseconds: a.magnitude - b.magnitude) }
            public static func * (a: Self, b: Self) -> Self { Self(nanoseconds: a.magnitude * b.magnitude) }
            public static func += (a: inout Self, b: Self) { a = a + b }
            public static func -= (a: inout Self, b: Self) { a = a - b }
            public static func *= (a: inout Self, b: Self) { a = a * b }
            private static func times(_ count: Int, _ unit: Int64) -> Self {
                let (product, overflows) = Int64(count).multipliedReportingOverflow(by: unit)
                return Self(nanoseconds: overflows ? (count < 0 ? .min : .max) : product)
            }
            public static func seconds(_ value: Double) -> Self { Self(nanoseconds: value >= 9e9 ? .max : value <= -9e9 ? .min : Int64(value * 1e9)) }
            public static func seconds(_ value: Int) -> Self { times(value, 1_000_000_000) }
            public static func milliseconds(_ value: Int) -> Self { times(value, 1_000_000) }
            public static func microseconds(_ value: Int) -> Self { times(value, 1_000) }
            public static func nanoseconds(_ value: Int) -> Self { times(value, 1) }
        }
    }
    public struct SchedulerOptions {
        public var qos: DispatchQoS, flags: DispatchWorkItemFlags, group: DispatchGroup?
        public init(qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [], group: DispatchGroup? = nil) {
            (self.qos, self.flags, self.group) = (qos, flags, group)
        }
    }

    public var now: SchedulerTimeType { SchedulerTimeType(.now()) }
    public var minimumTolerance: SchedulerTimeType.Stride { .nanoseconds(0) }
    public func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void) {
        async(group: options?.group, qos: options?.qos ?? .unspecified, flags: options?.flags ?? [], execute: action)
    }
    public func schedule(after date: SchedulerTimeType, tolerance: SchedulerTimeType.Stride, options: SchedulerOptions?, _ action: @escaping () -> Void) {
        asyncAfter(deadline: date.dispatchTime, qos: options?.qos ?? .unspecified, flags: options?.flags ?? [], execute: action)
    }
    public func schedule(after date: SchedulerTimeType, interval: SchedulerTimeType.Stride, tolerance: SchedulerTimeType.Stride,
                         options: SchedulerOptions?, _ action: @escaping () -> Void) -> any Cancellable {
        let timer = DispatchSource.makeTimerSource(queue: self)
        timer.setEventHandler(handler: action)
        timer.schedule(deadline: date.dispatchTime, repeating: interval.timeInterval)
        timer.resume()
        return AnyCancellable { timer.cancel() }
    }
}
#endif
