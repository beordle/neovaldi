import SwiftUI

/// Where the marks of a chart lie in a plot of some size.
struct PlotGeometry {
    enum Form {
        case rect(CGRect), point(CGPoint), rule(CGPoint, CGPoint), sector(Sector)
        /// A point of a line, and the two edges of an area.
        case line(CGPoint), area(CGPoint, CGPoint)
        /// The box that an annotation goes by.
        var box: CGRect {
            switch self {
            case .rect(let rect): rect
            case .point(let point), .line(let point): CGRect(origin: point, size: .zero)
            case .rule(let a, let b), .area(let a, let b): CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            case .sector(let sector): CGRect(origin: sector.middle, size: .zero)
            }
        }
    }
    let model: ChartModel
    let size: CGSize
    /// How large a pixel is: bars on top of each other and rectangles meet at one, or a line of what is behind would be seen between them. Nil where nothing is drawn.
    var pixel: CGFloat?
    /// All of the plot, seen from where the scales lie: larger by the room that annotations need.
    let plot: CGRect
    let x: PositionScale?, y: PositionScale?
    private let xGap: CGFloat?, yGap: CGFloat?

    init(_ model: ChartModel, _ size: CGSize, x: Dimension?, y: Dimension?, plot: CGRect? = nil) {
        (self.model, self.size, self.plot) = (model, size, plot ?? CGRect(origin: .zero, size: size))
        (self.x, self.y) = (x?.fitted(size.width), y?.fitted(size.height))
        (xGap, yGap) = (self.x.flatMap { x?.bandLength($0) }, self.y.flatMap { y?.bandLength($0) })
    }

    /// Other marks on the same scales.
    init(_ model: ChartModel, _ other: PlotGeometry) { (self.model, size, plot, x, y, xGap, yGap, pixel) = (model, other.size, other.plot, other.x, other.y, other.xGap, other.yGap, other.pixel) }

    /// The part of its step that a bar takes which says nothing of its width, and how round it is.
    static let barShare: CGFloat = 0.7, barCorner: CGFloat = 2

    // MARK: Along one dimension

    /// From where to where something reaches that takes room there: a bar across its axis, a rectangle.
    private func across(_ index: Int, _ axis: Axis) -> (CGFloat, CGFloat)? {
        let mark = model.marks[index], place = axis == .horizontal ? mark.x : mark.y, scale = axis == .horizontal ? x : y
        // Points are counted from the edge of the plot, which lies before the scales where annotations need room.
        let dimension = axis == .horizontal ? mark.width : mark.height, whole = axis == .horizontal ? (plot.minX, plot.maxX) : (plot.minY, plot.maxY)
        switch place {
        case .fixed(let middle):
            let length = dimension.length(of: whole.1 - whole.0, automatic: 10), middle = middle.map { $0 + whole.0 } ?? (whole.0 + whole.1) / 2
            return (middle - length / 2, middle + length / 2)
        case .fixedSpan(let start, let end): return (start.map { $0 + whole.0 } ?? whole.0, end.map { $0 + whole.0 } ?? whole.1)
        case .span(let start, let end):
            guard let scale, let a = scale.extent(start), let b = scale.extent(end) else { return nil }
            let all = [a.0, a.1 ?? a.0, b.0, b.1 ?? b.0]
            return (all.min()!, all.max()!)
        case .value(let value):
            guard let scale, let (first, second) = scale.extent(value) else { return nil }
            let gap = axis == .horizontal ? xGap : yGap
            var (low, high) = second.map { (min(first, $0), max(first, $0)) } ?? (first - (gap ?? 0) / 2, first + (gap ?? 0) / 2)
            let isPart = model.dodgesAlong(index, axis), dodge = model.dodged[index]
            /// What a bar takes of its step, and what all that stand beside each other take of theirs.
            func usual(_ step: CGFloat) -> CGFloat { step > 0 ? step * Self.barShare : 20 }
            if isPart, let dodge {
                let span = mark.dodge!.span.length(of: high - low, automatic: usual(high - low)), middle = (low + high) / 2
                let part = span / CGFloat(dodge.count)
                low = middle - span / 2 + CGFloat(dodge.index) * part
                high = low + part
                let length = dimension.length(of: part, automatic: mark.kind == .rectangle ? part : usual(part))
                return ((low + high - length) / 2, (low + high + length) / 2)
            }
            let length = dimension.length(of: high - low, automatic: usual(high - low)), middle = (low + high) / 2
            return (middle - length / 2, middle + length / 2)
        }
    }
    /// Where something lies that takes no room there.
    private func at(_ index: Int, _ axis: Axis) -> CGFloat? {
        let mark = model.marks[index], scale = axis == .horizontal ? x : y
        switch axis == .horizontal ? mark.x : mark.y {
        case .fixed(let point): return point.map { $0 + (axis == .horizontal ? plot.minX : plot.minY) } ?? (axis == .horizontal ? plot.midX : plot.midY)
        case .fixedSpan, .span: return nil
        case .value(let value):
            guard let scale else { return nil }
            guard model.dodgesAlong(index, axis), let dodge = model.dodged[index], let (low, high) = scale.extent(value), let high else { return scale.center(value) }
            let span = mark.dodge!.span.length(of: high - low, automatic: (high - low) * Self.barShare)
            return (low + high) / 2 + span * ((CGFloat(dodge.index) + 0.5) / CGFloat(dodge.count) - 0.5)
        }
    }
    /// From one value to another.
    private func ends(_ index: Int, _ axis: Axis) -> (CGFloat, CGFloat)? {
        let mark = model.marks[index], scale = axis == .horizontal ? x : y
        if model.valueAxes[index] == axis, let scale {
            if let (low, high) = model.stacked[index] {
                // A scale without a zero has bars from its start.
                guard let end = scale.position(high) ?? scale.position(low) else { return nil }
                return (scale.position(low) ?? scale.start, end)
            }
            if case .value(let value) = axis == .horizontal ? mark.x : mark.y, case .date = value.datum { return scale.center(value).map { (scale.start, $0) } }
            return nil
        }
        switch axis == .horizontal ? mark.x : mark.y {
        case .fixed: return at(index, axis).map { ($0, $0) }
        case .fixedSpan(let start, let end): return axis == .horizontal ? (start.map { $0 + plot.minX } ?? plot.minX, end.map { $0 + plot.minX } ?? plot.maxX) : (start.map { $0 + plot.minY } ?? plot.minY, end.map { $0 + plot.minY } ?? plot.maxY)
        case .span(let start, let end):
            guard let scale, let a = scale.center(start), let b = scale.center(end) else { return nil }
            return (a, b)
        case .value(let value):
            guard let scale else { return nil }
            if mark.kind == .rule { return scale.center(value).map { ($0, $0) } }
            // Without a zero, from the start of the scale.
            return scale.center(value).map { (scale.start, $0) }
        }
    }

    // MARK: Forms

    func form(_ index: Int) -> Form? {
        let mark = model.marks[index], start = mark.offsetStart, end = mark.offsetEnd
        switch mark.kind {
        case .bar, .rectangle:
            let axis = model.valueAxes[index]
            guard let h = axis == .horizontal ? ends(index, .horizontal) : across(index, .horizontal), let v = axis == .vertical ? ends(index, .vertical) : across(index, .vertical) else { return nil }
            let (left, right, top, bottom) = (h.0 + start.width, h.1 + end.width, v.0 + start.height, v.1 + end.height)
            return .rect(CGRect(x: min(left, right), y: min(top, bottom), width: abs(right - left), height: abs(bottom - top)))
        case .point, .line:
            guard let x = at(index, .horizontal), let y = at(index, .vertical) else { return nil }
            let point = CGPoint(x: x + start.width, y: y + start.height)
            return mark.kind == .point ? .point(point) : .line(point)
        case .rule:
            guard let h = ends(index, .horizontal), let v = ends(index, .vertical) else { return nil }
            return .rule(CGPoint(x: h.0 + start.width, y: v.0 + start.height), CGPoint(x: h.1 + end.width, y: v.1 + end.height))
        case .area:
            let isAcross: Bool = switch (model.valueAxes[index], mark.x) { case (.horizontal?, _): true; case (nil, .span): true; default: false }
            if isAcross {
                guard let h = ends(index, .horizontal), let y = at(index, .vertical) else { return nil }
                return .area(CGPoint(x: h.1 + end.width, y: y + start.height), CGPoint(x: h.0 + start.width, y: y + start.height))
            }
            guard let v = ends(index, .vertical), let x = at(index, .horizontal) else { return nil }
            return .area(CGPoint(x: x + start.width, y: v.1 + end.height), CGPoint(x: x + start.width, y: v.0 + start.height))
        case .surface: return nil
        case .sector:
            guard let (from, to) = model.turns[index] else { return nil }
            let room = min(plot.width, plot.height) / 2
            func radius(_ dimension: MarkDimension, of whole: CGFloat, automatic: CGFloat) -> CGFloat {
                // An inset is only from the outside: a radius has one end.
                if case .inset(let inset) = dimension.size { return max(whole - inset, 0) }
                return max(dimension.length(of: whole, automatic: automatic), 0)
            }
            let outer = radius(mark.outerRadius, of: room, automatic: room)
            return .sector(Sector(center: CGPoint(x: plot.midX + start.width, y: plot.midY + start.height), inner: min(radius(mark.innerRadius, of: outer, automatic: 0), outer), outer: outer,
                                  start: from * 2 * .pi, end: to * 2 * .pi, inset: mark.angularInset, corner: mark.corner?.radius ?? 0))
        }
    }

    /// What an annotation stands beside: of a point all of its symbol.
    func target(_ index: Int) -> CGRect? {
        guard let form = form(index) else { return nil }
        guard case .point(let point) = form else { return form.box }
        let mark = model.marks[index]
        guard case .shape(let shape) = symbol(mark) ?? .shape(BasicChartSymbolShape.circle) else { return form.box }
        return symbolBox(mark, shape, around: point)
    }

    // MARK: Looks

    /// The paint of a mark: its own, or that of its value, or the first of all.
    func style(_ mark: Mark) -> StyleBox { Self.style(mark, model) }
    static func style(_ mark: Mark, _ model: ChartModel) -> StyleBox {
        if let style = mark.style { return style }
        if let value = mark.styleValue, let scale = model.colors {
            if scale.isContinuous { return scale.part(value.datum).map { between(scale.looks, $0) } ?? ChartModel.paletteBoxes[0] }
            if let look = scale.look(value.datum) { return look }
        }
        return ChartModel.paletteBoxes[0]
    }
    private static var mixed: [AnyHashable: StyleBox] = [:]
    /// What lies between colors, in as many steps as are told apart.
    static func between(_ looks: [StyleBox], _ part: Double) -> StyleBox {
        guard looks.count > 1 else { return looks[0] }
        let at = (part * 64).rounded() / 64 * Double(looks.count - 1), index = min(Int(at), looks.count - 2), rest = at - Double(index)
        if rest == 0 { return looks[index] }
        guard let a = looks[index].style as? Color, let b = looks[index + 1].style as? Color else { return looks[rest < 0.5 ? index : index + 1] }
        let key = AnyHashable([AnyHashable(a), AnyHashable(b), AnyHashable(rest)])
        if let known = mixed[key] { return known }
        if mixed.count > 2000 { mixed = [:] }
        let box = StyleBox(a.mix(with: b, by: rest))
        mixed[key] = box
        return box
    }
    func symbol(_ mark: Mark) -> Mark.Symbol? {
        if case .view? = mark.symbol { return mark.symbol }
        let shape: (any ChartSymbolShape)? = if case .shape(let shape)? = mark.symbol { shape } else { mark.symbolValue.flatMap { model.symbols?.look($0.datum) } }
        return shape.map { .shape($0.bare) }
    }
    func line(_ mark: Mark) -> StrokeStyle {
        mark.line ?? mark.lineValue.flatMap { model.lines?.look($0.datum) } ?? StrokeStyle(lineWidth: mark.kind == .rule ? 1 : 2, lineCap: mark.kind == .rule ? .butt : .round, lineJoin: .round)
    }
    func symbolPath(_ mark: Mark, _ symbol: any ChartSymbolShape, around point: CGPoint) -> Path {
        symbol.path(in: symbolBox(mark, symbol, around: point))
    }
    private func symbolBox(_ mark: Mark, _ symbol: any ChartSymbolShape, around point: CGPoint) -> CGRect {
        if case .box(let size)? = mark.symbolSize { return CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height) }
        return symbol.box(area(mark), around: point)
    }
    func area(_ mark: Mark) -> CGFloat {
        if case .area(let area)? = mark.symbolSize { return area }
        return mark.symbolSizeValue.flatMap { model.sizes?.number($0.datum) } ?? ChartModel.symbolArea
    }

    // MARK: Pictures

    /// Something to draw. What looks the same is one path, however many marks it is.
    struct Piece: Identifiable {
        enum Content { case path(Path, StyleBox, StrokeStyle?), view(AnyView, CGPoint), layer(Int, [Piece]) }
        var id: PieceID
        var content: Content
        var opacity = 1.0
        var alignsWithPlot = false
        /// Where a line does not show: within its symbols.
        var gap = Path()
    }
    struct PieceID: Hashable { var kind: String; var look: AnyHashable?; var number: Int; var layer: Int? = nil }
    /// What tells one line or area from another.
    private struct Series: Hashable { var kind: Mark.Kind; var values: [_Datum?]; var layers: [Int] }
    /// What marks have to have in common to be one path.
    private struct Look: Hashable {
        var kind: String, style: AnyHashable, opacity: Double, line: [CGFloat], zIndex: Double, layers: [Int], cell: [Int]
        init(_ kind: String, _ style: AnyHashable, _ mark: Mark, _ line: StrokeStyle?, _ cell: [Int]) {
            (self.kind, self.style, opacity, zIndex, layers, self.cell) = (kind, style, mark.opacity, mark.zIndex ?? 0, mark.layers, cell)
            self.line = line.map { [$0.lineWidth, CGFloat($0.lineCap.rawValue), CGFloat($0.lineJoin.rawValue), $0.miterLimit, $0.dashPhase] + $0.dash } ?? []
        }
    }

    func pieces() -> [Piece] {
        let marks = model.marks
        /// In the order in which each is first drawn; with the effects that lie around it.
        var drawn: [(piece: Piece, zIndex: Double, layers: [Int])] = [], places: [Look: Int] = [:], counts: [String: Int] = [:]
        func number(_ kind: String) -> Int { counts[kind, default: 0] += 1; return counts[kind]! }
        func draw(_ kind: String, _ path: Path, _ mark: Mark, line: StrokeStyle? = nil, joins: Bool = true, cell: [Int] = []) {
            guard !path.isEmpty else { return }
            let style = style(mark)
            if joins, let plain = style.plain {
                let look = Look(kind, plain, mark, line, cell)
                if let place = places[look], case .path(var all, let style, let line) = drawn[place].piece.content {
                    // Taken out meanwhile, so that it is not copied for each mark.
                    drawn[place].piece.content = .layer(0, [])
                    all.addPath(path)
                    drawn[place].piece.content = .path(all, style, line)
                    return
                }
                places[look] = drawn.count
                drawn.append((Piece(id: PieceID(kind: kind, look: plain, number: number("\(kind) \(plain.hashValue)")), content: .path(path, style, line), opacity: mark.opacity), mark.zIndex ?? 0, mark.layers))
                return
            }
            drawn.append((Piece(id: PieceID(kind: kind + " alone", number: number(kind + " alone")), content: .path(path, style, line), opacity: mark.opacity, alignsWithPlot: mark.alignsWithPlot ?? false), mark.zIndex ?? 0, mark.layers))
        }
        // Lines and areas are made of many marks.
        var series: [Series: [Int]] = [:], keys: [Series?] = Array(repeating: nil, count: marks.count)
        for (index, mark) in marks.enumerated() where mark.kind == .line || mark.kind == .area {
            let look = model.colors?.isContinuous == true ? nil : mark.styleValue?.datum
            let key = Series(kind: mark.kind, values: [mark.series?.datum, look, mark.lineValue?.datum, mark.symbolValue?.datum], layers: mark.layers)
            series[key, default: []].append(index)
            keys[index] = key
        }
        let isDense = marks.count > 400
        var crowd = Crowd()
        /// How far one path may go and still be drawn sharp.
        let far: CGFloat = 160
        for (index, mark) in marks.enumerated() {
            switch mark.kind {
            case .line, .area:
                guard let key = keys[index], let all = series.removeValue(forKey: key) else { continue }
                var path = Path(), parts: [Path] = []
                let forms = all.map { form($0) }, method = mark.interpolation ?? .linear, isUpright = mark.kind == .line && goesDown(all), stroke = mark.kind == .line ? line(mark) : nil
                // Parts that meet are not seen where the line ends round and nothing shines through it.
                let isParted = stroke.map { $0.dash.isEmpty && $0.lineCap == .round && $0.lineJoin == .round } ?? false && mark.clip == nil && style(mark).isOpaque
                // Nor does a line show within its symbols where these do not cover it.
                var gap = Path()
                if mark.kind == .line {
                    for (place, form) in zip(all, forms) {
                        guard let form, case .line(let point) = form, case .shape(let shape)? = symbol(marks[place]) else { continue }
                        let hollow = shape as? any HollowSymbol
                        if hollow != nil || !style(marks[place]).isOpaque || marks[place].opacity < 1 { gap.addPath(symbolPath(marks[place], hollow?.whole ?? shape, around: point)) }
                    }
                }
                // Where a value is missing there is a gap.
                for run in forms.split(whereSeparator: { $0 == nil }) {
                    if mark.kind == .line {
                        guard run.count > 1 else { continue }
                        guard let curve = Curve(run.map { $0!.box.origin }, method, isUpright: isUpright) else { continue }
                        if isParted { parts += curve.parts(far, isUpright: isUpright).map { part in Path { part.add(to: &$0) } } } else { curve.add(to: &path) }
                        continue
                    }
                    let edges = run.compactMap { if case .area(let far, let near)? = $0 { (far, near) } else { nil } }
                    let isUpright = edges.first.map { $0.0.y == $0.1.y && edges.contains { $0.0.x != $0.1.x } } ?? false
                    guard edges.count > 1, let far = Curve(edges.map(\.0), method, isUpright: isUpright), let near = Curve(edges.map(\.1), method, isUpright: isUpright) else { continue }
                    far.add(to: &path)
                    near.reversed.add(to: &path, joins: true)
                    path.closeSubpath()
                }
                if let clip = mark.clip, !path.boundingRect.isNull { path = clip.path(in: path.boundingRect).intersection(path) }
                for (number, path) in (isParted ? parts : [path]).enumerated() where !path.isEmpty {
                    drawn.append((Piece(id: PieceID(kind: mark.kind == .line ? "line" : "area", look: AnyHashable(key), number: number), content: .path(path, style(mark), stroke), opacity: mark.opacity, alignsWithPlot: mark.alignsWithPlot ?? false, gap: gap), mark.zIndex ?? 0, mark.layers))
                }
                // The symbols of a line lie on it.
                for (place, form) in zip(all, forms) { if let form, case .line(let point) = form { draw(symbolOf: marks[place], at: point) } }
            case .bar, .rectangle:
                guard case .rect(var rect)? = form(index), rect.width > 0, rect.height > 0 else { continue }
                if let pixel {
                    func atPixels(_ start: inout CGFloat, _ length: inout CGFloat) {
                        let end = ((start + length) / pixel).rounded() * pixel
                        start = (start / pixel).rounded() * pixel
                        length = max(end - start, pixel)
                    }
                    let isStacked = model.stacked[index] != nil
                    if mark.kind == .rectangle || (isStacked && model.valueAxes[index] == .horizontal) { atPixels(&rect.origin.x, &rect.size.width) }
                    if mark.kind == .rectangle || (isStacked && model.valueAxes[index] == .vertical) { atPixels(&rect.origin.y, &rect.size.height) }
                }
                draw(mark.kind == .bar ? "bar" : "box", box(rect, index), mark)
            case .rule:
                guard case .rule(let a, let b)? = form(index) else { continue }
                if let boxes = line(mark).boxes(from: a, to: b) { draw("rule", boxes, mark) } else { draw("rule", Path { $0.move(to: a); $0.addLine(to: b) }, mark, line: line(mark)) }
            case .surface: continue
            case .sector:
                guard case .sector(let sector)? = form(index) else { continue }
                var path = sector.path()
                if let clip = mark.clip, !path.boundingRect.isNull { path = path.intersection(clip.path(in: path.boundingRect)) }
                draw("sector", path, mark)
            case .point:
                guard case .point(let point)? = form(index) else { continue }
                draw(symbolOf: mark, at: point)
            }
        }
        /// Where one can be seen through another, each is drawn by itself, unless they are too many for it.
        func draw(symbolOf mark: Mark, at point: CGPoint) {
            switch symbol(mark) ?? (mark.kind == .point ? .shape(BasicChartSymbolShape.circle) : nil) {
            case .shape(let shape)?:
                // Circles and squares are drawn sharp however many there are in one path; of others one path has only those that are close, unless they are so many that they are drawn as one picture.
                let isBox = (shape as? BasicChartSymbolShape).map { $0.figure == .circle || $0.figure == .square } ?? false
                let path = symbolPath(mark, shape, around: point), isClear = mark.opacity < 1 || !style(mark).isOpaque
                var cell = isBox || isDense && max(size.width, size.height) < 1400 ? [] : [Int((point.x / far).rounded(.down)), Int((point.y / far).rounded(.down))]
                // Of many that shine through each other one path has only those that do not touch: where two lie on each other it is darker. That ends where so many do that one more is hardly seen.
                if isDense, isClear { cell.append(crowd.depth(of: path.boundingRect)) }
                draw("symbol", path, mark, joins: isDense || isBox && !isClear, cell: cell)
            case .view(let view)?: drawn.append((Piece(id: PieceID(kind: "view", number: number("view")), content: .view(view, point), opacity: mark.opacity), mark.zIndex ?? 0, mark.layers))
            case nil: break
            }
        }
        let sorted = drawn.enumerated().sorted { ($0.element.zIndex, $0.offset) < ($1.element.zIndex, $1.offset) }.map { ($0.element.piece, $0.element.layers) }
        return nested(sorted[...], 0)
    }
    private func goesDown(_ marks: [Int]) -> Bool {
        guard let first = marks.first, case .value(let x) = model.marks[first].x, case .value(let y) = model.marks[first].y else { return false }
        // The dates or the names are what goes on.
        switch (x.datum, y.datum) { case (.number, .date), (.number, .category): return true; default: return false }
    }
    private func box(_ rect: CGRect, _ index: Int) -> Path {
        let mark = model.marks[index]
        if let clip = mark.clip { return clip.path(in: rect) }
        guard let (radius, style) = mark.corner else { return mark.kind == .bar ? bar(rect, index) : Path(rect) }
        guard radius > 0 else { return Path(rect) }
        return Path(roundedRect: rect, cornerRadius: min(radius, rect.width / 2, rect.height / 2), style: style)
    }
    /// Round at its ends, but not where it stands on zero or on another.
    private func bar(_ rect: CGRect, _ index: Int) -> Path {
        let radius = min(Self.barCorner, rect.width / 2, rect.height / 2), rounds = model.rounds[index], axis = model.valueAxes[index]
        let isTurned = (axis == .horizontal ? x : y).map { scale in scale.position(scale.lower).flatMap { low in scale.position(scale.upper).map { ($0 < low) == (scale.lower < scale.upper) } } ?? false } ?? false
        // How many pixels there are for it: one that is as thin as a line has no corners.
        guard rounds.low || rounds.high, radius > (pixel ?? 1) / 2 else { return Path(rect) }
        let (first, last) = isTurned ? (rounds.high, rounds.low) : (rounds.low, rounds.high)
        func corner(_ isRound: Bool) -> CGFloat { isRound ? radius : 0 }
        return Path(roundedRect: rect, cornerRadii: axis == .horizontal
            ? RectangleCornerRadii(topLeading: corner(first), bottomLeading: corner(first), bottomTrailing: corner(last), topTrailing: corner(last))
            : RectangleCornerRadii(topLeading: corner(first), bottomLeading: corner(last), bottomTrailing: corner(last), topTrailing: corner(first)))
    }
    /// Puts pieces that lie in one layer into one, from the outermost layer inwards.
    private func nested(_ pieces: ArraySlice<(Piece, [Int])>, _ depth: Int) -> [Piece] {
        var result: [Piece] = [], places: [Int: Int] = [:], inside: [Int: [(Piece, [Int])]] = [:]
        for (piece, layers) in pieces {
            guard depth < layers.count else { result.append(piece); continue }
            let layer = layers[layers.count - 1 - depth]
            if places[layer] == nil {
                places[layer] = result.count
                result.append(Piece(id: PieceID(kind: "layer", number: layer, layer: depth), content: .layer(layer, [])))
            }
            inside[layer, default: []].append((piece, layers))
        }
        for (layer, place) in places { result[place].content = .layer(layer, nested(inside[layer]![...], depth + 1)) }
        return result
    }
}
/// Boxes in layers, none of which touches another in its own, except in the last.
private struct Crowd {
    private var layers: [[SIMD2<Int>: [CGRect]]] = []
    private static let side: CGFloat = 40
    /// Each layer is drawn by itself, and searched for each box.
    static let most = 16
    /// Puts one into the first layer where nothing is in its way, or into the last.
    mutating func depth(of box: CGRect) -> Int {
        func cell(_ x: CGFloat, _ y: CGFloat) -> SIMD2<Int> { SIMD2(Int((x / Self.side).rounded(.down)), Int((y / Self.side).rounded(.down))) }
        guard !box.isNull, box.minX.isFinite, box.minY.isFinite, box.maxX.isFinite, box.maxY.isFinite else { return 0 }
        let first = cell(box.minX, box.minY), last = cell(box.maxX, box.maxY)
        let cells = (first.x...last.x).flatMap { x in (first.y...last.y).map { SIMD2(x, $0) } }
        let depth = layers.firstIndex { layer in !cells.contains { layer[$0]?.contains { $0.intersects(box) } ?? false } } ?? layers.count
        guard depth < Self.most else { return Self.most - 1 }
        if depth == layers.count { layers.append([:]) }
        for cell in cells { layers[depth][cell, default: []].append(box) }
        return depth
    }
}
