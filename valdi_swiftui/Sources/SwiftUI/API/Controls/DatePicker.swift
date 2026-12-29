import Foundation

public struct DatePickerComponents: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let hourAndMinute = DatePickerComponents(rawValue: 1), date = DatePickerComponents(rawValue: 2)
}

public struct DatePicker<Label: View>: View {
    public typealias Components = DatePickerComponents
    let selection: Binding<Date>
    let least, most: Date?
    let components: Components
    nonisolated(unsafe) let label: Label
    @Environment(\.datePickerStyle) private var style

    nonisolated private init(_ selection: Binding<Date>, _ least: Date?, _ most: Date?, _ components: Components, _ label: Label) {
        (self.selection, self.least, self.most, self.components, self.label) = (selection, least, most, components, label)
    }
    @MainActor @preconcurrency public var body: some View { Named(label) { name in styled(style, name ?? "") } }
    private func styled<S: DatePickerStyle>(_ style: S, _ name: String) -> AnyView {
        let configuration = DatePickerStyleConfiguration(label: .init(view: AnyView(TitleAndDetails(label: label)), name: name), minimumDate: least, maximumDate: most,
                                                         displayedComponents: components, selection: selection)
        return AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(DatePickerStyleKey.self))
    }
}
extension DatePicker {
    nonisolated public init(selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.init(selection, nil, nil, displayedComponents, label())
    }
    nonisolated public init(selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.init(selection, range.lowerBound, range.upperBound, displayedComponents, label())
    }
    nonisolated public init(selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.init(selection, range.lowerBound, nil, displayedComponents, label())
    }
    nonisolated public init(selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.init(selection, nil, range.upperBound, displayedComponents, label())
    }
}
extension DatePicker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection, nil, nil, displayedComponents, Text(titleKey))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection, range.lowerBound, range.upperBound, displayedComponents, Text(titleKey))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection, range.lowerBound, nil, displayedComponents, Text(titleKey))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection, nil, range.upperBound, displayedComponents, Text(titleKey))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection, nil, nil, displayedComponents, Text(title))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection, range.lowerBound, range.upperBound, displayedComponents, Text(title))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection, range.lowerBound, nil, displayedComponents, Text(title))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection, nil, range.upperBound, displayedComponents, Text(title))
    }
}

// MARK: Styles

@MainActor @preconcurrency public protocol DatePickerStyle {
    associatedtype Body: View
    typealias Configuration = DatePickerStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct DatePickerStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel, NamedLabel { nonisolated let view: AnyView; nonisolated let name: String; public var body: some View { view } }
    public let label: Label
    public let minimumDate, maximumDate: Date?
    public let displayedComponents: DatePickerComponents
    @Binding public var selection: Date
    init(label: Label, minimumDate: Date?, maximumDate: Date?, displayedComponents: DatePickerComponents, selection: Binding<Date>) {
        (self.label, self.minimumDate, self.maximumDate, self.displayedComponents, _selection) = (label, minimumDate, maximumDate, displayedComponents, selection)
    }
}
private enum DatePickerStyleKey: StyleKey { typealias Style = any DatePickerStyle; static var defaultValue: StyleChain<any DatePickerStyle> { StyleChain(DefaultDatePickerStyle()) } }
extension EnvironmentValues { fileprivate var datePickerStyle: any DatePickerStyle { self[DatePickerStyleKey.self].style } }
extension View { nonisolated public func datePickerStyle<S: DatePickerStyle>(_ style: S) -> some View { styled(DatePickerStyleKey.self, style) } }

/// The compact style.
public struct DefaultDatePickerStyle: DatePickerStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { CompactDatePickerStyle().makeBody(configuration: configuration) }
}
/// The date and the time, each in a capsule that opens a calendar or a wheel.
public struct CompactDatePickerStyle: DatePickerStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        LabeledControl(label: configuration.label) {
            HStack(spacing: 6) {
                if configuration.displayedComponents.contains(.date) { DateCapsule(configuration: configuration) }
                if configuration.displayedComponents.contains(.hourAndMinute) { TimeCapsule(configuration: configuration) }
            }
        }
    }
}
/// The parts of the date side by side, each a wheel.
public struct WheelDatePickerStyle: DatePickerStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { LabeledControl(label: configuration.label) { DateWheels(configuration: configuration).frame(maxWidth: 320).frame(maxWidth: .infinity) } }
}
/// A month of days, and the time below it.
public struct GraphicalDatePickerStyle: DatePickerStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 8) {
            if configuration.displayedComponents.contains(.date) { DayPicker(configuration: configuration) }
            if configuration.displayedComponents.contains(.hourAndMinute) {
                if configuration.displayedComponents.contains(.date) { TimeRow(configuration: configuration) } else { DateWheels(configuration: configuration) }
            }
        }
    }
}
extension DatePickerStyle where Self == DefaultDatePickerStyle { @MainActor @preconcurrency public static var automatic: DefaultDatePickerStyle { DefaultDatePickerStyle() } }
extension DatePickerStyle where Self == CompactDatePickerStyle { @MainActor @preconcurrency public static var compact: CompactDatePickerStyle { CompactDatePickerStyle() } }
extension DatePickerStyle where Self == WheelDatePickerStyle { @MainActor @preconcurrency public static var wheel: WheelDatePickerStyle { WheelDatePickerStyle() } }
extension DatePickerStyle where Self == GraphicalDatePickerStyle { @MainActor @preconcurrency public static var graphical: GraphicalDatePickerStyle { GraphicalDatePickerStyle() } }

// MARK: Parts

extension DatePickerStyleConfiguration {
    @MainActor func parts(_ calendar: Calendar) -> DateParts { DateParts(calendar: calendar, date: selection, least: minimumDate, most: maximumDate) }
    @MainActor func select(_ date: Date, _ calendar: Calendar) {
        let date = parts(calendar).allowed(date)
        if date != selection { selection = date }
    }
    /// The same date, one part of it alone.
    func only(_ components: DatePickerComponents) -> Self {
        Self(label: label, minimumDate: minimumDate, maximumDate: maximumDate, displayedComponents: components, selection: $selection)
    }
}
private struct DateCapsule: View {
    let configuration: DatePickerStyleConfiguration
    @Environment(\.self) private var environment
    var body: some View {
        let texts = DateTexts(environment)
        CardAnchor(name: configuration.label.name, value: texts.text(configuration.selection, "yMMMd"), width: 344) {
            DayPicker(configuration: configuration).padding(EdgeInsets(top: 14, leading: 14, bottom: 10, trailing: 14))
        }
    }
}
private struct TimeCapsule: View {
    let configuration: DatePickerStyleConfiguration
    @Environment(\.self) private var environment
    var body: some View {
        let texts = DateTexts(environment)
        CardAnchor(name: configuration.label.name, value: texts.text(configuration.selection, "jmm"), width: 230) {
            DateWheels(configuration: configuration.only(.hourAndMinute)).padding(.horizontal, 14).padding(.vertical, 6)
        }
    }
}
private struct TimeRow: View {
    let configuration: DatePickerStyleConfiguration
    @Environment(\.self) private var environment
    var body: some View { HStack { Text(verbatim: DateTexts(environment).name("时间", "Time")); Spacer(); TimeCapsule(configuration: configuration) } }
}

/// A capsule with a value that opens a card of glass beside it.
struct CardAnchor<Card: View>: View {
    let name, value: String
    let width: CGFloat
    @ViewBuilder let card: () -> Card
    @State private var place: CGRect?
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        let isOpen = place != nil
        let close = { withAnimation(.snappy(duration: 0.2)) { place = nil } }
        PresentingView(content: Text(verbatim: value).monospacedDigit().lineLimit(1).foregroundStyle(!isEnabled ? AnyShapeStyle(Color.tertiary) : isOpen ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.primary))
            .padding(.horizontal, 12).padding(.vertical, 6).background(Color.faintFill, in: Capsule())
            .modifier(GestureModifier { ["onTap": { event in withAnimation(.bouncy(duration: 0.35)) { place = event.place } }] })
            .accessibility(["accessibilityCategory": .string("button"), "accessibilityLabel": .string(name), "accessibilityValue": .string(value)]),
                       presentation: place.map { Presentation(kind: .menu($0, .besideContent), view: card().modifier(PresentationTraitsModifier(traits: PresentationTraits(width: width))), dismiss: close) })
    }
}

/// The wheels of a date, in the order in which the language writes its parts.
struct DateWheels: View {
    let configuration: DatePickerStyleConfiguration
    @Environment(\.self) private var environment
    /// The middle of the days that a wheel of days has. It moves before the chosen day gets near the first or the last of them.
    @State private var origin: Date?
    private static let days = 10_000

    var body: some View {
        let texts = DateTexts(environment), shown = configuration.displayedComponents
        ZStack {
            WheelBand()
            HStack(spacing: 0) {
                if shown == [.date] {
                    ForEach(order(texts.pattern("yMMMMd"), "yMd"), id: \.self) { part($0, texts) }
                } else {
                    // The days have what the columns of the time leave, which are as wide as their numbers.
                    let hasDays = shown.contains(.date)
                    if hasDays { day(texts) }
                    ForEach(order(texts.pattern("jmm"), "hma"), id: \.self) { part($0, texts).fixedSize(horizontal: hasDays, vertical: false) }
                }
            }.padding(.horizontal, 8)
        }.frame(height: WheelItem.height)
    }
    /// The letters of a pattern that are parts of a date, one of each. Hours have several, months too.
    private func order(_ pattern: String, _ wanted: String) -> [Character] {
        var order: [Character] = []
        for letter in pattern {
            let part: Character = "HKk".contains(letter) ? "h" : letter == "L" ? "M" : "bB".contains(letter) ? "a" : letter
            if wanted.contains(part), !order.contains(part) { order.append(part) }
        }
        return order
    }
    private func name(_ part: String) -> String { configuration.label.name.isEmpty ? part : configuration.label.name + ", " + part }

    @ViewBuilder private func part(_ part: Character, _ texts: DateTexts) -> some View {
        let calendar = texts.calendar, parts = configuration.parts(calendar), now = parts.parts
        let set = { (component: Calendar.Component, value: Int) in configuration.select(parts.with(component, value), calendar) }
        switch part {
        case "y":
            TextWheel(name: name(texts.name("年", "Year")), count: 9999, selected: (now.year ?? 1) - 1, longest: texts.isChinese ? "0000年" : "0000", text: { "\($0 + 1)" + (texts.isChinese ? "年" : "") },
                      isOff: { parts.isOut(parts.with(.year, $0 + 1), .year) }, select: { set(.year, $0 + 1) })
        case "M":
            let months = texts.months
            TextWheel(name: name(texts.name("月", "Month")), count: months.count, isEndless: true, selected: (now.month ?? 1) - 1, longest: months.max { $0.count < $1.count } ?? "", text: { months[$0 % months.count] },
                      isOff: { parts.isOut(parts.with(.month, $0 + 1), .month) }, select: { set(.month, $0 + 1) })
        case "d":
            let days = parts.daysInMonth
            TextWheel(name: name(texts.name("日", "Day")), count: calendar.maximumRange(of: .day)?.count ?? 31, isEndless: true, selected: (now.day ?? 1) - 1, longest: texts.isChinese ? "00日" : "00",
                      text: { "\($0 + 1)" + (texts.isChinese ? "日" : "") }, isOff: { $0 >= days || parts.isOut(parts.with(.day, $0 + 1), .day) }, select: { set(.day, $0 + 1) })
        case "h":
            let isShort = texts.countsToTwelve, half = (now.hour ?? 0) / 12
            TextWheel(name: name(texts.name("小时", "Hour")), count: isShort ? 12 : 24, isEndless: true, selected: (now.hour ?? 0) % (isShort ? 12 : 24), longest: "00",
                      text: { isShort ? "\($0 == 0 ? 12 : $0)" : $0 < 10 ? "0\($0)" : "\($0)" }, isOff: { parts.isOut(parts.with(.hour, isShort ? half * 12 + $0 : $0), .hour) },
                      select: { set(.hour, isShort ? half * 12 + $0 : $0) })
        case "m":
            TextWheel(name: name(texts.name("分钟", "Minute")), count: 60, isEndless: true, selected: now.minute ?? 0, longest: "00", text: { $0 < 10 ? "0\($0)" : "\($0)" },
                      isOff: { parts.isOut(parts.with(.minute, $0), .minute) }, select: { set(.minute, $0) })
        default:
            let halves = texts.halves, hour = (now.hour ?? 0) % 12
            TextWheel(name: name(texts.name("上午或下午", "AM/PM")), count: 2, selected: (now.hour ?? 0) / 12, longest: halves.max { $0.count < $1.count } ?? "", text: { halves[$0] },
                      isOff: { parts.isOut(parts.with(.hour, $0 * 12 + hour), .hour) }, select: { set(.hour, $0 * 12 + hour) })
        }
    }
    @ViewBuilder private func day(_ texts: DateTexts) -> some View {
        let calendar = texts.calendar, parts = configuration.parts(calendar), date = configuration.selection
        let between = { (from: Date, to: Date) in calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0 }
        let middle = self.origin.flatMap { abs(between($0, date)) < Self.days / 2 - 1000 ? $0 : nil } ?? date, first = calendar.startOfDay(for: middle), selected = between(first, date)
        let at = { (index: Int) in calendar.date(byAdding: .day, value: index - Self.days / 2, to: first) ?? first }
        TextWheel(name: name(texts.name("日期", "Date")), count: Self.days, base: between(Date(timeIntervalSinceReferenceDate: 0), first), selected: selected + Self.days / 2, alignment: .trailing, longest: texts.isChinese ? "00月00日 周三" : "Wed, May 00",
                  text: { calendar.isDateInToday(at($0)) ? texts.name("今天", "Today") : texts.text(at($0), "MMMdEEE") },
                  isOff: { parts.isOut(at($0), .day) }, select: { configuration.select(parts.on(at($0)), calendar) })
            .onChange(of: middle, initial: true) { self.origin = middle }
    }
}
