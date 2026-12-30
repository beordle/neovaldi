import SwiftUI

/// What the layout of a chart finds out and its parts go by, written before they are placed.
final class ChartRoom: @unchecked Sendable {
    /// Between the plot and the edges of the chart.
    var gutters = EdgeInsets()
    /// Between the edges of the plot and where the scales lie, for annotations.
    var inside = EdgeInsets()
    var plot = CGSize.zero
    /// How much room the axes take.
    var thick = EdgeInsets()
    /// How far labels may reach from the plot.
    var most = CGSize(width: CGFloat.infinity, height: .infinity)
    /// The part of the chart that what stands at one side of the plot may take, as long as it can do with less.
    static let share: CGFloat = 0.4

    /// How large a pixel is: lines begin at one, or they would be blurred.
    let pixel: CGFloat
    init(pixel: CGFloat = 1) { self.pixel = pixel }
    /// Where the middle of a line goes, half of which lies outside of the plot at its ends.
    func sharp(_ at: CGFloat, _ thickness: CGFloat) -> CGFloat { ((at - thickness / 2) / pixel).rounded() * pixel + thickness / 2 }
}
struct Role: LayoutValueKey {
    enum Part {
        case plot
        /// Only measured: it is shown elsewhere.
        case ghost(Edge)
        case axis(Edge), legend(AnnotationPosition, Alignment?, CGFloat?), title(AnnotationPosition, Alignment?, CGFloat?), note(Int, Int), scroller(Axis.Set)
    }
    static var defaultValue: Part { .plot }
}
extension Edge {
    var isVertical: Bool { self == .leading || self == .trailing }
}
/// The sides of a box by the four edges.
extension EdgeInsets { subscript(edge: Edge) -> CGFloat {
    get { switch edge { case .top: top; case .bottom: bottom; case .leading: leading; case .trailing: trailing } }
    set { switch edge { case .top: top = newValue; case .bottom: bottom = newValue; case .leading: leading = newValue; case .trailing: trailing = newValue } }
} }
extension Alignment {
    /// Which part of the free room lies before what is aligned.
    var part: CGPoint {
        CGPoint(x: horizontal == .leading ? 0 : horizontal == .trailing ? 1 : 0.5, y: vertical == .top ? 0 : vertical == .bottom ? 1 : 0.5)
    }
}
extension AnnotationPosition {
    /// The edge that it is beside, where it goes along that edge if nothing else is said, and nil for one that lies over all.
    func edge(_ usual: Edge) -> Edge? {
        switch place {
        case .automatic: usual
        case .overlay: nil
        case .top, .topLeading, .topTrailing: .top
        case .bottom, .bottomLeading, .bottomTrailing: .bottom
        case .leading: .leading
        case .trailing: .trailing
        }
    }
    var alignment: Alignment? {
        switch place { case .topLeading: .topLeading; case .topTrailing: .topTrailing; case .bottomLeading: .bottomLeading; case .bottomTrailing: .bottomTrailing; default: nil }
    }
}

/// Puts the plot between its axes, what they are called and the legend.
struct ChartLayout: Layout {
    nonisolated(unsafe) let model: ChartModel
    nonisolated(unsafe) let x: PlannedAxis?, y: PlannedAxis?
    let room: ChartRoom
    /// How many times longer than what is seen the plot is where it scrolls.
    var times = CGSize(width: 1, height: 1)
    /// Of the chart that this one scrolls in, whose axes stand beside it.
    var around: ChartRoom?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { proposal.replacingUnspecifiedDimensions(by: CGSize(width: 200, height: 200)) }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var free = bounds
        /// Takes room at an edge.
        func take(_ edge: Edge, _ length: CGFloat) -> CGRect {
            let length = min(length, edge.isVertical ? free.width : free.height)
            switch edge {
            case .top: defer { free = CGRect(x: free.minX, y: free.minY + length, width: free.width, height: free.height - length) }; return CGRect(x: free.minX, y: free.minY, width: free.width, height: length)
            case .bottom: defer { free.size.height -= length }; return CGRect(x: free.minX, y: free.maxY - length, width: free.width, height: length)
            case .leading: defer { free = CGRect(x: free.minX + length, y: free.minY, width: free.width - length, height: free.height) }; return CGRect(x: free.minX, y: free.minY, width: length, height: free.height)
            case .trailing: defer { free.size.width -= length }; return CGRect(x: free.maxX - length, y: free.minY, width: length, height: free.height)
            }
        }
        // From the outside inwards: the legend, then what the axes are called. Where along the plot they go is known later.
        struct Beside { var subview: LayoutSubview, edge: Edge, place: CGRect, part: CGFloat, size: CGSize }
        var beside: [Beside] = [], over: [(LayoutSubview, Alignment)] = []
        for isLegend in [true, false] {
            for subview in subviews {
                let position: AnnotationPosition, alignment: Alignment?, spacing: CGFloat, usual: Edge, along: CGFloat
                switch subview[Role.self] {
                case .legend(let place, let own, let space) where isLegend: (position, alignment, spacing, usual, along) = (place, own, space ?? 6, .bottom, 0)
                case .title(let place, let own, let space) where !isLegend: (position, alignment, spacing, usual, along) = (place, own, space ?? 4, .bottom, place.place == .top ? 1 : 0)
                default: continue
                }
                guard let edge = position.edge(usual) else { over.append((subview, alignment ?? .center)); continue }
                var size = subview.sizeThatFits(ProposedViewSize(width: edge.isVertical ? nil : free.width, height: edge.isVertical ? free.height : nil))
                let most = CGSize(width: free.width * ChartRoom.share, height: free.height * ChartRoom.share)
                if edge.isVertical ? size.width > most.width : size.height > most.height { size = subview.sizeThatFits(edge.isVertical ? ProposedViewSize(width: most.width, height: free.height) : ProposedViewSize(width: free.width, height: most.height)) }
                let place = take(edge, (edge.isVertical ? size.width : size.height) + spacing), part = (alignment ?? position.alignment)?.part
                beside.append(Beside(subview: subview, edge: edge, place: place, part: part.map { edge.isVertical ? $0.y : $0.x } ?? (edge.isVertical ? (isLegend ? 0 : 0.5) : along), size: size))
            }
        }
        // The axes at the sides first: how wide the plot is decides how high the labels below it are.
        var axes: [(LayoutSubview, Edge, isGhost: Bool)] = subviews.compactMap {
            switch $0[Role.self] { case .axis(let edge): ($0, edge, false); case .ghost(let edge): ($0, edge, true); default: nil }
        }
        room.most = around?.most ?? CGSize(width: free.width * ChartRoom.share, height: free.height * ChartRoom.share)
        axes.sort { $0.1.isVertical && !$1.1.isVertical }
        func thickness(_ axis: LayoutSubview, _ edge: Edge) -> CGFloat {
            let size = axis.sizeThatFits(edge.isVertical ? ProposedViewSize(width: nil, height: max(free.height * times.height, 0)) : ProposedViewSize(width: max(free.width * times.width, 0), height: nil))
            return (edge.isVertical ? size.width : size.height).rounded(.up)
        }
        var thick = EdgeInsets()
        for edge in [Edge.leading, .trailing] { thick[edge] = axes.filter { $0.1 == edge }.map { thickness($0.0, edge) }.max() ?? 0 }
        for edge in [Edge.leading, .trailing] where thick[edge] > 0 { _ = take(edge, thick[edge]) }
        for edge in [Edge.top, .bottom] {
            if let around { thick[edge] = around.thick[edge]; continue }
            thick[edge] = axes.filter { $0.1 == edge }.map { thickness($0.0, edge) }.max() ?? 0
            // The outermost labels at the side reach beyond the plot by half their height, and not over what the axes are called.
            if thick.leading + thick.trailing > 0, beside.contains(where: { $0.edge == edge }) { thick[edge] = max(thick[edge], 6) }
        }
        for edge in [Edge.top, .bottom] where thick[edge] > 0 { _ = take(edge, thick[edge]) }

        var plot = free
        for subview in subviews { if case .plot = subview[Role.self] { plot.size = subview.sizeThatFits(ProposedViewSize(free.size)) } }
        (room.plot, room.thick) = (plot.size, thick)
        room.gutters = EdgeInsets(top: plot.minY - bounds.minY, leading: plot.minX - bounds.minX, bottom: bounds.maxY - plot.maxY, trailing: bounds.maxX - plot.maxX)
        let notes = subviews.compactMap { subview in if case .note(let mark, let note) = subview[Role.self] { (subview, model.marks[mark].notes[note], mark) } else { nil } }
        // Beside an axis that stands still, all stays where it is.
        room.inside = around != nil ? EdgeInsets() : inside(notes.map { ($0.0.sizeThatFits(.unspecified), $0.1, $0.2) }, plot.size)
        place(notes, plot)
        for subview in subviews {
            switch subview[Role.self] {
            case .plot: subview.place(at: plot.origin, proposal: ProposedViewSize(plot.size))
            case .scroller(let along):
                var place = plot
                if along.contains(.horizontal) { place = CGRect(x: place.minX, y: place.minY - thick.top, width: place.width, height: place.height + thick.top + thick.bottom) }
                if along.contains(.vertical) { place = CGRect(x: place.minX - thick.leading, y: place.minY, width: place.width + thick.leading + thick.trailing, height: place.height) }
                subview.place(at: place.origin, proposal: ProposedViewSize(place.size))
            case .ghost: subview.leaveOut()
            case .axis(let edge):
                switch edge {
                case .top: subview.place(at: CGPoint(x: plot.minX, y: plot.minY), anchor: .bottomLeading, proposal: ProposedViewSize(width: plot.width, height: nil))
                case .bottom: subview.place(at: CGPoint(x: plot.minX, y: plot.maxY), proposal: ProposedViewSize(width: plot.width, height: nil))
                case .leading: subview.place(at: CGPoint(x: plot.minX, y: plot.minY), anchor: .topTrailing, proposal: ProposedViewSize(width: nil, height: plot.height))
                case .trailing: subview.place(at: CGPoint(x: plot.maxX, y: plot.minY), proposal: ProposedViewSize(width: nil, height: plot.height))
                }
            default: break
            }
        }
        for item in beside {
            // Along the plot, and as far as the chart goes where it is larger than that.
            let isUp = item.edge.isVertical, size = item.size
            let along = isUp ? plot.minY + (plot.height - size.height) * item.part : bounds.minX + (bounds.width - size.width) * item.part
            let origin: CGPoint = switch item.edge {
            case .top: CGPoint(x: along, y: item.place.minY)
            case .bottom: CGPoint(x: along, y: item.place.maxY - size.height)
            case .leading: CGPoint(x: item.place.minX, y: along)
            case .trailing: CGPoint(x: item.place.maxX - size.width, y: along)
            }
            item.subview.place(at: origin, proposal: ProposedViewSize(size))
        }
        for (subview, alignment) in over {
            subview.place(at: CGPoint(x: plot.minX + plot.width * alignment.part.x, y: plot.minY + plot.height * alignment.part.y), anchor: UnitPoint(x: alignment.part.x, y: alignment.part.y), proposal: ProposedViewSize(plot.size))
        }
    }

    // MARK: Annotations

    /// How much room annotations need between the edges of the plot and the scales.
    private func inside(_ notes: [(CGSize, Mark.Note, Int)], _ plot: CGSize) -> EdgeInsets {
        var inside = EdgeInsets()
        guard !notes.isEmpty, plot.width > 0, plot.height > 0 else { return inside }
        let geometry = PlotGeometry(model, plot, x: x?.dimension, y: y?.dimension)
        for (size, note, index) in notes {
            guard let box = geometry.form(index)?.box, let edge = note.position.edge(.top) else { continue }
            let mark = model.marks[index], strategy = edge.isVertical ? note.overflow.x : note.overflow.y
            switch strategy.way { case .automatic, .padScale: break; default: continue }
            // Only what goes with the scale gets out of the way when that shrinks.
            guard (edge.isVertical ? mark.x : mark.y).first != nil else { continue }
            let need = (edge.isVertical ? size.width : size.height) + (note.spacing ?? Self.spacing), length = edge.isVertical ? plot.width : plot.height
            let there: CGFloat = switch edge { case .top: box.minY; case .bottom: plot.height - box.maxY; case .leading: box.minX; case .trailing: plot.width - box.maxX }
            guard there < need, there >= -0.5, there < length * 0.9 else { continue }
            inside[edge] = max(inside[edge], min((need - there) / (1 - max(there, 0) / length), length / 2))
        }
        return inside
    }
    static let spacing: CGFloat = 4

    private func place(_ notes: [(LayoutSubview, Mark.Note, Int)], _ plot: CGRect) {
        guard !notes.isEmpty else { return }
        let inside = room.inside, region = CGSize(width: max(plot.width - inside.leading - inside.trailing, 0), height: max(plot.height - inside.top - inside.bottom, 0))
        let geometry = PlotGeometry(model, region, x: x?.dimension, y: y?.dimension, plot: CGRect(x: -inside.leading, y: -inside.top, width: plot.width, height: plot.height))
        for (subview, note, index) in notes {
            guard let box = geometry.form(index)?.box.offsetBy(dx: plot.minX + inside.leading, dy: plot.minY + inside.top) else { subview.leaveOut(); continue }
            let size = subview.sizeThatFits(.unspecified)
            var place = Self.place(size, note, box, isSector: model.marks[index].kind == .sector)
            /// Moves it inside, or as far as it goes.
            func fit(_ start: inout CGFloat, _ length: CGFloat, _ low: CGFloat, _ high: CGFloat) { start = length > high - low ? low : min(max(start, low), high - length) }
            let chart = CGRect(x: plot.minX - room.gutters.leading, y: plot.minY - room.gutters.top, width: plot.width + room.gutters.leading + room.gutters.trailing, height: plot.height + room.gutters.top + room.gutters.bottom)
            for isAcross in [true, false] {
                let boundary: CGRect
                switch (isAcross ? note.overflow.x : note.overflow.y).way {
                case .disabled, .padScale: continue
                case .fit(let wanted): boundary = wanted == .plot ? plot : chart
                case .automatic: boundary = chart
                }
                if isAcross { fit(&place.origin.x, size.width, boundary.minX, boundary.maxX) } else { fit(&place.origin.y, size.height, boundary.minY, boundary.maxY) }
            }
            subview.place(at: place.origin, proposal: .unspecified)
        }
    }
    static func place(_ size: CGSize, _ note: Mark.Note, _ box: CGRect, isSector: Bool) -> CGRect {
        let part = note.alignment.part, space = note.spacing ?? spacing
        let along = CGPoint(x: box.minX + (box.width - size.width) * part.x, y: box.minY + (box.height - size.height) * part.y)
        let origin: CGPoint = switch note.position.place {
        case .automatic where isSector: along
        case .automatic, .top: CGPoint(x: along.x, y: box.minY - space - size.height)
        case .overlay: along
        case .bottom: CGPoint(x: along.x, y: box.maxY + space)
        case .leading: CGPoint(x: box.minX - space - size.width, y: along.y)
        case .trailing: CGPoint(x: box.maxX + space, y: along.y)
        case .topLeading: CGPoint(x: box.minX - space - size.width, y: box.minY - space - size.height)
        case .topTrailing: CGPoint(x: box.maxX + space, y: box.minY - space - size.height)
        case .bottomLeading: CGPoint(x: box.minX - space - size.width, y: box.maxY + space)
        case .bottomTrailing: CGPoint(x: box.maxX + space, y: box.maxY + space)
        }
        return CGRect(origin: origin, size: size)
    }
}

/// Puts the lines of the axes and the marks into the plot.
struct PlotLayout: Layout {
    struct Line { var axis: Axis, value: PlannedValue, isCentered: Bool, offset: CGSize }
    struct Key: LayoutValueKey { static var defaultValue: Line? { nil } }
    let x: Dimension?, y: Dimension?
    let room: ChartRoom
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { proposal.replacingUnspecifiedDimensions(by: CGSize(width: 250, height: 150)) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let inside = room.inside
        let region = CGRect(x: bounds.minX + inside.leading, y: bounds.minY + inside.top, width: max(bounds.width - inside.leading - inside.trailing, 0), height: max(bounds.height - inside.top - inside.bottom, 0))
        let (across, up) = (x?.fitted(region.width), y?.fitted(region.height))
        for subview in subviews {
            guard let line = subview[Key.self] else { subview.place(at: region.origin, proposal: ProposedViewSize(region.size)); continue }
            guard let scale = line.axis == .horizontal ? across : up, var at = scale.place(line.value, isCentered: line.isCentered) else { subview.leaveOut(); continue }
            let size = subview.sizeThatFits(.unspecified)
            at = line.axis == .horizontal ? room.sharp(at + inside.leading, size.width) - inside.leading : room.sharp(at + inside.top, size.height) - inside.top
            if line.axis == .horizontal {
                subview.place(at: CGPoint(x: region.minX + at + line.offset.width, y: bounds.minY + line.offset.height), anchor: .top, proposal: ProposedViewSize(width: nil, height: bounds.height))
            } else {
                subview.place(at: CGPoint(x: bounds.minX + line.offset.width, y: region.minY + at + line.offset.height), anchor: .leading, proposal: ProposedViewSize(width: bounds.width, height: nil))
            }
        }
    }
}
extension PositionScale {
    /// Where the line at a value of an axis goes; or the middle between it and the next. Names are parted where one ends and another begins.
    func place(_ value: PlannedValue, isCentered: Bool) -> CGFloat? {
        if self.isCategory { return band(value.value.datum).map { value.isEnd ? $0.1 : isCentered ? ($0.0 + $0.1) / 2 : $0.0 } }
        guard let at = center(value.value.datum) else { return nil }
        return isCentered ? value.next.flatMap(center).map { (at + $0) / 2 } ?? at : at
    }
}
