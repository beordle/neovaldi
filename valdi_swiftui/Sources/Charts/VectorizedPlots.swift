import SwiftUI

/// What a property of the elements of some data is, by what it is called.
public struct PlottableProjection<DataElement, DataValue: Plottable> {
    let encode: (DataElement) -> Encoded
    private init(_ encode: @escaping (DataElement) -> Encoded) { self.encode = encode }
}
extension PlottableProjection {
    public static func value(_ labelKey: LocalizedStringKey, _ value: KeyPath<DataElement, DataValue>) -> PlottableProjection<DataElement, DataValue> { Self { Encoded(.key(labelKey), $0[keyPath: value]) } }
    public static func value(_ labelKey: LocalizedStringKey, _ value: DataValue) -> PlottableProjection<DataElement, DataValue> { Self { _ in Encoded(.key(labelKey), value) } }
    @_disfavoredOverload public static func value(_ labelResource: LocalizedStringResource, _ value: KeyPath<DataElement, DataValue>) -> PlottableProjection<DataElement, DataValue> { Self { Encoded(.resource(labelResource), $0[keyPath: value]) } }
    @_disfavoredOverload public static func value(_ labelResource: LocalizedStringResource, _ value: DataValue) -> PlottableProjection<DataElement, DataValue> { Self { _ in Encoded(.resource(labelResource), value) } }
    @_disfavoredOverload public static func value(_ label: some StringProtocol, _ value: KeyPath<DataElement, DataValue>) -> PlottableProjection<DataElement, DataValue> { let name = String(label); return Self { Encoded(.string(name), $0[keyPath: value]) } }
    @_disfavoredOverload public static func value(_ label: some StringProtocol, _ value: DataValue) -> PlottableProjection<DataElement, DataValue> { let name = String(label); return Self { _ in Encoded(.string(name), value) } }
    public static func value(_ label: Text, _ value: KeyPath<DataElement, DataValue>) -> PlottableProjection<DataElement, DataValue> { Self { Encoded(.text(label), $0[keyPath: value]) } }
    public static func value(_ label: Text, _ value: DataValue) -> PlottableProjection<DataElement, DataValue> { Self { _ in Encoded(.text(label), value) } }
    public static func value(_ labelKey: LocalizedStringKey, _ start: KeyPath<DataElement, DataValue>, _ end: KeyPath<DataElement, DataValue>) -> PlottableProjection<DataElement, DataValue> where DataValue: Comparable { Self { Encoded(.key(labelKey), $0[keyPath: start], $0[keyPath: end]) } }
    public static func value(_ labelKey: LocalizedStringKey, _ start: DataValue, _ end: DataValue) -> PlottableProjection<DataElement, DataValue> where DataValue: Comparable { Self { _ in Encoded(.key(labelKey), start, end) } }
    @_disfavoredOverload public static func value(_ labelResource: LocalizedStringResource, _ start: KeyPath<DataElement, DataValue>, _ end: KeyPath<DataElement, DataValue>) -> PlottableProjection<DataElement, DataValue> where DataValue: Comparable { Self { Encoded(.resource(labelResource), $0[keyPath: start], $0[keyPath: end]) } }
    @_disfavoredOverload public static func value(_ labelResource: LocalizedStringResource, _ start: DataValue, _ end: DataValue) -> PlottableProjection<DataElement, DataValue> where DataValue: Comparable { Self { _ in Encoded(.resource(labelResource), start, end) } }
    @_disfavoredOverload public static func value(_ label: some StringProtocol, _ start: KeyPath<DataElement, DataValue>, _ end: KeyPath<DataElement, DataValue>) -> PlottableProjection<DataElement, DataValue> where DataValue: Comparable { let name = String(label); return Self { Encoded(.string(name), $0[keyPath: start], $0[keyPath: end]) } }
    @_disfavoredOverload public static func value(_ label: some StringProtocol, _ start: DataValue, _ end: DataValue) -> PlottableProjection<DataElement, DataValue> where DataValue: Comparable { let name = String(label); return Self { _ in Encoded(.string(name), start, end) } }
    public static func value(_ label: Text, _ start: KeyPath<DataElement, DataValue>, _ end: KeyPath<DataElement, DataValue>) -> PlottableProjection<DataElement, DataValue> where DataValue: Comparable { Self { Encoded(.text(label), $0[keyPath: start], $0[keyPath: end]) } }
    public static func value(_ label: Text, _ start: DataValue, _ end: DataValue) -> PlottableProjection<DataElement, DataValue> where DataValue: Comparable { Self { _ in Encoded(.text(label), start, end) } }
    public static func value(_ labelKey: LocalizedStringKey, _ date: KeyPath<DataElement, DataValue>, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection<DataElement, DataValue> where DataValue.PrimitivePlottable == Date { Self { Encoded(.key(labelKey), $0[keyPath: date].primitivePlottable, unit, calendar) } }
    public static func value(_ labelKey: LocalizedStringKey, _ date: DataValue, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection<DataElement, DataValue> where DataValue == Date { Self { _ in Encoded(.key(labelKey), date, unit, calendar) } }
    @_disfavoredOverload public static func value(_ labelResource: LocalizedStringResource, _ date: KeyPath<DataElement, DataValue>, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection<DataElement, DataValue> where DataValue.PrimitivePlottable == Date { Self { Encoded(.resource(labelResource), $0[keyPath: date].primitivePlottable, unit, calendar) } }
    @_disfavoredOverload public static func value(_ labelResource: LocalizedStringResource, _ date: DataValue, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection<DataElement, DataValue> where DataValue == Date { Self { _ in Encoded(.resource(labelResource), date, unit, calendar) } }
    @_disfavoredOverload public static func value(_ label: some StringProtocol, _ date: KeyPath<DataElement, DataValue>, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection<DataElement, DataValue> where DataValue.PrimitivePlottable == Date { let name = String(label); return Self { Encoded(.string(name), $0[keyPath: date].primitivePlottable, unit, calendar) } }
    @_disfavoredOverload public static func value(_ label: some StringProtocol, _ date: DataValue, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection<DataElement, DataValue> where DataValue == Date { let name = String(label); return Self { _ in Encoded(.string(name), date, unit, calendar) } }
    public static func value(_ label: Text, _ date: KeyPath<DataElement, DataValue>, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection<DataElement, DataValue> where DataValue.PrimitivePlottable == Date { Self { Encoded(.text(label), $0[keyPath: date].primitivePlottable, unit, calendar) } }
    public static func value(_ label: Text, _ date: DataValue, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection<DataElement, DataValue> where DataValue == Date { Self { _ in Encoded(.text(label), date, unit, calendar) } }
}
/// How wide or high marks are, for all alike or by a property of their data.
public struct MarkDimensions<DataElement>: ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral {
    let dimension: (DataElement) -> MarkDimension
    private init(_ dimension: @escaping (DataElement) -> MarkDimension) { self.dimension = dimension }
    nonisolated public init(integerLiteral value: Int) { dimension = { _ in .fixed(CGFloat(value)) } }
    nonisolated public init(floatLiteral value: Double) { dimension = { _ in .fixed(CGFloat(value)) } }
    public static var automatic: MarkDimensions<DataElement> { Self { _ in .automatic } }
    public static func fixed(_ value: CGFloat) -> MarkDimensions<DataElement> { Self { _ in .fixed(value) } }
    public static func fixed(_ keyPath: KeyPath<DataElement, CGFloat>) -> MarkDimensions<DataElement> { Self { .fixed($0[keyPath: keyPath]) } }
    public static func inset(_ value: CGFloat) -> MarkDimensions<DataElement> { Self { _ in .inset(value) } }
    public static func inset(_ keyPath: KeyPath<DataElement, CGFloat>) -> MarkDimensions<DataElement> { Self { .inset($0[keyPath: keyPath]) } }
    public static func ratio(_ value: CGFloat) -> MarkDimensions<DataElement> { Self { _ in .ratio(value) } }
    public static func ratio(_ keyPath: KeyPath<DataElement, CGFloat>) -> MarkDimensions<DataElement> { Self { .ratio($0[keyPath: keyPath]) } }
}

/// Marks that are described by the properties of their data and not one by one.
@MainActor @preconcurrency public protocol VectorizedChartContent<DataElement>: ChartContent {
    associatedtype DataElement
    nonisolated var _marks: _VectorMarks<DataElement> { get }
}
public struct _VectorMarks<DataElement> {
    /// Makes the mark of each element.
    let each: ((Mark, DataElement) -> Void) -> Void
}
extension VectorizedChartContent {
    public func _collect(into marks: _MarkCollector) { _marks.each { mark, _ in marks.marks.append(mark) } }

    nonisolated private func changed(_ change: @escaping (inout Mark, DataElement) -> Void) -> ChangedMarks<DataElement> {
        let marks = _marks
        return ChangedMarks(_marks: _VectorMarks { add in
            marks.each { mark, element in
                var mark = mark
                change(&mark, element)
                add(mark, element)
            }
        })
    }
    nonisolated public func foregroundStyle(_ keyPath: KeyPath<DataElement, some ShapeStyle>) -> some VectorizedChartContent<DataElement> { changed { if $0.style == nil { $0.style = StyleBox($1[keyPath: keyPath]) } } }
    nonisolated public func foregroundStyle(by value: PlottableProjection<DataElement, some Plottable>) -> some VectorizedChartContent<DataElement> { changed { $0.styleValue = $0.styleValue ?? value.encode($1) } }
    nonisolated public func symbol(by value: PlottableProjection<DataElement, some Plottable>) -> some VectorizedChartContent<DataElement> { changed { $0.symbolValue = $0.symbolValue ?? value.encode($1) } }
    nonisolated public func symbolSize(_ size: KeyPath<DataElement, CGSize>) -> some VectorizedChartContent<DataElement> { changed { $0.symbolSize = $0.symbolSize ?? .box($1[keyPath: size]) } }
    nonisolated public func symbolSize(_ area: KeyPath<DataElement, CGFloat>) -> some VectorizedChartContent<DataElement> { changed { $0.symbolSize = $0.symbolSize ?? .area($1[keyPath: area]) } }
    nonisolated public func symbolSize(by value: PlottableProjection<DataElement, some Plottable>) -> some VectorizedChartContent<DataElement> { changed { $0.symbolSizeValue = $0.symbolSizeValue ?? value.encode($1) } }
    nonisolated public func lineStyle(_ style: KeyPath<DataElement, StrokeStyle>) -> some VectorizedChartContent<DataElement> { changed { $0.line = $0.line ?? $1[keyPath: style] } }
    nonisolated public func lineStyle(by value: PlottableProjection<DataElement, some Plottable>) -> some VectorizedChartContent<DataElement> { changed { $0.lineValue = $0.lineValue ?? value.encode($1) } }
    nonisolated public func opacity(_ keyPath: KeyPath<DataElement, CGFloat>) -> some VectorizedChartContent<DataElement> { changed { $0.opacity *= Double($1[keyPath: keyPath]) } }
    nonisolated public func position(by value: PlottableProjection<DataElement, some Plottable>, axis: Axis? = nil, span: MarkDimension = .automatic) -> some VectorizedChartContent<DataElement> {
        changed { $0.dodge = $0.dodge ?? Mark.Dodge(value: value.encode($1), axis: axis, span: span) }
    }
    nonisolated public func accessibilityLabel(_ label: KeyPath<DataElement, Text>) -> some VectorizedChartContent<DataElement> { changed { $0.accessibilityLabel = $0.accessibilityLabel ?? $1[keyPath: label] } }
    nonisolated public func accessibilityLabel(_ labelKey: KeyPath<DataElement, LocalizedStringKey>) -> some VectorizedChartContent<DataElement> { changed { $0.accessibilityLabel = $0.accessibilityLabel ?? Text($1[keyPath: labelKey]) } }
    nonisolated public func accessibilityLabel(_ label: KeyPath<DataElement, some StringProtocol>) -> some VectorizedChartContent<DataElement> { changed { $0.accessibilityLabel = $0.accessibilityLabel ?? Text($1[keyPath: label]) } }
    nonisolated public func accessibilityValue(_ valueDescription: KeyPath<DataElement, Text>) -> some VectorizedChartContent<DataElement> { changed { $0.accessibilityValue = $0.accessibilityValue ?? $1[keyPath: valueDescription] } }
    nonisolated public func accessibilityValue(_ valueKey: KeyPath<DataElement, LocalizedStringKey>) -> some VectorizedChartContent<DataElement> { changed { $0.accessibilityValue = $0.accessibilityValue ?? Text($1[keyPath: valueKey]) } }
    nonisolated public func accessibilityValue(_ value: KeyPath<DataElement, some StringProtocol>) -> some VectorizedChartContent<DataElement> { changed { $0.accessibilityValue = $0.accessibilityValue ?? Text($1[keyPath: value]) } }
    nonisolated public func accessibilityHidden(_ hidden: KeyPath<DataElement, Bool>) -> some VectorizedChartContent<DataElement> { changed { $0.isAccessibilityHidden = $0.isAccessibilityHidden ?? $1[keyPath: hidden] } }
    nonisolated public func accessibilityIdentifier(_ identifier: KeyPath<DataElement, String>) -> some VectorizedChartContent<DataElement> { changed { $0.accessibilityIdentifier = $0.accessibilityIdentifier ?? $1[keyPath: identifier] } }
}
struct ChangedMarks<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) let _marks: _VectorMarks<DataElement>
    var body: Never { fatalError() }
}

@MainActor @preconcurrency public struct VectorizedBarPlotContent<Data: RandomAccessCollection>: VectorizedChartContent {
    nonisolated(unsafe) public let _marks: _VectorMarks<Data.Element>
    nonisolated init(_ data: Data, _ make: @escaping (Data.Element) -> Mark) { _marks = _VectorMarks { add in for element in data { add(make(element), element) } } }
    public var body: Never { fatalError() }
}
@MainActor @preconcurrency public struct BarPlot<Content: ChartContent>: ChartContent {
    nonisolated(unsafe) let content: Content
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension BarPlot: VectorizedChartContent where Content: VectorizedChartContent {
    public typealias DataElement = Content.DataElement
    nonisolated public var _marks: _VectorMarks<Content.DataElement> { content._marks }
    // Of two ways to gather the marks, that of the content.
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension BarPlot {
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, width: MarkDimensions<Data.Element> = .automatic, height: MarkDimensions<Data.Element> = .automatic, stacking: MarkStackingMethod = .standard) where Content == VectorizedBarPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.bar, x: .value(x.encode($0)), y: .value(y.encode($0)))
            mark.width = width.dimension($0)
            mark.height = height.dimension($0)
            mark.stacking = stacking
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>, width: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedBarPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.bar, x: .value(x.encode($0)), y: .span(yStart.encode($0), yEnd.encode($0)))
            mark.width = width.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimensions<Data.Element> = .automatic, stacking: MarkStackingMethod = .standard) where Content == VectorizedBarPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.bar, x: .value(x.encode($0)), y: .fixedSpan(yStart, yEnd))
            mark.width = width.dimension($0)
            mark.stacking = stacking
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: KeyPath<Data.Element, CGFloat>, yEnd: KeyPath<Data.Element, CGFloat>, width: MarkDimensions<Data.Element> = .automatic, stacking: MarkStackingMethod = .standard) where Content == VectorizedBarPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.bar, x: .value(x.encode($0)), y: .fixedSpan($0[keyPath: yStart], $0[keyPath: yEnd]))
            mark.width = width.dimension($0)
            mark.stacking = stacking
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedBarPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.bar, x: .span(xStart.encode($0), xEnd.encode($0)), y: .value(y.encode($0)))
            mark.height = height.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, xStart: KeyPath<Data.Element, CGFloat>, xEnd: KeyPath<Data.Element, CGFloat>, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic, stacking: MarkStackingMethod = .standard) where Content == VectorizedBarPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.bar, x: .fixedSpan($0[keyPath: xStart], $0[keyPath: xEnd]), y: .value(y.encode($0)))
            mark.height = height.dimension($0)
            mark.stacking = stacking
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic, stacking: MarkStackingMethod = .standard) where Content == VectorizedBarPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.bar, x: .fixedSpan(xStart, xEnd), y: .value(y.encode($0)))
            mark.height = height.dimension($0)
            mark.stacking = stacking
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) where Content == VectorizedBarPlotContent<Data> { content = .init(data) { Mark(.bar, x: .span(xStart.encode($0), xEnd.encode($0)), y: .fixedSpan(yStart, yEnd)) } }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, xStart: KeyPath<Data.Element, CGFloat>, xEnd: KeyPath<Data.Element, CGFloat>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedBarPlotContent<Data> { content = .init(data) { Mark(.bar, x: .fixedSpan($0[keyPath: xStart], $0[keyPath: xEnd]), y: .span(yStart.encode($0), yEnd.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, yStart: KeyPath<Data.Element, CGFloat>, yEnd: KeyPath<Data.Element, CGFloat>) where Content == VectorizedBarPlotContent<Data> { content = .init(data) { Mark(.bar, x: .span(xStart.encode($0), xEnd.encode($0)), y: .fixedSpan($0[keyPath: yStart], $0[keyPath: yEnd])) } }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedBarPlotContent<Data> { content = .init(data) { Mark(.bar, x: .fixedSpan(xStart, xEnd), y: .span(yStart.encode($0), yEnd.encode($0))) } }
}
@MainActor @preconcurrency public struct VectorizedLinePlotContent<Data: RandomAccessCollection>: VectorizedChartContent {
    nonisolated(unsafe) public let _marks: _VectorMarks<Data.Element>
    nonisolated init(_ data: Data, _ make: @escaping (Data.Element) -> Mark) { _marks = _VectorMarks { add in for element in data { add(make(element), element) } } }
    public var body: Never { fatalError() }
}
@MainActor @preconcurrency public struct LinePlot<Content: ChartContent>: ChartContent {
    nonisolated(unsafe) let content: Content
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension LinePlot: VectorizedChartContent where Content: VectorizedChartContent {
    public typealias DataElement = Content.DataElement
    nonisolated public var _marks: _VectorMarks<Content.DataElement> { content._marks }
    // Of two ways to gather the marks, that of the content.
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension LinePlot {
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedLinePlotContent<Data> { content = .init(data) { Mark(.line, x: .value(x.encode($0)), y: .value(y.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, series: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedLinePlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.line, x: .value(x.encode($0)), y: .value(y.encode($0)))
            mark.series = series.encode($0)
            return mark
        }
    }
}
@MainActor @preconcurrency public struct VectorizedAreaPlotContent<Data: RandomAccessCollection>: VectorizedChartContent {
    nonisolated(unsafe) public let _marks: _VectorMarks<Data.Element>
    nonisolated init(_ data: Data, _ make: @escaping (Data.Element) -> Mark) { _marks = _VectorMarks { add in for element in data { add(make(element), element) } } }
    public var body: Never { fatalError() }
}
@MainActor @preconcurrency public struct AreaPlot<Content: ChartContent>: ChartContent {
    nonisolated(unsafe) let content: Content
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension AreaPlot: VectorizedChartContent where Content: VectorizedChartContent {
    public typealias DataElement = Content.DataElement
    nonisolated public var _marks: _VectorMarks<Content.DataElement> { content._marks }
    // Of two ways to gather the marks, that of the content.
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension AreaPlot {
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, stacking: MarkStackingMethod = .standard) where Content == VectorizedAreaPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.area, x: .value(x.encode($0)), y: .value(y.encode($0)))
            mark.stacking = stacking
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, series: PlottableProjection<Data.Element, some Plottable>, stacking: MarkStackingMethod = .standard) where Content == VectorizedAreaPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.area, x: .value(x.encode($0)), y: .value(y.encode($0)))
            mark.series = series.encode($0)
            mark.stacking = stacking
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedAreaPlotContent<Data> { content = .init(data) { Mark(.area, x: .value(x.encode($0)), y: .span(yStart.encode($0), yEnd.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>, series: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedAreaPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.area, x: .value(x.encode($0)), y: .span(yStart.encode($0), yEnd.encode($0)))
            mark.series = series.encode($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedAreaPlotContent<Data> { content = .init(data) { Mark(.area, x: .span(xStart.encode($0), xEnd.encode($0)), y: .value(y.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>, series: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedAreaPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.area, x: .span(xStart.encode($0), xEnd.encode($0)), y: .value(y.encode($0)))
            mark.series = series.encode($0)
            return mark
        }
    }
}
@MainActor @preconcurrency public struct VectorizedPointPlotContent<Data: RandomAccessCollection>: VectorizedChartContent {
    nonisolated(unsafe) public let _marks: _VectorMarks<Data.Element>
    nonisolated init(_ data: Data, _ make: @escaping (Data.Element) -> Mark) { _marks = _VectorMarks { add in for element in data { add(make(element), element) } } }
    public var body: Never { fatalError() }
}
@MainActor @preconcurrency public struct PointPlot<Content: ChartContent>: ChartContent {
    nonisolated(unsafe) let content: Content
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension PointPlot: VectorizedChartContent where Content: VectorizedChartContent {
    public typealias DataElement = Content.DataElement
    nonisolated public var _marks: _VectorMarks<Content.DataElement> { content._marks }
    // Of two ways to gather the marks, that of the content.
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension PointPlot {
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedPointPlotContent<Data> { content = .init(data) { Mark(.point, x: .value(x.encode($0)), y: .value(y.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: KeyPath<Data.Element, CGFloat>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedPointPlotContent<Data> { content = .init(data) { Mark(.point, x: .fixed($0[keyPath: x]), y: .value(y.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: CGFloat? = nil, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedPointPlotContent<Data> { content = .init(data) { Mark(.point, x: .fixed(x), y: .value(y.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: CGFloat? = nil) where Content == VectorizedPointPlotContent<Data> { content = .init(data) { Mark(.point, x: .value(x.encode($0)), y: .fixed(y)) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: KeyPath<Data.Element, CGFloat>) where Content == VectorizedPointPlotContent<Data> { content = .init(data) { Mark(.point, x: .value(x.encode($0)), y: .fixed($0[keyPath: y])) } }
}
@MainActor @preconcurrency public struct VectorizedRulePlotContent<Data: RandomAccessCollection>: VectorizedChartContent {
    nonisolated(unsafe) public let _marks: _VectorMarks<Data.Element>
    nonisolated init(_ data: Data, _ make: @escaping (Data.Element) -> Mark) { _marks = _VectorMarks { add in for element in data { add(make(element), element) } } }
    public var body: Never { fatalError() }
}
@MainActor @preconcurrency public struct RulePlot<Content: ChartContent>: ChartContent {
    nonisolated(unsafe) let content: Content
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension RulePlot: VectorizedChartContent where Content: VectorizedChartContent {
    public typealias DataElement = Content.DataElement
    nonisolated public var _marks: _VectorMarks<Content.DataElement> { content._marks }
    // Of two ways to gather the marks, that of the content.
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension RulePlot {
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .value(x.encode($0)), y: .fixedSpan(yStart, yEnd)) } }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: KeyPath<Data.Element, CGFloat>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .fixed($0[keyPath: x]), y: .span(yStart.encode($0), yEnd.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: KeyPath<Data.Element, CGFloat>, yEnd: KeyPath<Data.Element, CGFloat>) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .value(x.encode($0)), y: .fixedSpan($0[keyPath: yStart], $0[keyPath: yEnd])) } }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: CGFloat? = nil, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .fixed(x), y: .span(yStart.encode($0), yEnd.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .value(x.encode($0)), y: .span(yStart.encode($0), yEnd.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, xStart: KeyPath<Data.Element, CGFloat>, xEnd: KeyPath<Data.Element, CGFloat>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .fixedSpan($0[keyPath: xStart], $0[keyPath: xEnd]), y: .value(y.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .fixedSpan(xStart, xEnd), y: .value(y.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: KeyPath<Data.Element, CGFloat>) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .span(xStart.encode($0), xEnd.encode($0)), y: .fixed($0[keyPath: y])) } }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .span(xStart.encode($0), xEnd.encode($0)), y: .value(y.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: CGFloat? = nil) where Content == VectorizedRulePlotContent<Data> { content = .init(data) { Mark(.rule, x: .span(xStart.encode($0), xEnd.encode($0)), y: .fixed(y)) } }
}
@MainActor @preconcurrency public struct VectorizedRectanglePlotContent<Data: RandomAccessCollection>: VectorizedChartContent {
    nonisolated(unsafe) public let _marks: _VectorMarks<Data.Element>
    nonisolated init(_ data: Data, _ make: @escaping (Data.Element) -> Mark) { _marks = _VectorMarks { add in for element in data { add(make(element), element) } } }
    public var body: Never { fatalError() }
}
@MainActor @preconcurrency public struct RectanglePlot<Content: ChartContent>: ChartContent {
    nonisolated(unsafe) let content: Content
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension RectanglePlot: VectorizedChartContent where Content: VectorizedChartContent {
    public typealias DataElement = Content.DataElement
    nonisolated public var _marks: _VectorMarks<Content.DataElement> { content._marks }
    // Of two ways to gather the marks, that of the content.
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension RectanglePlot {
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, width: MarkDimensions<Data.Element> = .automatic, height: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.rectangle, x: .value(x.encode($0)), y: .value(y.encode($0)))
            mark.width = width.dimension($0)
            mark.height = height.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.rectangle, x: .value(x.encode($0)), y: .fixedSpan(yStart, yEnd))
            mark.width = width.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>, width: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.rectangle, x: .value(x.encode($0)), y: .span(yStart.encode($0), yEnd.encode($0)))
            mark.width = width.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: KeyPath<Data.Element, CGFloat>, yEnd: KeyPath<Data.Element, CGFloat>, width: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.rectangle, x: .value(x.encode($0)), y: .fixedSpan($0[keyPath: yStart], $0[keyPath: yEnd]))
            mark.width = width.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.rectangle, x: .span(xStart.encode($0), xEnd.encode($0)), y: .value(y.encode($0)))
            mark.height = height.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.rectangle, x: .fixedSpan(xStart, xEnd), y: .value(y.encode($0)))
            mark.height = height.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, xStart: KeyPath<Data.Element, CGFloat>, xEnd: KeyPath<Data.Element, CGFloat>, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.rectangle, x: .fixedSpan($0[keyPath: xStart], $0[keyPath: xEnd]), y: .value(y.encode($0)))
            mark.height = height.dimension($0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) where Content == VectorizedRectanglePlotContent<Data> { content = .init(data) { Mark(.rectangle, x: .span(xStart.encode($0), xEnd.encode($0)), y: .fixedSpan(yStart, yEnd)) } }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable, Y: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedRectanglePlotContent<Data> { content = .init(data) { Mark(.rectangle, x: .span(xStart.encode($0), xEnd.encode($0)), y: .span(yStart.encode($0), yEnd.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedRectanglePlotContent<Data> { content = .init(data) { Mark(.rectangle, x: .fixedSpan(xStart, xEnd), y: .span(yStart.encode($0), yEnd.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, yStart: KeyPath<Data.Element, CGFloat>, yEnd: KeyPath<Data.Element, CGFloat>) where Content == VectorizedRectanglePlotContent<Data> { content = .init(data) { Mark(.rectangle, x: .span(xStart.encode($0), xEnd.encode($0)), y: .fixedSpan($0[keyPath: yStart], $0[keyPath: yEnd])) } }
    nonisolated public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, xStart: KeyPath<Data.Element, CGFloat>, xEnd: KeyPath<Data.Element, CGFloat>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedRectanglePlotContent<Data> { content = .init(data) { Mark(.rectangle, x: .fixedSpan($0[keyPath: xStart], $0[keyPath: xEnd]), y: .span(yStart.encode($0), yEnd.encode($0))) } }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, xStart: KeyPath<Data.Element, CGFloat>, xEnd: KeyPath<Data.Element, CGFloat>, yStart: KeyPath<Data.Element, CGFloat>, yEnd: KeyPath<Data.Element, CGFloat>) where Content == VectorizedRectanglePlotContent<Data> { content = .init(data) { Mark(.rectangle, x: .fixedSpan($0[keyPath: xStart], $0[keyPath: xEnd]), y: .fixedSpan($0[keyPath: yStart], $0[keyPath: yEnd])) } }
}
@MainActor @preconcurrency public struct VectorizedSectorPlotContent<Data: RandomAccessCollection>: VectorizedChartContent {
    nonisolated(unsafe) public let _marks: _VectorMarks<Data.Element>
    nonisolated init(_ data: Data, _ make: @escaping (Data.Element) -> Mark) { _marks = _VectorMarks { add in for element in data { add(make(element), element) } } }
    public var body: Never { fatalError() }
}
@MainActor @preconcurrency public struct SectorPlot<Content: ChartContent>: ChartContent {
    nonisolated(unsafe) let content: Content
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension SectorPlot: VectorizedChartContent where Content: VectorizedChartContent {
    public typealias DataElement = Content.DataElement
    nonisolated public var _marks: _VectorMarks<Content.DataElement> { content._marks }
    // Of two ways to gather the marks, that of the content.
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
extension SectorPlot {
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, angle: PlottableProjection<Data.Element, some Plottable>, innerRadius: MarkDimensions<Data.Element> = .automatic, outerRadius: MarkDimensions<Data.Element> = .automatic,
                                                          angularInset: CGFloat? = nil) where Content == VectorizedSectorPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.sector)
            (mark.angle, mark.innerRadius, mark.outerRadius, mark.angularInset) = (angle.encode($0), innerRadius.dimension($0), outerRadius.dimension($0), angularInset ?? 0)
            return mark
        }
    }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, angle: PlottableProjection<Data.Element, some Plottable>, innerRadius: MarkDimensions<Data.Element> = .automatic, outerRadius: MarkDimensions<Data.Element> = .automatic,
                                                          angularInset: KeyPath<Data.Element, CGFloat>) where Content == VectorizedSectorPlotContent<Data> {
        content = .init(data) {
            var mark = Mark(.sector)
            (mark.angle, mark.innerRadius, mark.outerRadius, mark.angularInset) = (angle.encode($0), innerRadius.dimension($0), outerRadius.dimension($0), $0[keyPath: angularInset])
            return mark
        }
    }
}

// MARK: Functions

@MainActor @preconcurrency public struct FunctionLinePlotContent: MarkSource {
    nonisolated(unsafe) let mark: Mark
    nonisolated init(_ domain: ClosedRange<Double>?, _ values: PlotFunction.Values, _ labels: [PlotLabel]) {
        var mark = Mark(.line)
        mark.function = PlotFunction(domain: domain, values: values, labels: labels)
        self.mark = mark
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}
extension LinePlot where Content == FunctionLinePlotContent {
    nonisolated public init(x: LocalizedStringKey, y: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) { content = .init(domain, .y(function), [.key(x), .key(y)]) }
    @_disfavoredOverload nonisolated public init(x: LocalizedStringResource, y: LocalizedStringResource, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) { content = .init(domain, .y(function), [.resource(x), .resource(y)]) }
    @_disfavoredOverload nonisolated public init(x: some StringProtocol, y: some StringProtocol, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) { content = .init(domain, .y(function), [.string(String(x)), .string(String(y))]) }
    nonisolated public init(x: Text, y: Text, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) { content = .init(domain, .y(function), [.text(x), .text(y)]) }
    nonisolated public init(x: LocalizedStringKey, y: LocalizedStringKey, t: LocalizedStringKey, domain: ClosedRange<Double>, function: @escaping @Sendable (Double) -> (x: Double, y: Double)) { content = .init(domain, .point(function), [.key(x), .key(y)]) }
    @_disfavoredOverload nonisolated public init(x: LocalizedStringResource, y: LocalizedStringResource, t: LocalizedStringResource, domain: ClosedRange<Double>, function: @escaping @Sendable (Double) -> (x: Double, y: Double)) { content = .init(domain, .point(function), [.resource(x), .resource(y)]) }
    @_disfavoredOverload nonisolated public init(x: some StringProtocol, y: some StringProtocol, t: some StringProtocol, domain: ClosedRange<Double>, function: @escaping @Sendable (Double) -> (x: Double, y: Double)) { content = .init(domain, .point(function), [.string(String(x)), .string(String(y))]) }
    nonisolated public init(x: Text, y: Text, t: Text, domain: ClosedRange<Double>, function: @escaping @Sendable (Double) -> (x: Double, y: Double)) { content = .init(domain, .point(function), [.text(x), .text(y)]) }
}
@MainActor @preconcurrency public struct FunctionAreaPlotContent: MarkSource {
    nonisolated(unsafe) let mark: Mark
    nonisolated init(_ domain: ClosedRange<Double>?, _ values: PlotFunction.Values, _ labels: [PlotLabel]) {
        var mark = Mark(.area)
        mark.function = PlotFunction(domain: domain, values: values, labels: labels)
        self.mark = mark
    }
    public func _collect(into marks: _MarkCollector) { marks.marks.append(mark) }
}
extension AreaPlot where Content == FunctionAreaPlotContent {
    nonisolated public init(x: LocalizedStringKey, y: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) { content = .init(domain, .y(function), [.key(x), .key(y)]) }
    @_disfavoredOverload nonisolated public init(x: LocalizedStringResource, y: LocalizedStringResource, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) { content = .init(domain, .y(function), [.resource(x), .resource(y)]) }
    @_disfavoredOverload nonisolated public init(x: some StringProtocol, y: some StringProtocol, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) { content = .init(domain, .y(function), [.string(String(x)), .string(String(y))]) }
    nonisolated public init(x: Text, y: Text, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) { content = .init(domain, .y(function), [.text(x), .text(y)]) }
    nonisolated public init(x: LocalizedStringKey, yStart: LocalizedStringKey, yEnd: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)) { content = .init(domain, .span(function), [.key(x), .key(yStart), .key(yEnd)]) }
    @_disfavoredOverload nonisolated public init(x: LocalizedStringResource, yStart: LocalizedStringResource, yEnd: LocalizedStringResource, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)) { content = .init(domain, .span(function), [.resource(x), .resource(yStart), .resource(yEnd)]) }
    @_disfavoredOverload nonisolated public init(x: some StringProtocol, yStart: some StringProtocol, yEnd: some StringProtocol, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)) { content = .init(domain, .span(function), [.string(String(x)), .string(String(yStart)), .string(String(yEnd))]) }
    nonisolated public init(x: Text, yStart: Text, yEnd: Text, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)) { content = .init(domain, .span(function), [.text(x), .text(yStart), .text(yEnd)]) }
}
