@_exported import Foundation

public typealias CMTimeValue = Int64
public typealias CMTimeScale = Int32
public typealias CMTimeEpoch = Int64
public typealias CMPersistentTrackID = Int32
/// The greatest scale; one for sums that need more than they can have.
public let kCMTimeMaxTimescale: CMTimeScale = .max

public struct CMTimeFlags: OptionSet, Sendable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let valid = Self(rawValue: 1), hasBeenRounded = Self(rawValue: 2), positiveInfinity = Self(rawValue: 4), negativeInfinity = Self(rawValue: 8), indefinite = Self(rawValue: 16)
    public static let impliedValueFlagsMask: Self = [.positiveInfinity, .negativeInfinity, .indefinite]
}
public enum CMTimeRoundingMethod: UInt32, Sendable {
    case roundHalfAwayFromZero = 1, roundTowardZero, roundAwayFromZero, quickTime, roundTowardPositiveInfinity, roundTowardNegativeInfinity
    public static var `default`: Self { .roundHalfAwayFromZero }
}

/// A time as a fraction, so that sums of the times of pictures and samples are exact.
public struct CMTime: Sendable {
    public var value: CMTimeValue
    public var timescale: CMTimeScale
    public var flags: CMTimeFlags
    /// Which round of a loop it is in, or whatever else makes times of another count.
    public var epoch: CMTimeEpoch
    public init() { self.init(value: 0, timescale: 0, flags: [], epoch: 0) }
    public init(value: CMTimeValue, timescale: CMTimeScale, flags: CMTimeFlags, epoch: CMTimeEpoch) { (self.value, self.timescale, self.flags, self.epoch) = (value, timescale, flags, epoch) }
    public init(value: CMTimeValue, timescale: CMTimeScale) { self.init(value: value, timescale: timescale, flags: timescale > 0 ? .valid : [], epoch: 0) }
    /// The closest that the scale has; a coarser scale for a time that is too long for this one.
    public init(seconds: Double, preferredTimescale: CMTimeScale) {
        guard preferredTimescale > 0, !seconds.isNaN else { self = .invalid; return }
        guard seconds.isFinite else { self = seconds > 0 ? .positiveInfinity : .negativeInfinity; return }
        var scale = preferredTimescale
        while abs(seconds * Double(scale)) >= 0x1p63 {
            if scale == 1 { self = seconds > 0 ? .positiveInfinity : .negativeInfinity; return }
            scale /= 2
        }
        let exact = seconds * Double(scale), value = exact.rounded(.toNearestOrAwayFromZero)
        self.init(value: CMTimeValue(value), timescale: scale, flags: Double(CMTimeValue(value)) / Double(scale) == seconds ? .valid : [.valid, .hasBeenRounded], epoch: 0)
    }

    public static let invalid = CMTime()
    public static let zero = CMTime(value: 0, timescale: 1)
    public static let indefinite = CMTime(value: 0, timescale: 0, flags: [.valid, .indefinite], epoch: 0)
    public static let positiveInfinity = CMTime(value: 0, timescale: 0, flags: [.valid, .positiveInfinity], epoch: 0), negativeInfinity = CMTime(value: 0, timescale: 0, flags: [.valid, .negativeInfinity], epoch: 0)

    public var isValid: Bool { flags.contains(.valid) }
    public var isPositiveInfinity: Bool { isValid && flags.contains(.positiveInfinity) }
    public var isNegativeInfinity: Bool { isValid && flags.contains(.negativeInfinity) }
    public var isIndefinite: Bool { isValid && flags.contains(.indefinite) }
    public var isNumeric: Bool { isValid && flags.isDisjoint(with: .impliedValueFlagsMask) }
    public var hasBeenRounded: Bool { isNumeric && flags.contains(.hasBeenRounded) }
    /// Not a number for what is none.
    public var seconds: Double { isNumeric ? Double(value) / Double(timescale) : isPositiveInfinity ? .infinity : isNegativeInfinity ? -.infinity : .nan }

    public func convertScale(_ newTimescale: Int32, method: CMTimeRoundingMethod) -> CMTime {
        guard isNumeric else { return self }
        guard newTimescale > 0 else { return .invalid }
        return newTimescale == timescale ? self : Self(Fraction(value, timescale), scale: newTimescale, method, epoch, flags)
    }
}

/// A sum of whole numbers over another, larger than a time can be.
private struct Fraction {
    var over: Int128, under: Int128
    init(_ value: Int64, _ scale: Int32) { (over, under) = (Int128(value), Int128(scale)) }
    init(over: Int128, under: Int128) { (self.over, self.under) = (over, under) }
    /// What it is with another number below it; whether that is all of it.
    func over(_ scale: Int128, _ method: CMTimeRoundingMethod) -> (Int128, isExact: Bool) {
        let (whole, rest) = (over * scale).quotientAndRemainder(dividingBy: under), away: Int128 = over < 0 ? -1 : 1
        guard rest != 0 else { return (whole, true) }
        let isUp = switch method {
        case .roundHalfAwayFromZero: rest.magnitude * 2 >= under.magnitude
        case .roundTowardZero: false
        case .roundAwayFromZero: true
        // To a finer scale it is cut off, to a coarser one it never gets to be nothing.
        case .quickTime: scale < under
        case .roundTowardPositiveInfinity: over > 0
        case .roundTowardNegativeInfinity: over < 0
        }
        return (isUp ? whole + away : whole, false)
    }
}
extension CMTime {
    /// It takes a coarser scale if it is too long for the one that is wanted.
    fileprivate init(_ exact: Fraction, scale: Int32, _ method: CMTimeRoundingMethod = .default, _ epoch: CMTimeEpoch, _ flags: CMTimeFlags = .valid) {
        var scale = scale
        while true {
            let (value, isExact) = exact.over(Int128(scale), method)
            if let value = CMTimeValue(exactly: value) { self.init(value: value, timescale: scale, flags: isExact ? flags : flags.union(.hasBeenRounded), epoch: epoch); return }
            if scale == 1 { self = value > 0 ? .positiveInfinity : .negativeInfinity; return }
            scale /= 2
        }
    }
    /// A sum of two is exact as long as there is a scale that has both.
    private static func sum(_ a: CMTime, _ b: CMTime, _ sign: Int64) -> CMTime {
        guard a.isValid, b.isValid else { return .invalid }
        // What is subtracted turns round.
        let up = b.isPositiveInfinity && sign > 0 || b.isNegativeInfinity && sign < 0, down = b.isNegativeInfinity && sign > 0 || b.isPositiveInfinity && sign < 0
        if a.isIndefinite || b.isIndefinite { return .indefinite }
        if a.isPositiveInfinity || up { return a.isNegativeInfinity || down ? .invalid : .positiveInfinity }
        if a.isNegativeInfinity || down { return .negativeInfinity }
        // How long a round of a loop is nobody knows; those of round zero are lengths, which any can be moved by.
        guard a.epoch == b.epoch || a.epoch == 0 || b.epoch == 0 else { return .invalid }
        let epoch = a.epoch == b.epoch ? 0 : a.epoch + b.epoch
        let common = Int128(a.timescale) / Int128(gcd(a.timescale, b.timescale)) * Int128(b.timescale)
        let exact = Fraction(over: Int128(a.value) * (common / Int128(a.timescale)) + Int128(sign) * Int128(b.value) * (common / Int128(b.timescale)), under: common)
        return CMTime(exact, scale: Int32(exactly: common) ?? kCMTimeMaxTimescale, .default, epoch, a.flags.union(b.flags).intersection([.valid, .hasBeenRounded]))
    }
    private static func gcd(_ a: Int32, _ b: Int32) -> Int32 { b == 0 ? a : gcd(b, a % b) }
    fileprivate func times(_ over: Int64, by under: Int64) -> CMTime {
        guard isNumeric else { return !isValid || isIndefinite || over != 0 && (over < 0) == (under < 0) ? self : over == 0 ? .invalid : isPositiveInfinity ? .negativeInfinity : .positiveInfinity }
        guard under != 0 else { return .invalid }
        // The scale takes the divisor, so that a third of a second is one.
        let scale = Int128(timescale) * Int128(under.magnitude), exact = Fraction(over: Int128(value) * Int128(over) * (under < 0 ? -1 : 1), under: scale)
        return CMTime(exact, scale: exact.over(Int128(timescale), .default).isExact ? timescale : Int32(exactly: scale) ?? kCMTimeMaxTimescale, .default, epoch, flags)
    }

    public static func + (lhs: CMTime, rhs: CMTime) -> CMTime { sum(lhs, rhs, 1) }
    public static func - (lhs: CMTime, rhs: CMTime) -> CMTime { sum(lhs, rhs, -1) }
}
/// First comes negative infinity, then the numbers, those that are indefinite, positive infinity, and those that are invalid.
extension CMTime: Comparable, Hashable {
    private var place: Int { !isValid ? 4 : isNegativeInfinity ? 0 : isNumeric ? 1 : isIndefinite ? 2 : 3 }
    fileprivate func compared(to other: CMTime) -> Int32 {
        if place != other.place || !isNumeric { return place == other.place ? 0 : place < other.place ? -1 : 1 }
        if epoch != other.epoch { return epoch < other.epoch ? -1 : 1 }
        let a = Int128(value) * Int128(other.timescale), b = Int128(other.value) * Int128(timescale)
        return a == b ? 0 : a < b ? -1 : 1
    }
    public static func == (time1: CMTime, time2: CMTime) -> Bool { time1.compared(to: time2) == 0 }
    public static func < (time1: CMTime, time2: CMTime) -> Bool { time1.compared(to: time2) < 0 }
    public func hash(into hasher: inout Hasher) {
        hasher.combine(place)
        guard isNumeric else { return }
        var (a, b) = (value.magnitude, UInt64(timescale))
        while b != 0 { (a, b) = (b, a % b) }
        hasher.combine(epoch)
        hasher.combine(a == 0 ? 0 : value / Int64(a))
        hasher.combine(a == 0 || value == 0 ? 1 : Int64(timescale) / Int64(a))
    }
}
extension CMTime: CustomStringConvertible {
    public var description: String {
        if !isNumeric { return !isValid ? "{INVALID}" : isIndefinite ? "{INDEFINITE}" : isPositiveInfinity ? "{+INFINITY}" : "{-INFINITY}" }
        return "{\(value)/\(timescale) = \(String(format: "%.3f", seconds))\(hasBeenRounded ? ", rounded" : "")\(epoch == 0 ? "" : ", epoch \(epoch)")}"
    }
}

// MARK: By functions

public func CMTimeMake(value: Int64, timescale: Int32) -> CMTime { CMTime(value: value, timescale: timescale) }
public func CMTimeMakeWithEpoch(value: Int64, timescale: Int32, epoch: Int64) -> CMTime { CMTime(value: value, timescale: timescale, flags: timescale > 0 ? .valid : [], epoch: epoch) }
public func CMTimeMakeWithSeconds(_ seconds: Float64, preferredTimescale: Int32) -> CMTime { CMTime(seconds: seconds, preferredTimescale: preferredTimescale) }
public func CMTimeGetSeconds(_ time: CMTime) -> Float64 { time.seconds }
public func CMTimeAdd(_ lhs: CMTime, _ rhs: CMTime) -> CMTime { lhs + rhs }
public func CMTimeSubtract(_ lhs: CMTime, _ rhs: CMTime) -> CMTime { lhs - rhs }
public func CMTimeMultiply(_ time: CMTime, multiplier: Int32) -> CMTime { time.times(Int64(multiplier), by: 1) }
public func CMTimeMultiplyByFloat64(_ time: CMTime, multiplier: Float64) -> CMTime {
    guard time.isNumeric else { return time.times(multiplier == 0 ? 0 : multiplier < 0 ? -1 : 1, by: 1) }
    var scale = time.timescale
    while scale < 65536 { scale *= 2 }
    var made = CMTime(seconds: time.seconds * multiplier, preferredTimescale: scale)
    if made.isNumeric { (made.epoch, made.flags) = (time.epoch, made.flags.union(time.flags)) }
    return made
}
public func CMTimeMultiplyByRatio(_ time: CMTime, multiplier: Int32, divisor: Int32) -> CMTime { time.times(Int64(multiplier), by: Int64(divisor)) }
public func CMTimeConvertScale(_ time: CMTime, timescale newTimescale: Int32, method: CMTimeRoundingMethod) -> CMTime { time.convertScale(newTimescale, method: method) }
public func CMTimeCompare(_ time1: CMTime, _ time2: CMTime) -> Int32 { time1.compared(to: time2) }
public func CMTimeMinimum(_ time1: CMTime, _ time2: CMTime) -> CMTime { min(time1, time2) }
public func CMTimeMaximum(_ time1: CMTime, _ time2: CMTime) -> CMTime { max(time1, time2) }
public func CMTimeAbsoluteValue(_ time: CMTime) -> CMTime { time.isNegativeInfinity || time.isNumeric && time.value < 0 ? time.times(-1, by: 1) : time }
public func CMTimeShow(_ time: CMTime) { print(time) }
public func CMTIME_IS_VALID(_ time: CMTime) -> Bool { time.isValid }
public func CMTIME_IS_INVALID(_ time: CMTime) -> Bool { !time.isValid }
public func CMTIME_IS_POSITIVEINFINITY(_ time: CMTime) -> Bool { time.isPositiveInfinity }
public func CMTIME_IS_NEGATIVEINFINITY(_ time: CMTime) -> Bool { time.isNegativeInfinity }
public func CMTIME_IS_INDEFINITE(_ time: CMTime) -> Bool { time.isIndefinite }
public func CMTIME_IS_NUMERIC(_ time: CMTime) -> Bool { time.isNumeric }
public func CMTIME_HAS_BEEN_ROUNDED(_ time: CMTime) -> Bool { time.hasBeenRounded }
