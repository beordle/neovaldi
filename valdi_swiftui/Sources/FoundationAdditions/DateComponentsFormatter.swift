#if !canImport(Darwin)
import _FoundationICU
import Foundation

/// Writes how long something takes, in one or several units: "1h 5m", "1 hour, 5 minutes", "1:05:00".
///
/// The languages come from the library that Foundation itself uses. That one has no words for "about" and "remaining", so there are no
/// phrases of these.
open class DateComponentsFormatter: Formatter, @unchecked Sendable {
    public enum UnitsStyle: Int, Sendable {
        /// 1:05:00
        case positional
        /// 1h 5m
        case abbreviated
        /// 1 hr, 5 min
        case short
        /// 1 hour, 5 minutes
        case full
        /// one hour, five minutes
        case spellOut
        /// 1hr 5min
        case brief
    }
    /// What becomes of the units of which there are none.
    public struct ZeroFormattingBehavior: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        /// Between and after others they are written where only their place says what they are, and nowhere else.
        public static let `default` = ZeroFormattingBehavior(rawValue: 1)
        public static let dropLeading = ZeroFormattingBehavior(rawValue: 2), dropMiddle = ZeroFormattingBehavior(rawValue: 4), dropTrailing = ZeroFormattingBehavior(rawValue: 8)
        public static let dropAll: ZeroFormattingBehavior = [.dropLeading, .dropMiddle, .dropTrailing]
        /// All are written, and the first with two digits where the others have two.
        public static let pad = ZeroFormattingBehavior(rawValue: 1 << 16)
    }
    open var unitsStyle: UnitsStyle = .positional
    /// Of years, months, weeks, days, hours, minutes and seconds; empty for all but weeks.
    open var allowedUnits: NSCalendar.Unit = []
    open var zeroFormattingBehavior: ZeroFormattingBehavior = .default
    open var calendar: Calendar? = .autoupdatingCurrent
    /// From when on it is counted, which says how long a month is.
    open var referenceDate: Date?
    /// How many units are written at most, from the largest that there is; 0 for all.
    open var maximumUnitCount = 0
    /// Whether 1m 3s is written as 63s.
    open var collapsesLargestUnit = false

    private static let units: [(unit: NSCalendar.Unit, component: Calendar.Component, name: String, count: WritableKeyPath<DateComponents, Int?>)] = [
        (.year, .year, "year", \.year), (.month, .month, "month", \.month), (.weekOfMonth, .weekOfYear, "week", \.weekOfYear), (.day, .day, "day", \.day),
        (.hour, .hour, "hour", \.hour), (.minute, .minute, "minute", \.minute), (.second, .second, "second", \.second)]
    private typealias Part = (unit: NSCalendar.Unit, name: String, count: Double)

    open func string(from startDate: Date, to endDate: Date) -> String? {
        let allowed = Self.units.filter { allowedUnits.isEmpty ? $0.unit != .weekOfMonth : allowedUnits.contains($0.unit) || $0.unit == .weekOfMonth && allowedUnits.contains(.weekOfYear) }
        guard !allowed.isEmpty else { return nil }
        let isBefore = endDate < startDate
        func parts(_ units: ArraySlice<(unit: NSCalendar.Unit, component: Calendar.Component, name: String, count: WritableKeyPath<DateComponents, Int?>)>) -> [Part] {
            let between = (calendar ?? .current).dateComponents(Set(units.map(\.component)), from: min(startDate, endDate), to: max(startDate, endDate))
            return units.map { ($0.unit, $0.name, Double(between[keyPath: $0.count] ?? 0)) }
        }
        var all = parts(allowed[...])
        // One of the largest and something of the next is that many of the next, up to a hundred of them.
        if collapsesLargestUnit, let first = all.firstIndex(where: { $0.count > 0 }), first + 1 < all.count, all[first].count == 1, case let fewer = parts(allowed[(first + 1)...]), fewer[0].count < 100 { all = fewer }
        let isPositional = unitsStyle == .positional, behavior = zeroFormattingBehavior
        let isPadded = behavior.contains(.pad), usual = behavior.contains(.default)
        let first = all.firstIndex { $0.count > 0 } ?? all.count, last = all.lastIndex { $0.count > 0 } ?? -1
        var kept = all.enumerated().filter { index, part in
            if part.count > 0 || isPadded { return true }
            if first == all.count { return false }
            return index < first ? !(usual || behavior.contains(.dropLeading)) : index > last ? !(usual && !isPositional || behavior.contains(.dropTrailing)) : !(usual && !isPositional || behavior.contains(.dropMiddle))
        }.map(\.element)
        if kept.isEmpty { kept = [all[all.count - 1]] }
        if maximumUnitCount > 0 { kept = Array(kept.prefix(maximumUnitCount)) }
        // The sign stands before all of it, also where that begins with none of a unit: there is a negative zero for that.
        if isBefore, kept.contains(where: { $0.count > 0 }) { kept[0].count.negate() }
        return isPositional ? positional(kept, isPadded: isPadded) : written(kept, unitsStyle)
    }
    /// That many seconds from the reference date on.
    open func string(from ti: TimeInterval) -> String? {
        let start = referenceDate ?? Date(timeIntervalSinceReferenceDate: 0)
        return string(from: start, to: start + ti)
    }
    open func string(from components: DateComponents) -> String? {
        let start = referenceDate ?? Date(timeIntervalSinceReferenceDate: 0)
        return (calendar ?? .current).date(byAdding: components, to: start).flatMap { string(from: start, to: $0) }
    }
    open override func string(for obj: Any?) -> String? { (obj as? DateComponents).flatMap(string(from:)) ?? (obj as? TimeInterval).flatMap(string(from:)) }
    open class func localizedString(from components: DateComponents, unitsStyle: UnitsStyle) -> String? {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = unitsStyle
        return formatter.string(from: components)
    }

    private var locale: Locale { (calendar?.locale.flatMap { $0.identifier.isEmpty ? nil : $0 } ?? .autoupdatingCurrent).known }

    /// Only of hours, minutes and seconds does the place say what they are.
    private func positional(_ parts: [Part], isPadded: Bool) -> String {
        let clock: NSCalendar.Unit = [.hour, .minute, .second], times = parts.filter { clock.contains($0.unit) }
        let time = times.enumerated().map { index, part in
            part.count.formatted(.number.locale(locale).grouping(.never).precision(.integerLength((index > 0 || isPadded && times.count > 1 ? 2 : 1)...)))
        }.joined(separator: ":")
        let days = parts.filter { !clock.contains($0.unit) }
        return ((days.isEmpty ? [] : [written(days, .abbreviated)]) + (times.isEmpty ? [] : [time])).joined(separator: " ")
    }
    private func written(_ parts: [Part], _ style: UnitsStyle) -> String {
        let width = switch style { case .full, .spellOut: "full-name"; case .short, .brief: "short"; default: "narrow" }
        var texts = parts.map { part -> String in
            guard let written = MeasurementFormatter.written(part.count, "unit/\(part.name) unit-width-\(width)", locale.identifier) else { return "\(part.count.formatted()) \(part.name)" }
            guard style == .spellOut else { return written.text }
            let speller = NumberFormatter()
            (speller.locale, speller.numberStyle) = (locale, .spellOut)
            return written.text.replacingCharacters(in: written.number, with: speller.string(from: NSNumber(value: part.count)) ?? part.count.formatted())
        }
        if style == .brief { texts = texts.map { $0.filter { !$0.isWhitespace } } }
        guard texts.count > 1 else { return texts[0] }
        var status = U_ZERO_ERROR
        let isNarrow = style == .abbreviated || style == .brief
        guard let list = swift_ulistfmt_openForType(locale.identifier, ULISTFMT_TYPE_UNITS, isNarrow ? ULISTFMT_WIDTH_NARROW : ULISTFMT_WIDTH_SHORT, &status), status.rawValue <= 0 else { return texts.joined(separator: " ") }
        defer { swift_ulistfmt_close(list) }
        return texts.dropFirst().reduce(texts[0]) { Self.joined($0, $1, list) }
    }
    /// Joins one by one, as a list of units has the same between all of them.
    private static func joined(_ a: String, _ b: String, _ list: OpaquePointer) -> String {
        let (a, b) = (Array(a.utf16), Array(b.utf16))
        var status = U_ZERO_ERROR, text = [UInt16](repeating: 0, count: a.count + b.count + 32), count: Int32 = 0
        a.withUnsafeBufferPointer { first in
            b.withUnsafeBufferPointer { second in
                var strings = [first.baseAddress, second.baseAddress], lengths = [Int32(first.count), Int32(second.count)]
                count = swift_ulistfmt_format(list, &strings, &lengths, 2, &text, Int32(text.count), &status)
            }
        }
        return status.rawValue <= 0 ? String(decoding: text[..<Int(count)], as: UTF16.self) : String(decoding: a, as: UTF16.self) + " " + String(decoding: b, as: UTF16.self)
    }
}
#endif
