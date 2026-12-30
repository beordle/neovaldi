import Foundation

// What an app tells of a chart to those who do not see it: its axes, and the values of its points. The page has it as a table
// beside the chart. Each part counts how often it changed, so that thousands of points are written only when they are others.

/// A chart as it is told of: what it is about, its axes and its data.
open class AXChartDescriptor: NSObject, NSCopying {
    public var attributedTitle: NSAttributedString? { didSet { changes += 1 } }
    public var title: String? { get { attributedTitle?.string } set { attributedTitle = newValue.map(NSAttributedString.init(string:)) } }
    /// What there is to learn from the chart.
    public var summary: String? { didSet { changes += 1 } }
    public var xAxis: any AXDataAxisDescriptor { didSet { changes += 1 } }
    public var yAxis: AXNumericDataAxisDescriptor? { didSet { changes += 1 } }
    /// Of the further values that points have, in the same order.
    public var additionalAxes: [any AXDataAxisDescriptor] { didSet { changes += 1 } }
    public var series: [AXDataSeriesDescriptor] { didSet { changes += 1 } }
    private var changes = 0

    public init(attributedTitle: NSAttributedString?, summary: String?, xAxis: any AXDataAxisDescriptor, yAxis: AXNumericDataAxisDescriptor?, additionalAxes: [any AXDataAxisDescriptor] = [], series: [AXDataSeriesDescriptor]) {
        (self.attributedTitle, self.summary, self.xAxis, self.yAxis, self.additionalAxes, self.series) = (attributedTitle, summary, xAxis, yAxis, additionalAxes, series)
    }
    public convenience init(title: String?, summary: String?, xAxis: any AXDataAxisDescriptor, yAxis: AXNumericDataAxisDescriptor?, additionalAxes: [any AXDataAxisDescriptor] = [], series: [AXDataSeriesDescriptor]) {
        self.init(attributedTitle: title.map(NSAttributedString.init(string:)), summary: summary, xAxis: xAxis, yAxis: yAxis, additionalAxes: additionalAxes, series: series)
    }
    open func copy(with zone: NSZone? = nil) -> Any {
        func copied<T: NSCopying>(_ part: T) -> T { part.copy(with: nil) as! T }
        return AXChartDescriptor(attributedTitle: attributedTitle, summary: summary, xAxis: copied(xAxis), yAxis: yAxis.map { copied($0) }, additionalAxes: additionalAxes.map { copied($0) }, series: series.map { copied($0) })
    }
    /// Another number once anything of it was changed.
    public var _revision: Int {
        ([xAxis, yAxis].compactMap { $0 } + additionalAxes).reduce(changes) { $0 + (($1 as? any Counted)?.changes ?? 0) } + series.reduce(0) { $0 + $1.changes + $1.dataPoints.reduce(0) { $0 + $1.changes } }
    }
}
private protocol Counted { var changes: Int { get } }

public protocol AXDataAxisDescriptor: NSCopying {
    var title: String { get set }
    var attributedTitle: NSAttributedString { get set }
}
/// An axis of numbers.
open class AXNumericDataAxisDescriptor: NSObject, AXDataAxisDescriptor, Counted {
    public var attributedTitle: NSAttributedString { didSet { changes += 1 } }
    public var title: String { get { attributedTitle.string } set { attributedTitle = NSAttributedString(string: newValue) } }
    /// The least and the most that it goes to.
    public var range: ClosedRange<Double> { didSet { changes += 1 } }
    public var gridlinePositions: [Double] { didSet { changes += 1 } }
    /// Says a value of it as it is read out.
    public var valueDescriptionProvider: (Double) -> String { didSet { changes += 1 } }
    fileprivate private(set) var changes = 0

    public init(attributedTitle: NSAttributedString, range: ClosedRange<Double>, gridlinePositions: [Double], valueDescriptionProvider: @escaping (Double) -> String) {
        (self.attributedTitle, self.range, self.gridlinePositions, self.valueDescriptionProvider) = (attributedTitle, range, gridlinePositions, valueDescriptionProvider)
    }
    public convenience init(title: String, range: ClosedRange<Double>, gridlinePositions: [Double], valueDescriptionProvider: @escaping (Double) -> String) {
        self.init(attributedTitle: NSAttributedString(string: title), range: range, gridlinePositions: gridlinePositions, valueDescriptionProvider: valueDescriptionProvider)
    }
    open func copy(with zone: NSZone? = nil) -> Any {
        AXNumericDataAxisDescriptor(attributedTitle: attributedTitle, range: range, gridlinePositions: gridlinePositions, valueDescriptionProvider: valueDescriptionProvider)
    }
}
/// An axis of names.
open class AXCategoricalDataAxisDescriptor: NSObject, AXDataAxisDescriptor, Counted {
    public var attributedTitle: NSAttributedString { didSet { changes += 1 } }
    public var title: String { get { attributedTitle.string } set { attributedTitle = NSAttributedString(string: newValue) } }
    /// All that there are, as they follow each other.
    public var categoryOrder: [String] { didSet { changes += 1 } }
    fileprivate private(set) var changes = 0

    public init(attributedTitle: NSAttributedString, categoryOrder: [String]) { (self.attributedTitle, self.categoryOrder) = (attributedTitle, categoryOrder) }
    public init(title: String, categoryOrder: [String]) { (attributedTitle, self.categoryOrder) = (NSAttributedString(string: title), categoryOrder) }
    open func copy(with zone: NSZone? = nil) -> Any { AXCategoricalDataAxisDescriptor(attributedTitle: attributedTitle, categoryOrder: categoryOrder) }
}

/// Points that belong together: a line, or the bars of one color.
open class AXDataSeriesDescriptor: NSObject, NSCopying {
    public var attributedName: NSAttributedString { didSet { changes += 1 } }
    public var name: String? { get { attributedName.string } set { attributedName = NSAttributedString(string: newValue ?? "") } }
    /// Whether there is something between two points, as on a line.
    public var isContinuous: Bool { didSet { changes += 1 } }
    public var dataPoints: [AXDataPoint] { didSet { changes += 1 } }
    fileprivate private(set) var changes = 0

    public init(attributedName: NSAttributedString, isContinuous: Bool, dataPoints: [AXDataPoint]) { (self.attributedName, self.isContinuous, self.dataPoints) = (attributedName, isContinuous, dataPoints) }
    public init(name: String, isContinuous: Bool, dataPoints: [AXDataPoint]) { (attributedName, self.isContinuous, self.dataPoints) = (NSAttributedString(string: name), isContinuous, dataPoints) }
    open func copy(with zone: NSZone? = nil) -> Any { AXDataSeriesDescriptor(attributedName: attributedName, isContinuous: isContinuous, dataPoints: dataPoints.map { $0.copy(with: nil) as! AXDataPoint }) }
}

/// A number or a name, as its axis has them.
open class AXDataPointValue: NSObject, NSCopying {
    public var number: Double
    public var category: String?
    public convenience init(number: Double) { self.init(number, nil) }
    public convenience init(category: String) { self.init(0, category) }
    private init(_ number: Double, _ category: String?) { (self.number, self.category) = (number, category) }
    open func copy(with zone: NSZone? = nil) -> Any { AXDataPointValue(number, category) }
}
/// One point: a value for each axis, and what more there is to say of it.
open class AXDataPoint: NSObject, NSCopying {
    public enum Value { case number(Double), category(String) }
    public var xValue: AXDataPointValue { didSet { changes += 1 } }
    public var yValue: AXDataPointValue? { didSet { changes += 1 } }
    public var additionalValues: [AXDataPointValue] { didSet { changes += 1 } }
    public var attributedLabel: NSAttributedString? { didSet { changes += 1 } }
    public var label: String? { get { attributedLabel?.string } set { attributedLabel = newValue.map(NSAttributedString.init(string:)) } }
    fileprivate private(set) var changes = 0

    private init(_ x: AXDataPointValue, _ y: AXDataPointValue?, _ more: [AXDataPointValue], _ label: NSAttributedString?) { (xValue, yValue, additionalValues, attributedLabel) = (x, y, more, label) }
    private convenience init(_ x: AXDataPointValue, _ y: Double?, _ more: [Value], _ label: String?) {
        self.init(x, y.map(AXDataPointValue.init(number:)), more.map { switch $0 { case .number(let number): AXDataPointValue(number: number); case .category(let name): AXDataPointValue(category: name) } },
                  label.map(NSAttributedString.init(string:)))
    }
    public convenience init(x: Double, y: Double?, additionalValues: [Value] = [], label: String? = nil) { self.init(AXDataPointValue(number: x), y, additionalValues, label) }
    public convenience init(x: String, y: Double?, additionalValues: [Value] = [], label: String? = nil) { self.init(AXDataPointValue(category: x), y, additionalValues, label) }
    open func copy(with zone: NSZone? = nil) -> Any { AXDataPoint(xValue, yValue, additionalValues, attributedLabel) }
}

public enum AXCustomContent {
    /// What is important is read with the view, the rest when the user asks for more.
    public enum Importance: UInt, Hashable, Sendable { case `default`, high }
}
