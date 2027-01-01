import SwiftUI

/// How wide or high a mark is, or how far a sector reaches.
public struct MarkDimension: ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral, Sendable, CustomStringConvertible {
    enum Size: Hashable, Sendable { case automatic, fixed(CGFloat), inset(CGFloat), ratio(CGFloat) }
    let size: Size
    public var description: String { "\(size)" }
    init(_ size: Size) { self.size = size }
    public init(integerLiteral value: Int) { size = .fixed(CGFloat(value)) }
    public init(floatLiteral value: Double) { size = .fixed(CGFloat(value)) }
    public static var automatic: MarkDimension { MarkDimension(.automatic) }
    /// What is left of a step without so much on each side.
    public static func inset(_ value: CGFloat) -> MarkDimension { MarkDimension(.inset(value)) }
    public static func fixed(_ value: CGFloat) -> MarkDimension { MarkDimension(.fixed(value)) }
    /// A share of a step.
    public static func ratio(_ value: CGFloat) -> MarkDimension { MarkDimension(.ratio(value)) }

    /// How much of `whole` it takes.
    func length(of whole: CGFloat, automatic: @autoclosure () -> CGFloat) -> CGFloat {
        switch size {
        case .automatic: automatic()
        case .fixed(let length): length
        case .inset(let inset): max(whole - 2 * inset, 0)
        case .ratio(let ratio): max(whole * ratio, 0)
        }
    }
}
/// How bars and areas that lie at the same place are put onto each other.
public struct MarkStackingMethod: Hashable, Sendable, CustomStringConvertible {
    enum Method: Sendable { case standard, normalized, center, unstacked }
    let method: Method
    public var description: String { "\(method)" }
    public static var standard: MarkStackingMethod { Self(method: .standard) }
    public static var normalized: MarkStackingMethod { Self(method: .normalized) }
    public static var center: MarkStackingMethod { Self(method: .center) }
    public static var unstacked: MarkStackingMethod { Self(method: .unstacked) }
}

@MainActor @preconcurrency public struct BarMark: MarkSource {
    nonisolated(unsafe) var mark: Mark
    nonisolated private init(_ x: Mark.Place, _ y: Mark.Place, _ width: MarkDimension, _ height: MarkDimension, _ stacking: MarkStackingMethod) {
        mark = Mark(.bar, x: x, y: y)
        (mark.width, mark.height, mark.stacking) = (width, height, stacking)
    }
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) {
        self.init(.value(x.encoded), .value(y.encoded), width, height, stacking)
    }
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic) {
        self.init(.value(x.encoded), .span(yStart.encoded, yEnd.encoded), width, .automatic, .unstacked)
    }
    nonisolated public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) {
        self.init(.value(x.encoded), .fixedSpan(yStart, yEnd), width, .automatic, stacking)
    }
    nonisolated public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic) {
        self.init(.span(xStart.encoded, xEnd.encoded), .value(y.encoded), .automatic, height, .unstacked)
    }
    nonisolated public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) {
        self.init(.fixedSpan(xStart, xEnd), .value(y.encoded), .automatic, height, stacking)
    }
    nonisolated public init<X: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        self.init(.span(xStart.encoded, xEnd.encoded), .fixedSpan(yStart, yEnd), .automatic, .automatic, .unstacked)
    }
    nonisolated public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        self.init(.fixedSpan(xStart, xEnd), .span(yStart.encoded, yEnd.encoded), .automatic, .automatic, .unstacked)
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}

@MainActor @preconcurrency public struct LineMark: MarkSource {
    nonisolated(unsafe) var mark: Mark
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) { mark = Mark(.line, x: .value(x.encoded), y: .value(y.encoded)) }
    nonisolated public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) {
        self.init(x: x, y: y)
        mark.series = series.encoded
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}

@MainActor @preconcurrency public struct AreaMark: MarkSource {
    nonisolated(unsafe) var mark: Mark
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, stacking: MarkStackingMethod = .standard) {
        mark = Mark(.area, x: .value(x.encoded), y: .value(y.encoded))
        mark.stacking = stacking
    }
    nonisolated public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>, stacking: MarkStackingMethod = .standard) {
        self.init(x: x, y: y, stacking: stacking)
        mark.series = series.encoded
    }
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        mark = Mark(.area, x: .value(x.encoded), y: .span(yStart.encoded, yEnd.encoded))
    }
    nonisolated public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, series: PlottableValue<S>) {
        self.init(x: x, yStart: yStart, yEnd: yEnd)
        mark.series = series.encoded
    }
    nonisolated public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) {
        mark = Mark(.area, x: .span(xStart.encoded, xEnd.encoded), y: .value(y.encoded))
    }
    nonisolated public init<X: Plottable, Y: Plottable, S: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) {
        self.init(xStart: xStart, xEnd: xEnd, y: y)
        mark.series = series.encoded
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}

@MainActor @preconcurrency public struct PointMark: MarkSource {
    nonisolated(unsafe) var mark: Mark
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) { mark = Mark(.point, x: .value(x.encoded), y: .value(y.encoded)) }
    nonisolated public init<X: Plottable>(x: PlottableValue<X>, y: CGFloat? = nil) { mark = Mark(.point, x: .value(x.encoded), y: .fixed(y)) }
    nonisolated public init<Y: Plottable>(x: CGFloat? = nil, y: PlottableValue<Y>) { mark = Mark(.point, x: .fixed(x), y: .value(y.encoded)) }
    /// In space. It takes three points.
    nonisolated public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) {
        mark = Mark(.point, x: .value(x.encoded), y: .value(y.encoded))
        mark.z = .value(z.encoded)
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}

@MainActor @preconcurrency public struct RuleMark: MarkSource {
    nonisolated(unsafe) var mark: Mark
    nonisolated public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) { mark = Mark(.rule, x: .value(x.encoded), y: .fixedSpan(yStart, yEnd)) }
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) { mark = Mark(.rule, x: .value(x.encoded), y: .span(yStart.encoded, yEnd.encoded)) }
    nonisolated public init<Y: Plottable>(x: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) { mark = Mark(.rule, x: .fixed(x), y: .span(yStart.encoded, yEnd.encoded)) }
    nonisolated public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>) { mark = Mark(.rule, x: .fixedSpan(xStart, xEnd), y: .value(y.encoded)) }
    nonisolated public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) { mark = Mark(.rule, x: .span(xStart.encoded, xEnd.encoded), y: .value(y.encoded)) }
    nonisolated public init<X: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: CGFloat? = nil) { mark = Mark(.rule, x: .span(xStart.encoded, xEnd.encoded), y: .fixed(y)) }
    /// In space. It takes two points and a range, along which it goes.
    nonisolated public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) {
        mark = Mark(.rule, x: .value(x.encoded), y: .value(y.encoded))
        mark.z = .value(z.encoded)
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}

@MainActor @preconcurrency public struct RectangleMark: MarkSource {
    nonisolated(unsafe) var mark: Mark
    nonisolated private init(_ x: Mark.Place, _ y: Mark.Place, _ width: MarkDimension = .automatic, _ height: MarkDimension = .automatic) {
        mark = Mark(.rectangle, x: x, y: y)
        (mark.width, mark.height) = (width, height)
    }
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic) {
        self.init(.value(x.encoded), .value(y.encoded), width, height)
    }
    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic) {
        self.init(.value(x.encoded), .span(yStart.encoded, yEnd.encoded), width)
    }
    nonisolated public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic) {
        self.init(.value(x.encoded), .fixedSpan(yStart, yEnd), width)
    }
    nonisolated public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic) {
        self.init(.span(xStart.encoded, xEnd.encoded), .value(y.encoded), .automatic, height)
    }
    nonisolated public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic) {
        self.init(.fixedSpan(xStart, xEnd), .value(y.encoded), .automatic, height)
    }
    nonisolated public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        self.init(.span(xStart.encoded, xEnd.encoded), .span(yStart.encoded, yEnd.encoded))
    }
    nonisolated public init<X: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        self.init(.span(xStart.encoded, xEnd.encoded), .fixedSpan(yStart, yEnd))
    }
    nonisolated public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        self.init(.fixedSpan(xStart, xEnd), .span(yStart.encoded, yEnd.encoded))
    }
    nonisolated public init(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) { self.init(.fixedSpan(xStart, xEnd), .fixedSpan(yStart, yEnd)) }
    /// In space. It takes one point, and two ranges that it fills.
    nonisolated public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) {
        mark = Mark(.rectangle, x: .value(x.encoded), y: .value(y.encoded))
        mark.z = .value(z.encoded)
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}

/// A part of a pie, or of a ring if it has an inner radius.
@MainActor @preconcurrency public struct SectorMark: MarkSource {
    nonisolated(unsafe) var mark: Mark
    nonisolated public init(angle: PlottableValue<some Plottable>, innerRadius: MarkDimension = .automatic, outerRadius: MarkDimension = .automatic, angularInset: CGFloat? = nil) {
        mark = Mark(.sector)
        (mark.angle, mark.innerRadius, mark.outerRadius, mark.angularInset) = (angle.encoded, innerRadius, outerRadius, angularInset ?? 0)
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}
