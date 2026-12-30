import SwiftUI

/// How a scale goes from values to places, sizes or colors.
public struct ScaleType: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case linear, log, power(Double), symmetricLog(Double), date, category }
    let kind: Kind
    public static var linear: ScaleType { Self(kind: .linear) }
    public static var log: ScaleType { Self(kind: .log) }
    public static var squareRoot: ScaleType { power(exponent: 0.5) }
    public static func power(exponent: Double) -> ScaleType { Self(kind: .power(exponent)) }
    public static var symmetricLog: ScaleType { symmetricLog(slopeAtZero: 1) }
    public static func symmetricLog(slopeAtZero: Double) -> ScaleType { Self(kind: .symmetricLog(slopeAtZero)) }
    public static var date: ScaleType { Self(kind: .date) }
    public static var category: ScaleType { Self(kind: .category) }
}
extension ScaleType.Kind {
    /// A number so that equal steps of it are equally long.
    func warp(_ value: Double) -> Double {
        switch self {
        case .linear, .date, .category: value
        case .log: value > 0 ? log10(value) : .nan
        case .power(let exponent): value < 0 ? -pow(-value, exponent) : pow(value, exponent)
        case .symmetricLog(let slope): (value < 0 ? -1 : 1) * log1p(abs(value * slope))
        }
    }
    func unwarp(_ value: Double) -> Double {
        switch self {
        case .linear, .date, .category: value
        case .log: pow(10, value)
        case .power(let exponent): value < 0 ? -pow(-value, 1 / exponent) : pow(value, 1 / exponent)
        case .symmetricLog(let slope): (value < 0 ? -1 : 1) * expm1(abs(value)) / slope
        }
    }
}

// MARK: Domains

/// Which values a scale is for.
public protocol ScaleDomain { var _domain: _ScaleDomain { get } }
public struct _ScaleDomain {
    enum Values {
        case automatic(includesZero: Bool?, isReversed: Bool)
        /// The first and the last of numbers or dates, or all categories.
        case exactly([_Datum])
    }
    var values: Values
    var change: ((inout [_Datum]) -> Void)?
}
/// A domain that goes by the values that are drawn.
public struct AutomaticScaleDomain: ScaleDomain { public let _domain: _ScaleDomain }
extension ScaleDomain where Self == AutomaticScaleDomain {
    public static var automatic: AutomaticScaleDomain { automatic() }
    public static func automatic(includesZero: Bool? = nil, reversed: Bool? = nil) -> AutomaticScaleDomain {
        AutomaticScaleDomain(_domain: .init(values: .automatic(includesZero: includesZero, isReversed: reversed ?? false)))
    }
    public static func automatic<DataValue: Plottable>(includesZero: Bool? = nil, reversed: Bool? = nil, dataType: DataValue.Type, modifyInferredDomain: @escaping (inout [DataValue]) -> Void) -> AutomaticScaleDomain {
        AutomaticScaleDomain(_domain: .init(values: .automatic(includesZero: includesZero, isReversed: reversed ?? false)) { values in
            var domain = values.compactMap { DataValue($0, nearest: true) }
            modifyInferredDomain(&domain)
            values = domain.map(\.datum)
        })
    }
}
extension ClosedRange: ScaleDomain where Bound: Plottable { public var _domain: _ScaleDomain { .init(values: .exactly([lowerBound.datum, upperBound.datum])) } }
extension Array: ScaleDomain where Element: Plottable { public var _domain: _ScaleDomain { .init(values: .exactly(map(\.datum))) } }

// MARK: Ranges

/// What a scale makes of its values.
public protocol ScaleRange {
    associatedtype VisualValue
    var _range: _ScaleRange<VisualValue> { get }
}
public struct _ScaleRange<Value> {
    var values: [Value] = []
    /// Of a place in the plot: how much is left free at its ends.
    var padding: (start: CGFloat, end: CGFloat)?
}
public protocol PositionScaleRange: ScaleRange where VisualValue == CGFloat {}
/// All of the plot, or all but some room at its ends.
public struct PlotDimensionScaleRange: PositionScaleRange {
    public typealias VisualValue = CGFloat
    public let _range: _ScaleRange<CGFloat>
}
extension PositionScaleRange where Self == PlotDimensionScaleRange {
    public static var plotDimension: PlotDimensionScaleRange { plotDimension() }
    public static func plotDimension(padding: CGFloat) -> PlotDimensionScaleRange { plotDimension(startPadding: padding, endPadding: padding) }
    public static func plotDimension(startPadding: CGFloat = 0, endPadding: CGFloat = 0) -> PlotDimensionScaleRange { PlotDimensionScaleRange(_range: .init(padding: (startPadding, endPadding))) }
}
extension ClosedRange: ScaleRange, PositionScaleRange where Bound == CGFloat {
    public typealias VisualValue = CGFloat
    public var _range: _ScaleRange<CGFloat> { .init(values: [lowerBound, upperBound]) }
}
extension Array: ScaleRange { public var _range: _ScaleRange<Element> { .init(values: self) } }
extension Gradient: ScaleRange { public var _range: _ScaleRange<Color> { .init(values: stops.map(\.color)) } }

// MARK: What an app says about a scale

struct PositionSettings {
    var domain: _ScaleDomain?
    var range: _ScaleRange<CGFloat>?
    var type: ScaleType?
}
/// How values become looks.
struct LookSettings<Look> {
    var domain: _ScaleDomain?
    var range: [Look]?
    var type: ScaleType?
    /// The look of each value that has one of its own.
    var mapping: ((_Datum) -> Look?)?
}
