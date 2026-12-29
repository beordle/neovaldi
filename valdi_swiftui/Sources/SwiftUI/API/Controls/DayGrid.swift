import Foundation

/// A month with the chosen day in it.
struct DayPicker: View {
    let configuration: DatePickerStyleConfiguration
    @Environment(\.self) private var environment
    var body: some View {
        let calendar = DateTexts(environment).calendar, parts = configuration.parts(calendar)
        DayGrid(name: configuration.label.name, first: configuration.selection, follows: calendar.startOfDay(for: configuration.selection), isOn: { calendar.isDate($0, inSameDayAs: configuration.selection) }, isOut: { parts.isOut($0, $1) }) {
            configuration.select(parts.on($0), calendar)
        }
    }
}

/// The days of a month in weeks, arrows to the months beside it, and wheels to one far away.
struct DayGrid: View {
    let name: String
    /// The month of this day shows first.
    let first: Date
    /// When this day becomes another one, its month shows, wherever the user had turned.
    var follows: Date?
    let isOn: (Date) -> Bool
    let isOut: (Date, Calendar.Component) -> Bool
    let choose: (Date) -> Void
    @State private var turnedTo: Date?
    @State private var choosesMonth = false
    @Environment(\.self) private var environment
    private static let row: CGFloat = 44

    var body: some View {
        let texts = DateTexts(environment), calendar = texts.calendar, month = turnedTo ?? first
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { withAnimation(.snappy) { choosesMonth.toggle() } } label: {
                    HStack(spacing: 5) {
                        Text(verbatim: texts.text(month, "yMMMM")).font(.headline).foregroundStyle(choosesMonth ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.primary))
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(.tint).rotationEffect(.degrees(choosesMonth ? 90 : 0))
                    }.padding(.leading, 6).frame(height: Self.row)
                }.buttonStyle(.plain)
                Spacer()
                if !choosesMonth {
                    arrow("chevron.left", texts.name("上个月", "Previous Month"), -1, month, calendar)
                    arrow("chevron.right", texts.name("下个月", "Next Month"), 1, month, calendar)
                }
            }.font(.body)
            if choosesMonth {
                let configuration = DatePickerStyleConfiguration(label: .init(view: AnyView(EmptyView()), name: name), minimumDate: nil, maximumDate: nil, displayedComponents: .date,
                                                                 selection: Binding(get: { month }, set: { turnedTo = $0 }))
                MonthWheels(configuration: configuration).frame(height: 20 + 6 * Self.row)
            } else {
                HStack(spacing: 0) {
                    let weekdays = texts.weekdays
                    ForEach(weekdays.indices, id: \.self) { Text(verbatim: weekdays[$0]).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.tertiary).frame(maxWidth: .infinity) }
                }.frame(height: 20)
                days(month, texts)
            }
        }.onChange(of: follows) { _, day in
            if let day, let turnedTo, !calendar.isDate(day, equalTo: turnedTo, toGranularity: .month) { self.turnedTo = nil }
        }
    }
    private func arrow(_ symbol: String, _ name: String, _ months: Int, _ month: Date, _ calendar: Calendar) -> some View {
        let next = calendar.date(byAdding: .month, value: months, to: month) ?? month
        return Button { turnedTo = next } label: { Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).frame(width: 40, height: Self.row) }
            .disabled(isOut(next, .month)).accessibilityLabel(Text(verbatim: name))
    }
    private func days(_ month: Date, _ texts: DateTexts) -> some View {
        let calendar = texts.calendar, start = calendar.date(from: calendar.dateComponents([.era, .year, .month], from: month)) ?? month
        let count = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        let before = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7, weeks = (before + count + 6) / 7
        return VStack(spacing: 0) {
            ForEach(0..<weeks, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { weekday in
                        let day = week * 7 + weekday - before
                        if day >= 0, day < count, let date = calendar.date(byAdding: .day, value: day, to: start) {
                            DayCell(number: day + 1, isOn: isOn(date), isToday: calendar.isDateInToday(date), name: texts.text(date, "yMMMMdEEEE")) {
                                // The month stays, whichever days are chosen in it.
                                turnedTo = month
                                choose(date)
                            }.disabled(isOut(date, .day))
                        } else { Color.clear.frame(height: Self.row) }
                    }
                }
            }
            // As high for every month, so that the arrows stay where they are.
            if weeks < 6 { Color.clear.frame(height: CGFloat(6 - weeks) * Self.row) }
        }.id(start)
    }
    private struct DayCell: View {
        let number: Int
        let isOn, isToday: Bool
        let name: String
        let choose: () -> Void
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            Button(action: choose) {
                Text(verbatim: "\(number)").font(.system(size: isOn ? 22 : 20, weight: isOn ? .medium : .regular))
                    .foregroundStyle(!isEnabled ? AnyShapeStyle(Color.tertiary) : isOn && isToday ? AnyShapeStyle(Color.white) : isOn || isToday ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.primary))
                    .frame(maxWidth: .infinity, minHeight: DayGrid.row)
                    .background { if isOn { Circle().fill(isToday ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(TintShapeStyle().opacity(0.15))) } }
            }.buttonStyle(.plain).accessibility(["accessibilityLabel": .string(name), "accessibilityStateSelected": .bool(isOn)])
        }
    }
}
/// The month and the year alone.
private struct MonthWheels: View {
    let configuration: DatePickerStyleConfiguration
    @Environment(\.self) private var environment
    var body: some View {
        let texts = DateTexts(environment), calendar = texts.calendar, parts = configuration.parts(calendar), now = parts.parts, months = texts.months
        let isYearFirst = texts.pattern("yMMMM").first == "y"
        ZStack {
            WheelBand()
            HStack(spacing: 0) {
                if isYearFirst { year(texts, now.year ?? 1, parts) }
                TextWheel(name: texts.name("月", "Month"), count: months.count, isEndless: true, selected: (now.month ?? 1) - 1, longest: months.max { $0.count < $1.count } ?? "", text: { months[$0 % months.count] },
                          select: { configuration.selection = parts.with(.month, $0 + 1) })
                if !isYearFirst { year(texts, now.year ?? 1, parts) }
            }
        }
    }
    private func year(_ texts: DateTexts, _ year: Int, _ parts: DateParts) -> some View {
        TextWheel(name: texts.name("年", "Year"), count: 9999, selected: year - 1, longest: "0000年", text: { "\($0 + 1)" + (texts.isChinese ? "年" : "") }, select: { configuration.selection = parts.with(.year, $0 + 1) })
    }
}

// MARK: Several days

/// Any number of days. Each is kept as its day, month, year, era and calendar.
public struct MultiDatePicker<Label: View>: View {
    let selection: Binding<Set<DateComponents>>
    let least, end: Date?
    nonisolated(unsafe) let label: Label
    @Environment(\.self) private var environment
    @State private var opened = Date()

    nonisolated private init(_ selection: Binding<Set<DateComponents>>, _ least: Date?, _ end: Date?, _ label: Label) {
        (self.selection, self.least, self.end, self.label) = (selection, least, end, label)
    }
    @MainActor @preconcurrency public var body: some View {
        Named(label) { name in grid(name ?? "") }
    }
    private func grid(_ name: String) -> some View {
        let calendar = DateTexts(environment).calendar
        let chosen = selection.wrappedValue.compactMap { calendar.date(from: $0) }
        let all = Set(chosen.map { calendar.startOfDay(for: $0) })
        let now = max(opened, least ?? opened), start = end.map { min(now, $0.addingTimeInterval(-1)) } ?? now
        return DayGrid(name: name, first: chosen.min() ?? start, isOn: { all.contains(calendar.startOfDay(for: $0)) }, isOut: { date, part in
            if let least, calendar.compare(date, to: least, toGranularity: part) == .orderedAscending { return true }
            guard let end else { return false }
            let start = calendar.dateInterval(of: part, for: date)?.start ?? date
            return start >= end
        }) { date in
            if all.contains(calendar.startOfDay(for: date)) {
                selection.wrappedValue = selection.wrappedValue.filter { calendar.date(from: $0).map { !calendar.isDate($0, inSameDayAs: date) } ?? true }
            } else { selection.wrappedValue.insert(calendar.dateComponents([.calendar, .era, .year, .month, .day], from: date)) }
        }
    }
}
extension MultiDatePicker {
    nonisolated public init(selection: Binding<Set<DateComponents>>, @ViewBuilder label: () -> Label) { self.init(selection, nil, nil, label()) }
    nonisolated public init(selection: Binding<Set<DateComponents>>, in bounds: Range<Date>, @ViewBuilder label: () -> Label) { self.init(selection, bounds.lowerBound, bounds.upperBound, label()) }
    nonisolated public init(selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>, @ViewBuilder label: () -> Label) { self.init(selection, bounds.lowerBound, nil, label()) }
    nonisolated public init(selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>, @ViewBuilder label: () -> Label) { self.init(selection, nil, bounds.upperBound, label()) }
}
extension MultiDatePicker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>) { self.init(selection, nil, nil, Text(titleKey)) }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) { self.init(selection, bounds.lowerBound, bounds.upperBound, Text(titleKey)) }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) { self.init(selection, bounds.lowerBound, nil, Text(titleKey)) }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>) { self.init(selection, nil, bounds.upperBound, Text(titleKey)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>) { self.init(selection, nil, nil, Text(title)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) { self.init(selection, bounds.lowerBound, bounds.upperBound, Text(title)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) { self.init(selection, bounds.lowerBound, nil, Text(title)) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>) { self.init(selection, nil, bounds.upperBound, Text(title)) }
}
