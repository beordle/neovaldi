internal import CWebSystem
import WASILibc

public typealias dispatch_time_t = UInt64

public enum DispatchTimeInterval: Equatable, Sendable {
    case seconds(Int), milliseconds(Int), microseconds(Int), nanoseconds(Int), never

    /// Nothing for `never`.
    var inNanoseconds: Int64? {
        func times(_ count: Int, _ unit: Int64) -> Int64 {
            let (product, overflows) = Int64(count).multipliedReportingOverflow(by: unit)
            return overflows ? (count < 0 ? .min : .max) : product
        }
        switch self {
        case let .seconds(count): return times(count, 1_000_000_000)
        case let .milliseconds(count): return times(count, 1_000_000)
        case let .microseconds(count): return times(count, 1_000)
        case let .nanoseconds(count): return Int64(count)
        case .never: return nil
        }
    }

    public static func == (a: Self, b: Self) -> Bool { a.inNanoseconds == b.inNanoseconds }
}

/// A time later or earlier by an interval, within what a time can say.
private func moved(_ time: UInt64, by interval: DispatchTimeInterval) -> UInt64 {
    guard time != .max, let by = interval.inNanoseconds else { return .max }
    return by < 0 ? (time > by.magnitude ? time - by.magnitude : 1) : time.addingReportingOverflow(by.magnitude).overflow ? .max : time + by.magnitude
}
private func interval(_ seconds: Double) -> Int64 { seconds >= 9e9 ? .max : seconds <= -9e9 ? .min : Int64(seconds * 1e9) }
private func moved(_ time: UInt64, by seconds: Double) -> UInt64 {
    let by = interval(seconds)
    guard time != .max, by != .max else { return .max }
    return by < 0 ? (time > by.magnitude ? time - by.magnitude : 1) : time + by.magnitude
}

public struct DispatchTime: Comparable, Hashable, Sendable {
    public let rawValue: dispatch_time_t
    init(rawValue: UInt64) { self.rawValue = rawValue }
    public init(uptimeNanoseconds: UInt64) { rawValue = uptimeNanoseconds }
    public var uptimeNanoseconds: UInt64 { rawValue }
    public static func now() -> DispatchTime { DispatchTime(rawValue: web_system_uptime()) }
    public static let distantFuture = DispatchTime(rawValue: .max)
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public static func + (time: Self, interval: DispatchTimeInterval) -> Self { Self(rawValue: moved(time.rawValue, by: interval)) }
    public static func + (time: Self, seconds: Double) -> Self { Self(rawValue: moved(time.rawValue, by: seconds)) }
    public static func - (time: Self, seconds: Double) -> Self { Self(rawValue: moved(time.rawValue, by: -seconds)) }
    /// In the smallest unit that this machine's `Int` can count it in.
    public func distance(to other: Self) -> DispatchTimeInterval {
        if other == .distantFuture { return .never }
        let distance = Int64(bitPattern: other.rawValue &- rawValue)
        if let exact = Int(exactly: distance) { return .nanoseconds(exact) }
        if let exact = Int(exactly: distance / 1_000) { return .microseconds(exact) }
        return Int(exactly: distance / 1_000_000).map(DispatchTimeInterval.milliseconds) ?? .seconds(Int(distance / 1_000_000_000))
    }
}

public struct DispatchWallTime: Comparable, Hashable, Sendable {
    public let rawValue: dispatch_time_t
    init(rawValue: UInt64) { self.rawValue = rawValue }
    public init(timespec: timespec) { rawValue = UInt64(timespec.tv_sec) * 1_000_000_000 + UInt64(timespec.tv_nsec) }
    public static func now() -> DispatchWallTime { DispatchWallTime(rawValue: web_system_wall_time()) }
    public static let distantFuture = DispatchWallTime(rawValue: .max)
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public static func + (time: Self, interval: DispatchTimeInterval) -> Self { Self(rawValue: moved(time.rawValue, by: interval)) }
    public static func + (time: Self, seconds: Double) -> Self { Self(rawValue: moved(time.rawValue, by: seconds)) }
    var uptime: DispatchTime {
        guard rawValue != .max else { return .distantFuture }
        let now = Self.now().rawValue
        return DispatchTime(rawValue: rawValue > now ? DispatchTime.now().rawValue + (rawValue - now) : 1)
    }
}
