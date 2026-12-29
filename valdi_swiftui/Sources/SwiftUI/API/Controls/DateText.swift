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

    private struct Kind: Hashable { let template: String; let calendar: Calendar.Identifier; let locale, zone: String }
    /// Making one takes a millisecond, and a month asks for dozens.
    private static var known: [Kind: DateFormatter] = [:]
    private func formatter(_ template: String) -> DateFormatter {
        let kind = Kind(template: template, calendar: calendar.identifier, locale: locale.identifier, zone: calendar.timeZone.identifier)
        if let formatter = Self.known[kind] { return formatter }
        let formatter = DateFormatter()
        (formatter.locale, formatter.calendar, formatter.timeZone) = (locale, calendar, calendar.timeZone)
        formatter.setLocalizedDateFormatFromTemplate(template)
        Self.known[kind] = formatter
        return formatter
    }
    func text(_ date: Date, _ template: String) -> String { formatter(template).string(from: date) }
    /// Its letters say the order of the parts of a date.
    func pattern(_ template: String) -> String { formatter(template).dateFormat ?? template }

    var countsToTwelve: Bool { pattern("jmm").contains("a") }
    var months: [String] { formatter("MMMM").standaloneMonthSymbols }
    var halves: [String] { [formatter("jmm").amSymbol, formatter("jmm").pmSymbol] }
    /// From the first day of the week.
    var weekdays: [String] {
        let days = formatter("MMMM").veryShortStandaloneWeekdaySymbols, first = calendar.firstWeekday - 1
        return Array(days[first...] + days[..<first])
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
