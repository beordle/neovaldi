import SwiftUI

@MainActor @preconcurrency public struct Chart<Content: ChartContent>: View {
    nonisolated(unsafe) let content: Content
    @Environment(\.chart) private var settings
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar

    nonisolated public init(@ChartContentBuilder content: () -> Content) { self.content = content() }
    nonisolated public init<Data: RandomAccessCollection, C: ChartContent>(_ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> C) where Content == ForEach<Data, Data.Element.ID, C>, Data.Element: Identifiable {
        self.content = ForEach(data, content: content)
    }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, C: ChartContent>(_ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> C) where Content == ForEach<Data, ID, C> {
        self.content = ForEach(data, id: id, content: content)
    }
    public var body: some View { ChartFrame(model: ChartModel(content, settings, locale: locale, calendar: calendar)) }
}

/// The plot with all that stands beside it.
struct ChartFrame: View {
    let model: ChartModel
    /// The plot as it became, for annotations that ask how large their mark is.
    @State private var seen: CGSize?
    @Environment(\.displayScale) private var displayScale
    private var isMeasuring: Bool { model.marks.contains { $0.notes.contains(where: \.isMeasuring) } }

    var body: some View {
        GeometryReader { space in content(space.size) }
            .frame(idealWidth: 200, idealHeight: 200)
            .accessibilityElement(children: .contain)
    }

    /// About how large the plot becomes. How many values its axes mark does not depend on a few points.
    private func estimate(_ size: CGSize) -> CGSize {
        let settings = model.settings, hasLegend = settings.legend.visibility != .hidden && Legend.isNeeded(model)
        let width = size.width - (model.y == nil || settings.yAxis.isHidden ? 0 : model.y!.scale.isCategory ? 60 : 32)
        let height = size.height - (model.x == nil || settings.xAxis.isHidden ? 0 : 20) - (hasLegend ? 24 : 0) - (settings.xAxis.titles.isEmpty ? 0 : 18)
        return CGSize(width: max(width, 1), height: max(height, 1))
    }

    private func content(_ size: CGSize) -> some View {
        let settings = model.settings, plot = estimate(size)
        let times = CGSize(width: settings.scrollAxes.contains(.horizontal) ? Scrolling.times(model.x, settings.xAxis, plot.width) : 1, height: settings.scrollAxes.contains(.vertical) ? Scrolling.times(model.y, settings.yAxis, plot.height) : 1)
        let x = model.plan(.horizontal, length: plot.width, share: 1 / times.width), y = model.plan(.vertical, length: plot.height, share: 1 / times.height)
        let scrolls = (times.width > 1 ? Axis.Set.horizontal : []).union(times.height > 1 ? .vertical : []), room = ChartRoom(pixel: 1 / max(displayScale, 1))
        return ChartLayout(model: model, x: x, y: y, room: room, times: times) {
            if scrolls.isEmpty {
                plotView(x, y, room, scrolls)
            } else {
                Scrolling(model: model, axes: scrolls, times: times, x: x, y: y, room: room) { inner, x, y in
                    plotView(x, y, inner, scrolls)
                    if scrolls.contains(.horizontal) { axis(x, .horizontal, inner) }
                    if scrolls.contains(.vertical) { axis(y, .vertical, inner) }
                    notes(x, y, plot, times)
                }
                .layoutValue(key: Role.self, value: .scroller(scrolls))
            }
            axis(scrolls.contains(.horizontal) ? x?.sample : x, .horizontal, room, isGhost: scrolls.contains(.horizontal))
            axis(scrolls.contains(.vertical) ? y?.sample : y, .vertical, room, isGhost: scrolls.contains(.vertical))
            titles(settings.xAxis, .horizontal)
            titles(settings.yAxis, .vertical)
            if settings.legend.visibility != .hidden, settings.legend.content != nil || Legend.isNeeded(model) {
                Legend(model: model).layoutValue(key: Role.self, value: .legend(settings.legend.position, settings.legend.alignment, settings.legend.spacing))
            }
            if scrolls.isEmpty { notes(x, y, plot, times) }
        }
    }

    @ViewBuilder private func plotView(_ x: PlannedAxis?, _ y: PlannedAxis?, _ room: ChartRoom, _ scrolls: Axis.Set) -> some View {
        let plot = PlotView(model: model, x: x, y: y, room: room, scrolls: scrolls, isMeasuring: isMeasuring, seen: $seen)
        let content = ChartPlotContent(content: AnyView(plot))
        (model.settings.plotStyle?(content) ?? AnyView(content)).layoutValue(key: Role.self, value: .plot)
    }
    @ViewBuilder private func axis(_ planned: PlannedAxis?, _ axis: Axis, _ room: ChartRoom, isGhost: Bool = false) -> some View {
        if let planned {
            let style = (axis == .horizontal ? model.settings.xAxis : model.settings.yAxis).style
            ForEach(Array(planned.groups.enumerated()), id: \.offset) { _, group in
                let content = ChartAxisContent(content: AnyView(AxisView(model: model, group: group, dimension: planned.dimension, room: room)))
                (style?(content) ?? AnyView(content)).layoutValue(key: Role.self, value: isGhost ? .ghost(group.edge) : .axis(group.edge))
            }
        }
    }
    private func titles(_ settings: ChartSettings.AxisSettings, _ axis: Axis) -> some View {
        // Of the upright axis it stands above the plot, over the labels.
        let usual: AnnotationPosition = axis == .horizontal ? .bottom : .top
        return ForEach(Array(settings.titles.enumerated()), id: \.offset) { _, title in
            let position = title.position == .automatic ? usual : title.position, edge = position.edge(.bottom)
            let alignment = title.alignment ?? position.alignment ?? (axis == .horizontal ? edge == .top || edge == .bottom ? .center : nil : edge == .top || edge == .bottom ? .trailing : .center)
            Group { if axis == .vertical, let edge, edge.isVertical { Turned(isReversed: edge == .leading) { title.view } } else { title.view } }
                .font(.caption)
                .foregroundStyle(.secondary)
                .besidePlot()
                .layoutValue(key: Role.self, value: .title(position, alignment, title.spacing))
        }
    }
    @ViewBuilder private func notes(_ x: PlannedAxis?, _ y: PlannedAxis?, _ plot: CGSize, _ times: CGSize) -> some View {
        let all = model.marks.indices.flatMap { mark in model.marks[mark].notes.indices.map { NoteID(mark: mark, note: $0) } }
        if !all.isEmpty {
            let geometry = PlotGeometry(model, seen ?? CGSize(width: plot.width * times.width, height: plot.height * times.height), x: x?.dimension, y: y?.dimension)
            ForEach(all, id: \.self) { id in
                let note = model.marks[id.mark].notes[id.note]
                note.content(AnnotationContext(targetSize: note.isMeasuring ? geometry.target(id.mark)?.size ?? .zero : .zero)).layoutValue(key: Role.self, value: .note(id.mark, id.note))
            }
        }
    }
}

/// The lines of the axes and the marks, and what tells of them.
struct PlotView: View {
    let model: ChartModel
    let x: PlannedAxis?, y: PlannedAxis?
    let room: ChartRoom
    let scrolls: Axis.Set, isMeasuring: Bool
    @Binding var seen: CGSize?

    private struct Line: Identifiable { var id: String, line: PlotLayout.Line, stroke: StrokeStyle?, style: StyleBox? }
    private var lines: [Line] {
        [(x, Axis.horizontal), (y, .vertical)].flatMap { planned, axis in
            (planned?.groups ?? []).enumerated().flatMap { number, group in
                group.values.flatMap { value in
                    value.parts.enumerated().compactMap { place, part -> Line? in
                        guard case .grid(let isCentered, let stroke) = part.kind else { return nil }
                        return Line(id: "\(axis) \(number) \(value.value.datum)\(value.isEnd ? " end" : "") \(place)", line: .init(axis: axis, value: value, isCentered: isCentered, offset: part.offset), stroke: stroke, style: part.style)
                    }
                }
            }
        }
    }
    var body: some View {
        PlotLayout(x: x?.dimension, y: y?.dimension, room: room) {
            ForEach(lines) { line in AxisLine(axis: line.line.axis, stroke: line.stroke, style: line.style).layoutValue(key: PlotLayout.Key.self, value: line.line) }
            GeometryReader(waitsForLayout: true) { space in
                let inside = room.inside, plot = CGSize(width: space.size.width + inside.leading + inside.trailing, height: space.size.height + inside.top + inside.bottom)
                let geometry = PlotGeometry(model, space.size, x: x?.dimension, y: y?.dimension, plot: CGRect(origin: CGPoint(x: -inside.leading, y: -inside.top), size: plot))
                Marks(geometry: geometry)
                    // The frame is that of the scales, and the plot reaches beyond it where annotations need room.
                    .anchorPreference(key: ProxyKey.self, value: .rect(geometry.plot)) {
                        ChartProxy(.init(geometry: geometry, origin: CGPoint(x: inside.leading, y: inside.top), size: plot, frame: $0), container: scrolls.isEmpty ? $0 : nil)
                    }
                    .onChange(of: plot, initial: true) { if isMeasuring, seen != $1 { seen = $1 } }
            }
        }
        .modifier(Selecting(settings: model.settings, scrolls: !scrolls.isEmpty))
    }
}

/// All marks, of one size.
struct Marks: View {
    let geometry: PlotGeometry
    @Environment(\.displayScale) private var displayScale
    private var drawn: PlotGeometry {
        var drawn = geometry
        drawn.pixel = 1 / max(displayScale, 1)
        return drawn
    }
    var body: some View {
        Pieces(pieces: drawn.pieces(), geometry: drawn)
            .allowsHitTesting(false)
            .accessibilityChildren { MarkElements(geometry: geometry) }
    }
}
private struct Pieces: View {
    let pieces: [PlotGeometry.Piece]
    let geometry: PlotGeometry
    var body: some View {
        ZStack(alignment: .topLeading) { ForEach(pieces) { piece in view(piece) } }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
    }
    @ViewBuilder private func view(_ piece: PlotGeometry.Piece) -> some View {
        switch piece.content {
        case .path(let path, let style, let line) where !piece.gap.isEmpty:
            ZStack(alignment: .topLeading) {
                PathView(path: path, style: style, line: line, isLong: false, area: piece.alignsWithPlot ? geometry.plot : nil)
                piece.gap.fill(Color.black).blendMode(.destinationOut)
            }
            .compositingGroup()
            .opacity(piece.opacity)
        case .path(let path, let style, let line): PathView(path: path, style: style, line: line, isLong: max(geometry.size.width, geometry.size.height) > 4000, area: piece.alignsWithPlot ? geometry.plot : nil).opacity(piece.opacity)
        case .view(let view, let point): view.fixedSize().position(point).opacity(piece.opacity)
        case .layer(let number, let inner):
            switch geometry.model.layers[number].effect {
            case .around(let effect): effect(AnyView(Pieces(pieces: inner, geometry: geometry)))
            case .mask:
                let shown = Pieces(pieces: inner, geometry: geometry)
                if let model = geometry.model.maskModel(number) { shown.mask { MaskMarks(geometry: geometry.with(model)) } } else { shown }
            }
        }
    }
}
/// Something written at a mark.
private struct NoteID: Hashable { var mark: Int, note: Int }
/// What others are cut to: marks, and what is written at them.
private struct MaskMarks: View {
    let geometry: PlotGeometry
    private struct Notes: Layout {
        nonisolated(unsafe) let geometry: PlotGeometry
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { geometry.size }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
            for subview in subviews {
                guard case .note(let index, let number) = subview[Role.self], let box = geometry.target(index) else { subview.leaveOut(); continue }
                let mark = geometry.model.marks[index], place = ChartLayout.place(subview.sizeThatFits(.unspecified), mark.notes[number], box, isSector: mark.kind == .sector)
                subview.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: .unspecified)
            }
        }
    }
    var body: some View {
        let marks = geometry.model.marks, all = marks.indices.flatMap { mark in marks[mark].notes.indices.map { NoteID(mark: mark, note: $0) } }
        Pieces(pieces: geometry.pieces(), geometry: geometry).overlay(alignment: .topLeading) {
            Notes(geometry: geometry) {
                ForEach(all, id: \.self) { id in
                    marks[id.mark].notes[id.note].content(AnnotationContext(targetSize: geometry.target(id.mark)?.size ?? .zero)).layoutValue(key: Role.self, value: .note(id.mark, id.note))
                }
            }
        }
    }
}
/// One path; in the place of its mark where a gradient begins and ends with that, where it is a single box, and in a long chart that scrolls, in whose frame the engine no longer tells one point from the next.
private struct PathView: View {
    let path: Path, style: StyleBox, line: StrokeStyle?, isLong: Bool, area: CGRect?
    var body: some View {
        if style.plain != nil, line != nil || !path.isBox, !isLong { painted(path) } else {
            let bounds = area ?? path.boundingRect
            painted(path.offsetBy(dx: -bounds.minX, dy: -bounds.minY)).frame(width: max(bounds.width, 0.01), height: max(bounds.height, 0.01)).offset(x: bounds.minX, y: bounds.minY)
        }
    }
    @ViewBuilder private func painted(_ path: Path) -> some View {
        if let line { path.stroke(style.shown, style: line) } else { path.fill(style.shown) }
    }
}
extension PlotGeometry {
    /// The same place for the marks of another.
    func with(_ other: ChartModel) -> PlotGeometry { PlotGeometry(other, self) }
}

/// What is read out in the place of the marks.
struct MarkElements: View {
    let model: ChartModel
    let size: CGSize
    /// Where a mark is seen, if it is.
    let place: (Int) -> CGRect?
    init(model: ChartModel, size: CGSize, place: @escaping (Int) -> CGRect?) { (self.model, self.size, self.place) = (model, size, place) }
    init(geometry: PlotGeometry) { self.init(model: geometry.model, size: geometry.size) { geometry.form($0)?.box } }
    static let most = 100

    struct Element: Identifiable { var id: Int, box: CGRect, label: Text, value: Text?, identifier: String? }
    var elements: [Element] {
        var shown = model.marks.indices.filter { model.marks[$0].isAccessibilityHidden != true }
        // Nobody listens to thousands: every so manieth stands for those around it.
        if shown.count > Self.most {
            let own = shown.filter { model.marks[$0].accessibilityLabel != nil || model.marks[$0].accessibilityValue != nil || model.marks[$0].accessibilityIdentifier != nil }
            if own.count > 0, own.count <= Self.most { shown = own } else {
                let count = shown.count
                shown = (0..<Self.most).map { shown[$0 * count / Self.most] }
            }
        }
        return shown.compactMap { index in
            guard var box = place(index) else { return nil }
            let mark = model.marks[index], (label, value) = model.reading(index)
            if box.width < 8 { box = box.insetBy(dx: (box.width - 8) / 2, dy: 0) }
            if box.height < 8 { box = box.insetBy(dx: 0, dy: (box.height - 8) / 2) }
            return Element(id: index, box: box, label: mark.accessibilityLabel ?? label, value: mark.accessibilityValue ?? value, identifier: mark.accessibilityIdentifier)
        }
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(elements) { element in
                Color.clear.frame(width: element.box.width, height: element.box.height)
                    .accessibilityElement()
                    .accessibilityLabel(element.label)
                    .modifier(Described(value: element.value, identifier: element.identifier))
                    .offset(x: element.box.minX, y: element.box.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    private struct Described: ViewModifier {
        let value: Text?, identifier: String?
        func body(content: Content) -> some View { content.accessibilityValue(value ?? Text(verbatim: "")).accessibilityIdentifier(identifier ?? "") }
    }
}
extension ChartModel {
    /// "Day, Monday" and "Sales, 12": what a mark stands at, and what it says of it.
    func reading(_ index: Int) -> (label: Text, value: Text?) {
        let mark = marks[index]
        func said(_ place: Mark.Place) -> Text? {
            switch place {
            case .fixed, .fixedSpan: nil
            case .value(let value): value.label.text + Text(verbatim: ", ") + spoken(value)
            case .span(let start, let end): start.label.text + Text(verbatim: ", ") + spoken(start) + Text(verbatim: " – ") + spoken(end)
            }
        }
        var (base, value) = (said(mark.x), said(mark.y))
        if valueAxes[index] == .horizontal { swap(&base, &value) }
        if mark.kind == .sector { (base, value) = (nil, mark.angle.map { $0.label.text + Text(verbatim: ", ") + spoken($0) }) }
        if base == nil { swap(&base, &value) }
        if let depth = said(mark.z) { value = value.map { $0 + Text(verbatim: ", ") + depth } ?? depth }
        // Which of several it is, unless that is where it stands.
        var known = Set([mark.x.first?.datum, mark.y.first?.datum, mark.z.first?.datum].compactMap { $0 })
        for series in [mark.series, mark.styleValue, mark.symbolValue, mark.lineValue, mark.symbolSizeValue, mark.dodge?.value] {
            guard let series, known.insert(series.datum).inserted else { continue }
            if case .string("") = series.label { continue }
            let text = series.label.text + Text(verbatim: ", ") + spoken(series)
            if mark.kind == .sector, value == nil { (base, value) = (text, base) } else { value = value.map { $0 + Text(verbatim: ", ") + text } ?? text }
        }
        return (base ?? Text(verbatim: ""), value)
    }
}
