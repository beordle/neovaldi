import SwiftUI

/// What the views around a chart say about it.
struct ChartSettings {
    struct AxisSettings {
        var isHidden = false
        /// Nil for the usual ones.
        var groups: [_AxisGroup]?
        var titles: [Title] = []
        var style: (@MainActor (ChartAxisContent) -> AnyView)?
        /// How much of the scale is seen at once where it scrolls, in units of its values.
        var visibleLength: Double?
        var initial: _Datum?
        var position: Position?
        var select: Select?
    }
    struct Title { var view: AnyView, position: AnnotationPosition, alignment: Alignment?, spacing: CGFloat? }
    /// `set` says which value it became: an app may count in whole numbers.
    struct Position { var value: _Datum; var set: (_Datum) -> _Datum }
    struct Select { var value: ((_Datum?) -> Void)?, range: (((_Datum, _Datum)?) -> Void)? }
    struct Legend { var visibility = Visibility.automatic, position = AnnotationPosition.automatic, alignment: Alignment?, spacing: CGFloat?, content: AnyView? }
    var x = PositionSettings(), y = PositionSettings(), z = PositionSettings()
    var xAxis = AxisSettings(), yAxis = AxisSettings(), zAxis = AxisSettings()
    /// From where a chart in space is seen: from there at first, or from there all the time.
    var pose = Chart3DPose.default, setPose: Binding<Chart3DPose>?
    var projection = Chart3DCameraProjection.automatic
    var colors: LookSettings<StyleBox>?, symbols: LookSettings<any ChartSymbolShape>?, lines: LookSettings<StrokeStyle>?, sizes: LookSettings<CGFloat>?
    var legend = Legend()
    var plotStyle: (@MainActor (ChartPlotContent) -> AnyView)?
    var scrollAxes: Axis.Set = []
    var scrollBehavior: (any ChartScrollTargetBehavior)?
    var selectAngle: ((_Datum?) -> Void)?
    var gesture: (@MainActor (AnyView, ChartProxy) -> AnyView)?
}
private enum ChartKey: EnvironmentKey { static var defaultValue: ChartSettings { ChartSettings() } }
extension EnvironmentValues { var chart: ChartSettings { get { self[ChartKey.self] } set { self[ChartKey.self] = newValue } } }

/// The plot of a chart: its marks and the lines behind them.
public struct ChartPlotContent: View {
    nonisolated(unsafe) let content: AnyView
    public var body: some View { content }
}
/// The ticks and labels of an axis.
public struct ChartAxisContent: View {
    nonisolated(unsafe) let content: AnyView
    public var body: some View { content }
}

extension View {
    /// The outermost says it: what stands nearer to the chart is asked last, and wins.
    nonisolated private func chart(_ change: @escaping (inout ChartSettings) -> Void) -> some View { transformEnvironment(\.chart, transform: change) }

    // MARK: Scales

    nonisolated public func chartXScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View {
        chart { $0.x = PositionSettings(domain: domain._domain, range: range._range, type: type) }
    }
    nonisolated public func chartXScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View { chart { ($0.x.domain, $0.x.type) = (domain._domain, type ?? $0.x.type) } }
    nonisolated public func chartXScale<Range: PositionScaleRange>(range: Range, type: ScaleType? = nil) -> some View { chart { ($0.x.range, $0.x.type) = (range._range, type ?? $0.x.type) } }
    nonisolated public func chartXScale(type: ScaleType? = nil) -> some View { chart { $0.x.type = type ?? $0.x.type } }
    nonisolated public func chartYScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View {
        chart { $0.y = PositionSettings(domain: domain._domain, range: range._range, type: type) }
    }
    nonisolated public func chartYScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View { chart { ($0.y.domain, $0.y.type) = (domain._domain, type ?? $0.y.type) } }
    nonisolated public func chartYScale<Range: PositionScaleRange>(range: Range, type: ScaleType? = nil) -> some View { chart { ($0.y.range, $0.y.type) = (range._range, type ?? $0.y.type) } }
    nonisolated public func chartYScale(type: ScaleType? = nil) -> some View { chart { $0.y.type = type ?? $0.y.type } }
    nonisolated public func chartZScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View {
        chart { $0.z = PositionSettings(domain: domain._domain, range: range._range, type: type) }
    }
    nonisolated public func chartZScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View { chart { ($0.z.domain, $0.z.type) = (domain._domain, type ?? $0.z.type) } }
    nonisolated public func chartZScale<Range: PositionScaleRange>(range: Range, type: ScaleType? = nil) -> some View { chart { ($0.z.range, $0.z.type) = (range._range, type ?? $0.z.type) } }

    nonisolated public func chartForegroundStyleScale<DataValue: Plottable, S: ShapeStyle>(_ mapping: KeyValuePairs<DataValue, S>) -> some View {
        let looks = named(mapping.map { ($0, StyleBox($1)) })
        return chart { $0.colors = looks }
    }
    nonisolated public func chartForegroundStyleScale<Domain: Collection, S: ShapeStyle>(domain: Domain, mapping: @escaping (Domain.Element) -> S) -> some View where Domain.Element: Plottable {
        let looks = named(domain.map { ($0, StyleBox(mapping($0))) })
        return chart { $0.colors = looks }
    }
    nonisolated public func chartForegroundStyleScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View where Range.VisualValue: ShapeStyle {
        let boxes = range._range.values.map { StyleBox($0) }
        return chart { $0.colors = LookSettings(domain: domain._domain, range: boxes, type: type) }
    }
    nonisolated public func chartForegroundStyleScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View { chart { change(&$0.colors) { ($0.domain, $0.type) = (domain._domain, type ?? $0.type) } } }
    nonisolated public func chartForegroundStyleScale<Range: ScaleRange>(range: Range, type: ScaleType? = nil) -> some View where Range.VisualValue: ShapeStyle {
        let boxes = range._range.values.map { StyleBox($0) }
        return chart { change(&$0.colors) { ($0.range, $0.type) = (boxes, type ?? $0.type) } }
    }
    nonisolated public func chartForegroundStyleScale<DataValue: Plottable, S: ShapeStyle>(mapping: @escaping (DataValue) -> S) -> some View {
        chart { $0.colors = LookSettings(mapping: { DataValue($0).map { StyleBox(mapping($0)) } }) }
    }
    nonisolated public func chartForegroundStyleScale(type: ScaleType? = nil) -> some View { chart { change(&$0.colors) { $0.type = type ?? $0.type } } }

    nonisolated public func chartSymbolScale<DataValue: Plottable, S: ChartSymbolShape>(_ mapping: KeyValuePairs<DataValue, S>) -> some View {
        let looks = named(mapping.map { ($0, $1 as any ChartSymbolShape) })
        return chart { $0.symbols = looks }
    }
    nonisolated public func chartSymbolScale<Domain: Collection, S: ChartSymbolShape>(domain: Domain, mapping: @escaping (Domain.Element) -> S) -> some View where Domain.Element: Plottable {
        let looks = named(domain.map { ($0, mapping($0) as any ChartSymbolShape) })
        return chart { $0.symbols = looks }
    }
    nonisolated public func chartSymbolScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range) -> some View where Range.VisualValue: ChartSymbolShape {
        chart { $0.symbols = LookSettings(domain: domain._domain, range: range._range.values.map { $0 as any ChartSymbolShape }) }
    }
    nonisolated public func chartSymbolScale<Domain: ScaleDomain>(domain: Domain) -> some View { chart { change(&$0.symbols) { $0.domain = domain._domain } } }
    nonisolated public func chartSymbolScale(range: [any ChartSymbolShape]) -> some View { chart { change(&$0.symbols) { $0.range = range } } }
    @_disfavoredOverload nonisolated public func chartSymbolScale<Range: ScaleRange>(range: Range) -> some View where Range.VisualValue: ChartSymbolShape {
        chart { change(&$0.symbols) { $0.range = range._range.values.map { $0 as any ChartSymbolShape } } }
    }
    nonisolated public func chartSymbolScale<DataValue: Plottable, S: ChartSymbolShape>(mapping: @escaping (DataValue) -> S) -> some View {
        chart { $0.symbols = LookSettings(mapping: { DataValue($0).map { mapping($0) as any ChartSymbolShape } }) }
    }

    nonisolated public func chartLineStyleScale<DataValue: Plottable>(_ mapping: KeyValuePairs<DataValue, StrokeStyle>) -> some View {
        let looks = named(mapping.map { ($0, $1) })
        return chart { $0.lines = looks }
    }
    nonisolated public func chartLineStyleScale<Domain: Collection>(domain: Domain, mapping: @escaping (Domain.Element) -> StrokeStyle) -> some View where Domain.Element: Plottable {
        let looks = named(domain.map { ($0, mapping($0)) })
        return chart { $0.lines = looks }
    }
    nonisolated public func chartLineStyleScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range) -> some View where Range.VisualValue == StrokeStyle {
        chart { $0.lines = LookSettings(domain: domain._domain, range: range._range.values) }
    }
    nonisolated public func chartLineStyleScale<Domain: ScaleDomain>(domain: Domain) -> some View { chart { change(&$0.lines) { $0.domain = domain._domain } } }
    nonisolated public func chartLineStyleScale<Range: ScaleRange>(range: Range) -> some View where Range.VisualValue == StrokeStyle { chart { change(&$0.lines) { $0.range = range._range.values } } }
    nonisolated public func chartLineStyleScale<DataValue: Plottable>(mapping: @escaping (DataValue) -> StrokeStyle) -> some View {
        chart { $0.lines = LookSettings(mapping: { DataValue($0).map(mapping) }) }
    }

    nonisolated public func chartSymbolSizeScale<DataValue: Plottable>(_ mapping: KeyValuePairs<DataValue, CGFloat>) -> some View {
        let looks = named(mapping.map { ($0, $1) })
        return chart { $0.sizes = looks }
    }
    nonisolated public func chartSymbolSizeScale<Domain: Collection>(domain: Domain, mapping: @escaping (Domain.Element) -> CGFloat) -> some View where Domain.Element: Plottable {
        let looks = named(domain.map { ($0, mapping($0)) })
        return chart { $0.sizes = looks }
    }
    nonisolated public func chartSymbolSizeScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View where Range.VisualValue == CGFloat {
        chart { $0.sizes = LookSettings(domain: domain._domain, range: range._range.values, type: type) }
    }
    nonisolated public func chartSymbolSizeScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View { chart { change(&$0.sizes) { ($0.domain, $0.type) = (domain._domain, type ?? $0.type) } } }
    nonisolated public func chartSymbolSizeScale<Range: ScaleRange>(range: Range, type: ScaleType? = nil) -> some View where Range.VisualValue == CGFloat {
        chart { change(&$0.sizes) { ($0.range, $0.type) = (range._range.values, type ?? $0.type) } }
    }
    nonisolated public func chartSymbolSizeScale<DataValue: Plottable>(mapping: @escaping (DataValue) -> CGFloat) -> some View {
        chart { $0.sizes = LookSettings(mapping: { DataValue($0).map(mapping) }) }
    }
    nonisolated public func chartSymbolSizeScale(type: ScaleType? = nil) -> some View { chart { change(&$0.sizes) { $0.type = type ?? $0.type } } }

    // MARK: Axes, legend and plot

    nonisolated public func chartXAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View { let groups = content()._groups(); return chart { $0.xAxis.groups = groups } }
    nonisolated public func chartXAxis(_ visibility: Visibility) -> some View { chart { $0.xAxis.isHidden = visibility == .hidden } }
    nonisolated public func chartYAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View { let groups = content()._groups(); return chart { $0.yAxis.groups = groups } }
    nonisolated public func chartYAxis(_ visibility: Visibility) -> some View { chart { $0.yAxis.isHidden = visibility == .hidden } }
    nonisolated public func chartZAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View { let groups = content()._groups(); return chart { $0.zAxis.groups = groups } }
    nonisolated public func chartZAxis(_ visibility: Visibility) -> some View { chart { $0.zAxis.isHidden = visibility == .hidden } }
    nonisolated public func chartXAxisStyle<Content: View>(@ViewBuilder content: @escaping (ChartAxisContent) -> Content) -> some View { chart { $0.xAxis.style = { AnyView(content($0)) } } }
    nonisolated public func chartYAxisStyle<Content: View>(@ViewBuilder content: @escaping (ChartAxisContent) -> Content) -> some View { chart { $0.yAxis.style = { AnyView(content($0)) } } }

    nonisolated public func chartXAxisLabel<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) -> some View {
        let view = AnyView(content())
        return chart { $0.xAxis.titles.append(.init(view: view, position: position, alignment: alignment, spacing: spacing)) }
    }
    nonisolated public func chartXAxisLabel(_ labelKey: LocalizedStringKey, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chartXAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(labelKey) }
    }
    @_disfavoredOverload nonisolated public func chartXAxisLabel(_ labelResource: LocalizedStringResource, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chartXAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(labelResource) }
    }
    @_disfavoredOverload nonisolated public func chartXAxisLabel<S: StringProtocol>(_ label: S, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chartXAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(label) }
    }
    nonisolated public func chartXAxisLabel(_ label: Text, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chartXAxisLabel(position: position, alignment: alignment, spacing: spacing) { label }
    }
    nonisolated public func chartYAxisLabel<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) -> some View {
        let view = AnyView(content())
        return chart { $0.yAxis.titles.append(.init(view: view, position: position, alignment: alignment, spacing: spacing)) }
    }
    nonisolated public func chartYAxisLabel(_ labelKey: LocalizedStringKey, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chartYAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(labelKey) }
    }
    @_disfavoredOverload nonisolated public func chartYAxisLabel(_ labelResource: LocalizedStringResource, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chartYAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(labelResource) }
    }
    @_disfavoredOverload nonisolated public func chartYAxisLabel<S: StringProtocol>(_ label: S, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chartYAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(label) }
    }
    nonisolated public func chartYAxisLabel(_ label: Text, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chartYAxisLabel(position: position, alignment: alignment, spacing: spacing) { label }
    }
    nonisolated public func chartZAxisLabel(_ labelKey: LocalizedStringKey, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        depthLabel(Text(labelKey), position, alignment, spacing)
    }
    @_disfavoredOverload nonisolated public func chartZAxisLabel(_ labelResource: LocalizedStringResource, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        depthLabel(Text(labelResource), position, alignment, spacing)
    }
    @_disfavoredOverload nonisolated public func chartZAxisLabel<S: StringProtocol>(_ label: S, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        depthLabel(Text(label), position, alignment, spacing)
    }
    nonisolated private func depthLabel(_ text: Text, _ position: AnnotationPosition, _ alignment: Alignment?, _ spacing: CGFloat?) -> some View {
        let view = AnyView(text)
        return chart { $0.zAxis.titles.append(.init(view: view, position: position, alignment: alignment, spacing: spacing)) }
    }

    nonisolated public func chartLegend(_ visibility: Visibility) -> some View { chart { $0.legend.visibility = visibility } }
    nonisolated public func chartLegend(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        chart { $0.legend = .init(visibility: $0.legend.visibility, position: position, alignment: alignment, spacing: spacing) }
    }
    nonisolated public func chartLegend<Content: View>(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) -> some View {
        let view = AnyView(content())
        return chart { $0.legend = .init(visibility: $0.legend.visibility, position: position, alignment: alignment, spacing: spacing, content: view) }
    }
    nonisolated public func chartPlotStyle<Content: View>(@ViewBuilder content: @escaping (ChartPlotContent) -> Content) -> some View { chart { $0.plotStyle = { AnyView(content($0)) } } }

    // MARK: Selection

    nonisolated public func chartXSelection<P: Plottable>(value: Binding<P?>) -> some View { chart { $0.xAxis.select = .init(value: { value.set($0) }) } }
    nonisolated public func chartXSelection<P: Plottable & Comparable>(range: Binding<ClosedRange<P>?>) -> some View { chart { $0.xAxis.select = .init(range: { range.set($0) }) } }
    nonisolated public func chartYSelection<P: Plottable>(value: Binding<P?>) -> some View { chart { $0.yAxis.select = .init(value: { value.set($0) }) } }
    nonisolated public func chartYSelection<P: Plottable & Comparable>(range: Binding<ClosedRange<P>?>) -> some View { chart { $0.yAxis.select = .init(range: { range.set($0) }) } }
    /// In a chart in space, a tap selects the mark that it meets, along each axis that is asked for.
    nonisolated public func chartZSelection<P: Plottable>(value: Binding<P?>) -> some View { chart { $0.zAxis.select = .init(value: { value.set($0) }) } }
    nonisolated public func chartAngleSelection<P: Plottable>(value: Binding<P?>) -> some View { chart { $0.selectAngle = { value.set($0) } } }
    /// Selects by this gesture and not by the usual one. The proxy says what lies where, and selects.
    nonisolated public func chartGesture(_ gesture: @escaping (ChartProxy) -> some Gesture) -> some View { chart { $0.gesture = { view, proxy in AnyView(view.gesture(gesture(proxy))) } } }

    // MARK: Scrolling

    nonisolated public func chartScrollableAxes(_ axes: Axis.Set) -> some View { chart { $0.scrollAxes = axes } }
    nonisolated public func chartXVisibleDomain<P: Plottable & Numeric>(length: P) -> some View { chart { $0.xAxis.visibleLength = length.number } }
    nonisolated public func chartYVisibleDomain<P: Plottable & Numeric>(length: P) -> some View { chart { $0.yAxis.visibleLength = length.number } }
    nonisolated public func chartScrollPosition(x: Binding<some Plottable>) -> some View { let value = x.wrappedValue.datum; return chart { $0.xAxis.position = .init(value: value) { x.set($0); return x.wrappedValue.datum } } }
    nonisolated public func chartScrollPosition(y: Binding<some Plottable>) -> some View { let value = y.wrappedValue.datum; return chart { $0.yAxis.position = .init(value: value) { y.set($0); return y.wrappedValue.datum } } }
    nonisolated public func chartScrollPosition(initialX: some Plottable) -> some View { let value = initialX.datum; return chart { $0.xAxis.initial = value } }
    nonisolated public func chartScrollPosition(initialY: some Plottable) -> some View { let value = initialY.datum; return chart { $0.yAxis.initial = value } }
    nonisolated public func chartScrollTargetBehavior(_ behavior: some ChartScrollTargetBehavior) -> some View { chart { $0.scrollBehavior = behavior } }

    // MARK: Charts in space

    nonisolated public func chart3DCameraProjection(_ projection: Chart3DCameraProjection = .automatic) -> some View { chart { $0.projection = projection } }
    /// The user's finger changes what is bound.
    public func chart3DPose(_ pose: Binding<Chart3DPose>) -> some View { chart { $0.setPose = pose } }
    /// Where it is seen from until the user turns it.
    nonisolated public func chart3DPose(_ pose: Chart3DPose) -> some View { chart { ($0.pose, $0.setPose) = (pose, nil) } }

    // MARK: Beside the chart

    nonisolated public func chartOverlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View {
        overlayPreferenceValue(ProxyKey.self, alignment: alignment) { content($0 ?? ChartProxy(nil)) }
    }
    nonisolated public func chartBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View {
        backgroundPreferenceValue(ProxyKey.self, alignment: alignment) { content($0 ?? ChartProxy(nil)) }
    }
}
/// Looks for values that are named; others are none of the scale's.
private func named<Value: Plottable, Look>(_ looks: [(Value, Look)]) -> LookSettings<Look> {
    let table = Dictionary(looks.map { ($0.datum, $1) }) { first, _ in first }
    return LookSettings(domain: _ScaleDomain(values: .exactly(looks.map(\.0.datum))), mapping: { table[$0] })
}
private func change<Look>(_ looks: inout LookSettings<Look>?, _ change: (inout LookSettings<Look>) -> Void) {
    var settings = looks ?? LookSettings()
    change(&settings)
    looks = settings
}
extension Plottable {
    var number: Double? { switch datum { case .number(let value), .date(let value): value; case .category: nil } }
}
extension Binding {
    fileprivate func set<P: Plottable>(_ datum: _Datum?) where Value == P? {
        let value = datum.flatMap { P($0, nearest: true) }
        if value?.datum != wrappedValue?.datum { wrappedValue = value }
    }
    fileprivate func set<P: Plottable & Comparable>(_ ends: (_Datum, _Datum)?) where Value == ClosedRange<P>? {
        guard let ends, let a = P(ends.0, nearest: true), let b = P(ends.1, nearest: true) else { if wrappedValue != nil { wrappedValue = nil }; return }
        let range = a < b ? a...b : b...a
        if range != wrappedValue { wrappedValue = range }
    }
}
extension Binding where Value: Plottable {
    fileprivate func set(_ datum: _Datum) { if let value = Value(datum, nearest: true), value.datum != wrappedValue.datum { wrappedValue = value } }
}
/// The first chart of a view.
enum ProxyKey: PreferenceKey {
    static var defaultValue: ChartProxy? { nil }
    static func reduce(value: inout ChartProxy?, nextValue: () -> ChartProxy?) {
        guard let next = nextValue() else { return }
        guard value?.contents != nil else { value = next; return }
        // What is around a plot that scrolls says so beside it.
        if value?.container == nil, next.contents == nil { value?.container = next.container }
    }
}
