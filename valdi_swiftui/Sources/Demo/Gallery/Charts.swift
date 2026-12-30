import Charts
import SwiftUI

/// Charts that change, that answer a finger and that scroll.
struct ChartsGallery: View {
    private struct Sale: Identifiable {
        var city: String, day: Int, count: Double
        var id: String { "\(city) \(day)" }
        var date: Date { Calendar.current.date(from: DateComponents(year: 2024, month: 3, day: day))! }
    }
    @State private var seed = 1
    @State private var isStacked = true
    @State private var day: Date?
    @State private var range: ClosedRange<Int>?
    @State private var angle: Double?
    @State private var start = Calendar.current.date(from: DateComponents(year: 2024, month: 3, day: 8))!

    private func value(_ index: Int) -> Double { Double((index * 7919 + seed * 104_729) % 97) }
    private var sales: [Sale] { ["Cupertino", "Lisbon", "Kyoto"].enumerated().flatMap { city, name in (1...7).map { Sale(city: name, day: $0, count: 20 + value(city * 7 + $0)) } } }
    private let parts = [("Glazed", 38.0), ("Plain", 24), ("Berry", 20), ("Maple", 11), ("Other", 7)]

    var body: some View {
        NavigationStack {
            List {
                Section("Changes") {
                    HStack {
                        Button("Other numbers") { withAnimation(.easeInOut(duration: 0.6)) { seed += 1 } }.accessibilityIdentifier("shuffle")
                        Spacer()
                        Toggle("Stacked", isOn: $isStacked.animation()).fixedSize()
                    }
                    .buttonStyle(.borderless)
                    bars.frame(height: 220)
                    lines.frame(height: 200)
                }
                Section("Selection") {
                    selectable.frame(height: 220)
                    ranged.frame(height: 160)
                    ring.frame(height: 220)
                }
                Section("Scrolling") { scrolling.frame(height: 200) }
                Section("Right to left") { bars.frame(height: 200).environment(\.layoutDirection, .rightToLeft) }
                Section("Ten thousand points") { many.frame(height: 200) }
            }
            .navigationTitle("Charts")
        }
    }

    private var bars: some View {
        Chart(sales) { sale in
            if isStacked {
                BarMark(x: .value("Day", sale.date, unit: .day), y: .value("Sales", sale.count)).foregroundStyle(by: .value("City", sale.city))
            } else {
                BarMark(x: .value("Day", sale.date, unit: .day), y: .value("Sales", sale.count)).foregroundStyle(by: .value("City", sale.city)).position(by: .value("City", sale.city))
            }
        }
        .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true) } }
    }
    private var lines: some View {
        Chart(sales) { LineMark(x: .value("Day", $0.date), y: .value("Sales", $0.count)).foregroundStyle(by: .value("City", $0.city)).symbol(by: .value("City", $0.city)).interpolationMethod(.catmullRom) }
    }
    private var selectable: some View {
        Chart {
            ForEach(sales.filter { $0.city == "Lisbon" }) { LineMark(x: .value("Day", $0.date, unit: .day), y: .value("Sales", $0.count)).symbol(.circle) }
            if let day {
                RuleMark(x: .value("Selected", day, unit: .day)).foregroundStyle(.gray.opacity(0.4)).zIndex(-1)
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(alignment: .leading) {
                            Text(day, format: .dateTime.month().day()).font(.caption).foregroundStyle(.secondary)
                            Text(sales.first { $0.city == "Lisbon" && Calendar.current.isDate($0.date, inSameDayAs: day) }?.count ?? 0, format: .number).font(.headline).accessibilityIdentifier("selected")
                        }
                        .padding(8)
                        .background(.background.secondary, in: .rect(cornerRadius: 8))
                    }
            }
        }
        .chartXSelection(value: $day)
        .padding(.top, 50)
    }
    private var ranged: some View {
        Chart(0..<40, id: \.self) { index in
            BarMark(x: .value("Index", index), y: .value("Value", value(index))).foregroundStyle(range.map { $0.contains(index) } ?? true ? Color.indigo : .indigo.opacity(0.25))
        }
        .chartXSelection(range: $range)
        .chartXAxisLabel(range.map { "\($0.lowerBound) – \($0.upperBound)" } ?? "Drag to select")
    }
    private var chosen: String? {
        var sum = 0.0
        return angle.flatMap { angle in parts.first { sum += $0.1; return angle <= sum }?.0 }
    }
    private var ring: some View {
        Chart(parts, id: \.0) { name, count in
            SectorMark(angle: .value("Share", count), innerRadius: .ratio(0.6), angularInset: 1.5).cornerRadius(5).foregroundStyle(by: .value("Kind", name)).opacity(chosen == nil || chosen == name ? 1 : 0.3)
        }
        .chartAngleSelection(value: $angle)
        .chartBackground { proxy in
            GeometryReader { space in
                if let frame = proxy.plotFrame { Text(chosen ?? "Tap a part").font(.headline).position(x: space[frame].midX, y: space[frame].midY) }
            }
        }
    }
    private var scrolling: some View {
        Chart(1..<61, id: \.self) { BarMark(x: .value("Day", Calendar.current.date(from: DateComponents(year: 2024, month: 3, day: $0))!, unit: .day), y: .value("Steps", value($0) * 100)) }
            .chartScrollableAxes(.horizontal)
            .chartXVisibleDomain(length: 14 * 24 * 3600)
            .chartScrollPosition(x: $start)
            .chartScrollTargetBehavior(.valueAligned(matching: DateComponents(hour: 0)))
    }
    private static let points: [(x: Double, y: Double)] = (0..<10_000).map { index in
        let turn = Double(index), radius = Double(index % 977)
        return (x: sin(turn * 1.7) * radius, y: cos(turn * 2.3) * radius)
    }
    private var many: some View {
        Chart { PointPlot(Self.points, x: .value("x", \.x), y: .value("y", \.y)).symbolSize(4).opacity(0.5) }
    }
}
