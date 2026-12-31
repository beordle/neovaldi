import Foundation
import SwiftUI
import Testing
@testable import Charts

/// Which values axes mark, and where scales put values.
struct ScaleTests {
    private func ticks(_ low: Double, _ high: Double, _ desired: Int = 5, isWhole: Bool = false, rounds: Bool = true) -> [Double] {
        Ticks.multiples(of: Ticks.step(high - low, desired: desired, isWhole: isWhole), from: low, to: high, roundLower: rounds, roundUpper: rounds)
    }
    static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        (calendar.timeZone, calendar.locale) = (TimeZone(identifier: zone)!, Locale(identifier: "en_US"))
        return calendar
    }
    private func date(_ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Double {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!.timeIntervalSinceReferenceDate
    }

    @Test func numbersAreMarkedAtRoundOnes() {
        #expect(ticks(0, 137) == [0, 50, 100, 150])
        #expect(ticks(0, 296) == [0, 100, 200, 300])
        #expect(ticks(0, 1) == [0, 0.5, 1] || ticks(0, 1) == [0, 0.2, 0.4, 0.6, 0.8, 1])
        #expect(ticks(-45, 80) == [-50, -25, 0, 25, 50, 75, 100])
        // Not 0.30000000000000004.
        #expect(ticks(0, 0.45, 6) == [0, 0.1, 0.2, 0.3, 0.4, 0.5])
        #expect(ticks(0, 9, rounds: false) == [0, 2, 4, 6, 8])
        #expect(ticks(0, 3, 9, isWhole: true) == [0, 1, 2, 3])
        #expect(ticks(0, 3_000_000_000) == [0, 1e9, 2e9, 3e9], "More than 32 bits hold")
        #expect(ticks(0, 6.02e23).count < 9)
        #expect(ticks(1e-9, 4e-9).count > 2)
        #expect(Ticks.step(0, desired: 5) == 1 && Ticks.step(.infinity, desired: 5) == 1)
        #expect(Ticks.multiples(of: 1, from: 0, to: 1e18, roundLower: true, roundUpper: true).isEmpty, "Nobody waits for so many")
        #expect(Ticks.step(1, desired: 5, minimum: 3) == 5)
    }
    @Test func powersOfTen() {
        #expect(Ticks.logarithmic(from: 1, to: 6561, desired: 5, roundLower: true, roundUpper: true) == [1, 10, 100, 1000, 10000])
        #expect(Ticks.logarithmic(from: 2, to: 40, desired: 6, roundLower: false, roundUpper: false).first == 2)
        #expect(Ticks.logarithmic(from: 0, to: 40, desired: 6, roundLower: false, roundUpper: false).isEmpty)
        // So short a part of the scale holds none of them.
        let short = Ticks.logarithmic(from: 1.2, to: 1.8, desired: 5, roundLower: false, roundUpper: false)
        #expect(short.count > 2 && short.allSatisfy { $0 >= 1.2 && $0 <= 1.8 }, "\(short)")
        var scale = PositionScale(.log)
        (scale.lower, scale.upper, scale.start, scale.end) = (1, 1000, 0, 300)
        #expect(abs(scale.position(10)! - 100) < 1e-9 && scale.position(0) == nil && scale.position(-5) == nil)
        #expect(scale.datum(at: 200) == .number(100) || abs(((scale.datum(at: 200)).flatMap { if case .number(let value) = $0 { value } else { nil } } ?? 0) - 100) < 1e-6)
    }
    @Test func powersOfTenOnBothSidesOfZero() {
        func marks(_ low: Double, _ high: Double, _ slope: Double = 1, rounds: Bool = true) -> [Double] { Ticks.symmetricLogarithmic(from: low, to: high, slope: slope, desired: 5, roundLower: rounds, roundUpper: rounds) }
        #expect(marks(0, 1e6) == [0, 1, 100, 10000, 1e6])
        #expect(marks(-1000, 1000) == [-1000, -10, 0, 10, 1000] || marks(-1000, 1000) == marks(-1000, 1000).reversed().map { -$0 } && marks(-1000, 1000).contains(0), "\(marks(-1000, 1000))")
        #expect(marks(0, 4) == [0, 1, 2, 3, 4], "Where it is even, so are they")
        #expect(marks(0, 1, 1000).contains(0.1) && marks(20, 5000).first == 10 && marks(0, .infinity).isEmpty)
    }
    @Test func rootsAndTheirInverse() {
        for type in [ScaleType.squareRoot, .symmetricLog, .power(exponent: 3), .linear] {
            for value in [-8.0, -0.5, 0, 0.25, 900] { #expect(abs(type.kind.unwarp(type.kind.warp(value)) - value) < 1e-6 * max(1, abs(value))) }
        }
    }
    @Test func aDayOf23HoursIsOne() {
        // On March 10th of 2024 the clocks of New York go from 2 to 3.
        let calendar = Self.calendar("America/New_York"), days = Ticks.dates(.init(component: .day), from: date(calendar, 2024, 3, 9), to: date(calendar, 2024, 3, 12), roundLower: false, roundUpper: false, calendar: calendar)
        #expect(days == [9, 10, 11, 12].map { date(calendar, 2024, 3, $0) })
        #expect(days[2] - days[1] == 23 * 3600 && days[1] - days[0] == 24 * 3600)
        let hours = Ticks.dates(.init(component: .hour, count: 6), from: days[1], to: days[2], roundLower: false, roundUpper: false, calendar: calendar)
        #expect(hours.count >= 4 && hours.first == days[1] && Set(hours).count == hours.count && hours == hours.sorted())
        // The hours are those of the clock on this day and after it.
        func clock(_ count: Int, _ from: Double, _ to: Double) -> [String] {
            Ticks.dates(.init(component: .hour, count: count), from: from, to: to, roundLower: false, roundUpper: false, calendar: calendar).map {
                let parts = calendar.dateComponents([.day, .hour], from: Date(timeIntervalSinceReferenceDate: $0))
                return "\(parts.day!)/\(parts.hour!)"
            }
        }
        #expect(clock(6, days[0], days[3]) == ["9/0", "9/6", "9/12", "9/18", "10/0", "10/6", "10/12", "10/18", "11/0", "11/6", "11/12", "11/18", "12/0"])
        #expect(clock(12, date(calendar, 2024, 11, 2), date(calendar, 2024, 11, 5)) == ["2/0", "2/12", "3/0", "3/12", "4/0", "4/12", "5/0"], "And one of 25 hours")
        #expect(clock(2, days[1], days[1] + 5 * 3600) == ["10/0", "10/4", "10/6"], "2 is not there")
        #expect(clock(1, days[1], days[2]).count == 24 && clock(1, days[1], days[2])[1...2] == ["10/1", "10/3"])
        #expect(clock(48, days[0], days[3]) == ["9/0", "11/0"])
        let bins = DateBins(unit: .hour, by: 6, range: Date(timeIntervalSinceReferenceDate: days[0])...Date(timeIntervalSinceReferenceDate: days[3]), calendar: calendar)
        #expect(bins.thresholds.map { calendar.component(.hour, from: $0) } == [0, 6, 12, 18, 0, 6, 12, 18, 0, 6, 12, 18, 0])
        let value = Encoded(.string("day"), Date(timeIntervalSinceReferenceDate: date(calendar, 2024, 3, 10, 14)), .day, calendar)
        #expect(value.datum == .date(days[1]) && value.interval?.end == .date(days[2]))
    }
    @Test func unitsOfTheCalendar() {
        func unit(_ days: Double, _ desired: Int = 5) -> Ticks.Unit { Ticks.unit(days * 86400, desired: desired) }
        #expect(unit(1) == .init(component: .hour, count: 6))
        #expect(unit(7) == .init(component: .day) || unit(7) == .init(component: .day, count: 2))
        #expect(unit(31) == .init(component: .weekOfYear))
        #expect(unit(366) == .init(component: .month, count: 3))
        #expect(unit(365 * 35).component == .year && unit(365 * 35).count == 10)
        #expect(Ticks.unit(86400, desired: 5, minimum: .init(component: .day)) == .init(component: .day))
        let calendar = Self.calendar("Europe/Berlin")
        // From January, whichever month the data begin with.
        let quarters = Ticks.dates(.init(component: .month, count: 3), from: date(calendar, 2024, 2, 5), to: date(calendar, 2025, 1, 9), roundLower: false, roundUpper: false, calendar: calendar)
        #expect(quarters == [date(calendar, 2024, 4, 1), date(calendar, 2024, 7, 1), date(calendar, 2024, 10, 1), date(calendar, 2025, 1, 1)])
        let rounded = Ticks.dates(.init(component: .month), from: date(calendar, 2024, 2, 5), to: date(calendar, 2024, 3, 9), roundLower: true, roundUpper: true, calendar: calendar)
        #expect(rounded == [date(calendar, 2024, 2, 1), date(calendar, 2024, 3, 1), date(calendar, 2024, 4, 1)])
        #expect(Ticks.dates(.init(component: .second), from: 0, to: 1e9, roundLower: false, roundUpper: false, calendar: calendar).isEmpty)
    }
    @Test func namesHaveBands() {
        var scale = PositionScale(.category)
        (scale.categories, scale.start, scale.end) = (["a", "b", "c", "d"].map { .category($0) }, 0, 200)
        #expect(scale.band(.category("b"))! == (50, 100) && scale.center(.category("d")) == 175 && scale.band(.category("e")) == nil)
        #expect(scale.datum(at: 120) == .category("c") && scale.datum(at: -1) == nil && scale.datum(at: 200) == nil)
        #expect(PositionScale(.category).datum(at: 10) == nil)
    }
    @Test func aPlaceAndItsValue() {
        var scale = PositionScale(.linear)
        (scale.lower, scale.upper, scale.start, scale.end) = (10, 20, 100, 0)
        #expect(scale.position(10) == 100 && scale.position(20) == 0 && scale.position(15) == 50 && scale.datum(at: 25) == .number(17.5))
        #expect(scale.position(.nan) == nil && scale.position(.infinity) == nil && scale.position(1e300) == nil)
        #expect(Int(.number(17.5), nearest: true) == 18 || Int(.number(17.5), nearest: true) == 17)
        #expect(Int8(.number(1000), nearest: true) == nil || Int8(.number(1000), nearest: true) == 127, "What does not fit does not trap")
        #expect(Int(.number(.nan), nearest: true) == nil)
    }
    @Test func binsOfNumbersAndDates() {
        let bins = NumberBins(data: [1, 2, 2, 3, 5, 8, 13, 21], desiredCount: 5)
        #expect(bins.thresholds == [0, 5, 10, 15, 20, 25] && bins.count == 5)
        #expect(bins.index(for: 4) == 0 && bins.index(for: 5) == 1 && bins.index(for: 21) == 4 && bins[4].contains(25) && !bins[0].contains(5))
        #expect(NumberBins(range: 0.0...1, count: 4).thresholds == [0, 0.25, 0.5, 0.75, 1])
        #expect(NumberBins(size: 10, range: 3...38).thresholds == [0, 10, 20, 30, 40])
        #expect(NumberBins(data: [Int](), desiredCount: 5).isEmpty && NumberBins(data: [7, 7, 7]).count >= 1)
        let calendar = Self.calendar("America/New_York"), first = Date(timeIntervalSinceReferenceDate: date(calendar, 2024, 3, 9, 5)), last = Date(timeIntervalSinceReferenceDate: date(calendar, 2024, 3, 11, 5))
        let days = DateBins(unit: .day, range: first...last, calendar: calendar)
        #expect(days.count == 3 && days[1].upperBound.timeIntervalSince(days[1].lowerBound) == 23 * 3600 && days.index(for: first) == 0)
    }
    @Test func asManyBinsAsAreAskedFor() {
        let calendar = Self.calendar("America/New_York")
        func bins(_ unit: Calendar.Component, _ days: Double) -> DateBins {
            let first = Date(timeIntervalSinceReferenceDate: date(calendar, 2021, 1, 1))
            return DateBins(unit: unit, range: first...first.addingTimeInterval(days * 86400), calendar: calendar)
        }
        #expect(bins(.minute, 1).count == 1440 && bins(.day, 1096).count == 1096 && bins(.hour, 50).count == 1200 && bins(.second, 2).count == 172_800)
        #expect(NumberBins(size: 1, range: 0...2000).count == 2000 && NumberBins(size: 0.01, range: 0.0...20).count == 2000)
        let days = bins(.day, 1096), last = days.thresholds.last!.addingTimeInterval(-60)
        #expect(days[days.index(for: last)].contains(last) && days.index(for: last) == 1095)
    }
    /// Scott's rule: as wide as 3.49 times the deviation, over the cube root of how many there are.
    @Test func binsGoByHowFarValuesSpread() {
        let even = (0..<100).map(Double.init)
        #expect(NumberBins(data: even).thresholds == [0, 20, 40, 60, 80, 100])
        #expect(NumberBins(data: Array(0..<100)).thresholds == [0, 20, 40, 60, 80, 100])
        // The same range, but nearly all in the middle.
        let close = even.map { 50 + 50 * pow(($0 - 50) / 50, 11) }
        #expect(NumberBins(data: close).count > NumberBins(data: even).count)
        #expect(NumberBins(data: [-1e308, 0, 1e308]).count >= 0 && NumberBins(data: [7.0, 7, 7]).count == 1)
        let first = Date(timeIntervalSinceReferenceDate: 0)
        #expect(DateBins(data: (0..<100).map { first.addingTimeInterval(Double($0) * 86400) }).count < 20)
    }
    @Test func whatTheseAreCalled() {
        #expect("\(MarkDimension.ratio(0.5)) \(MarkDimension.automatic)" == "ratio(0.5) automatic" && MarkStackingMethod.center.description == "center" && InterpolationMethod.stepEnd.description == "stepEnd")
    }
    enum Kind: String, Plottable { case sweet, sour }
    @Test func whatCanBePlotted() {
        #expect(Kind.sour.datum == .category("sour") && Kind(.category("sweet"), nearest: false) == .sweet && Kind(.category("bitter"), nearest: false) == nil)
        #expect(3.datum == .number(3) && Float(0.5).datum == .number(0.5) && Decimal(string: "1.25")!.datum == .number(1.25) && UInt8(7).datum == .number(7))
        #expect(Double(.number(2), nearest: false) == 2 && String(.number(2), nearest: false) == nil && Date(.date(0), nearest: false) == Date(timeIntervalSinceReferenceDate: 0))
    }
}
