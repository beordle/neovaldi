import SwiftUI

/// A line of an axis, as thick as its stroke and as long as there is room.
struct AxisLine: View {
    let axis: Axis
    /// Without one it is thin: from side to side solid, and upright dashed, so that one that an app draws solid stands out.
    var stroke: StrokeStyle?
    /// Goes on where the line of the plot ends, and not from there.
    var isTick = false
    let style: StyleBox?
    @Environment(\.displayScale) private var displayScale
    /// It takes no more room than its thickness across.
    var body: some View {
        LineShape(isUpright: axis == .horizontal, width: width, stroke: stroke, isTick: isTick).fill(style?.shown ?? AnyShapeStyle(Color.gridLine))
            .frame(width: axis == .horizontal ? width : nil, height: axis == .horizontal ? nil : width)
            .accessibilityHidden(true)
    }
    /// Half a point is rounded up to whole pixels.
    private var width: CGFloat { stroke.map { max($0.lineWidth, 0.1) } ?? (0.5 * max(displayScale, 1)).rounded(.up) / max(displayScale, 1) }
}
private struct LineShape: Shape {
    let isUpright: Bool, width: CGFloat, stroke: StrokeStyle?, isTick: Bool
    func path(in rect: CGRect) -> Path {
        guard let stroke else {
            // A short one would be no more than a dot. The dashes are counted from where the plot ends, on both sides of it.
            guard isUpright, rect.height > 8 else { return Path(rect) }
            let ends = [rect.minY, rect.maxY].map { CGPoint(x: rect.midX, y: $0) }
            return Path { $0.move(to: ends[isTick ? 0 : 1]); $0.addLine(to: ends[isTick ? 1 : 0]) }.strokedPath(StrokeStyle(lineWidth: width, dash: [2, 2], dashPhase: isTick ? 2 : 0))
        }
        let (from, to) = isUpright ? (CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.midX, y: rect.maxY)) : (CGPoint(x: rect.minX, y: rect.midY), CGPoint(x: rect.maxX, y: rect.midY))
        return stroke.boxes(from: from, to: to) ?? Path { $0.move(to: from); $0.addLine(to: to) }.strokedPath(stroke)
    }
}
extension Color { static let gridLine = Color.secondary.opacity(0.42) }

/// Turns what is in it by a quarter, and takes as much room as it then needs.
struct Turned<Content: View>: View {
    var isReversed = false
    @ViewBuilder let content: Content
    private struct Quarter: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
            let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.height, height: proposal.width)) ?? .zero
            return CGSize(width: size.height, height: size.width)
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
            subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(width: bounds.height, height: bounds.width))
        }
    }
    var body: some View { Quarter() { content.rotationEffect(.degrees(isReversed ? -90 : 90)) } }
}

extension View {
    /// Text beside the plot grows with the size that the user reads best up to where the chart, which does not grow with it, would have no room for its marks.
    func besidePlot() -> some View { dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
}

/// The ticks and labels of one `AxisMarks`, beside the plot.
struct AxisView: View {
    let model: ChartModel
    let group: PlannedGroup
    let dimension: Dimension
    let room: ChartRoom

    private struct Item: Identifiable { var id: String; var value: Int; var part: _AxisPart }
    var body: some View {
        let items = group.values.enumerated().flatMap { index, value in
            value.parts.enumerated().compactMap { place, part -> Item? in if case .grid = part.kind { nil } else { Item(id: "\(value.value.datum)\(value.isEnd ? " end" : "") \(place)", value: index, part: part) } }
        }
        let axis = Axis.of(group.edge)
        let content = AxisLayout(edge: group.edge, preset: group.preset, values: group.values, dimension: dimension, room: room, offsets: items.map(\.part.offset)) {
            ForEach(items) { item in
                switch item.part.kind {
                case .tick(_, _, let stroke): AxisLine(axis: axis, stroke: stroke, isTick: true, style: item.part.style).layoutValue(key: AxisLayout.Key.self, value: (item.value, item.part.kind))
                case .label(let label):
                    self.label(label, group.values[item.value].value.datum, item.part).layoutValue(key: AxisLayout.Key.self, value: (item.value, item.part.kind))
                case .grid: EmptyView()
                }
            }
        }
        group.effects.reduce(AnyView(content)) { $1($0) }
    }
    @ViewBuilder private func label(_ label: _AxisPart.Label, _ datum: _Datum, _ part: _AxisPart) -> some View {
        let content = Group {
            switch label.content {
            case .value: model.text(datum, dimension.scale)
            case .format(let format): if let text = format(datum, model.locale) { Text(verbatim: text) }
            case .view(let view): view
            }
        }
        .font(part.font ?? .caption2)
        .foregroundStyle(part.style?.shown ?? AnyShapeStyle(.secondary))
        .multilineTextAlignment(group.edge.isVertical ? group.edge == .leading ? .trailing : .leading : .center)
        .besidePlot()
        switch label.orientation.way {
        case .automatic, .horizontal: content
        case .vertical: Turned { content.lineLimit(1) }
        case .verticalReversed: Turned(isReversed: true) { content.lineLimit(1) }
        }
    }
}
extension Axis {
    /// The dimension whose values stand at an edge.
    static func of(_ edge: Edge) -> Axis { edge.isVertical ? .vertical : .horizontal }
}

struct AxisLayout: Layout {
    struct Key: LayoutValueKey { static var defaultValue: (Int, _AxisPart.Kind)? { nil } }
    let edge: Edge, preset: AxisMarkPreset
    nonisolated(unsafe) let values: [PlannedValue]
    let dimension: Dimension
    let room: ChartRoom
    let offsets: [CGSize]
    private var isUp: Bool { edge.isVertical }

    /// Where a view goes: along the axis, and away from the plot.
    private struct Place { var index: Int, along: CGFloat, away: CGFloat, size: CGSize, proposal: ProposedViewSize, keepsToBand = false }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let length = (isUp ? proposal.height : proposal.width) ?? 100
        let thickness = arrange(length, subviews).thickness
        return isUp ? CGSize(width: thickness, height: length) : CGSize(width: length, height: thickness)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let (places, _) = arrange(isUp ? bounds.height : bounds.width, subviews)
        for (index, subview) in subviews.enumerated() {
            guard let place = places[index] else { subview.leaveOut(); continue }
            let size = place.size, offset = offsets.indices.contains(index) ? offsets[index] : .zero
            let origin: CGPoint = switch edge {
            case .bottom: CGPoint(x: bounds.minX + place.along, y: bounds.minY + place.away)
            case .top: CGPoint(x: bounds.minX + place.along, y: bounds.maxY - place.away - size.height)
            case .trailing: CGPoint(x: bounds.minX + place.away, y: bounds.minY + place.along)
            case .leading: CGPoint(x: bounds.maxX - place.away - size.width, y: bounds.minY + place.along)
            }
            subview.place(at: CGPoint(x: origin.x + offset.width, y: origin.y + offset.height), proposal: place.proposal)
        }
    }

    private func arrange(_ length: CGFloat, _ subviews: Subviews) -> (places: [Int: Place], thickness: CGFloat) {
        let before = isUp ? room.inside.top : room.inside.leading, after = isUp ? room.inside.bottom : room.inside.trailing
        let scale = dimension.fitted(max(length - before - after, 0)), step = scale.isCategory ? abs(scale.step1) : 0
        let isInset = preset == .inset
        func at(_ value: Int, _ isCentered: Bool) -> CGFloat? { scale.place(values[value], isCentered: isCentered).map { $0 + before } }

        var labels: [(index: Int, value: Int, label: _AxisPart.Label, isCentered: Bool)] = [], ticks: [(index: Int, value: Int, isCentered: Bool, length: AxisTick.Length)] = []
        for (index, subview) in subviews.enumerated() {
            guard let (value, kind) = subview[Key.self] else { continue }
            switch kind {
            case .tick(let isCentered, let length, _): ticks.append((index, value, isCentered, length))
            case .label(let label): labels.append((index, value, label, label.isCentered ?? scale.isCategory))
            case .grid: break
            }
        }
        // Numbers and dates stand beside their ticks, which go on to the end of the label: a day begins at its line. So do those between names.
        let isBeside = !isUp && !isInset && (preset == .extended || preset == .automatic)
        func tickLength(_ length: AxisTick.Length) -> CGFloat? {
            switch length.kind {
            case .automatic: isBeside && labels.contains { $0.label.anchor == nil } ? nil : 4
            case .fixed(let points): points
            case .label, .longestLabel: nil
            }
        }
        let shortTicks = ticks.compactMap { tickLength($0.length) }.max() ?? 0

        var places: [Int: Place] = [:], reach: [Int: CGFloat] = [:], thickness: CGFloat = 0, widest: CGFloat = 0
        var shown: [(Place, _AxisPart.Label, isCentered: Bool, value: Int)] = []
        for item in labels {
            guard let point = at(item.value, item.isCentered) else { continue }
            // Nothing lies between the last value and the end that it stands at.
            if item.isCentered, values.count > 1, !scale.isCategory, values[item.value].next == values[item.value].value.datum { continue }
            // Nothing begins where the scale ends.
            if isBeside, !item.isCentered, item.label.anchor == nil, item.value > 0, abs(point - before - max(scale.start, scale.end)) < 1 { continue }
            let label = item.label, subview = subviews[item.index]
            // How much a label may take that stands between two values.
            let band = item.isCentered ? scale.isCategory ? step : at(item.value, false).map { abs(point - $0) * 2 } ?? 0 : 0
            var proposal = ProposedViewSize.unspecified, size = subview.sizeThatFits(.unspecified)
            /// Asks for less than it would like. Of a text two lines are read well, more leave no room for the plot.
            func limit(width: CGFloat, lines: CGFloat) {
                guard size.width > width else { return }
                proposal = ProposedViewSize(width: width, height: size.height * lines)
                size = subview.sizeThatFits(proposal)
            }
            var keepsToBand = false
            if isUp {
                let around = item.isCentered && band > 0 ? band : abs(step)
                limit(width: max(room.most.width - (label.horizontalSpacing ?? shortTicks + 4), 0), lines: around >= size.height * 2 ? 2 : 1)
            } else {
                switch label.collision.way {
                // Names stand below their bars as long as there is room for more than a letter or two.
                case .automatic where scale.isCategory && band >= size.height * 1.8, .truncate:
                    keepsToBand = true
                    limit(width: max((band > 0 ? band : abs(length) / CGFloat(max(values.count, 1))) - 2, 0), lines: 2)
                default: limit(width: abs(length), lines: 2)
                }
                if size.height > room.most.height {
                    proposal = ProposedViewSize(width: proposal.width, height: room.most.height)
                    size = subview.sizeThatFits(proposal)
                }
            }
            let anchor = label.anchor ?? (isUp ? UnitPoint(x: 0, y: isInset ? 1 : 0.5) : UnitPoint(x: isBeside && !item.isCentered ? 0 : 0.5, y: 0))
            let gap: CGFloat = isUp ? 0 : isBeside && !item.isCentered && label.anchor == nil ? 4 : 0
            var along = isUp ? point - anchor.y * size.height + (label.verticalSpacing ?? 0) : point - anchor.x * size.width + (label.horizontalSpacing ?? gap)
            var away = isUp ? label.horizontalSpacing ?? (shortTicks > 0 ? shortTicks + 3 : 4) : label.verticalSpacing ?? (shortTicks > 0 ? shortTicks + 2 : 4)
            if isInset {
                if isUp, label.verticalSpacing == nil { along -= 1 }
                away = -away - (isUp ? size.width : size.height)
            }
            // Not beyond the chart, and not beyond the plot where it is to be aligned with it.
            // At the side they stand in the middle of their lines, also those that reach over the top.
            let (low, high) = preset == .aligned ? (0, 0) : isUp ? (.infinity, .infinity) : (room.gutters.leading, room.gutters.trailing)
            let extent = isUp ? size.height : size.width
            if extent < length + low + high { along = min(max(along, -low), length + high - extent) }
            shown.append((Place(index: item.index, along: along, away: away, size: size, proposal: proposal, keepsToBand: keepsToBand), label, item.isCentered, item.value))
        }
        // The most important first; of those the first.
        var taken: [(CGFloat, CGFloat)] = []
        func priority(_ label: _AxisPart.Label) -> Double { switch label.collision.way { case .greedy(let priority, _): priority; case .disabled: .infinity; default: 0 } }
        for (place, label, _, value) in shown.enumerated().sorted(by: { (priority($0.element.1), -$0.offset) > (priority($1.element.1), -$1.offset) }).map(\.element) {
            let extent = isUp ? place.size.height : place.size.width
            var space: CGFloat? = isUp ? 0 : 4
            switch label.collision.way {
            case .greedy(_, let wanted): space = wanted ?? space
            case .automatic: if place.keepsToBand { space = nil }
            case .truncate, .disabled: space = nil
            }
            if let space, taken.contains(where: { place.along < $0.1 + space && $0.0 < place.along + extent + space }) { continue }
            if extent > 0 { taken.append((place.along, place.along + extent)) }
            places[place.index] = place
            reach[value] = place.away + (isUp ? place.size.width : place.size.height)
            if label.takesRoom, !isInset, extent > 0 { thickness = max(thickness, reach[value]!) }
            if isUp { widest = max(widest, place.size.width) }
        }
        // Labels of several widths are aligned with each other: towards the plot, or as they want.
        if isUp {
            for (place, label, _, _) in shown {
                guard places[place.index] != nil, let part = label.alignment?.part.x else { continue }
                places[place.index]!.away += (widest - place.size.width) * (edge == .leading ? 1 - part : part)
            }
        }
        let longest = reach.values.max() ?? 0
        for tick in ticks {
            guard let point = at(tick.value, tick.isCentered) else { continue }
            var extent = tickLength(tick.length) ?? 0
            switch tick.length.kind {
            case .label(let more): extent = max((reach[tick.value] ?? 0) + more, 0)
            case .longestLabel(let more): extent = max(longest + more, 0)
            case .automatic where tickLength(tick.length) == nil: extent = longest
            default: break
            }
            let width = subviews[tick.index].sizeThatFits(.unspecified)
            let size = isUp ? CGSize(width: extent, height: width.height) : CGSize(width: width.width, height: extent)
            let thick = isUp ? size.height : size.width, middle = room.sharp(point, thick)
            places[tick.index] = Place(index: tick.index, along: middle - thick / 2, away: 0, size: size, proposal: ProposedViewSize(size))
            if !isInset { thickness = max(thickness, extent) }
        }
        return (places, thickness)
    }
}
