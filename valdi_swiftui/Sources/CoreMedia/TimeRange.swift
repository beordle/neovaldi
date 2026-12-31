import Foundation

/// A stretch of time, without its end.
public struct CMTimeRange: Hashable, Sendable {
    public var start: CMTime
    public var duration: CMTime
    public init() { self = .invalid }
    public init(start: CMTime, duration: CMTime) { (self.start, self.duration) = (start, duration) }
    public init(start: CMTime, end: CMTime) { self.init(start: start, duration: end - start) }
    public static let zero = CMTimeRange(start: .zero, duration: .zero), invalid = CMTimeRange(start: .invalid, duration: .invalid)

    public var end: CMTime { start + duration }
    public var isValid: Bool { start.isValid && duration.isValid && duration.epoch == 0 && duration >= .zero }
    public var isIndefinite: Bool { isValid && (start.isIndefinite || duration.isIndefinite) }
    public var isEmpty: Bool { isValid && duration == .zero }
    public func containsTime(_ time: CMTime) -> Bool { isValid && time.isValid && start <= time && time < end }
    /// One with nothing in it has only itself.
    public func containsTimeRange(_ range: CMTimeRange) -> Bool { isValid && range.isValid && (isEmpty ? self == range : start <= range.start && range.end <= end && range.start < end) }
    public func intersection(_ otherRange: CMTimeRange) -> CMTimeRange {
        guard isValid, otherRange.isValid else { return .invalid }
        let from = max(start, otherRange.start), to = min(end, otherRange.end)
        return from < to ? CMTimeRange(start: from, end: to) : .zero
    }
    /// And what is between the two.
    public func union(_ otherRange: CMTimeRange) -> CMTimeRange {
        guard isValid, otherRange.isValid else { return .invalid }
        if isEmpty || otherRange.isEmpty { return isEmpty ? otherRange : self }
        return CMTimeRange(start: min(start, otherRange.start), end: max(end, otherRange.end))
    }
}
public func CMTimeRangeMake(start: CMTime, duration: CMTime) -> CMTimeRange { CMTimeRange(start: start, duration: duration) }
public func CMTimeRangeFromTimeToTime(start: CMTime, end: CMTime) -> CMTimeRange { CMTimeRange(start: start, end: end) }
public func CMTimeRangeGetEnd(_ range: CMTimeRange) -> CMTime { range.end }
public func CMTimeRangeContainsTime(_ range: CMTimeRange, time: CMTime) -> Bool { range.containsTime(time) }
public func CMTimeRangeContainsTimeRange(_ range: CMTimeRange, otherRange: CMTimeRange) -> Bool { range.containsTimeRange(otherRange) }
public func CMTimeRangeGetIntersection(_ range: CMTimeRange, otherRange: CMTimeRange) -> CMTimeRange { range.intersection(otherRange) }
public func CMTimeRangeGetUnion(_ range: CMTimeRange, otherRange: CMTimeRange) -> CMTimeRange { range.union(otherRange) }
public func CMTimeRangeEqual(_ range1: CMTimeRange, _ range2: CMTimeRange) -> Bool { range1 == range2 }
public func CMTimeClampToRange(_ time: CMTime, range: CMTimeRange) -> CMTime { time.isValid && range.isValid ? min(max(time, range.start), range.end) : .invalid }

/// A time in a list of objects, such as those at which a player tells that it gets there.
private final class TimeValue: NSValue, @unchecked Sendable {
    let content: AnyHashable
    init(content: AnyHashable) {
        self.content = content
        super.init()
    }
    required init(bytes value: UnsafeRawPointer, objCType type: UnsafePointer<CChar>) {
        content = 0
        super.init()
    }
    required init?(coder: NSCoder) { nil }
    override func isEqual(_ object: Any?) -> Bool { (object as? TimeValue)?.content == content }
    override var hash: Int { content.hashValue }
    override var description: String { "\(content.base)" }
    override func copy(with zone: NSZone? = nil) -> Any { self }
}
/// The class of what an initializer makes is not its to choose, but for one of a protocol.
public protocol _HoldsTimes {}
extension _HoldsTimes {
    init(holding value: some Hashable) { self = TimeValue(content: value) as! Self }
}
extension NSValue: _HoldsTimes {
    public convenience init(time: CMTime) { self.init(holding: time) }
    public convenience init(timeRange: CMTimeRange) { self.init(holding: timeRange) }
    public var timeValue: CMTime { (self as? TimeValue)?.content.base as? CMTime ?? .invalid }
    public var timeRangeValue: CMTimeRange { (self as? TimeValue)?.content.base as? CMTimeRange ?? .invalid }
}
