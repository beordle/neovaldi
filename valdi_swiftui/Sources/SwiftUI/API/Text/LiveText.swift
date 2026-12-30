import Foundation

/// The time that texts go by, and turns of the event loop when it has gone on. A test sets a time of its own.
@MainActor enum WallClock {
    nonisolated(unsafe) static var now: () -> Date = { Date() }
    /// Clocks that ring once cannot be set for any time there is, those of a page for a few weeks at most. Who is woken early looks again.
    static let longestWait: TimeInterval = 86_400
    static var wait: (TimeInterval) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64(max($0, 0) * 1e9)) }
}

extension Text {
    /// How a date is written, and with some of them the text changes as time goes on.
    public struct DateStyle: Codable, Equatable, Sendable {
        enum Kind: Codable, Sendable { case time, date, relative, offset, timer }
        let kind: Kind
        public static let time = DateStyle(kind: .time), date = DateStyle(kind: .date), relative = DateStyle(kind: .relative)
        public static let offset = DateStyle(kind: .offset), timer = DateStyle(kind: .timer)
    }
    nonisolated public init(_ date: Date, style: DateStyle) { self.init(.live(LiveText(kind: .date(date, style.kind)))) }
    nonisolated public init(_ dates: ClosedRange<Date>) { self.init(.live(LiveText(kind: .range(dates)))) }
    nonisolated public init(_ interval: DateInterval) { self.init(interval.start...interval.end) }
    /// Counts through an interval, and stands still before it, after it and from `pauseTime` on.
    nonisolated public init(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) {
        self.init(.live(LiveText(kind: .timer(timerInterval, pause: pauseTime, countsDown: countsDown, showsHours: showsHours))))
    }
    /// What a source of time says at each moment, as a format writes it.
    nonisolated public init<V, F: DiscreteFormatStyle>(_ source: TimeDataSource<V>, format: F) where V == F.FormatInput, F.FormatOutput == AttributedString {
        self.init(.live(LiveText(kind: .source(AttributedSource(source: source, format: format)))))
    }
    nonisolated public init<V, F: DiscreteFormatStyle>(_ source: TimeDataSource<V>, format: F) where V == F.FormatInput, F.FormatOutput == String {
        self.init(.live(LiveText(kind: .source(StringSource(source: source, format: format)))))
    }
}

/// A text that depends on the time.
struct LiveText: Equatable {
    enum Kind {
        case date(Date, Text.DateStyle.Kind), range(ClosedRange<Date>), timer(ClosedRange<Date>, pause: Date?, countsDown: Bool, showsHours: Bool), source(any LiveSource)
    }
    let kind: Kind
    static func == (a: LiveText, b: LiveText) -> Bool {
        switch (a.kind, b.kind) {
        case (.date(let a, let styleA), .date(let b, let styleB)): a == b && styleA == styleB
        case (.range(let a), .range(let b)): a == b
        case (.timer(let a, let pauseA, let downA, let hoursA), .timer(let b, let pauseB, let downB, let hoursB)): a == b && pauseA == pauseB && downA == downB && hoursA == hoursB
        case (.source(let a), .source(let b)): a.isSame(as: b)
        default: false
        }
    }

    /// What it says at a moment, and when it will say something else.
    func reading(at now: Date, in environment: EnvironmentValues) -> (text: AttributedString, next: Date?) {
        func format(_ date: Date.FormatStyle.DateStyle, _ time: Date.FormatStyle.TimeStyle) -> Date.FormatStyle {
            Date.FormatStyle(date: date, time: time, locale: environment.locale, calendar: environment.calendar, timeZone: environment.timeZone)
        }
        switch kind {
        case .date(let date, .time): return (AttributedString(format(.omitted, .shortened).format(date)), nil)
        case .date(let date, .date): return (AttributedString(format(.long, .omitted).format(date)), nil)
        case .date(let date, .timer):
            let passed = now.timeIntervalSince(date)
            let seconds = passed < 0 ? (-passed).rounded(.up) : passed.rounded(.down)
            return (AttributedString(LiveText.clock(seconds)), now + LiveText.untilChange(passed, every: 1))
        case .date(let date, let style):
            let offset = DateOffsetText(anchor: date, count: style == .relative ? 2 : 1, isWide: style == .offset, sign: style == .offset ? .always() : .never)
            return offset.reading(at: now, environment.locale, environment.calendar)
        case .range(let dates):
            let sameDay = environment.calendar.isDate(dates.lowerBound, inSameDayAs: dates.upperBound)
            let format = Date.IntervalFormatStyle(date: sameDay ? .omitted : .abbreviated, time: .shortened, locale: environment.locale, calendar: environment.calendar, timeZone: environment.timeZone)
            return (AttributedString(format.format(dates.lowerBound..<max(dates.upperBound, dates.lowerBound))), nil)
        case .timer(let interval, let pause, let countsDown, let showsHours):
            let shown = min(max(min(now, pause ?? now), interval.lowerBound), interval.upperBound)
            let seconds = countsDown ? interval.upperBound.timeIntervalSince(shown).rounded(.up) : shown.timeIntervalSince(interval.lowerBound).rounded(.down)
            var next: Date?
            if now < interval.lowerBound { next = interval.lowerBound } else if shown == now, now < interval.upperBound {
                next = now + (countsDown ? LiveText.untilChange(-interval.upperBound.timeIntervalSince(now), every: 1) : LiveText.untilChange(now.timeIntervalSince(interval.lowerBound), every: 1))
            }
            return (AttributedString(LiveText.clock(seconds, showsHours: showsHours)), next)
        case .source(let source): return source.reading(at: now, environment.locale)
        }
    }

    /// How long until as many whole steps have passed, or are left while `passed` is below 0, as now are not.
    static func untilChange(_ passed: TimeInterval, every step: TimeInterval) -> TimeInterval {
        let part = abs(passed).truncatingRemainder(dividingBy: step)
        // A moment more: a clock that comes back early would find the old text.
        return (passed < 0 ? (part == 0 ? step : part) : step - part) + 0.002
    }
    /// `2:32`, `36:59:01`.
    static func clock(_ seconds: TimeInterval, showsHours: Bool = true) -> String {
        let whole = Int64(seconds), hours = showsHours ? whole / 3600 : 0
        func two(_ number: Int64) -> String { number < 10 ? "0\(number)" : "\(number)" }
        let minutes = (whole - hours * 3600) / 60
        return hours > 0 ? "\(hours):\(two(minutes)):\(two(whole % 60))" : "\(minutes):\(two(whole % 60))"
    }
}

/// Something that says another time, or how much of it, at each moment.
public struct TimeDataSource<Value> {
    let value: (Date) -> Value
    /// The moment at which it says `value`.
    let moment: (Value) -> Date?
    let name: String
}
extension TimeDataSource: @unchecked Sendable where Value: Sendable {}
extension TimeDataSource where Value == Date {
    public static var currentDate: TimeDataSource<Date> { TimeDataSource(value: { $0 }, moment: { $0 }, name: "date") }
}
extension TimeDataSource where Value == Duration {
    public static func durationOffset(to date: Date) -> TimeDataSource<Duration> {
        TimeDataSource(value: { .seconds($0.timeIntervalSince(date)) }, moment: { date + $0 / .seconds(1) }, name: "duration \(date.timeIntervalSince1970)")
    }
}
extension TimeDataSource where Value == Range<Date> {
    public static func dateRange(startingAt date: Date) -> TimeDataSource<Range<Date>> {
        TimeDataSource(value: { date..<max($0, date) }, moment: { $0.upperBound }, name: "from \(date.timeIntervalSince1970)")
    }
    public static func dateRange(endingAt date: Date) -> TimeDataSource<Range<Date>> {
        TimeDataSource(value: { min($0, date)..<date }, moment: { $0.lowerBound }, name: "to \(date.timeIntervalSince1970)")
    }
}

protocol LiveSource {
    func reading(at now: Date, _ locale: Locale) -> (text: AttributedString, next: Date?)
    func isSame(as other: any LiveSource) -> Bool
}
extension DiscreteFormatStyle {
    fileprivate func next<V>(after now: Date, of source: TimeDataSource<V>) -> Date? where V == FormatInput {
        // It may tell the last input that still gives the same text: one after it gives another.
        discreteInput(after: source.value(now)).flatMap(source.moment).map { max($0 + 0.002, now + 0.01) }
    }
}
private struct AttributedSource<F: DiscreteFormatStyle>: LiveSource where F.FormatOutput == AttributedString {
    let source: TimeDataSource<F.FormatInput>, format: F
    func reading(at now: Date, _ locale: Locale) -> (text: AttributedString, next: Date?) {
        let format = format.read(in: locale)
        return (format.format(source.value(now)), format.next(after: now, of: source))
    }
    func isSame(as other: any LiveSource) -> Bool { (other as? Self).map { $0.source.name == source.name && $0.format == format } ?? false }
}
private struct StringSource<F: DiscreteFormatStyle>: LiveSource where F.FormatOutput == String {
    let source: TimeDataSource<F.FormatInput>, format: F
    func reading(at now: Date, _ locale: Locale) -> (text: AttributedString, next: Date?) {
        let format = format.read(in: locale)
        return (AttributedString(format.format(source.value(now))), format.next(after: now, of: source))
    }
    func isSame(as other: any LiveSource) -> Bool { (other as? Self).map { $0.source.name == source.name && $0.format == format } ?? false }
}
