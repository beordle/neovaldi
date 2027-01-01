import SwiftUI

/// One value of an axis with what stands at it.
struct PlannedValue {
    var value: AxisValue
    /// Asked for only where the value is seen: a long chart that scrolls has many more.
    private let made: Made
    var parts: [_AxisPart] { made.parts }
    /// The next value, or the end of the scale: what lies between is where something centered goes.
    var next: _Datum?
    /// The end of the last name, where there is one more line.
    var isEnd = false
    private final class Made {
        let make: () -> [_AxisPart]
        lazy var parts = make()
        init(_ make: @escaping () -> [_AxisPart]) { self.make = make }
    }
    init(value: AxisValue, next: _Datum?, parts: @escaping () -> [_AxisPart]) { (self.value, self.next, made) = (value, next, Made(parts)) }
}
struct PlannedGroup {
    var edge: Edge
    var preset: AxisMarkPreset
    var values: [PlannedValue]
    var format: ((_Datum, Locale) -> String?)?
    var effects: [@MainActor (AnyView) -> AnyView]
}
/// An axis for a length: which values it marks, and a scale that ends where they do.
struct PlannedAxis {
    var dimension: Dimension
    var groups: [PlannedGroup] = []
    /// So many values an axis shows all the time, seen or not.
    private static let few = 200

    /// What lies at some place of an axis so long, where there is more than a few.
    func seen(_ place: ClosedRange<CGFloat>?, _ length: CGFloat) -> PlannedAxis {
        guard let place, groups.contains(where: { $0.values.count > Self.few }) else { return self }
        let scale = dimension.fitted(length)
        return with { values in values.filter { scale.place($0, isCentered: false).map(place.contains) ?? false } }
    }
    /// Some of all values, to find out how much room they need.
    var sample: PlannedAxis { with { values in stride(from: 0, to: values.count, by: values.count / Self.few + 1).map { values[$0] } } }
    private func with(_ values: ([PlannedValue]) -> [PlannedValue]) -> PlannedAxis {
        var axis = self
        for index in groups.indices where groups[index].values.count > Self.few { axis.groups[index].values = values(groups[index].values) }
        return axis
    }
}

extension ChartModel {
    /// How many values have room along an axis of this length.
    private static func count(_ length: CGFloat, _ axis: Axis, isDate: Bool) -> Int {
        guard length.isFinite else { return 5 }
        return axis == .vertical ? min(max(Int((length / 40).rounded()) + 1, 2), 6) : min(max(Int((length / (isDate ? 78 : 70)).rounded()), 2), isDate ? 7 : 9)
    }
    /// `share` is how much of the scale is seen at once.
    func plan(_ axis: Axis, length: CGFloat, share: Double = 1) -> PlannedAxis? { plan(Direction(axis), length: length, share: share) }
    func plan(_ direction: Direction, length: CGFloat, share: Double = 1) -> PlannedAxis? {
        guard var dimension = self[direction] else { return nil }
        let settings = self.settings.axis(direction), axis = direction.axis
        let groups = settings.groups ?? [_AxisGroup(preset: .automatic, position: .automatic, values: .automatic)]
        let scale = dimension.scale, isAutomatic = dimension.isAutomatic
        let (low, high) = (min(scale.lower, scale.upper), max(scale.lower, scale.upper))
        var all: [[_Datum]] = [], ends = (low, high)
        if scale.isCategory, scale.unit == nil {
            let dates = scale.categories.compactMap { if case .date(let time) = $0 { time } else { nil } }
            if !dates.isEmpty { dimension.scale.unit = Self.unit(of: dates, scale.calendar) }
        }
        for group in groups {
            guard !scale.isCategory else {
                if case .values(let values) = group.values.kind { all.append(values.filter { scale.center($0) != nil }) } else {
                    all.append(every(scale.categories, group.values))
                }
                continue
            }
            // Numbers end at a round one unless the app says where or nothing is marked, dates do not unless it wants it.
            let rounds = isAutomatic && !scale.isDate && !settings.isHidden, roundsLower = isAutomatic && (group.values.roundsLower ?? rounds), roundsUpper = isAutomatic && (group.values.roundsUpper ?? rounds)
            let marks = values(group.values, &dimension.scale, low, high, Self.count(length, axis, isDate: scale.isDate), share, roundsLower, roundsUpper)
            if isAutomatic {
                if case .values = group.values.kind {} else {
                    if roundsLower, let first = marks.first { ends.0 = min(ends.0, first) }
                    if roundsUpper, let last = marks.last { ends.1 = max(ends.1, last) }
                }
            }
            all.append(marks.map { scale.isDate ? .date($0) : .number($0) })
        }
        if !scale.isCategory {
            // An app may have it from the largest to the smallest.
            let isDown = dimension.isReversed != (scale.lower > scale.upper)
            (dimension.scale.lower, dimension.scale.upper) = isDown ? (ends.1, ends.0) : ends
            all = all.map { $0.filter { datum in switch datum { case .number(let value), .date(let value): dimension.scale.contains(value); case .category: false } } }
        }
        let shown = !settings.isHidden
        return PlannedAxis(dimension: dimension, groups: shown ? zip(groups, all).map { group, values in
            PlannedGroup(edge: edge(group.position, axis, dimension.scale), preset: group.preset, values: planned(group, values, axis, dimension.scale), format: group.format, effects: group.effects)
        } : [])
    }
    private func every(_ names: [_Datum], _ values: AxisMarkValues) -> [_Datum] {
        var step = 1
        if case .automatic(_, let count?) = values.kind, count > 0, names.count > count { step = (names.count + count - 1) / count }
        return stride(from: 0, to: names.count, by: step).map { names[$0] }
    }
    private func edge(_ position: AxisMarkPosition, _ axis: Axis, _ scale: PositionScale) -> Edge {
        switch position.place {
        case .leading where axis == .vertical: .leading
        case .trailing where axis == .vertical: .trailing
        case .top where axis == .horizontal: .top
        case .bottom where axis == .horizontal: .bottom
        // Names stand where their bars begin.
        default: axis == .horizontal ? .bottom : scale.isCategory ? .leading : .trailing
        }
    }
    private func values(_ wanted: AxisMarkValues, _ scale: inout PositionScale, _ low: Double, _ high: Double, _ room: Int, _ share: Double, _ roundLower: Bool, _ roundUpper: Bool) -> [Double] {
        let span = (high - low) * share, calendar = scale.calendar, most = Int(min(Double(Ticks.most) / share, Double(Ticks.mostOfAll)))
        /// Of more than an axis can show it has every so manieth.
        func every(_ count: Double) -> Double { max(((high - low) / count / Double(most) * 1.01).rounded(.up), 1) }
        /// Of what is seen at once there are as many; in all there are more.
        func numbers(_ step: Double) -> [Double] {
            scale.step = scale.step.map { min($0, step) } ?? step
            return Ticks.multiples(of: step * every(step), from: low, to: high, roundLower: roundLower, roundUpper: roundUpper, most: most + 2)
        }
        func dates(_ unit: Ticks.Unit, _ calendar: Calendar) -> [Double] {
            if scale.unit.map({ Ticks.seconds($0.component) > Ticks.seconds(unit.component) }) ?? true { scale.unit = unit }
            let more = every(Ticks.seconds(unit.component) * Double(unit.count))
            return Ticks.dates(.init(component: unit.component, count: Int(min(Double(unit.count) * more, 1e9))), from: low, to: high, roundLower: roundLower, roundUpper: roundUpper, calendar: calendar, most: most + 2)
        }
        switch wanted.kind {
        case .values(let values):
            let isDate = scale.isDate, numbers = values.compactMap { datum -> Double? in switch datum { case .date(let value) where isDate: value; case .number(let value) where !isDate: value; default: nil } }
            if scale.isDate {
                if scale.unit == nil { scale.unit = Self.unit(of: numbers, calendar) }
            } else if scale.step == nil {
                scale.step = zip(numbers.sorted(), numbers.sorted().dropFirst()).map { $1 - $0 }.filter { $0 > 0 }.min()
            }
            return numbers
        case .stride(let step): return scale.isDate ? Ticks.multiples(of: step * every(step), from: low, to: high, roundLower: roundLower, roundUpper: roundUpper, most: most + 2) : numbers(step)
        case .units(let component, let count, let own): return scale.isDate ? dates(.init(component: component, count: max(count, 1)), own ?? calendar) : numbers(Double(max(count, 1)))
        case .automatic(let minimum, let count):
            let desired = max(count ?? room, 1)
            if scale.isDate {
                guard high > low else { return [low] }
                return dates(Ticks.unit(span, desired: desired, minimum: smallestUnit), calendar)
            }
            if scale.kind == .log { return Ticks.logarithmic(from: low, to: high, desired: desired, roundLower: roundLower, roundUpper: roundUpper) }
            if case .symmetricLog(let slope) = scale.kind { return Ticks.symmetricLogarithmic(from: low, to: high, slope: slope, desired: desired, roundLower: roundLower, roundUpper: roundUpper) }
            return numbers(Ticks.step(span, desired: desired, minimum: minimum ?? 0, isWhole: scale.isWhole))
        }
    }
    /// Within the unit that the bars stand for there is nothing to mark.
    private var smallestUnit: Ticks.Unit? {
        marks.lazy.compactMap { mark in [mark.x.first, mark.y.first, mark.z.first].compactMap { $0?.interval?.unit }.min { Ticks.seconds($0) < Ticks.seconds($1) } }.first.map { Ticks.Unit(component: $0) }
    }
    /// The largest unit that all dates are the start of.
    private static func unit(of dates: [Double], _ calendar: Calendar) -> Ticks.Unit {
        let dates = dates.map(Date.init(timeIntervalSinceReferenceDate:))
        return Ticks.Unit(component: [Calendar.Component.year, .month, .day, .hour, .minute].first { unit in dates.allSatisfy { calendar.dateInterval(of: unit, for: $0)?.start == $0 } } ?? .second)
    }

    private func planned(_ group: _AxisGroup, _ values: [_Datum], _ axis: Axis, _ scale: PositionScale) -> [PlannedValue] {
        let planned = values.enumerated().map { index, datum in
            let value = AxisValue(datum: datum, index: index, count: values.count)
            return PlannedValue(value: value, next: scale.isCategory ? nil : index + 1 < values.count ? values[index + 1] : scale.domain[1]) { group.content?(value) ?? self.usual(group, scale, axis) }
        }
        guard scale.isCategory, let last = planned.last, last.value.datum == scale.categories.last else { return planned }
        // Names have lines on both of their sides.
        var end = PlannedValue(value: last.value, next: nil) {
            last.parts.filter { part in switch part.kind { case .grid(let isCentered, _), .tick(let isCentered, _, _): !isCentered; case .label: false } }
        }
        end.isEnd = true
        return planned + [end]
    }
    private func usual(_ group: _AxisGroup, _ scale: PositionScale, _ axis: Axis) -> [_AxisPart] {
        let label = _AxisPart(.label(.init(content: group.format.map { .format($0) } ?? .value)))
        if scale.isCategory, axis == .vertical { return group.stroke == nil ? [label] : [.init(.tick(isCentered: false, .automatic, group.stroke)), label] }
        let grid = _AxisPart(.grid(isCentered: false, group.stroke))
        return axis == .vertical ? [grid, label] : [grid, .init(.tick(isCentered: false, .automatic, group.stroke)), label]
    }

    // MARK: Texts

    /// How a value is written at an axis: numbers with as many digits as its steps have, dates as much as tells them apart.
    func text(_ datum: _Datum, _ scale: PositionScale) -> Text {
        switch datum {
        case .category(let name): return scale.isKey ? Text(LocalizedStringKey(name)) : Text(verbatim: name)
        case .number(let value): return Text(verbatim: number(value, step: scale.isLogarithmic ? nil : scale.step))
        case .date(let time):
            let date = Date(timeIntervalSinceReferenceDate: time)
            var style = Date.FormatStyle.dateTime.locale(locale)
            (style.calendar, style.timeZone) = (scale.calendar, scale.calendar.timeZone)
            switch scale.unit?.component {
            case .year?, .yearForWeekOfYear?, .era?: style = style.year()
            case .month?, .quarter?: style = style.month(.abbreviated)
            case .hour?: style = style.hour()
            case .minute?: style = style.hour().minute()
            case .second?, .nanosecond?: style = style.hour().minute().second()
            default: style = style.month(.abbreviated).day()
            }
            return Text(verbatim: date.formatted(style))
        }
    }
    func number(_ value: Double, step: Double?) -> String {
        let size = max(abs(value), step ?? 0), style = FloatingPointFormatStyle<Double>.number.locale(locale)
        if let text = scientific(value, size, style) { return text }
        guard let step, step > 0 else { return value.formatted(style.precision(.significantDigits(1...6))) }
        var digits = 0
        while digits < 9, abs((step * pow(10, Double(digits))).rounded() - step * pow(10, Double(digits))) > 1e-6 * step * pow(10, Double(digits)) { digits += 1 }
        return value.formatted(style.precision(.fractionLength(digits)))
    }
    /// So large and so small numbers are written with a power of ten.
    private func scientific(_ value: Double, _ size: Double, _ style: FloatingPointFormatStyle<Double>) -> String? {
        size >= 1e15 || size > 0 && size < 1e-6 ? value.formatted(style.notation(.scientific).precision(.significantDigits(1...3))) : nil
    }
    /// A number by itself: three digits after the point, and more where these would all be zeros.
    private func number(spoken value: Double) -> String {
        let size = abs(value), style = FloatingPointFormatStyle<Double>.number.locale(locale)
        return scientific(value, size, style) ?? value.formatted(style.precision(size > 0 && size < 0.1 ? .significantDigits(1...3) : .fractionLength(0...3)))
    }
    /// How a value is read out.
    func spoken(_ value: Encoded) -> Text {
        func one(_ datum: _Datum) -> Text {
            switch datum {
            case .category(let name): return value.isKey ? Text(LocalizedStringKey(name)) : Text(verbatim: name)
            case .number(let value): return Text(verbatim: number(spoken: value))
            case .date(let time):
                var style = Date.FormatStyle.dateTime.locale(locale)
                let calendar = value.interval?.calendar ?? calendar
                (style.calendar, style.timeZone) = (calendar, calendar.timeZone)
                switch value.interval?.unit {
                case .year?: style = style.year()
                case .month?, .quarter?: style = style.month(.wide).year()
                case .hour?, .minute?, .second?: style = style.month(.wide).day().hour().minute()
                case .some: style = style.weekday(.wide).month(.wide).day()
                case nil:
                    let date = Date(timeIntervalSinceReferenceDate: time)
                    style = style.month(.wide).day().year()
                    if calendar.startOfDay(for: date) != date { style = style.hour().minute() }
                }
                return Text(verbatim: Date(timeIntervalSinceReferenceDate: time).formatted(style))
            }
        }
        guard let interval = value.interval, interval.unit == nil else { return one(value.original) }
        return one(value.datum) + Text(verbatim: " – ") + one(interval.end)
    }
}
