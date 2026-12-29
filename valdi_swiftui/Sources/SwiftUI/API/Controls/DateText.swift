import Foundation

/// Dates as the page's language writes them, and the calendar that the environment asks for.
@MainActor struct DateTexts {
    let calendar: Calendar
    let isChinese: Bool
    init(_ environment: EnvironmentValues) {
        var calendar = environment.calendar
        calendar.locale = environment.locale
        calendar.timeZone = environment.timeZone
        self.calendar = calendar
        isChinese = environment.locale.identifier.hasPrefix("zh")
    }
    var locale: Locale { calendar.locale! }

    /// What is said of a date in one place.
    enum Shape { case date, time, shortDay, month, wholeDay, wholeDate }
    private var plain: Date.FormatStyle { Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone) }
    private func style(_ shape: Shape) -> Date.FormatStyle {
        switch shape {
        case .date: plain.year().month(.abbreviated).day()
        case .time: plain.hour().minute()
        case .shortDay: plain.month(.abbreviated).day().weekday(.abbreviated)
        case .month: plain.year().month(.wide)
        case .wholeDate: plain.year().month(.wide).day()
        case .wholeDay: plain.year().month(.wide).day().weekday(.wide)
        }
    }
    func text(_ date: Date, _ shape: Shape) -> String { style(shape).format(date) }
    /// The order in which the language writes the parts of a date.
    func order(_ shape: Shape) -> [Part] {
        style(shape).attributed.format(Date(timeIntervalSinceReferenceDate: 0)).runs.compactMap(\.dateField)
    }
    typealias Part = AttributeScopes.FoundationAttributes.DateFieldAttribute.Field
    private func symbol(_ format: Date.FormatString, _ date: Date) -> String {
        Date.VerbatimFormatStyle(format: format, locale: locale, timeZone: calendar.timeZone, calendar: calendar).format(date)
    }

    var countsToTwelve: Bool { order(.time).contains(.amPM) }
    var months: [String] {
        (calendar.maximumRange(of: .month) ?? 1..<13).compactMap { calendar.date(from: DateComponents(year: 2024, month: $0, day: 1)) }.map { symbol("\(standaloneMonth: .wide)", $0) }
    }
    var halves: [String] {
        let day = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
        return [1, 13].map { symbol("\(dayPeriod: .standard(.abbreviated))", day.addingTimeInterval($0 * 3600)) }
    }
    /// From the first day of the week.
    var weekdays: [String] {
        let start = calendar.dateInterval(of: .weekOfYear, for: Date(timeIntervalSinceReferenceDate: 0))?.start ?? Date(timeIntervalSinceReferenceDate: 0)
        return (0..<7).map { symbol("\(standaloneWeekday: .narrow)", calendar.date(byAdding: .day, value: $0, to: start) ?? start) }
    }
    func name(_ chinese: String, _ english: String) -> String { isChinese ? chinese : english }
}

/// Changes one part of a date and keeps the others, as far as there is such a day, and within what is allowed.
@MainActor struct DateParts {
    let calendar: Calendar
    let date: Date
    let least, most: Date?
    var parts: DateComponents { calendar.dateComponents([.era, .year, .month, .day, .hour, .minute, .second], from: date) }

    func with(_ part: Calendar.Component, _ value: Int) -> Date {
        var parts = parts
        let day = parts.day ?? 1
        parts.day = 1
        if part != .day { parts.setValue(value, for: part) }
        guard let month = calendar.date(from: parts), let days = calendar.range(of: .day, in: .month, for: month)?.count else { return date }
        parts.day = min(part == .day ? value : day, days)
        return calendar.date(from: parts) ?? date
    }
    /// This day, at the time of the date.
    func on(_ day: Date) -> Date {
        let time = parts
        var parts = calendar.dateComponents([.era, .year, .month, .day], from: day)
        (parts.hour, parts.minute, parts.second) = (time.hour, time.minute, time.second)
        return calendar.date(from: parts) ?? date
    }
    func allowed(_ date: Date) -> Date { min(max(date, least ?? date), max(most ?? date, least ?? date)) }
    /// Whether nothing of this part of `date` is allowed.
    func isOut(_ date: Date, _ part: Calendar.Component) -> Bool {
        if let least, calendar.compare(date, to: least, toGranularity: part) == .orderedAscending { return true }
        if let most, calendar.compare(date, to: most, toGranularity: part) == .orderedDescending { return true }
        return false
    }
    var daysInMonth: Int { calendar.range(of: .day, in: .month, for: date)?.count ?? 31 }
}
