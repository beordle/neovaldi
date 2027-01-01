import SwiftUI

/// Along which of the dimensions something lies: `z` is there in space only.
enum Direction: CaseIterable {
    case x, y, z
    init(_ axis: Axis) { self = axis == .horizontal ? .x : .y }
    /// Whose rules its scale and its ticks have.
    var axis: Axis { self == .y ? .vertical : .horizontal }
}
extension Mark {
    subscript(direction: Direction) -> Place {
        get { switch direction { case .x: x; case .y: y; case .z: z } }
        set { switch direction { case .x: x = newValue; case .y: y = newValue; case .z: z = newValue } }
    }
}
extension ChartSettings {
    func scale(_ direction: Direction) -> PositionSettings { switch direction { case .x: x; case .y: y; case .z: z } }
    func axis(_ direction: Direction) -> AxisSettings { switch direction { case .x: xAxis; case .y: yAxis; case .z: zAxis } }
}

/// One of the dimensions of the plot, before its length is known.
struct Dimension {
    var scale: PositionScale
    /// Whether it goes by the values that are drawn, so that an axis may make it end at a round one.
    var isAutomatic: Bool
    var isReversed = false
    /// Free at the start and at the end, or the very places where it starts and ends.
    var padding: (start: CGFloat, end: CGFloat)?
    var places: (CGFloat, CGFloat)?
    /// Numbers and dates go up, all else goes down.
    var isUpwards: Bool
    /// The least distance of two values where bars stand, so that they get as much room.
    var gap: Double?
    /// How far marks reach beyond the first and the last value where the plot scrolls, and would cut them: as a share of the gap or in points.
    var reach: (share: CGFloat, points: CGFloat) = (0, 0)
    var ends: (lower: Double, upper: Double)?

    /// Laid out in a plot of some length.
    func fitted(_ length: CGFloat) -> PositionScale {
        var scale = scale
        var (first, last) = places ?? (0, length)
        if places == nil {
            let pad = padding ?? (0, 0)
            (first, last) = (min(pad.start, length / 2), length - min(pad.end, length / 2))
            if padding == nil, isAutomatic, !scale.isCategory, let ends, reach.share > 0 || reach.points > 0 {
                (scale.start, scale.end) = (first, last)
                let half = reach(in: scale)
                let low = scale.position(ends.lower) ?? first, high = scale.position(ends.upper) ?? last
                let (before, after) = (max(half - (min(low, high) - first), 0), max(half - (last - max(low, high)), 0))
                if before + after < length { (first, last) = (first + before * length / (length + before + after), last - after * length / (length + before + after)) }
            }
        }
        if isUpwards, places == nil { (first, last) = (length - first, length - last) }
        (scale.start, scale.end) = (first, last)
        return scale
    }
    /// How far marks reach beyond the first and the last value, in points.
    func reach(in scale: PositionScale) -> CGFloat { max(reach.points, reach.share * (gapLength(scale) ?? 0)) }
    /// The gap in points.
    func gapLength(_ scale: PositionScale) -> CGFloat? {
        guard let gap, let ends, let a = scale.position(ends.lower), let b = scale.position(ends.upper), ends.upper > ends.lower else { return nil }
        return abs(b - a) * CGFloat(gap / (ends.upper - ends.lower))
    }
    /// What each bar of values without a unit has of the length, if all of them had to share it: the first and the last stand at its ends.
    func bandLength(_ scale: PositionScale) -> CGFloat? {
        guard let gap = gapLength(scale), scale.length != 0 else { return nil }
        let length = abs(scale.length)
        return gap * length / (length + gap)
    }
}

/// A chart as its content and what is around it say: which marks there are, and what their values become. Knows no size.
final class ChartModel {
    private(set) var marks: [Mark]
    let layers: [Layer]
    let settings: ChartSettings
    let locale: Locale, calendar: Calendar
    private(set) var x: Dimension?, y: Dimension?, z: Dimension?
    subscript(direction: Direction) -> Dimension? { switch direction { case .x: x; case .y: y; case .z: z } }
    private(set) var colors: LookScale<StyleBox>?, symbols: LookScale<any ChartSymbolShape>?, lines: LookScale<StrokeStyle>?, sizes: LookScale<CGFloat>?
    /// From where to where a mark reaches once those at the same place are stacked, on the axis of its values.
    private(set) var stacked: [(Double, Double)?] = []
    /// Which of the two axes the values of a bar or an area are on.
    private(set) var valueAxes: [Axis?] = []
    /// Where a mark stands beside others: the how manieth of how many.
    private(set) var dodged: [(index: Int, count: Int)?] = []
    /// Whether a bar is round at the smaller and at the larger of its values: where a stack ends, but not where it stands on zero.
    private(set) var rounds: [(low: Bool, high: Bool)] = []
    /// The part of the circle of each sector, from 0 to 1.
    private(set) var turns: [(Double, Double)?] = []
    private(set) var angleTotal = 0.0

    static let palette: [Color] = [.blue, .green, .orange, .purple, .red, .cyan, .yellow]
    static let paletteBoxes = palette.map(StyleBox.init)
    static let symbolShapes: [any ChartSymbolShape] = [.circle, .cross, .triangle, .square, .diamond, .pentagon, .plus, .asterisk].map { (shape: BasicChartSymbolShape) in shape }
    static let lineStyles = [[], [6, 4], [2, 3], [8, 3, 2, 3], [10, 5], [4, 2, 1, 2]].map { StrokeStyle(lineWidth: 2, lineJoin: .round, dash: $0) }
    static let heat = [Color.blue.opacity(0.15), .blue].map(StyleBox.init)
    /// The area of a point that has no other.
    static let symbolArea: CGFloat = 50

    @MainActor convenience init(_ content: some ChartContent, _ settings: ChartSettings = ChartSettings(), locale: Locale = .current, calendar: Calendar = .current) {
        let collector = _MarkCollector()
        content._collect(into: collector)
        self.init(collector.marks, collector.layers, settings, locale, calendar)
    }
    @MainActor convenience init(space content: some Chart3DContent, _ settings: ChartSettings = ChartSettings(), locale: Locale = .current, calendar: Calendar = .current) {
        let collector = _MarkCollector()
        content._collectInSpace(into: collector)
        self.init(collector.marks, collector.layers, settings, locale, calendar)
    }
    private init(_ marks: [Mark], _ layers: [Layer], _ settings: ChartSettings, _ locale: Locale, _ calendar: Calendar) {
        (self.marks, self.layers, self.settings, self.locale, self.calendar) = (marks, layers, settings, locale, calendar)
        arrange()
    }
    /// The marks that others are cut to, on the scales of these.
    private var maskModels: [Int: ChartModel] = [:]
    func maskModel(_ layer: Int) -> ChartModel? {
        if let known = maskModels[layer] { return known }
        guard case .mask(let marks) = layers[layer].effect else { return nil }
        let model = ChartModel(marks, [], settings, locale, calendar)
        maskModels[layer] = model
        return model
    }

    private func arrange() {
        sampleFunctions()
        valueAxes = marks.map(valueAxis)
        dodge()
        stack()
        turn()
        spreadSurfaces()
        (x, z) = (dimension(.x), dimension(.z))
        measureSurfaces()
        y = dimension(.y)
        colors = LookScale(marks.compactMap(\.styleValue), settings.colors, defaults: Self.paletteBoxes, defaultRange: Self.heat)
        symbols = LookScale(marks.compactMap(\.symbolValue), settings.symbols, defaults: Self.symbolShapes, defaultRange: Self.symbolShapes)
        lines = LookScale(marks.compactMap(\.lineValue), settings.lines, defaults: Self.lineStyles, defaultRange: Self.lineStyles)
        sizes = LookScale(marks.compactMap(\.symbolSizeValue), settings.sizes, defaults: [20, 40, 80, 120, 160, 200], defaultRange: [8, 320])
    }

    // MARK: Which way bars go

    /// An app may have numbers and dates stand beside each other like names.
    private func isCategory(_ axis: Axis) -> Bool { (axis == .horizontal ? settings.x : settings.y).type?.kind == .category }
    private func isDiscrete(_ value: Encoded, _ axis: Axis) -> Bool { if case .category = value.datum { true } else { value.interval != nil || isCategory(axis) } }
    private func valueAxis(_ mark: Mark) -> Axis? {
        guard mark.kind == .bar || mark.kind == .area else { return nil }
        switch (mark.x, mark.y) {
        case (.value(let x), .value(let y)):
            let (isAcross, isUp) = (isDiscrete(x, .horizontal), isDiscrete(y, .vertical))
            if isAcross != isUp { return isUp ? .horizontal : .vertical }
            // Two places, and nothing that reaches from one to another.
            if isAcross { return nil }
            if case .date = y.datum, case .number = x.datum { return .horizontal }
            return .vertical
        case (.value(let x), .fixedSpan): return isDiscrete(x, .horizontal) || mark.width.size != .automatic ? nil : .horizontal
        case (.fixedSpan, .value(let y)): return isDiscrete(y, .vertical) || mark.height.size != .automatic ? nil : .vertical
        default: return nil
        }
    }
    /// The axis along which a mark stands beside others.
    private func dodgeAxis(_ index: Int) -> Axis {
        let mark = marks[index]
        if let axis = mark.dodge?.axis { return axis }
        if let axis = valueAxes[index] { return axis == .horizontal ? .vertical : .horizontal }
        if let y = mark.y.first, isDiscrete(y, .vertical), !(mark.x.first.map { isDiscrete($0, .horizontal) } ?? false) { return .vertical }
        return .horizontal
    }
    func dodgesAlong(_ index: Int, _ axis: Axis) -> Bool { dodged[index] != nil && dodgeAxis(index) == axis }

    private func dodge() {
        var places: [_Datum: Int] = [:]
        for mark in marks { if let datum = mark.dodge?.value.datum, places[datum] == nil { places[datum] = places.count } }
        dodged = marks.map { mark in mark.dodge.flatMap { places[$0.value.datum] }.map { ($0, places.count) } }
    }

    // MARK: Stacks

    private struct Pile: Hashable { var base: _Datum?, dodge: _Datum?, isArea: Bool, layers: [Int], method: MarkStackingMethod, axis: Axis }
    private func stack() {
        stacked = Array(repeating: nil, count: marks.count)
        rounds = Array(repeating: (true, true), count: marks.count)
        var ends: [Pile: (Double, Double)] = [:], piles: [Pile?] = Array(repeating: nil, count: marks.count)
        for (index, mark) in marks.enumerated() {
            guard let axis = valueAxes[index], let value = (axis == .horizontal ? mark.x : mark.y).first, case .number(let number) = value.datum, number.isFinite else {
                // A bar of dates reaches from the start of the scale, as there is no zero.
                continue
            }
            guard mark.stacking != .unstacked else {
                (stacked[index], rounds[index]) = ((0, number), (number < 0, number > 0))
                continue
            }
            let pile = Pile(base: (axis == .horizontal ? mark.y : mark.x).first?.datum, dodge: mark.dodge?.value.datum, isArea: mark.kind == .area, layers: mark.layers, method: mark.stacking, axis: axis)
            piles[index] = pile
            var (below, above) = ends[pile] ?? (0, 0)
            if number < 0 { stacked[index] = (below, below + number); below += number } else { stacked[index] = (above, above + number); above += number }
            ends[pile] = (below, above)
        }
        for (index, pile) in piles.enumerated() {
            guard let pile, let (low, high) = stacked[index], let (below, above) = ends[pile] else { continue }
            let isCentered = pile.method == .center
            rounds[index] = (min(low, high) == below && (isCentered || below < 0), max(low, high) == above && (isCentered || above > 0))
            guard pile.method != .standard else { continue }
            if isCentered {
                let middle = (below + above) / 2
                stacked[index] = (low - middle, high - middle)
            } else {
                let total = above - below
                stacked[index] = total > 0 ? (low / total, high / total) : (0, 0)
            }
        }
    }
    private func turn() {
        turns = Array(repeating: nil, count: marks.count)
        var at = 0.0, most = 0.0, spans: [(Int, Double, Double)] = []
        for (index, mark) in marks.enumerated() where mark.kind == .sector {
            guard let angle = mark.angle, case .number(let value) = angle.datum, value.isFinite else { continue }
            if let interval = angle.interval, case .number(let end) = interval.end, end.isFinite {
                spans.append((index, value, end))
                most = max(most, value, end)
            } else if value > 0 {
                spans.append((index, at, at + value))
                at += value
                most = max(most, at)
            }
        }
        angleTotal = most
        guard most > 0 else { return }
        for (index, start, end) in spans { turns[index] = (min(start, end) / most, max(start, end) / most) }
    }

    // MARK: Functions

    /// Puts points in the place of a function.
    private func sampleFunctions() {
        guard marks.contains(where: { $0.function != nil }) else { return }
        // Those that say nothing of where they are defined are drawn over all of the scale.
        var domain = 0.0...1.0
        func numbers(_ mark: Mark) -> [Double] { [mark.x.first, mark.x.second].compactMap { if case .number(let value)? = $0?.datum, value.isFinite { value } else { nil } } }
        let others = marks.flatMap { mark in mark.function.map { function in if case .point = function.values { [] } else { function.domain.map { [$0.lowerBound, $0.upperBound] } ?? [] } } ?? numbers(mark) }
        if let low = others.min(), let high = others.max(), low < high { domain = low...high }
        if case .exactly(let ends)? = settings.x.domain?.values {
            let ends = ends.compactMap { if case .number(let value) = $0, value.isFinite { value } else { nil } }
            if let low = ends.min(), let high = ends.max(), low < high { domain = low...high }
        }
        var sampled: [Mark] = []
        for (index, mark) in marks.enumerated() {
            guard let function = mark.function else { sampled.append(mark); continue }
            let range = function.domain ?? domain, count = 256
            for step in 0...count {
                let at = range.lowerBound + (range.upperBound - range.lowerBound) * Double(step) / Double(count)
                var point = mark
                point.function = nil
                // What stands at it stands at its middle.
                if step != count / 2 { point.notes = [] }
                point.series = mark.series ?? Encoded(.string(""), "function \(index)")
                switch function.values {
                case .y(let value):
                    (point.x, point.y) = (.value(Encoded(function.labels[0], at)), .value(Encoded(function.labels[1], value(at))))
                    if mark.kind == .area { point.y = .span(Encoded(function.labels[1], 0.0), Encoded(function.labels[1], value(at))) }
                case .span(let values):
                    let (low, high) = values(at)
                    (point.x, point.y) = (.value(Encoded(function.labels[0], at)), .span(Encoded(function.labels[1], low), Encoded(function.labels[2], high)))
                case .point(let values):
                    let (x, y) = values(at)
                    (point.x, point.y) = (.value(Encoded(function.labels[0], x)), .value(Encoded(function.labels[1], y)))
                }
                sampled.append(point)
            }
        }
        marks = sampled
    }

    // MARK: Surfaces

    /// A surface is there for all values that the scales have; where nothing else says which these are, on both sides of zero.
    private func spreadSurfaces() {
        guard marks.contains(where: { $0.kind == .surface }) else { return }
        for direction in [Direction.x, .z] where !marks.contains(where: { $0[direction].first != nil }) {
            if case .exactly(let values)? = settings.scale(direction).domain?.values, !values.isEmpty { continue }
            for index in marks.indices {
                guard let labels = marks[index].surface?.labels else { continue }
                let label = direction == .x ? labels.x : labels.z
                marks[index][direction] = .span(Encoded(label, -1.0), Encoded(label, 1.0))
            }
        }
    }
    /// Finds out how high and low the surfaces are.
    private func measureSurfaces() {
        guard marks.contains(where: { $0.kind == .surface }), let across = plan(.x, length: 300), let along = plan(.z, length: 300) else { return }
        for index in marks.indices {
            guard let surface = marks[index].surface else { continue }
            let heights = SurfaceGrid(surface, x: across.dimension.inSpace, z: along.dimension.inSpace, cells: 48).heights.lazy.filter(\.isFinite)
            guard let low = heights.min(), let high = heights.max() else { continue }
            marks[index].y = .span(Encoded(surface.labels.y, low), Encoded(surface.labels.y, high))
        }
    }

    // MARK: Scales

    private func dimension(_ direction: Direction) -> Dimension? {
        let settings = settings.scale(direction), axis = direction.axis
        func place(_ mark: Mark) -> Mark.Place { mark[direction] }
        let groups = self.settings.axis(direction).groups ?? []
        var explicit: [_Datum]?, isReversed = false, includesZero: Bool?
        switch settings.domain?.values {
        case .exactly(let values)? where !values.isEmpty: explicit = values
        case .automatic(let zero, let reversed)?: (includesZero, isReversed) = (zero, reversed)
        default: break
        }
        let first = marks.lazy.compactMap { place($0).first }.first
        guard let sample = first?.datum ?? explicit?.first else { return nil }
        let kind: ScaleType.Kind = switch (settings.type?.kind, sample) {
        case (_, .category), (.category?, _): .category
        case (_, .date): .date
        case (.date?, _), (nil, _): .linear
        case (let kind?, _): kind
        }
        var scale = PositionScale(kind)
        scale.calendar = first?.interval?.calendar ?? calendar
        scale.isKey = first?.isKey ?? false
        var dimension = Dimension(scale: scale, isAutomatic: explicit == nil, isReversed: isReversed, padding: settings.range?.padding, isUpwards: axis == .vertical && kind != .category)
        if let values = settings.range?.values, values.count > 1 { dimension.places = (values[0], values[values.count - 1]) }

        if kind == .category {
            var names: [_Datum] = [], known: Set<_Datum> = []
            func add(_ datum: _Datum) {
                switch datum { case .number(let value), .date(let value): guard value.isFinite else { return }; case .category: break }
                if known.insert(datum).inserted { names.append(datum) }
            }
            if let explicit { explicit.forEach(add) } else {
                for mark in marks { [place(mark).first, place(mark).second].forEach { if let value = $0 { add(value.datum) } } }
                for group in groups { if case .values(let values) = group.values.kind { values.forEach(add) } }
                if let change = settings.domain?.change {
                    var data = names
                    change(&data)
                    (names, known) = ([], [])
                    data.forEach(add)
                }
                if isReversed { names.reverse() }
            }
            dimension.scale.categories = names
            dimension.scale.unit = first?.interval?.unit.map { Ticks.Unit(component: $0) }
            return dimension
        }

        func number(_ datum: _Datum) -> Double? {
            switch datum {
            case .number(let value) where kind != .date: value.isFinite && !(kind == .log && value <= 0) ? value : nil
            case .date(let value) where kind == .date: value.isFinite ? value : nil
            default: nil
            }
        }
        var low = Double.infinity, high = -Double.infinity, isWhole = true, bases: [Double] = []
        func add(_ value: Double?) { if let value { (low, high) = (min(low, value), max(high, value)) } }
        for (index, mark) in marks.enumerated() {
            if let first = place(mark).first { isWhole = isWhole && first.isWhole }
            if valueAxes[index] == axis, let (from, to) = stacked[index] {
                // Where a bar stands is seen as well, unless the scale has no zero.
                add(number(.number(from)))
                add(number(.number(to)))
                if mark.stacking == .normalized || mark.stacking == .center { isWhole = false }
                continue
            }
            for value in [place(mark).first, place(mark).second] {
                guard let value else { continue }
                add(number(value.datum))
                if let interval = value.interval { add(number(interval.end)) }
            }
            // Bars get as much room as lies between the two that are the closest.
            guard mark.kind == .bar || mark.kind == .rectangle, case .value(let value) = place(mark) else { continue }
            let size = axis == .horizontal ? mark.width : mark.height
            if value.interval == nil {
                if let base = number(value.datum) { bases.append(base) }
                guard self.settings.scrollAxes.contains(axis == .horizontal ? .horizontal : .vertical) else { continue }
                switch size.size {
                case .fixed(let points): dimension.reach.points = max(dimension.reach.points, points / 2)
                case .automatic, .inset: dimension.reach.share = max(dimension.reach.share, 0.4)
                case .ratio(let ratio): dimension.reach.share = max(dimension.reach.share, ratio / 2)
                }
            }
        }
        dimension.scale.isWhole = isWhole && first != nil && kind != .date
        if low <= high { dimension.ends = (low, high) }
        if bases.count > 1 {
            bases.sort()
            dimension.gap = zip(bases, bases.dropFirst()).lazy.map { $1 - $0 }.filter { $0 > 1e-9 }.min()
        }
        if let explicit {
            let ends = explicit.compactMap(number)
            guard let first = ends.first, let last = ends.last else { return dimension }
            (dimension.scale.lower, dimension.scale.upper) = first == last && ends.count == 1 ? widened(first, first, kind) : (first, last)
            return dimension
        }
        let hasZero = kind != .date && kind != .log && (includesZero ?? true)
        if hasZero { add(0) }
        if let change = settings.domain?.change {
            var data: [_Datum] = low <= high ? [low, high].map { kind == .date ? .date($0) : .number($0) } : []
            change(&data)
            (low, high) = (.infinity, -.infinity)
            data.forEach { add(number($0)) }
        }
        for group in groups { if case .values(let values) = group.values.kind { values.forEach { add(number($0)) } } }
        if low > high { (low, high) = kind == .log ? (1, 10) : (0, 1) }
        (dimension.scale.lower, dimension.scale.upper) = low == high && kind != .date ? hasZero && low == 0 ? (0, 1) : widened(low, high, kind) : (low, high)
        return dimension
    }
    /// Some room around the only value.
    private func widened(_ low: Double, _ high: Double, _ kind: ScaleType.Kind) -> (Double, Double) {
        if kind == .log { return (low / 10, high * 10) }
        let room = kind == .date ? 43200 : max(abs(low) * 0.1, low == 0 ? 1 : 0)
        return (low - room, high + room)
    }
}
