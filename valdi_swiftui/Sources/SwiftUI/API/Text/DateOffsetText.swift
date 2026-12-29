import Foundation

extension Date.ComponentsFormatStyle.Field {
    static let allFromLongest: [Self] = [.year, .month, .week, .day, .hour, .minute, .second]
    var component: Calendar.Component {
        switch self { case .year: .year; case .month: .month; case .week: .weekOfMonth; case .day: .day; case .hour: .hour; case .minute: .minute; default: .second }
    }
    /// About how long one lasts.
    var seconds: TimeInterval {
        switch self { case .year: 31_536_000; case .month: 2_592_000; case .week: 604_800; case .day: 86_400; case .hour: 3600; case .minute: 60; default: 1 }
    }
}

/// How far a moment is from another, in the largest units that there are any of.
struct DateOffsetText: Hashable, Sendable {
    let anchor: Date
    var allowed: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .day, .hour, .minute, .second]
    let count: Int
    let isWide: Bool
    let sign: NumberFormatStyleConfiguration.SignDisplayStrategy

    /// The units shown and how many there are of each.
    private func counts(at now: Date, _ calendar: Calendar) -> ArraySlice<(field: Date.ComponentsFormatStyle.Field, count: Int)> {
        let units = Date.ComponentsFormatStyle.Field.allFromLongest.filter(allowed.contains), start = min(now, anchor), passed = now.timeIntervalSince(anchor)
        guard !units.isEmpty else { return [] }
        // Time that is left counts begun seconds: an hour before, it says an hour until the first of them is over.
        let end = passed < 0 && units.last == .second ? start + (-passed).rounded(.up) : max(now, anchor)
        let parts = calendar.dateComponents(Set(units.map(\.component)), from: start, to: end)
        let counts = units.map { (field: $0, count: parts.value(for: $0.component) ?? 0) }
        let first = counts.firstIndex { $0.count > 0 } ?? counts.count - 1
        return counts[first..<min(first + max(count, 1), counts.count)]
    }
    func text(at now: Date, _ locale: Locale, _ calendar: Calendar) -> String {
        // Units that there are none of are left out, unless there are none at all.
        let counts = counts(at: now, calendar), some = counts.filter { $0.count != 0 }, shown = some.isEmpty ? Array(counts.suffix(1)) : some
        let text = shown.map { write($0.count, $0.field, locale) }.joined(separator: Self.isChinese(locale) ? "" : ", ")
        return Self.sign(sign, now.timeIntervalSince(anchor), isZero: some.isEmpty) + text
    }
    func reading(at now: Date, _ locale: Locale, _ calendar: Calendar) -> (text: AttributedString, next: Date?) {
        // Days are not all of one length: from hours on it looks again every hour.
        let step = min(counts(at: now, calendar).last?.field.seconds ?? 1, 3600)
        return (AttributedString(text(at: now, locale, calendar)), now + untilChange(now.timeIntervalSince(anchor), every: step))
    }
    /// What is left has a step fewer as soon as it falls below the whole steps that are shown: with begun seconds, a second after it came down to them.
    private func untilChange(_ passed: TimeInterval, every step: TimeInterval) -> TimeInterval {
        guard passed < 0 else { return LiveText.untilChange(passed, every: step) }
        let left = -passed, second: TimeInterval = allowed.contains(.second) ? 1 : 0, counted = second > 0 ? left.rounded(.up) : left
        return left - (counted / step).rounded(.down) * step + second + 0.002
    }

    /// The sign that the strategy would write before a number on this side of zero.
    private static func sign(_ strategy: NumberFormatStyleConfiguration.SignDisplayStrategy, _ passed: TimeInterval, isZero: Bool) -> String {
        let number = isZero ? 0 : passed < 0 ? -1 : 1
        return number.formatted(.number.sign(strategy: strategy).locale(Locale(identifier: "en"))).filter { $0 == "+" || $0 == "-" }
    }
    private static func isChinese(_ locale: Locale) -> Bool { locale.language.languageCode?.identifier == "zh" }
    private func write(_ count: Int, _ field: Date.ComponentsFormatStyle.Field, _ locale: Locale) -> String {
        let number = count.formatted(.number.locale(locale)), isOne = count == 1, isChinese = Self.isChinese(locale)
        let unit: Duration.UnitsFormatStyle.Unit
        switch field {
        // Months and years have no fixed length, and so no words among the units of a duration.
        case .year: return isChinese ? "\(number)年" : "\(number) \(isWide ? isOne ? "year" : "years" : isOne ? "yr" : "yrs")"
        case .month: return isChinese ? "\(number)个月" : "\(number) \(isWide ? isOne ? "month" : "months" : isOne ? "mth" : "mths")"
        case .week: unit = .weeks
        case .day: unit = .days
        case .hour: unit = .hours
        case .minute: unit = .minutes
        default: unit = .seconds
        }
        return Duration.seconds(Double(count) * field.seconds).formatted(.units(allowed: [unit], width: isWide ? .wide : .abbreviated).locale(locale))
    }
}
