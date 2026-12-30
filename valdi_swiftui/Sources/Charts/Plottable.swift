import Foundation
import SwiftUI

/// A type whose values a chart can draw: a number, a date, a text, or what stands for one of these.
public protocol Plottable {
    associatedtype PrimitivePlottable: PrimitivePlottableProtocol
    var primitivePlottable: Self.PrimitivePlottable { get }
    nonisolated init?(primitivePlottable: Self.PrimitivePlottable)
}
/// What a scale knows by itself: numbers, dates and texts.
public protocol PrimitivePlottableProtocol: Plottable where Self == Self.PrimitivePlottable {
    var _datum: _Datum { get }
    /// Nil where the value is of another kind, or cannot be one of this type. With `nearest`, a number becomes the closest one that the type has.
    static func _value(_ datum: _Datum, nearest: Bool) -> Self?
    /// Whether nothing lies between two neighbors.
    static var _isWhole: Bool { get }
}
extension PrimitivePlottableProtocol {
    public var primitivePlottable: Self { self }
    nonisolated public init?(primitivePlottable: Self) { self = primitivePlottable }
    public static var _isWhole: Bool { false }
}
/// A value as the scales see it.
public enum _Datum: Hashable, Sendable {
    case number(Double)
    /// In seconds since the reference date.
    case date(Double)
    case category(String)
}

extension BinaryInteger where Self: PrimitivePlottableProtocol {
    public var _datum: _Datum { .number(Double(self)) }
    public static func _value(_ datum: _Datum, nearest: Bool) -> Self? {
        guard case .number(let number) = datum, number.isFinite else { return nil }
        return Self(exactly: nearest ? number.rounded() : number)
    }
    public static var _isWhole: Bool { true }
}
extension BinaryFloatingPoint where Self: PrimitivePlottableProtocol {
    public var _datum: _Datum { .number(Double(self)) }
    public static func _value(_ datum: _Datum, nearest: Bool) -> Self? { if case .number(let number) = datum { Self(number) } else { nil } }
}
extension Int: PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int }
extension Int8: PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int8 }
extension Int16: PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int16 }
extension Int32: PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int32 }
extension Int64: PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int64 }
extension UInt: PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt }
extension UInt8: PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt8 }
extension UInt16: PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt16 }
extension UInt32: PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt32 }
extension UInt64: PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt64 }
extension Double: PrimitivePlottableProtocol { public typealias PrimitivePlottable = Double }
extension Float: PrimitivePlottableProtocol { public typealias PrimitivePlottable = Float }
extension CGFloat: PrimitivePlottableProtocol { public typealias PrimitivePlottable = CGFloat }
extension Decimal: PrimitivePlottableProtocol {
    public typealias PrimitivePlottable = Decimal
    public var _datum: _Datum { .number(NSDecimalNumber(decimal: self).doubleValue) }
    public static func _value(_ datum: _Datum, nearest: Bool) -> Decimal? {
        // Through its text, so that 0.1 stays 0.1.
        if case .number(let number) = datum, number.isFinite { Decimal(string: "\(number)") } else { nil }
    }
}
extension Date: PrimitivePlottableProtocol {
    public typealias PrimitivePlottable = Date
    public var _datum: _Datum { .date(timeIntervalSinceReferenceDate) }
    public static func _value(_ datum: _Datum, nearest: Bool) -> Date? { if case .date(let time) = datum { Date(timeIntervalSinceReferenceDate: time) } else { nil } }
}
extension String: PrimitivePlottableProtocol {
    public typealias PrimitivePlottable = String
    public var _datum: _Datum { .category(self) }
    public static func _value(_ datum: _Datum, nearest: Bool) -> String? { if case .category(let text) = datum { text } else { nil } }
}
extension Plottable where Self: RawRepresentable, RawValue == String {
    public var primitivePlottable: String { rawValue }
    nonisolated public init?(primitivePlottable: Self.RawValue) { self.init(rawValue: primitivePlottable) }
}
extension Plottable {
    var datum: _Datum { primitivePlottable._datum }
    init?(_ datum: _Datum, nearest: Bool = false) {
        guard let value = PrimitivePlottable._value(datum, nearest: nearest) else { return nil }
        self.init(primitivePlottable: value)
    }
}

// MARK: Labeled values

/// The name of what a value measures.
enum PlotLabel: @unchecked Sendable {
    case string(String), key(LocalizedStringKey), resource(LocalizedStringResource), text(Text)
    var text: Text {
        switch self {
        case .string(let string): Text(verbatim: string)
        case .key(let key): Text(key)
        case .resource(let resource): Text(resource)
        case .text(let text): text
        }
    }
}
/// A value, or an interval of values, by what it is called.
struct Encoded: @unchecked Sendable {
    /// What the value lies in, where it takes more than a point.
    struct Interval { var end: _Datum; var includesEnd = false; var unit: Calendar.Component?; var calendar: Calendar? }
    var label: PlotLabel
    var datum: _Datum
    var interval: Interval?
    /// The value as it was given, which may lie within the interval.
    var original: _Datum
    var isWhole = false
    /// Its texts are keys that the app may have translations of.
    var isKey = false

    init<Value: Plottable>(_ label: PlotLabel, _ value: Value) {
        self.label = label
        (datum, original) = (value.datum, value.datum)
        isWhole = Value.PrimitivePlottable._isWhole
        isKey = value is any RawRepresentable
    }
    init<Value: Plottable>(_ label: PlotLabel, _ start: Value, _ end: Value, includesEnd: Bool = false) {
        self.init(label, start)
        interval = Interval(end: end.datum, includesEnd: includesEnd)
    }
    init(_ label: PlotLabel, _ datum: _Datum, isKey: Bool) { (self.label, self.datum, original, self.isKey) = (label, datum, datum, isKey) }
    init(_ label: PlotLabel, _ date: Date, _ unit: Calendar.Component, _ calendar: Calendar?) {
        self.init(label, date)
        let calendar = calendar ?? .current
        guard date.timeIntervalSinceReferenceDate.isFinite, let place = calendar.dateInterval(of: unit, for: date) else { return }
        datum = place.start.datum
        interval = Interval(end: place.end.datum, unit: unit, calendar: calendar)
    }
}

/// A value with a label, as marks are given them.
public struct PlottableValue<Value: Plottable> {
    let encoded: Encoded
}
extension PlottableValue: Sendable where Value: Sendable {}
extension PlottableValue {
    nonisolated public static func value(_ labelKey: LocalizedStringKey, _ value: Value) -> PlottableValue<Value> { Self(encoded: Encoded(.key(labelKey), value)) }
    @_disfavoredOverload nonisolated public static func value(_ labelResource: LocalizedStringResource, _ value: Value) -> PlottableValue<Value> { Self(encoded: Encoded(.resource(labelResource), value)) }
    @_disfavoredOverload nonisolated public static func value<S: StringProtocol>(_ label: S, _ value: Value) -> PlottableValue<Value> { Self(encoded: Encoded(.string(String(label)), value)) }
    nonisolated public static func value(_ label: Text, _ value: Value) -> PlottableValue<Value> { Self(encoded: Encoded(.text(label), value)) }

    nonisolated public static func value(_ labelKey: LocalizedStringKey, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Value> where Value == Date {
        Self(encoded: Encoded(.key(labelKey), date, unit, calendar))
    }
    @_disfavoredOverload nonisolated public static func value(_ labelResource: LocalizedStringResource, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Value> where Value == Date {
        Self(encoded: Encoded(.resource(labelResource), date, unit, calendar))
    }
    @_disfavoredOverload nonisolated public static func value<S: StringProtocol>(_ label: S, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Value> where Value == Date {
        Self(encoded: Encoded(.string(String(label)), date, unit, calendar))
    }
    nonisolated public static func value(_ label: Text, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Value> where Value == Date {
        Self(encoded: Encoded(.text(label), date, unit, calendar))
    }
}
extension PlottableValue where Value: Comparable {
    nonisolated public static func value(_ labelKey: LocalizedStringKey, _ range: Range<Value>) -> PlottableValue<Value> { Self(encoded: Encoded(.key(labelKey), range.lowerBound, range.upperBound)) }
    @_disfavoredOverload nonisolated public static func value(_ labelResource: LocalizedStringResource, _ range: Range<Value>) -> PlottableValue<Value> { Self(encoded: Encoded(.resource(labelResource), range.lowerBound, range.upperBound)) }
    @_disfavoredOverload nonisolated public static func value<S: StringProtocol>(_ label: S, _ range: Range<Value>) -> PlottableValue<Value> { Self(encoded: Encoded(.string(String(label)), range.lowerBound, range.upperBound)) }
    nonisolated public static func value(_ label: Text, _ range: Range<Value>) -> PlottableValue<Value> { Self(encoded: Encoded(.text(label), range.lowerBound, range.upperBound)) }

    nonisolated public static func value(_ labelKey: LocalizedStringKey, _ range: ChartBinRange<Value>) -> PlottableValue<Value> { Self(encoded: range.encoded(.key(labelKey))) }
    @_disfavoredOverload nonisolated public static func value(_ labelResource: LocalizedStringResource, _ range: ChartBinRange<Value>) -> PlottableValue<Value> { Self(encoded: range.encoded(.resource(labelResource))) }
    @_disfavoredOverload nonisolated public static func value<S: StringProtocol>(_ label: S, _ range: ChartBinRange<Value>) -> PlottableValue<Value> { Self(encoded: range.encoded(.string(String(label)))) }
    nonisolated public static func value(_ label: Text, _ range: ChartBinRange<Value>) -> PlottableValue<Value> { Self(encoded: range.encoded(.text(label))) }
}
