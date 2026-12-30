import Foundation

/// Says what a chart shows, for those who do not see it.
public protocol AXChartDescriptorRepresentable {
    /// Asked for once, as long as the view is the same one.
    func makeChartDescriptor() -> AXChartDescriptor
    /// Brings it up to date with the view and its environment.
    func updateChartDescriptor(_ descriptor: AXChartDescriptor)
}
extension AXChartDescriptorRepresentable { public func updateChartDescriptor(_ descriptor: AXChartDescriptor) {} }
extension View {
    /// The view is a chart, with these values. A page has them as a table that belongs to the view.
    nonisolated public func accessibilityChartDescriptor<R: AXChartDescriptorRepresentable>(_ representable: R) -> some View { modifier(ChartDescriptionModifier(representable: representable)) }
}

private struct ChartDescriptionModifier<R: AXChartDescriptorRepresentable>: ViewModifier {
    let representable: R
    @State private var made = Made()
    @MainActor private final class Made {
        private var descriptor: AXChartDescriptor?, changes = 0
        private(set) var table: ChartTable!
        nonisolated init() {}
        func bring(_ representable: R) -> ChartTable {
            if let descriptor { representable.updateChartDescriptor(descriptor) } else { descriptor = representable.makeChartDescriptor() }
            // Another chart may have been what changed: then the table stays the same one, and nothing is sent.
            if table == nil || changes != _AXChanges.count {
                changes = _AXChanges.count
                let now = ChartTable(descriptor!)
                if table?.title != now.title || table?.json != now.json { table = now }
            }
            return table
        }
    }
    func body(content: Content) -> some View { content.saying(.chart(made.bring(PartStorage.installed(representable)))) }
}

/// The values of a chart as texts, as the page is given them (`valdi_glass/web/page_accessibility.mjs`).
final class ChartTable: Equatable, @unchecked Sendable {
    /// What the chart is called where nothing else is said of it.
    let title: String?
    let json: String
    static func == (a: ChartTable, b: ChartTable) -> Bool { a === b }

    init(_ chart: AXChartDescriptor) {
        title = chart.title.flatMap { $0.isEmpty ? nil : $0 }
        let axes = [chart.xAxis] + (chart.yAxis.map { [$0] } ?? []) + chart.additionalAxes
        func said(_ value: AXDataPointValue?, _ axis: any AXDataAxisDescriptor) -> String {
            guard let value else { return "" }
            return value.category ?? (axis as? AXNumericDataAxisDescriptor)?.valueDescriptionProvider(value.number) ?? value.number.formatted()
        }
        var parts: [String: Any] = ["columns": axes.map(\.title)]
        if let title { parts["title"] = title }
        if let summary = chart.summary, !summary.isEmpty { parts["summary"] = summary }
        // From where to where the numbers go is what a listener cannot see from the first of them.
        parts["ranges"] = axes.map { axis in (axis as? AXNumericDataAxisDescriptor).map { [$0.valueDescriptionProvider($0.range.lowerBound), $0.valueDescriptionProvider($0.range.upperBound)] } ?? [] }
        parts["series"] = chart.series.map { series -> [String: Any] in
            ["name": series.name ?? "", "rows": series.dataPoints.map { point -> [String] in
                let values = [point.xValue] + (chart.yAxis == nil ? [] : [point.yValue]) + point.additionalValues.map { $0 }
                var row = zip(axes, values).map { said($1, $0) }
                if let label = point.label, !label.isEmpty { row[0] = [row[0], label].filter { !$0.isEmpty }.joined(separator: ", ") }
                return row
            }]
        }
        json = SpokenDetails.json(parts) ?? "{}"
    }
}
