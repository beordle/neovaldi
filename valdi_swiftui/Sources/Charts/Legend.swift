import SwiftUI

/// What the looks of the marks stand for.
struct Legend: View {
    let model: ChartModel
    /// Beside the plot its entries stand below each other.
    private var isUpright: Bool { model.settings.legend.position.edge(.bottom)?.isVertical == true }

    static func isNeeded(_ model: ChartModel) -> Bool { model.colors != nil || model.symbols != nil || model.lines != nil || model.sizes?.isContinuous == false }

    private struct Entry: Identifiable { var id: _Datum, text: Text, style: StyleBox?, symbol: (any ChartSymbolShape)?, line: StrokeStyle?, area: CGFloat? }
    /// Looks that stand for the same values are shown together.
    private var groups: [(id: Int, entries: [Entry])] {
        var groups: [[Entry]] = []
        func add<Look>(_ scale: LookScale<Look>?, _ change: (inout Entry, Look) -> Void) {
            guard let scale, !scale.isContinuous, !scale.categories.isEmpty else { return }
            let place = groups.firstIndex { $0.map(\.id) == scale.categories } ?? groups.count
            if place == groups.count {
                groups.append(scale.categories.map { Entry(id: $0, text: model.spoken(Encoded(scale.label ?? .string(""), $0, isKey: scale.isKey)), style: nil, symbol: nil, line: nil, area: nil) })
            }
            for index in groups[place].indices { if let look = scale.look(groups[place][index].id) { change(&groups[place][index], look) } }
        }
        add(model.colors) { $0.style = $1 }
        add(model.symbols) { $0.symbol = $1 }
        add(model.lines) { $0.line = $1 }
        add(model.sizes) { $0.area = $1 }
        return groups.enumerated().map { ($0, $1) }
    }
    var body: some View {
        if let content = model.settings.legend.content { content } else {
            Flow(isUpright: isUpright) {
                ForEach(groups, id: \.id) { group in ForEach(group.entries) { entry in view(entry) } }
                if let colors = model.colors, colors.isContinuous { bar(colors) }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .besidePlot()
            .accessibilityElement(children: .contain)
        }
    }
    private func view(_ entry: Entry) -> some View {
        HStack(spacing: 5) {
            Group {
                let style = entry.style?.shown ?? AnyShapeStyle(.secondary)
                if let line = entry.line, entry.symbol == nil {
                    Path { $0.move(to: CGPoint(x: 0, y: 4)); $0.addLine(to: CGPoint(x: 20, y: 4)) }.stroke(style, style: line).frame(width: 20, height: 8)
                } else {
                    let side = entry.area.map { min(max($0.squareRoot(), 4), 14) } ?? 8
                    AnyChartSymbolShape(entry.symbol ?? BasicChartSymbolShape.circle).fill(style).frame(width: side, height: side)
                }
            }
            .accessibilityHidden(true)
            entry.text.lineLimit(1)
        }
    }
    /// From the least to the most.
    private func bar(_ colors: LookScale<StyleBox>) -> some View {
        let isDate = if case .date? = model.marks.lazy.compactMap(\.styleValue).first?.datum { true } else { false }
        func text(_ value: Double) -> Text { model.spoken(Encoded(.string(""), isDate ? .date(value) : .number(value), isKey: false)) }
        let stops = (0...8).map { PlotGeometry.between(colors.looks, Double($0) / 8).style as? Color ?? .blue }
        return HStack(spacing: 5) {
            text(colors.lower)
            RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing)).frame(width: 80, height: 6).accessibilityHidden(true)
            text(colors.upper)
        }
    }
}
/// One after another, in as many lines as it takes and as there is room for: what does not fit is left out.
private struct Flow: Layout {
    let isUpright: Bool
    var spacing = CGSize(width: 8, height: 4)
    private func lines(_ width: CGFloat, _ height: CGFloat, _ subviews: Subviews) -> (places: [CGPoint], size: CGSize) {
        var places: [CGPoint] = [], at = CGPoint.zero, high: CGFloat = 0, wide: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if at.x > 0, isUpright || at.x + size.width > width + 0.01 { (at, high) = (CGPoint(x: 0, y: at.y + high + spacing.height), 0) }
            if at.y > 0, at.y + size.height > height + 0.01 { return (places, CGSize(width: wide, height: at.y - spacing.height)) }
            places.append(at)
            (wide, high) = (max(wide, at.x + size.width), max(high, size.height))
            at.x += size.width + spacing.width
        }
        return (places, CGSize(width: wide, height: at.y + high))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { lines(proposal.width ?? .infinity, proposal.height ?? .infinity, subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let places = lines(bounds.width, bounds.height, subviews).places
        for (index, subview) in subviews.enumerated() {
            guard index < places.count else { subview.leaveOut(); continue }
            subview.place(at: CGPoint(x: bounds.minX + places[index].x, y: bounds.minY + places[index].y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}
