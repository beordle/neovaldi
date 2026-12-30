import SwiftUI

/// The part of a chart that scrolls between the axes that do not.
struct Scrolling<Content: View>: View {
    let model: ChartModel
    let axes: Axis.Set, times: CGSize
    let x: PlannedAxis?, y: PlannedAxis?
    let room: ChartRoom
    /// Of the axes it is given what is near to what is seen.
    @ViewBuilder let content: (ChartRoom, PlannedAxis?, PlannedAxis?) -> Content
    @State private var position: ScrollPosition?
    /// How many lengths of what is seen it was scrolled on, in whole ones.
    @State private var pages: Pages?
    private struct Pages: Equatable {
        var x: Int, y: Int
        init(_ offset: CGPoint, _ seen: CGSize) {
            func page(_ offset: CGFloat, _ length: CGFloat) -> Int { length > 0 && offset.isFinite ? Int((min(max(offset, 0), Scrolling<EmptyView>.longest) / max(length, 1)).rounded(.down)) : 0 }
            (x, y) = (page(offset.x, seen.width), page(offset.y, seen.height))
        }
        /// One more before and after, so that what comes into sight is there.
        static func around(_ page: Int, _ length: CGFloat) -> ClosedRange<CGFloat> { CGFloat(page - 1) * length...CGFloat(page + 2) * length }
    }
    /// The last values that were told or heard.
    @State private var known = Known()
    private final class Known { var x: _Datum?, y: _Datum?, first: CGPoint?, proxy = ChartProxy(nil) }

    var body: some View {
        GeometryReader(waitsForLayout: true) { space in
            let settings = model.settings, thick = room.thick
            // The axes that scroll along lie beside the plot in what scrolls.
            let seen = CGSize(width: space.size.width - (axes.contains(.vertical) ? thick.leading + thick.trailing : 0), height: space.size.height - (axes.contains(.horizontal) ? thick.top + thick.bottom : 0))
            let whole = CGSize(width: seen.width * times.width, height: seen.height * times.height)
            let geometry = PlotGeometry(model, whole, x: x?.dimension, y: y?.dimension), inner = ChartRoom(pixel: room.pixel)
            // Only where it begins: from then on what changes the position is told to it.
            let first = known.first ?? CGPoint(x: Self.place(settings.xAxis.position?.value ?? settings.xAxis.initial, geometry.x, x?.dimension) ?? 0, y: Self.place(settings.yAxis.position?.value ?? settings.yAxis.initial, geometry.y, y?.dimension) ?? 0)
            let _ = known.first = first
            let start = ScrollPosition(x: first.x, y: first.y), pages = pages ?? Pages(first, seen)
            ScrollView(axes, showsIndicators: false) {
                ChartLayout(model: model, x: x, y: y, room: inner, around: room) {
                    content(inner, axes.contains(.horizontal) ? x?.seen(Pages.around(pages.x, seen.width), whole.width) : x, axes.contains(.vertical) ? y?.seen(Pages.around(pages.y, seen.height), whole.height) : y)
                }
                    .frame(width: whole.width + space.size.width - seen.width, height: whole.height + space.size.height - seen.height)
            }
            .scrollPosition(Binding { position ?? start } set: { position = $0 })
            .scrollTargetBehavior(ChartBehavior(base: settings.scrollBehavior, proxy: { [known] in known.proxy }, geometry: geometry))
            .onScrollGeometryChange(for: CGPoint.self) { $0.contentOffset } action: { _, offset in
                if axes.contains(.horizontal), let position = settings.xAxis.position, let value = Self.value(offset.x, geometry.x) { known.x = position.set(value) }
                if axes.contains(.vertical), let position = settings.yAxis.position, let value = Self.value(offset.y, geometry.y) { known.y = position.set(value) }
            }
            .onScrollGeometryChange(for: Pages.self) { Pages($0.contentOffset, seen) } action: { self.pages = $1 }
            .onChange(of: settings.xAxis.position?.value) { go(to: $1, geometry.x, x?.dimension, &known.x) { position = ScrollPosition(x: $0) } }
            .onChange(of: settings.yAxis.position?.value) { go(to: $1, geometry.y, y?.dimension, &known.y) { position = ScrollPosition(y: $0) } }
            .overlayPreferenceValue(ProxyKey.self) { proxy in
                let _ = known.proxy = proxy ?? ChartProxy(nil)
                EmptyView()
            }
            // What is seen of the plot.
            Color.clear.frame(width: seen.width, height: seen.height).anchorPreference(key: ProxyKey.self, value: .bounds) { ChartProxy(nil, container: $0) }
                .offset(x: axes.contains(.vertical) ? thick.leading : 0, y: axes.contains(.horizontal) ? thick.top : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
    /// Where the app wants it, unless that is where the user has brought it.
    private func go(to value: _Datum?, _ scale: PositionScale?, _ dimension: Dimension?, _ known: inout _Datum?, _ go: (CGFloat) -> Void) {
        guard let value, let scale, let place = Self.place(value, scale, dimension) else { return }
        if let last = known, let there = Self.place(last, scale, dimension), abs(there - place) < 1 { return }
        known = value
        go(place)
    }
    /// How far to scroll so that a value is the first that is seen.
    static func place(_ value: _Datum?, _ scale: PositionScale?, _ dimension: Dimension?) -> CGFloat? {
        guard let value, let scale else { return nil }
        if scale.isCategory { return scale.band(value)?.0 }
        guard let place = scale.center(value) else { return nil }
        // The first of all bars begins before its value, and it is seen whole.
        if let dimension, let ends = dimension.ends, let first = [ends.lower, ends.upper].compactMap(scale.position).min(), abs(place - first) < 0.5 { return max(place - dimension.reach(in: scale), 0) }
        return place
    }
    static func value(_ offset: CGFloat, _ scale: PositionScale?) -> _Datum? { scale?.datum(at: max(offset, 0) + 0.01) }
}
extension Scrolling where Content == EmptyView {
    /// There is an end to what can be drawn: further away the engine knows a place only to a point.
    static var longest: CGFloat { 1e7 }
    /// How many times longer than what is seen all of it is.
    static func times(_ dimension: Dimension?, _ settings: ChartSettings.AxisSettings, _ length: CGFloat) -> CGFloat {
        guard let dimension else { return 1 }
        let scale = dimension.scale, all = scale.isCategory ? Double(scale.categories.count) : abs(scale.upper - scale.lower)
        // Names get as much room as they need to be read, if nobody says how many are to be seen.
        guard let seen = settings.visibleLength, seen > 0 else { return scale.isCategory ? max(CGFloat(all) * 44 / length, 1) : 1 }
        let times = all / seen
        return times.isFinite ? min(max(CGFloat(times), 1), max(longest / max(length, 1), 1)) : 1
    }
}

// MARK: Where scrolling comes to rest

@dynamicMemberLookup public struct ChartScrollTargetBehaviorContext {
    let base: ScrollTargetBehaviorContext
    public let chartProxy: ChartProxy
    let geometry: PlotGeometry
    public subscript<T>(dynamicMember keyPath: KeyPath<ScrollTargetBehaviorContext, T>) -> T { base[keyPath: keyPath] }
}
public protocol ChartScrollTargetBehavior: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: ChartScrollTargetBehaviorContext)
}
extension ChartScrollTargetBehavior {
    /// Outside of a chart there are no values to stop at.
    public func updateTarget(_ target: inout ScrollTarget, context: ScrollTargetBehaviorContext) {}
}
/// Tells a chart's behavior of the chart.
struct ChartBehavior: ScrollTargetBehavior {
    let base: (any ChartScrollTargetBehavior)?
    let proxy: () -> ChartProxy
    nonisolated(unsafe) let geometry: PlotGeometry
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        base?.updateTarget(&target, context: ChartScrollTargetBehaviorContext(base: context, chartProxy: proxy(), geometry: geometry))
    }
}
/// Which values a longer scroll stops at.
public struct MajorValueAlignment<Value: Plottable> {
    let stops: ValueStops
    /// A whole length of what is seen on.
    public static var page: MajorValueAlignment<Value> { Self(stops: .page) }
    public static func unit(_ unit: Value) -> MajorValueAlignment<Value> where Value: Numeric { Self(stops: .unit(unit.number ?? 0)) }
    public static func matching(_ components: DateComponents) -> MajorValueAlignment<Value> where Value == Date { Self(stops: .matching(components)) }
}
/// Whether one scroll goes further than one step of the longer ones.
public struct ValueAlignedLimitBehavior: Hashable, Sendable {
    enum Way { case automatic, always, never }
    let way: Way
    public static var automatic: Self { Self(way: .automatic) }
    public static var always: Self { Self(way: .always) }
    public static var never: Self { Self(way: .never) }
}
enum ValueStops {
    case page, unit(Double), matching(DateComponents)
    /// The place that is the nearest to where it would stop.
    func nearest(_ offset: CGFloat, _ scale: PositionScale) -> CGFloat {
        switch self {
        case .page: return offset
        case .unit(let unit):
            guard unit > 0 else { return offset }
            if scale.isCategory { return ((offset / scale.step1) / CGFloat(unit)).rounded() * CGFloat(unit) * scale.step1 }
            guard case .number(let value)? = scale.datum(at: offset) else { return offset }
            return scale.position((value / unit).rounded() * unit) ?? offset
        case .matching(let components):
            guard case .date(let time)? = scale.datum(at: offset) else { return offset }
            let date = Date(timeIntervalSinceReferenceDate: time), calendar = components.calendar ?? scale.calendar
            let next = calendar.nextDate(after: date, matching: components, matchingPolicy: .nextTime), last = calendar.nextDate(after: date.addingTimeInterval(0.001), matching: components, matchingPolicy: .nextTime, direction: .backward)
            let places = [last, next].compactMap { $0.flatMap { scale.position($0.timeIntervalSinceReferenceDate) } }
            return places.min { abs($0 - offset) < abs($1 - offset) } ?? offset
        }
    }
}
public struct ValueAlignedChartScrollTargetBehavior: ChartScrollTargetBehavior {
    struct Along { var stops: ValueStops, major: ValueStops? }
    let x: Along, y: Along, limit: ValueAlignedLimitBehavior

    nonisolated public init(matching components: DateComponents, majorAlignment: MajorValueAlignment<Date>? = nil, limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        self.init(xMatching: components, yMatching: components, xMajorAlignment: majorAlignment, yMajorAlignment: majorAlignment, limitBehavior: limitBehavior)
    }
    nonisolated public init<T: Plottable & Numeric>(unit: T, majorAlignment: MajorValueAlignment<T>? = nil, limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        self.init(xUnit: unit, yUnit: unit, xMajorAlignment: majorAlignment, yMajorAlignment: majorAlignment, limitBehavior: limitBehavior)
    }
    nonisolated public init(xMatching xComponents: DateComponents, yMatching yComponents: DateComponents, xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil, limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        (x, y, limit) = (Along(stops: .matching(xComponents), major: xMajorAlignment?.stops), Along(stops: .matching(yComponents), major: yMajorAlignment?.stops), limitBehavior)
    }
    nonisolated public init<Y: Plottable & Numeric>(xMatching xComponents: DateComponents, yUnit: Y, xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil, limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        (x, y, limit) = (Along(stops: .matching(xComponents), major: xMajorAlignment?.stops), Along(stops: .unit(yUnit.number ?? 0), major: yMajorAlignment?.stops), limitBehavior)
    }
    nonisolated public init<X: Plottable & Numeric>(xUnit: X, yMatching yComponents: DateComponents, xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil, limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        (x, y, limit) = (Along(stops: .unit(xUnit.number ?? 0), major: xMajorAlignment?.stops), Along(stops: .matching(yComponents), major: yMajorAlignment?.stops), limitBehavior)
    }
    nonisolated public init<X: Plottable & Numeric, Y: Plottable & Numeric>(xUnit: X, yUnit: Y, xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil, limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        (x, y, limit) = (Along(stops: .unit(xUnit.number ?? 0), major: xMajorAlignment?.stops), Along(stops: .unit(yUnit.number ?? 0), major: yMajorAlignment?.stops), limitBehavior)
    }

    public func updateTarget(_ target: inout ScrollTarget, context: ChartScrollTargetBehaviorContext) {
        let start = context.originalTarget.rect.origin, page = context.containerSize
        let isLimited = switch limit.way { case .always: true; case .never: false; case .automatic: context.horizontalSizeClass == .compact }
        if context.axes.contains(.horizontal), let scale = context.geometry.x { target.rect.origin.x = Self.stop(target.rect.minX, from: start.x, page.width, scale, x, isLimited) }
        if context.axes.contains(.vertical), let scale = context.geometry.y { target.rect.origin.y = Self.stop(target.rect.minY, from: start.y, page.height, scale, y, isLimited) }
    }
    static func stop(_ offset: CGFloat, from start: CGFloat, _ page: CGFloat, _ scale: PositionScale, _ along: Along, _ isLimited: Bool) -> CGFloat {
        guard page > 0 else { return offset }
        let way = isLimited ? min(max(offset - start, -page), page) : offset - start, most = max(abs(scale.length) - page, 0)
        // A short way goes to the next of the values, a long one to the next of the larger steps.
        guard abs(way) >= page / 2 else { return min(max(along.stops.nearest(start + way, scale), 0), most) }
        let far = switch along.major ?? .page { case .page: along.stops.nearest(start + (way / page).rounded() * page, scale); case let major: major.nearest(start + way, scale) }
        return min(max(far, 0), most)
    }
}
extension ChartScrollTargetBehavior where Self == ValueAlignedChartScrollTargetBehavior {
    public static func valueAligned(matching components: DateComponents, majorAlignment: MajorValueAlignment<Date>? = nil, limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        .init(matching: components, majorAlignment: majorAlignment, limitBehavior: limitBehavior)
    }
    public static func valueAligned<P: Plottable & Numeric>(unit: P, majorAlignment: MajorValueAlignment<P>? = nil, limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        .init(unit: unit, majorAlignment: majorAlignment, limitBehavior: limitBehavior)
    }
    public static func valueAligned(xMatching xComponents: DateComponents, yMatching yComponents: DateComponents, xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                                    limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        .init(xMatching: xComponents, yMatching: yComponents, xMajorAlignment: xMajorAlignment, yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }
    public static func valueAligned<Y: Plottable & Numeric>(xMatching xComponents: DateComponents, yUnit: Y, xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                                            limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        .init(xMatching: xComponents, yUnit: yUnit, xMajorAlignment: xMajorAlignment, yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }
    public static func valueAligned<X: Plottable & Numeric>(xUnit: X, yMatching yComponents: DateComponents, xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                                                            limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        .init(xUnit: xUnit, yMatching: yComponents, xMajorAlignment: xMajorAlignment, yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }
    public static func valueAligned<X: Plottable & Numeric, Y: Plottable & Numeric>(xUnit: X, yUnit: Y, xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                                                                    limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        .init(xUnit: xUnit, yUnit: yUnit, xMajorAlignment: xMajorAlignment, yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }
}
