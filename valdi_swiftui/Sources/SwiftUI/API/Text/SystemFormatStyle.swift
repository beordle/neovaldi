import Foundation

/// The ways in which the system writes times that go on: `Text(.currentDate, format: .timer(countingDownIn: range))`.
public enum SystemFormatStyle {
    /// Counts through an interval: `4:32`.
    public struct Timer: Codable, Hashable, Sendable {
        private let interval: Range<Date>
        private let countsDown: Bool
        private let clock: ClockText
        public init(countingDownIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3, maxPrecision: Duration = .seconds(1)) {
            (self.interval, countsDown, clock) = (interval, true, ClockText(showsHours: showsHours, fields: maxFieldCount, precision: maxPrecision, isPadded: false))
        }
        public init(countingUpIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3, maxPrecision: Duration = .seconds(1)) {
            (self.interval, countsDown, clock) = (interval, false, ClockText(showsHours: showsHours, fields: maxFieldCount, precision: maxPrecision, isPadded: false))
        }
        private func seconds(_ date: Date) -> TimeInterval {
            let date = min(max(date, interval.lowerBound), interval.upperBound)
            return countsDown ? interval.upperBound.timeIntervalSince(date) : date.timeIntervalSince(interval.lowerBound)
        }
    }
    /// Counts from a moment on, to hundredths of a second: `00:05.23`.
    public struct Stopwatch: Codable, Hashable, Sendable {
        private let start: Date
        private let clock: ClockText
        public init(startingAt startDate: Date, showsHours: Bool = true, maxFieldCount: Int = 4, maxPrecision: Duration = .milliseconds(10)) {
            (start, clock) = (startDate, ClockText(showsHours: showsHours, fields: maxFieldCount, precision: maxPrecision, isPadded: true))
        }
    }
    /// How far it is from a moment: `3 minutes, 42 seconds`.
    public struct DateOffset: Codable, Hashable, Sendable {
        private let anchor: Date
        private let fields: Set<Date.ComponentsFormatStyle.Field>
        private let count: Int
        private let signs: Signs
        fileprivate var calendar = Calendar.autoupdatingCurrent, locale = Locale.autoupdatingCurrent
        /// The strategy, as a file can hold it.
        private enum Signs: Codable, Hashable { case automatic, never, always(includingZero: Bool)
            var strategy: NumberFormatStyleConfiguration.SignDisplayStrategy {
                switch self { case .automatic: .automatic; case .never: .never; case .always(let zero): .always(includingZero: zero) }
            }
        }
        public init(to anchor: Date, allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .week, .day, .hour, .minute, .second], maxFieldCount: Int = 2,
                    sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic) {
            (self.anchor, fields, count) = (anchor, allowedFields, maxFieldCount)
            signs = sign == .never ? .never : sign == .always(includingZero: true) ? .always(includingZero: true) : sign == .always(includingZero: false) ? .always(includingZero: false) : .automatic
        }
        public func calendar(_ calendar: Calendar) -> Self { var copy = self; copy.calendar = calendar; return copy }
        /// Hours, minutes and seconds that are all there make a time.
        private var isClock: Bool { fields == [.minute, .second] && count == 2 || fields == [.hour, .minute, .second] && count == 3 }
        private var units: DateOffsetText { DateOffsetText(anchor: anchor, allowed: fields, count: count, isWide: true, sign: signs.strategy) }
        fileprivate func reading(_ date: Date) -> (text: String, next: Date?) {
            guard isClock else { return (units.text(at: date, locale, calendar), units.reading(at: date, locale, calendar).next) }
            let passed = date.timeIntervalSince(anchor), whole = passed < 0 ? (-passed).rounded(.up) : passed.rounded(.down)
            let sign = (whole == 0 ? 0 : passed < 0 ? -1 : 1).formatted(.number.sign(strategy: signs.strategy).locale(Locale(identifier: "en"))).filter { "+-".contains($0) }
            return (sign + LiveText.clock(whole, showsHours: fields.contains(.hour)), date + LiveText.untilChange(passed, every: 1))
        }
    }
    /// A date as seen from another: "in 5 minutes", "June 3", "June 2019".
    public struct DateReference: Codable, Hashable, Sendable {
        private let date: Date
        private let fields: Set<Date.RelativeFormatStyle.Field>
        private let count: Int
        private let threshold: Date.RelativeFormatStyle.Field
        fileprivate var calendar = Calendar.autoupdatingCurrent, locale = Locale.autoupdatingCurrent
        public init(to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute], maxFieldCount: Int = 2,
                    thresholdField: Date.RelativeFormatStyle.Field = .day) {
            (self.date, fields, count, threshold) = (date, allowedFields.union([thresholdField]), maxFieldCount, thresholdField)
        }
        public func calendar(_ calendar: Calendar) -> Self { var copy = self; copy.calendar = calendar; return copy }

        /// As long as fewer of the threshold's unit lie between than make one of the next.
        private var farthest: TimeInterval {
            switch threshold { case .second: 60; case .minute: 3600; case .hour: 86_400; case .day: 2_592_000; case .week: 2_592_000; case .month: 31_536_000; default: .infinity }
        }
        fileprivate func reading(_ now: Date) -> (text: String, next: Date?) {
            let passed = now.timeIntervalSince(date), distance = abs(passed)
            if distance < farthest {
                var format = Date.AnchoredRelativeFormatStyle(anchor: now, allowedFields: fields, presentation: .named, unitsStyle: .wide)
                (format.locale, format.calendar) = (locale, calendar)
                return (format.format(date), now + LiveText.untilChange(passed, every: distance < 60 ? 1 : distance < 3600 ? 60 : 3600))
            }
            // What is the same for both dates goes without saying, from the year on.
            let isThisYear = calendar.isDate(date, equalTo: now, toGranularity: .year), isToday = calendar.isDate(date, inSameDayAs: now)
            var parts = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone), left = max(count, 1)
            func take(_ change: (Date.FormatStyle) -> Date.FormatStyle) { if left > 0 { parts = change(parts); left -= 1 } }
            if !isThisYear { take { $0.year() } }
            if !isToday { take { $0.month(.wide) }; take { $0.day() } }
            if left > 0 { parts = parts.hour().minute() }
            return (parts.format(date), now + 3600)
        }
    }
}

/// Hours, minutes, seconds and what is left of one, up to a precision.
struct ClockText: Codable, Hashable, Sendable {
    let showsHours: Bool
    let fields: Int
    let precision: Duration
    /// Whether the first number has two digits as well.
    let isPadded: Bool

    private var step: TimeInterval { max(precision / .seconds(1), 0.001) }
    private func hasHours(_ seconds: TimeInterval) -> Bool { showsHours && seconds >= 3600 }
    /// What the text goes by: fewer numbers are shown than there are, when they do not fit.
    private func step(_ seconds: TimeInterval) -> TimeInterval {
        let left = fields - (hasHours(seconds) ? 1 : 0)
        return max(step, left <= 1 ? 60 : left == 2 ? 1 : 0)
    }
    func text(_ exact: TimeInterval, countsDown: Bool, _ locale: Locale) -> String {
        let step = step(exact)
        let seconds = countsDown ? ((exact / step - 1e-6).rounded(.up) * step) : ((exact / step + 1e-6).rounded(.down) * step)
        if self.step >= 60 {
            let isHours = seconds >= 3600 && showsHours
            let units: Set<Duration.UnitsFormatStyle.Unit> = isHours ? [.hours, .minutes] : [.minutes]
            return Duration.seconds(seconds).formatted(.units(allowed: units, width: .wide).locale(locale))
        }
        func two(_ number: Int64, _ isFirst: Bool = false) -> String { number < 10 && (!isFirst || isPadded && fields > 2) ? "0\(number)" : "\(number)" }
        let whole = Int64(seconds + 1e-6), hours = hasHours(seconds) ? whole / 3600 : 0, minutes = (whole - hours * 3600) / 60
        var numbers = hours > 0 ? [two(hours, true), two(minutes)] : [two(minutes, true)]
        if numbers.count < fields { numbers.append(two(whole % 60)) }
        var text = numbers.joined(separator: ":")
        if step < 1 {
            let digits = step <= 0.0011 ? 3 : step <= 0.011 ? 2 : 1, unit = pow(10.0, Double(digits))
            let part = "\(Int(((seconds - Double(whole)) * unit).rounded()))"
            text += (locale.decimalSeparator ?? ".") + String(repeating: "0", count: max(0, digits - part.count)) + part
        }
        return text
    }
    func change(_ passed: TimeInterval) -> TimeInterval { LiveText.untilChange(passed, every: step(abs(passed))) }
}

extension SystemFormatStyle.Timer: DiscreteFormatStyle {
    public func format(_ value: Date) -> AttributedString { AttributedString(clock.text(seconds(value), countsDown: countsDown, .autoupdatingCurrent)) }
    public func discreteInput(before input: Date) -> Date? {
        input <= interval.lowerBound ? nil : max(interval.lowerBound, min(input, interval.upperBound) - clock.change(-seconds(input)))
    }
    public func discreteInput(after input: Date) -> Date? {
        guard input < interval.upperBound else { return nil }
        guard input >= interval.lowerBound else { return interval.lowerBound }
        return input + clock.change(countsDown ? -seconds(input) : seconds(input))
    }
}
extension SystemFormatStyle.Stopwatch: DiscreteFormatStyle {
    public func format(_ value: Date) -> AttributedString { AttributedString(clock.text(max(0, value.timeIntervalSince(start)), countsDown: false, .autoupdatingCurrent)) }
    public func discreteInput(before input: Date) -> Date? { input <= start ? nil : max(start, input - clock.change(-input.timeIntervalSince(start))) }
    public func discreteInput(after input: Date) -> Date? { input < start ? start : input + clock.change(input.timeIntervalSince(start)) }
}
extension SystemFormatStyle.DateOffset: DiscreteFormatStyle {
    public func format(_ value: Date) -> AttributedString { AttributedString(reading(value).text) }
    public func locale(_ locale: Locale) -> Self { var copy = self; copy.locale = locale; return copy }
    public func discreteInput(before input: Date) -> Date? { input - 1 }
    public func discreteInput(after input: Date) -> Date? { reading(input).next }
}
extension SystemFormatStyle.DateReference: DiscreteFormatStyle {
    public func format(_ value: Date) -> AttributedString { AttributedString(reading(value).text) }
    public func locale(_ locale: Locale) -> Self { var copy = self; copy.locale = locale; return copy }
    public func discreteInput(before input: Date) -> Date? { input - 1 }
    public func discreteInput(after input: Date) -> Date? { reading(input).next }
}

extension FormatStyle where Self == SystemFormatStyle.Timer {
    public static func timer(countingDownIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3, maxPrecision: Duration = .seconds(1)) -> Self {
        Self(countingDownIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
    public static func timer(countingUpIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3, maxPrecision: Duration = .seconds(1)) -> Self {
        Self(countingUpIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
}
extension FormatStyle where Self == SystemFormatStyle.Stopwatch {
    public static func stopwatch(startingAt startDate: Date, showsHours: Bool = true, maxFieldCount: Int = 4, maxPrecision: Duration = .milliseconds(10)) -> Self {
        Self(startingAt: startDate, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
}
extension FormatStyle where Self == SystemFormatStyle.DateOffset {
    public static func offset(to anchor: Date, allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .day, .hour, .minute, .second], maxFieldCount: Int = 2,
                              sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic) -> Self {
        Self(to: anchor, allowedFields: allowedFields, maxFieldCount: maxFieldCount, sign: sign)
    }
}
extension FormatStyle where Self == SystemFormatStyle.DateReference {
    public static func reference(to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute], maxFieldCount: Int = 2,
                                 thresholdField: Date.RelativeFormatStyle.Field = .day) -> Self {
        Self(to: date, allowedFields: allowedFields, maxFieldCount: maxFieldCount, thresholdField: thresholdField)
    }
}
