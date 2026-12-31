import Foundation

/// Which values an axis marks: round numbers, and dates where a unit of the calendar begins.
enum Ticks {
    /// More than this nobody sees at once at an axis, whatever an app asks for.
    static let most = 1000
    /// More than this nobody waits for, where not all are seen at once.
    static let mostOfAll = 1_000_000

    /// The round step that parts a span into about as many steps as wanted.
    static func step(_ span: Double, desired: Int, minimum: Double = 0, isWhole: Bool = false) -> Double {
        let least = max(minimum, isWhole ? 1 : 0)
        guard span.isFinite, span > 0 else { return max(least, 1) }
        let wanted = Double(max(desired - 1, 1)), power = pow(10, (log10(span / wanted)).rounded(.down))
        // A quarter is only as round as the rest where it leaves no digit more.
        let steps = [0.5, 1, 2, 2.5, 5, 10, 20].map { $0 * power }.filter { $0 > 0 && $0 >= least && (!isWhole || $0 == $0.rounded()) && ($0 / power != 2.5 || power >= 10) }
        // Rather a line less than one more.
        func distance(_ step: Double) -> Double { let more = log(span / step / wanted); return more > 0 ? more * 1.3 : -more }
        guard let best = steps.min(by: { distance($0) < distance($1) - 1e-9 }) else {
            // Not even the largest is as large as the least: the next round one above that.
            let power = pow(10, log10(least).rounded(.down))
            return [1, 2, 5, 10].map { $0 * power }.first { $0 >= least - 1e-12 && (!isWhole || $0 == $0.rounded()) } ?? least
        }
        return best
    }
    /// The multiples of a step from one value to another; with those around it where the ends are to be round.
    static func multiples(of step: Double, from lower: Double, to upper: Double, roundLower: Bool, roundUpper: Bool, most: Int = most) -> [Double] {
        guard step > 0, step.isFinite, lower.isFinite, upper.isFinite, lower <= upper else { return [] }
        let slack = 1e-9
        let first = roundLower ? (lower / step + slack).rounded(.down) : (lower / step - slack).rounded(.up)
        let last = roundUpper ? (upper / step - slack).rounded(.up) : (upper / step + slack).rounded(.down)
        guard last >= first, last - first < Double(most) else { return [] }
        return (0...Int(last - first)).map { (first + Double($0)) * step }.map { value in
            // 0.1 + 0.2 is 0.3 on an axis.
            let digits = pow(10, max(0, 12 - max(log10(step).rounded(.up), log10(max(abs(value), step)).rounded(.up))))
            return digits.isFinite && abs(value * digits) < 1e15 ? (value * digits).rounded() / digits : value
        }
    }
    /// The powers of ten; and what lies between them where there are few.
    static func logarithmic(from lower: Double, to upper: Double, desired: Int, roundLower: Bool, roundUpper: Bool) -> [Double] {
        guard lower > 0, upper.isFinite, lower <= upper else { return [] }
        let low = log10(lower), high = log10(upper), first = roundLower ? (low + 1e-9).rounded(.down) : low, last = roundUpper ? (high - 1e-9).rounded(.up) : high
        let powers = max(last - first, 0)
        let parts: [Double] = powers >= 3 || powers * 3 > Double(desired) * 1.5 ? [1] : powers >= 1 ? [1, 2, 5] : [1, 2, 3, 4, 5, 6, 7, 8, 9]
        let every = max(1, Int((powers / Double(max(desired, 1))).rounded(.up)))
        let values = stride(from: Int(first.rounded(.down)), through: Int(last.rounded(.up)), by: every).flatMap { power in parts.map { $0 * pow(10, Double(power)) } }
            .filter { log10($0) >= first - 1e-9 && log10($0) <= last + 1e-9 }
        // From 1.2 to 1.8 there is none of these: so short a part of the scale is nearly even.
        return values.count > 1 || lower == upper ? values : multiples(of: step(upper - lower, desired: desired), from: lower, to: upper, roundLower: false, roundUpper: false)
    }
    /// Zero and the powers of ten on both sides of it, from where the scale is no longer even: that is at 1 for a slope of 1.
    static func symmetricLogarithmic(from lower: Double, to upper: Double, slope: Double, desired: Int, roundLower: Bool, roundUpper: Bool) -> [Double] {
        let even = pow(10, (-log10(abs(slope))).rounded())
        guard lower.isFinite, upper.isFinite, lower <= upper, even.isFinite, even > 0 else { return [] }
        guard max(-lower, upper) >= even * 10 else { return multiples(of: step(upper - lower, desired: desired), from: lower, to: upper, roundLower: roundLower, roundUpper: roundUpper) }
        let desired = lower < 0 && upper > 0 ? max(desired / 2, 2) : desired
        func side(_ from: Double, _ to: Double, _ roundFrom: Bool, _ roundTo: Bool) -> [Double] { to > even ? logarithmic(from: max(from, even), to: to, desired: desired, roundLower: roundFrom, roundUpper: roundTo) : [] }
        return side(-upper, -lower, roundUpper, roundLower).reversed().map { -$0 } + (lower <= 0 && upper >= 0 ? [0] : []) + side(lower, upper, roundLower, roundUpper)
    }

    // MARK: Dates

    /// So many of a unit of the calendar.
    struct Unit: Equatable { var component: Calendar.Component; var count = 1 }
    private static let units: [(unit: Unit, seconds: Double)] = [
        (.init(component: .second), 1), (.init(component: .second, count: 5), 5), (.init(component: .second, count: 15), 15), (.init(component: .second, count: 30), 30),
        (.init(component: .minute), 60), (.init(component: .minute, count: 5), 300), (.init(component: .minute, count: 15), 900), (.init(component: .minute, count: 30), 1800),
        (.init(component: .hour), 3600), (.init(component: .hour, count: 3), 10800), (.init(component: .hour, count: 6), 21600), (.init(component: .hour, count: 12), 43200),
        (.init(component: .day), 86400), (.init(component: .day, count: 2), 172800), (.init(component: .weekOfYear), 604800), (.init(component: .weekOfYear, count: 2), 1209600),
        (.init(component: .month), 2629746), (.init(component: .month, count: 3), 7889238), (.init(component: .month, count: 6), 15778476), (.init(component: .year), 31556952),
    ]
    static func seconds(_ component: Calendar.Component) -> Double {
        switch component {
        case .nanosecond: 1e-9
        case .second: 1
        case .minute: 60
        case .hour: 3600
        case .day, .weekday, .weekdayOrdinal, .dayOfYear: 86400
        case .weekOfYear, .weekOfMonth, .yearForWeekOfYear: 604800
        case .month: 2629746
        case .quarter: 7889238
        case .era: 31556952 * 1000
        default: 31556952
        }
    }
    /// The unit of the calendar of which about as many as wanted lie within a span of seconds.
    static func unit(_ span: Double, desired: Int, minimum: Unit? = nil) -> Unit {
        guard span.isFinite, span > 0 else { return minimum ?? Unit(component: .day) }
        let wanted = Double(max(desired, 1)), least = minimum.map { seconds($0.component) * Double($0.count) * 0.99 } ?? 0
        func distance(_ seconds: Double) -> Double { abs(log(span / seconds / wanted)) }
        let year = 31556952.0
        if span / year > wanted * 1.4 { return Unit(component: .year, count: max(1, Int(min(step(span / year, desired: desired + 1, isWhole: true), 1e6)))) }
        return units.filter { $0.seconds >= least }.min { distance($0.seconds) < distance($1.seconds) }?.unit ?? minimum ?? Unit(component: .year)
    }
    /// Where the units begin from one time to another, in seconds since the reference date. Steps through the calendar, so that a day of 23 hours is one as well.
    static func dates(_ unit: Unit, from lower: Double, to upper: Double, roundLower: Bool, roundUpper: Bool, calendar: Calendar, most: Int = most) -> [Double] {
        // As many hours as whole days are days.
        if unit.component == .hour, unit.count > 0, unit.count % 24 == 0 {
            return dates(Unit(component: .day, count: unit.count / 24), from: lower, to: upper, roundLower: roundLower, roundUpper: roundUpper, calendar: calendar, most: most)
        }
        guard lower.isFinite, upper.isFinite, lower <= upper, unit.count > 0, (upper - lower) / (seconds(unit.component) * Double(unit.count)) < Double(most), abs(lower) < 1e11, abs(upper) < 1e11 else { return [] }
        let start = Date(timeIntervalSinceReferenceDate: lower), end = Date(timeIntervalSinceReferenceDate: upper)
        guard let anchor = anchor(unit, start, calendar) else { return [] }
        var values: [Double] = [], beginnings = Beginnings(unit: unit, calendar: calendar, anchor: anchor)
        while let date = beginnings.next() {
            let isBefore = date < start.addingTimeInterval(-1e-6), isAfter = date > end.addingTimeInterval(1e-6)
            if isBefore {
                // Only the last that lies before.
                if roundLower { values = [date.timeIntervalSinceReferenceDate] }
                continue
            }
            if roundLower, values.count == 1, abs(date.timeIntervalSince(start)) < 1e-6 { values = [] }
            if isAfter {
                if roundUpper, (values.last ?? -.infinity) < upper - 1e-6 { values.append(date.timeIntervalSinceReferenceDate) }
                break
            }
            values.append(date.timeIntervalSinceReferenceDate)
        }
        return values
    }
    /// Where one unit after another begins.
    private struct Beginnings {
        let unit: Unit, calendar: Calendar
        var anchor: Date
        private var index = 0
        /// Of the day that `anchor` begins.
        private var tomorrow: Date?
        init(unit: Unit, calendar: Calendar, anchor: Date) { (self.unit, self.calendar, self.anchor) = (unit, calendar, anchor) }
        mutating func next() -> Date? {
            let count = unit.count
            switch unit.component {
            // These always take the same time.
            case .second, .minute:
                defer { index += 1 }
                return anchor.addingTimeInterval(Double(index) * Double(count) * Ticks.seconds(unit.component))
            // Every sixth hour is 0, 6, 12 and 18 of the clock, also on a day of 23 hours and after it. One that such a day does not have is not there.
            case .hour where count > 1 && 24 % count == 0:
                while true {
                    if index >= 24 {
                        guard let tomorrow else { return nil }
                        (anchor, self.tomorrow, index) = (tomorrow, nil, 0)
                    }
                    let hour = index
                    index += count
                    if hour == 0 { return anchor }
                    if tomorrow == nil { tomorrow = calendar.dateInterval(of: .day, for: anchor)?.end }
                    if tomorrow?.timeIntervalSince(anchor) == 86400 { return anchor.addingTimeInterval(Double(hour) * 3600) }
                    if let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: anchor), calendar.component(.hour, from: date) == hour { return date }
                }
            default:
                defer { index += 1 }
                let (months, isOver) = index.multipliedReportingOverflow(by: count * (unit.component == .quarter ? 3 : 1))
                return isOver ? nil : calendar.date(byAdding: unit.component == .quarter ? .month : unit.component, value: months, to: anchor)
            }
        }
    }
    /// The start of a unit not after a date, from which on they are counted: every third hour from midnight, every third month from January.
    private static func anchor(_ unit: Unit, _ date: Date, _ calendar: Calendar) -> Date? {
        guard let start = calendar.dateInterval(of: unit.component, for: date)?.start else { return nil }
        let around: (outer: Calendar.Component, first: Int)? = switch unit.component {
        case .second: (.minute, 0)
        case .minute: (.hour, 0)
        case .hour: (.day, 0)
        case .month, .quarter: (.year, 1)
        default: nil
        }
        if unit.component == .year, unit.count > 1 {
            let year = calendar.component(.year, from: start)
            return calendar.date(byAdding: .year, value: -(year % unit.count), to: start)
        }
        guard unit.count > 1, let around else { return start }
        return calendar.dateInterval(of: around.outer, for: date)?.start
    }
}
