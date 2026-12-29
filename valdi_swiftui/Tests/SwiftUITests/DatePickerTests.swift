import Foundation
import Testing
@testable import SwiftUI

@MainActor struct DatePickerTests {
    static let zone = TimeZone(identifier: "UTC")!
    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 9, _ minute: Int = 41) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
    private final class Box { var date: Date; init(_ date: Date) { self.date = date } }
    private struct Page<Content: View>: View {
        let box: Box
        let locale: String
        @ViewBuilder let content: (Binding<Date>) -> Content
        @State private var turn = 0
        var body: some View {
            let _ = turn
            content(Binding(get: { box.date }, set: { box.date = $0; turn += 1 })).environment(\.locale, Locale(identifier: locale)).environment(\.timeZone, zone)
                .environment(\.calendar, Calendar(identifier: .gregorian))
        }
    }
    private func screen<V: View>(_ box: Box, _ locale: String = "en_US", @ViewBuilder _ content: @escaping (Binding<Date>) -> V) -> Screen {
        Screen(CGSize(width: 400, height: 800)) { Page(box: box, locale: locale, content: content) }
    }

    /// In the order and the words of each language.
    @Test func theWordsOfADateAreThoseOfTheLanguage() {
        func texts(_ locale: String) -> DateTexts {
            var environment = EnvironmentValues()
            (environment.locale, environment.calendar, environment.timeZone) = (Locale(identifier: locale), Calendar(identifier: .gregorian), Self.zone)
            return DateTexts(environment)
        }
        let english = texts("en_US"), chinese = texts("zh_CN"), date = Self.date(2026, 12, 9)
        #expect(english.months.count == 12 && english.months[4] == "May" && english.halves == ["AM", "PM"] && english.weekdays == ["S", "M", "T", "W", "T", "F", "S"])
        #expect(english.order(.wholeDate) == [.month, .day, .year] && english.order(.time) == [.hour, .minute, .amPM] && english.countsToTwelve)
        #expect(chinese.halves == ["上午", "下午"] && chinese.order(.wholeDate) == [.year, .month, .day] && chinese.order(.time) == [.hour, .minute] && !chinese.countsToTwelve)
        #expect(english.text(date, .wholeDay) == "Wednesday, December 9, 2026" && chinese.text(date, .wholeDay) == "2026年12月9日 星期三" && chinese.text(date, .shortDay) == "12月9日 周三")
    }
    @Test func aCompactPickerShowsADateAndATime() {
        let box = Box(Self.date(2026, 12, 9))
        let english = screen(box) { DatePicker("Due", selection: $0) }
        #expect(english.texts.first == "Due" && english.texts[1] == "Dec 9, 2026" && english.texts[2].hasPrefix("9:41") && english.texts.count == 3)
        #expect(screen(box, "zh_CN") { DatePicker("Due", selection: $0, displayedComponents: .date) }.texts == ["Due", "2026年12月9日"])
        #expect(screen(box, "zh_CN") { DatePicker("Due", selection: $0, displayedComponents: .hourAndMinute).labelsHidden() }.texts == ["09:41"])
        // Its parts are called what the picker is, and say their value.
        let button = english.all.first { $0.attributes["accessibilityCategory"] as? String == "button" }!
        #expect(button.attributes["accessibilityLabel"] as? String == "Due" && button.attributes["accessibilityValue"] as? String == "Dec 9, 2026")
    }

    @Test func aDayIsChosenInTheCard() {
        let box = Box(Self.date(2026, 12, 9))
        let screen = screen(box) { DatePicker("Due", selection: $0, in: Self.date(2026, 11, 20)...Self.date(2027, 1, 5), displayedComponents: .date) }
        screen.send("onTap", to: "Dec 9, 2026")
        #expect(screen.panes.count == 1 && screen.panes[0].width == 344)
        #expect(screen.texts.contains("December 2026") && screen.texts.filter { $0 == "31" }.count == 1)
        screen.send("onTap", to: "24")
        #expect(box.date == Self.date(2026, 12, 24))
        // The month after, of which only five days are left, and the one before.
        screen.send("onTap", toNamed: "Next Month")
        #expect(screen.texts.contains("January 2027"))
        func isOff(_ day: String) -> Bool { screen.all.first { ($0.attributes["accessibilityLabel"] as? String)?.contains("January \(day),") == true }!.attributes["accessibilityStateDisabled"] as? Bool == true }
        #expect(isOff("6") && !isOff("5"))
        screen.send("onTap", to: "5")
        #expect(box.date == Self.date(2027, 1, 5))
        #expect(screen.texts.contains("Jan 5, 2027"))
    }

    /// December of 2026 begins on a Tuesday.
    @Test func weeksBeginWithTheDayOfTheCalendar() {
        let box = Box(Self.date(2026, 12, 9))
        func column(_ first: Int) -> CGFloat {
            Screen(CGSize(width: 350, height: 800)) {
                Page(box: box, locale: "en_US") { date in
                    DatePicker("Due", selection: date, displayedComponents: .date).datePickerStyle(.graphical).environment(\.calendar, { var calendar = Calendar(identifier: .gregorian); calendar.firstWeekday = first; return calendar }())
                }
            }.text("1").midX
        }
        #expect(column(1) == 125 && column(2) == 75)
    }

    private func wheels(_ screen: Screen) -> [RecordingBackend.Node] { screen.all.filter { $0.name == "scroll" && $0.attributes["accessibilityCategory"] as? String == "input" } }
    private func turn(_ screen: Screen, _ wheel: Int, by rows: Int) {
        let node = wheels(screen)[wheel], y = (node.attributes["contentOffsetY"] as! Double) + Double(rows) * 32
        screen.session.event(element: node.id, name: "onScroll", arguments: #"[{"y":\#(y)}]"#)
        screen.session.event(element: node.id, name: "onDragEnd", arguments: #"[{"y":\#(y + 5),"velocityY":0}]"#)
        screen.session.update()
    }

    @Test func wheelsTurnTheParts() {
        let box = Box(Self.date(2026, 1, 31))
        let screen = screen(box) { DatePicker("Due", selection: $0, displayedComponents: .date).datePickerStyle(.wheel) }
        #expect(wheels(screen).map { $0.attributes["accessibilityLabel"] as? String } == ["Due, Month", "Due, Day", "Due, Year"])
        #expect(wheels(screen).map { $0.attributes["accessibilityValue"] as? String } == ["January", "31", "2026"])
        // There is no 31st of February.
        turn(screen, 0, by: 1)
        #expect(box.date == Self.date(2026, 2, 28))
        turn(screen, 0, by: -2)
        #expect(box.date == Self.date(2026, 12, 28))
        turn(screen, 2, by: 1)
        #expect(box.date == Self.date(2027, 12, 28))
        #expect(wheels(screen)[0].place.height == 216)
    }

    @Test func aWheelTurnsBackFromWhatIsNotAllowed() {
        let box = Box(Self.date(2026, 6, 15, 9))
        let screen = screen(box, "de_DE") { DatePicker("Due", selection: $0, in: Self.date(2026, 6, 15, 8, 0)..., displayedComponents: .hourAndMinute).datePickerStyle(.wheel) }
        #expect(wheels(screen).count == 2)
        let before = wheels(screen)[0].attributes["contentOffsetY"] as! Double
        turn(screen, 0, by: -4)
        #expect(box.date == Self.date(2026, 6, 15, 8, 0))
        #expect(abs((wheels(screen)[0].attributes["contentOffsetY"] as! Double) - (before - 32)) < 0.1)
    }

    @Test func twelveHoursHaveTwoHalves() {
        let box = Box(Self.date(2026, 6, 15, 9))
        let screen = screen(box) { DatePicker("Due", selection: $0).datePickerStyle(.wheel) }
        #expect(wheels(screen).count == 4)
        #expect(wheels(screen).allSatisfy { $0.place.width > 30 } && wheels(screen)[0].place.width > 100)
        turn(screen, 3, by: 1)
        #expect(box.date == Self.date(2026, 6, 15, 21))
        turn(screen, 0, by: 3)
        #expect(box.date == Self.date(2026, 6, 18, 21))
    }

    @Test func theDaysReachAnyDate() {
        let box = Box(Self.date(2026, 3, 9)), far = Self.date(1990, 8, 2)
        let screen = screen(box) { date in VStack { DatePicker("Due", selection: date).datePickerStyle(.wheel); Button("Far") { date.wrappedValue = far } } }
        screen.send("onTap", to: "Far")
        #expect((wheels(screen)[0].attributes["accessibilityValue"] as? String)?.contains("Aug 2") == true && screen.texts.contains { $0.contains("Aug 3") })
        // On and on, further than the wheel has days at once, without a jump to another day.
        for _ in 0..<9 { turn(screen, 0, by: 900) }
        #expect(box.date == far.addingTimeInterval(8100 * 86400))
        turn(screen, 0, by: -1)
        #expect(box.date == far.addingTimeInterval(8099 * 86400))
    }

    @Test func aStyleOfTheAppsOwnMayUseThePicker() {
        struct Mine: DatePickerStyle {
            func makeBody(configuration: Configuration) -> some View {
                VStack { Text(verbatim: "Mine"); DatePicker(selection: configuration.$selection, displayedComponents: configuration.displayedComponents) { configuration.label } }
            }
        }
        #expect(screen(Box(Self.date(2026, 12, 9))) { DatePicker("Due", selection: $0, displayedComponents: .date).datePickerStyle(Mine()) }.texts == ["Mine", "Due", "Dec 9, 2026"])
    }

    @Test func theMonthFollowsADateThatTheAppSets() {
        let box = Box(Self.date(2026, 3, 9))
        let screen = screen(box) { date in VStack { DatePicker("Due", selection: date, displayedComponents: .date).datePickerStyle(.graphical); Button("Set") { date.wrappedValue = Self.date(2026, 8, 2) } } }
        screen.send("onTap", toNamed: "Next Month")
        #expect(screen.texts.contains("April 2026"))
        screen.send("onTap", to: "Set")
        #expect(screen.texts.contains("August 2026"))
    }

    @Test func theMonthStaysWhereDaysAreChosen() {
        struct Days: View {
            @State var days: Set<DateComponents> = [DateComponents(year: 2026, month: 3, day: 9), DateComponents(year: 2026, month: 6, day: 9)]
            var body: some View {
                MultiDatePicker("Days", selection: $days).environment(\.timeZone, DatePickerTests.zone).environment(\.locale, Locale(identifier: "en_US")).environment(\.calendar, Calendar(identifier: .gregorian))
            }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Days() }
        screen.send("onTap", to: "9")
        #expect(screen.texts.contains("March 2026"))
    }

    @Test func severalDays() {
        struct Days: View {
            @State var days: Set<DateComponents> = []
            var body: some View {
                VStack {
                    MultiDatePicker("Days", selection: $days, in: DatePickerTests.date(2026, 12, 3)..<DatePickerTests.date(2026, 12, 20, 0, 0))
                    Text(verbatim: days.compactMap(\.day).sorted().map { "\($0)" }.joined(separator: "+") + ".")
                }.environment(\.timeZone, DatePickerTests.zone).environment(\.locale, Locale(identifier: "en_US")).environment(\.calendar, Calendar(identifier: .gregorian))
            }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Days() }
        // Whatever day it is now, the month that shows has days that can be chosen.
        #expect(screen.texts.contains("December 2026"))
        for day in ["5", "7", "5", "19"] { screen.send("onTap", to: day) }
        #expect(screen.texts.last == "7+19.")
    }
}
