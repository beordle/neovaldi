import Foundation
import SwiftUI

/// What one bin takes in: all but its upper bound, which only the last one takes in.
public struct ChartBinRange<Bound: Comparable>: RangeExpression {
    public let lowerBound: Bound
    public let upperBound: Bound
    let includesUpperBound: Bool
    public func contains(_ element: Bound) -> Bool { element >= lowerBound && (element < upperBound || includesUpperBound && element == upperBound) }
    public func relative<C: Collection>(to collection: C) -> Range<Bound> where C.Index == Bound {
        let end = includesUpperBound && upperBound < collection.endIndex ? collection.index(after: upperBound) : upperBound
        return lowerBound..<end
    }
}
extension ChartBinRange: Equatable, Hashable where Bound: Hashable {}
extension ChartBinRange: Sendable where Bound: Sendable {}
extension ChartBinRange where Bound: Plottable {
    func encoded(_ label: PlotLabel) -> Encoded { Encoded(label, lowerBound, upperBound, includesEnd: includesUpperBound) }
}

/// Which bin of those between the thresholds a value lies in; the first or the last if it lies beside them all.
private func bin<Value: Comparable>(of value: Value, _ thresholds: [Value]) -> Int {
    var (low, high) = (0, thresholds.count)
    while low < high {
        let middle = (low + high) / 2
        if thresholds[middle] <= value { low = middle + 1 } else { high = middle }
    }
    return Swift.min(Swift.max(low - 1, 0), Swift.max(thresholds.count - 2, 0))
}
/// So many bins as show how values are spread, by Scott's rule: the further they spread, the wider a bin, and the more they are, the narrower.
private func bins(for values: [Double]) -> Int {
    guard let low = values.min(), let high = values.max(), low < high else { return 1 }
    // Of the largest numbers even a sum is no number.
    let span = high - low, count = Double(values.count), parts = values.map { ($0 - low) / span }, mean = parts.reduce(0, +) / count
    let width = 3.49 * (parts.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / (count - 1)).squareRoot() * pow(count, -1 / 3)
    return width.isFinite && width > 0 ? Int(Swift.min(Swift.max((1 / width).rounded(.up), 1), 200)) : 1
}

/// Bins of numbers, to count values in.
public struct NumberBins<Value: Comparable & Numeric>: Collection, Equatable {
    public typealias Element = ChartBinRange<Value>
    public typealias Index = Int
    public var thresholds: [Value]
    public init(thresholds: [Value]) { self.thresholds = thresholds.sorted() }
    public var startIndex: Int { 0 }
    public var endIndex: Int { Swift.max(thresholds.count - 1, 0) }
    public func index(after i: Int) -> Int { i + 1 }
    public subscript(position: Int) -> ChartBinRange<Value> { ChartBinRange(lowerBound: thresholds[position], upperBound: thresholds[position + 1], includesUpperBound: position == endIndex - 1) }
    public func index(for value: Value) -> Int { bin(of: value, thresholds) }
    /// Round thresholds around a range.
    private static func round(_ lower: Double, _ upper: Double, _ desired: Int, _ minimum: Double, isWhole: Bool) -> [Double] {
        // Values that are all the same lie in one bin as well.
        let step = Ticks.step(upper - lower, desired: desired + 1, minimum: minimum, isWhole: isWhole), upper = upper > lower ? upper : lower + step
        return Ticks.multiples(of: step, from: lower, to: upper, roundLower: true, roundUpper: true, most: Ticks.mostOfAll)
    }
}
extension NumberBins where Value: BinaryFloatingPoint {
    public init(data: [Value], desiredCount: Int? = nil, minimumStride: Value = 0) {
        let data = data.filter(\.isFinite)
        guard let lower = data.min(), let upper = data.max() else { self.init(thresholds: []); return }
        self.init(range: lower...upper, desiredCount: desiredCount ?? bins(for: data.map { Double($0) }), minimumStride: minimumStride)
    }
    public init(range: ClosedRange<Value>, desiredCount: Int = 10, minimumStride: Value = 0) {
        self.init(thresholds: Self.round(Double(range.lowerBound), Double(range.upperBound), desiredCount, Double(minimumStride), isWhole: false).map { Value($0) })
    }
    public init(range: ClosedRange<Value>, count: Int) {
        let step = (range.upperBound - range.lowerBound) / Value(Swift.max(count, 1))
        self.init(thresholds: (0...Swift.max(count, 1)).map { $0 == count ? range.upperBound : range.lowerBound + Value($0) * step })
    }
    public init(size: Value, range: ClosedRange<Value>) {
        guard size > 0 else { self.init(thresholds: []); return }
        self.init(thresholds: Ticks.multiples(of: Double(size), from: Double(range.lowerBound), to: Double(range.upperBound), roundLower: true, roundUpper: true, most: Ticks.mostOfAll).map { Value($0) })
    }
}
extension NumberBins where Value: BinaryInteger {
    public init(data: [Value], desiredCount: Int? = nil, minimumStride: Value = 0) {
        guard let lower = data.min(), let upper = data.max() else { self.init(thresholds: []); return }
        self.init(range: lower...upper, desiredCount: desiredCount ?? bins(for: data.map { Double($0) }), minimumStride: minimumStride)
    }
    public init(range: ClosedRange<Value>, desiredCount: Int = 10, minimumStride: Value = 0) {
        self.init(thresholds: Self.round(Double(range.lowerBound), Double(range.upperBound), desiredCount, Double(minimumStride), isWhole: true).compactMap { Value(exactly: $0) })
    }
    public init(range: ClosedRange<Value>, count: Int) {
        let step = (range.upperBound - range.lowerBound) / Value(Swift.max(count, 1))
        self.init(thresholds: (0...Swift.max(count, 1)).map { $0 == count ? range.upperBound : range.lowerBound + Value($0) * step })
    }
    public init(size: Value, range: ClosedRange<Value>) {
        guard size > 0 else { self.init(thresholds: []); return }
        self.init(thresholds: Ticks.multiples(of: Double(size), from: Double(range.lowerBound), to: Double(range.upperBound), roundLower: true, roundUpper: true, most: Ticks.mostOfAll).compactMap { Value(exactly: $0) })
    }
}

/// Bins of dates: days, months, or what else the calendar has.
public struct DateBins: Collection, Equatable {
    public typealias Element = ChartBinRange<Date>
    public typealias Index = Int
    public var thresholds: [Date]
    public init(thresholds: [Date]) { self.thresholds = thresholds.sorted() }
    public init(timeInterval: TimeInterval, range: ClosedRange<Date>) {
        let span = range.upperBound.timeIntervalSince(range.lowerBound), count = (span / timeInterval - 1e-9).rounded(.up)
        guard timeInterval > 0, count.isFinite, count < Double(Ticks.mostOfAll) else { self.init(thresholds: []); return }
        self.init(thresholds: (0...Swift.max(Int(count), 1)).map { range.lowerBound.addingTimeInterval(Double($0) * timeInterval) })
    }
    public init(unit: Calendar.Component, by stride: Int = 1, range: ClosedRange<Date>, calendar: Calendar = .autoupdatingCurrent) {
        let lower = range.lowerBound.timeIntervalSinceReferenceDate, upper = range.upperBound.timeIntervalSinceReferenceDate
        var dates = Ticks.dates(.init(component: unit, count: stride), from: lower, to: upper, roundLower: true, roundUpper: true, calendar: calendar, most: Ticks.mostOfAll)
        // A range that is one date lies in the bin that begins there.
        if dates.count == 1, let next = calendar.date(byAdding: unit == .quarter ? .month : unit, value: stride * (unit == .quarter ? 3 : 1), to: Date(timeIntervalSinceReferenceDate: dates[0])) { dates.append(next.timeIntervalSinceReferenceDate) }
        self.init(thresholds: dates.map(Date.init(timeIntervalSinceReferenceDate:)))
    }
    public init(range: ClosedRange<Date>, desiredCount: Int = 10, calendar: Calendar = .autoupdatingCurrent) {
        let unit = Ticks.unit(range.upperBound.timeIntervalSince(range.lowerBound), desired: desiredCount)
        self.init(unit: unit.component, by: unit.count, range: range, calendar: calendar)
    }
    public init(data: [Date], desiredCount: Int? = nil, calendar: Calendar = .autoupdatingCurrent) {
        guard let first = data.min(), let last = data.max() else { self.init(thresholds: []); return }
        self.init(range: first...last, desiredCount: desiredCount ?? bins(for: data.map(\.timeIntervalSinceReferenceDate)), calendar: calendar)
    }
    public var startIndex: Int { 0 }
    public var endIndex: Int { Swift.max(thresholds.count - 1, 0) }
    public func index(after i: Int) -> Int { i + 1 }
    public subscript(position: Int) -> ChartBinRange<Date> { ChartBinRange(lowerBound: thresholds[position], upperBound: thresholds[position + 1], includesUpperBound: position == endIndex - 1) }
    public func index(for value: Date) -> Int { bin(of: value, thresholds) }
}
