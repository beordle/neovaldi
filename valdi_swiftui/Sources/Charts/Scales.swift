import SwiftUI

/// Where the values of one dimension lie in the plot.
struct PositionScale {
    var kind: ScaleType.Kind
    /// Of numbers and dates, in seconds. `lower` is where the scale starts, also if it is the larger one.
    var lower = 0.0, upper = 1.0
    var categories: [_Datum] = [] { didSet { index = Dictionary(categories.enumerated().map { ($1, $0) }) { first, _ in first } } }
    private(set) var index: [_Datum: Int] = [:]
    /// Where it starts and ends in the plot. Upwards, the start is the larger one.
    var start: CGFloat = 0, end: CGFloat = 0
    /// Nothing lies between two neighbors.
    var isWhole = false
    var calendar = Calendar.current
    /// Its categories are keys that the app may have translations of.
    var isKey = false
    /// How numbers of it are written and dates told apart, by the steps of its axis.
    var step: Double?, unit: Ticks.Unit?

    init(_ kind: ScaleType.Kind) { self.kind = kind }
    var isCategory: Bool { kind == .category }
    var isDate: Bool { kind == .date }
    /// Its steps are of very different sizes.
    var isLogarithmic: Bool { switch kind { case .log, .symmetricLog: true; default: false } }
    var length: CGFloat { end - start }

    func position(_ value: Double) -> CGFloat? {
        guard !isCategory else { return nil }
        let (low, high, value) = (kind.warp(lower), kind.warp(upper), kind.warp(value))
        guard low.isFinite, high.isFinite, value.isFinite else { return nil }
        // All in the middle, where there is but one value.
        let part = high == low ? 0.5 : (value - low) / (high - low), place = start + CGFloat(part) * length
        return place.isFinite && abs(place) < 1e8 ? place : nil
    }
    /// The width of what one category has.
    var step1: CGFloat { categories.isEmpty ? 0 : length / CGFloat(categories.count) }
    func band(_ category: _Datum) -> (CGFloat, CGFloat)? { index[category].map { (start + CGFloat($0) * step1, start + CGFloat($0 + 1) * step1) } }

    /// Where a value lies: the middle of a category.
    func center(_ datum: _Datum) -> CGFloat? {
        if isCategory { return band(datum).map { ($0.0 + $0.1) / 2 } }
        return switch datum {
        case .number(let value): isDate ? nil : position(value)
        case .date(let time): isDate ? position(time) : nil
        case .category: nil
        }
    }
    /// From where to where a value reaches; nil in the second place for one that is a point.
    func extent(_ value: Encoded) -> (CGFloat, CGFloat?)? {
        if isCategory { return band(value.datum).map { ($0.0, $0.1) } }
        guard let first = center(value.datum) else { return nil }
        guard let interval = value.interval else { return (first, nil) }
        return center(interval.end).map { (first, $0) }
    }
    func center(_ value: Encoded) -> CGFloat? { extent(value).map { $1 == nil ? $0 : ($0 + $1!) / 2 } }

    /// The value at a place.
    func datum(at place: CGFloat) -> _Datum? {
        guard length != 0, place.isFinite else { return nil }
        let part = Double((place - start) / length)
        if isCategory {
            let at = (part * Double(categories.count)).rounded(.down)
            return at >= 0 && at < Double(categories.count) ? categories[Int(at)] : nil
        }
        let (low, high) = (kind.warp(lower), kind.warp(upper)), value = kind.unwarp(low + part * (high - low))
        return value.isFinite ? isDate ? .date(value) : .number(value) : nil
    }
    var domain: [_Datum] { isCategory ? categories : isDate ? [.date(lower), .date(upper)] : [.number(lower), .number(upper)] }
    /// Whether it lies between the ends.
    func contains(_ value: Double) -> Bool { value >= min(lower, upper) - abs(upper - lower) * 1e-6 && value <= max(lower, upper) + abs(upper - lower) * 1e-6 }
}

/// How values become looks: of a list, one for each category; or in between, along numbers.
struct LookScale<Look> {
    var categories: [_Datum] = []
    var index: [_Datum: Int] = [:]
    var looks: [Look] = []
    var isContinuous = false
    var kind = ScaleType.Kind.linear, lower = 0.0, upper = 1.0
    var isKey = false
    var label: PlotLabel?

    /// How far along the scale a number lies.
    func part(_ datum: _Datum) -> Double? {
        let value: Double
        switch datum { case .number(let number): value = number; case .date(let time): value = time; case .category: return nil }
        let (low, high, at) = (kind.warp(lower), kind.warp(upper), kind.warp(value))
        guard at.isFinite, low.isFinite, high.isFinite else { return nil }
        return high == low ? 1 : min(max((at - low) / (high - low), 0), 1)
    }
    func look(_ datum: _Datum) -> Look? {
        guard !looks.isEmpty, let index = index[datum] else { return nil }
        return looks[index % looks.count]
    }
}
extension LookScale {
    /// From what the marks say and what the app says. `defaults` go around again after the last.
    init?(_ values: [Encoded], _ settings: LookSettings<Look>?, defaults: [Look], defaultRange: [Look]) {
        guard !values.isEmpty || settings?.domain != nil else { return nil }
        label = values.first?.label
        isKey = values.first?.isKey ?? false
        if let mapping = settings?.mapping {
            var explicit: [_Datum] = []
            if case .exactly(let domain)? = settings?.domain?.values { explicit = domain }
            fill(explicit, values)
            // A value without a look of its own gets one of the usual.
            var next = 0
            looks = categories.map { datum in mapping(datum) ?? { defer { next += 1 }; return defaults[next % defaults.count] }() }
            return
        }
        var isCategory = settings?.type?.kind == .category, explicit: [_Datum]?
        if case .exactly(let domain)? = settings?.domain?.values { explicit = domain }
        let first = values.first?.datum ?? explicit?.first
        if case .category? = first { isCategory = true }
        // Several numbers that are named are all there are.
        if let explicit, explicit.count > 2 || (settings?.range?.count ?? 2) != 2, settings?.type == nil, let count = settings?.range?.count, count == explicit.count { isCategory = true }
        if isCategory {
            fill(explicit ?? [], values)
            if explicit == nil, let change = settings?.domain?.change {
                change(&categories)
                index = Dictionary(categories.enumerated().map { ($1, $0) }) { first, _ in first }
            }
            if case .automatic(_, true)? = settings?.domain?.values { categories.reverse(); index = Dictionary(categories.enumerated().map { ($1, $0) }) { first, _ in first } }
            looks = settings?.range.flatMap { $0.isEmpty ? nil : $0 } ?? defaults
            return
        }
        isContinuous = true
        kind = settings?.type?.kind ?? .linear
        looks = settings?.range.flatMap { $0.isEmpty ? nil : $0 } ?? defaultRange
        var isDate = false
        if case .date? = first { isDate = true }
        func number(_ datum: _Datum) -> Double? { switch datum { case .number(let value), .date(let value): value.isFinite ? value : nil; case .category: nil } }
        if let explicit = explicit?.compactMap(number), let first = explicit.first { (lower, upper) = (first, explicit.last!); return }
        var all = values.flatMap { [number($0.datum), $0.interval.flatMap { number($0.end) }].compactMap { $0 } }
        var includesZero = !isDate && kind != .log, isReversed = false
        if case .automatic(let zero, let reversed)? = settings?.domain?.values { (includesZero, isReversed) = (zero ?? includesZero, reversed) }
        if includesZero { all.append(0) }
        if var ends = all.min().map({ [$0, all.max()!] }) {
            if let change = settings?.domain?.change {
                var data = ends.map { isDate ? _Datum.date($0) : .number($0) }
                change(&data)
                let changed = data.compactMap(number)
                if let low = changed.min() { ends = [low, changed.max()!] }
            }
            // An app reads the ends of it in the legend.
            if settings?.domain?.change == nil, !isDate, kind != .log {
                let round = Ticks.multiples(of: Ticks.step(ends[1] - ends[0], desired: 5), from: ends[0], to: ends[1], roundLower: true, roundUpper: true)
                if let first = round.first, let last = round.last { ends = [first, last] }
            }
            (lower, upper) = isReversed ? (ends[1], ends[0]) : (ends[0], ends[1])
        }
    }
    private mutating func fill(_ explicit: [_Datum], _ values: [Encoded]) {
        for datum in explicit.isEmpty ? values.map(\.datum) : explicit where index[datum] == nil {
            index[datum] = categories.count
            categories.append(datum)
        }
    }
}
extension LookScale where Look == CGFloat {
    func number(_ datum: _Datum) -> CGFloat? {
        guard isContinuous else { return look(datum) }
        guard let part = part(datum), let first = looks.first, let last = looks.last else { return nil }
        return first + (last - first) * CGFloat(part)
    }
}
