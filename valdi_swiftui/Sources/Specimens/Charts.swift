import Charts
import SwiftUI

extension Specimen {
    /// Charts of each kind of mark, with the axes, scales and looks that they get by themselves and with those an app wants.
    @MainActor static var charts: [Specimen] {
        [
            Specimen("charts-bars") { BarsPage() },
            Specimen("charts-bar-groups") { BarGroupsPage() },
            Specimen("charts-lines") { LinesPage() },
            Specimen("charts-areas") { AreasPage() },
            Specimen("charts-points") { PointsPage() },
            Specimen("charts-sectors") { SectorsPage() },
            Specimen("charts-rectangles") { RectanglesPage() },
            Specimen("charts-dates") { DatesPage() },
            Specimen("charts-axes") { AxesPage() },
            Specimen("charts-scales") { ScalesPage() },
            Specimen("charts-annotations") { AnnotationsPage() },
            Specimen("charts-scrolling") { ScrollingPage() },
            Specimen("charts-functions") { FunctionsPage() },
        ]
    }
}

// MARK: - Data

private struct Sale: Identifiable {
    var city: String, day: Int, count: Int
    var id: String { city + "\(day)" }
    var date: Date { Date.at(2024, 3, day) }
    static let days = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
    var weekday: String { Sale.days[(day - 1) % 7] }
    static let all: [Sale] = [("北京", [54, 42, 88, 74, 38, 120, 96]), ("上海", [81, 90, 52, 72, 84, 84, 137]), ("广州", [30, 48, 61, 33, 70, 92, 58])].flatMap { city, counts in
        counts.enumerated().map { Sale(city: city, day: $0 + 1, count: $1) }
    }
    static let oneCity = Array(all.prefix(7))
}
private extension Date {
    static func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date { Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }
}
/// The same numbers every time, that look like chance.
private func noise(_ index: Int, _ salt: Int = 0) -> Double {
    let value = sin(Double(index * 127 + salt * 311) * 12.9898) * 43758.5453
    return value - value.rounded(.down)
}

private struct Page<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 24) { content }.padding(20) }
    }
}
private struct Titled<Content: View>: View {
    let title: String, height: CGFloat
    let content: Content
    init(_ title: String, height: CGFloat = 200, @ViewBuilder content: () -> Content) { (self.title, self.height, self.content) = (title, height, content()) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content.frame(height: height).mark(title)
        }
    }
}

// MARK: - Pages

private struct BarsPage: View {
    var body: some View {
        Page {
            Titled("名称的条形") { Chart(Sale.oneCity) { BarMark(x: .value("日", $0.weekday), y: .value("销量", $0.count)) } }
            Titled("按城市堆叠") { Chart(Sale.all) { BarMark(x: .value("日", $0.weekday), y: .value("销量", $0.count)).foregroundStyle(by: .value("城市", $0.city)) } }
            Titled("横向的条形", height: 240) { Chart(Sale.oneCity) { BarMark(x: .value("销量", $0.count), y: .value("日", $0.weekday)) } }
            Titled("一条里的几部分", height: 70) {
                Chart(Sale.all.filter { $0.day == 1 }) { BarMark(x: .value("销量", $0.count)).foregroundStyle(by: .value("城市", $0.city)) }
            }
        }
    }
}
private struct BarGroupsPage: View {
    var body: some View {
        Page {
            Titled("并排") {
                Chart(Sale.all.filter { $0.day < 5 }) {
                    BarMark(x: .value("日", $0.weekday), y: .value("销量", $0.count)).foregroundStyle(by: .value("城市", $0.city)).position(by: .value("城市", $0.city))
                }
            }
            Titled("各占几成") { Chart(Sale.all) { BarMark(x: .value("日", $0.weekday), y: .value("销量", $0.count), stacking: .normalized).foregroundStyle(by: .value("城市", $0.city)) } }
            Titled("正与负") {
                Chart(1..<13, id: \.self) { month in
                    BarMark(x: .value("月", month), y: .value("盈亏", (noise(month) - 0.45) * 100)).foregroundStyle(noise(month) > 0.45 ? Color.green : .red)
                }
            }
            Titled("圆角与宽度") { Chart(Sale.oneCity) { BarMark(x: .value("日", $0.weekday), y: .value("销量", $0.count), width: 16).foregroundStyle(Color.indigo.gradient).cornerRadius(6) } }
        }
    }
}
private struct LinesPage: View {
    var body: some View {
        Page {
            Titled("一条线") { Chart(0..<30, id: \.self) { LineMark(x: .value("日", $0), y: .value("温度", 12 + noise($0) * 10)) } }
            Titled("几条线和记号") {
                Chart(Sale.all) {
                    LineMark(x: .value("日", $0.date, unit: .day), y: .value("销量", $0.count)).foregroundStyle(by: .value("城市", $0.city)).symbol(by: .value("城市", $0.city)).interpolationMethod(.catmullRom)
                }
            }
            Titled("线的样子") {
                Chart(Sale.all) { LineMark(x: .value("日", $0.weekday), y: .value("销量", $0.count)).lineStyle(by: .value("城市", $0.city)).foregroundStyle(.teal) }
            }
            Titled("阶梯与平滑") {
                Chart(0..<10, id: \.self) { index in
                    LineMark(x: .value("x", index), y: .value("y", noise(index)), series: .value("s", "a")).interpolationMethod(.stepCenter).foregroundStyle(.orange)
                    LineMark(x: .value("x", index), y: .value("y", noise(index)), series: .value("s", "b")).interpolationMethod(.monotone).foregroundStyle(.purple)
                }
            }
        }
    }
}
private struct AreasPage: View {
    private func warmth(_ series: String) -> some ChartContent {
        ForEach(0..<25) { hour in AreaMark(x: .value("时", hour), y: .value("度", 14 - 8 * cos(Double(hour - 3) / 12 * .pi)), series: .value("列", series), stacking: .unstacked) }.interpolationMethod(.catmullRom)
    }
    var body: some View {
        Page {
            Titled("堆叠的面积") { Chart(Sale.all) { AreaMark(x: .value("日", $0.date), y: .value("销量", $0.count)).foregroundStyle(by: .value("城市", $0.city)) } }
            Titled("渐变下的线") {
                Chart(0..<24, id: \.self) { hour in
                    AreaMark(x: .value("时", hour), y: .value("用量", 20 + noise(hour) * 30)).foregroundStyle(LinearGradient(colors: [.blue.opacity(0.5), .blue.opacity(0)], startPoint: .top, endPoint: .bottom)).interpolationMethod(.monotone)
                    LineMark(x: .value("时", hour), y: .value("用量", 20 + noise(hour) * 30)).interpolationMethod(.monotone)
                }
            }
            Titled("最低到最高") {
                Chart(1..<13, id: \.self) { month in
                    AreaMark(x: .value("月", Date.at(2024, month, 1)), yStart: .value("最低", noise(month) * 10), yEnd: .value("最高", 14 + noise(month, 1) * 10)).opacity(0.3)
                    LineMark(x: .value("月", Date.at(2024, month, 1)), y: .value("平均", 7 + (noise(month) + noise(month, 1)) * 5))
                }
            }
            Titled("夜里的气温") {
                Chart {
                    warmth("气温").foregroundStyle(.linearGradient(colors: [.teal, .orange], startPoint: .bottom, endPoint: .top))
                    ForEach([0, 18], id: \.self) { night in
                        RectangleMark(xStart: .value("时", night), xEnd: .value("时", night + 6)).opacity(0.4).mask { warmth("夜 \(night)") }
                    }
                    RuleMark(x: .value("时", 18)).foregroundStyle(.indigo).lineStyle(StrokeStyle(lineWidth: 2)).annotation(position: .top) { Image(systemName: "moon.fill").font(.caption).foregroundStyle(.indigo) }
                }
                .chartYScale(domain: 0...30)
            }
            Titled("以中线堆叠") { Chart(Sale.all) { AreaMark(x: .value("日", $0.date), y: .value("销量", $0.count), stacking: .center).foregroundStyle(by: .value("城市", $0.city)).interpolationMethod(.cardinal) } }
        }
    }
}
private struct PointsPage: View {
    var body: some View {
        Page {
            Titled("三类的点", height: 260) {
                Chart(0..<60, id: \.self) { index in
                    PointMark(x: .value("长", 30 + noise(index) * 30), y: .value("宽", 10 + noise(index, 1) * 12)).foregroundStyle(by: .value("种类", ["甲", "乙", "丙"][index % 3])).symbol(by: .value("种类", ["甲", "乙", "丙"][index % 3]))
                }
                .chartXScale(domain: .automatic(includesZero: false))
            }
            Titled("大小", height: 220) {
                Chart(0..<16, id: \.self) { PointMark(x: .value("x", noise($0)), y: .value("y", noise($0, 2))).symbolSize(by: .value("人口", noise($0, 3) * 100)).foregroundStyle(.pink.opacity(0.6)) }
            }
            Titled("深浅", height: 220) {
                Chart(0..<80, id: \.self) { PointMark(x: .value("x", noise($0)), y: .value("y", noise($0, 2))).foregroundStyle(by: .value("高度", noise($0, 3) * 100)) }
            }
        }
    }
}
private struct SectorsPage: View {
    private let parts = [("甲", 40), ("乙", 25), ("丙", 18), ("丁", 12), ("戊", 5)]
    var body: some View {
        Page {
            Titled("圆饼", height: 240) { Chart(parts, id: \.0) { SectorMark(angle: .value("份", $0.1)).foregroundStyle(by: .value("名", $0.0)) } }
            Titled("圆环", height: 240) {
                Chart(parts, id: \.0) { SectorMark(angle: .value("份", $0.1), innerRadius: .ratio(0.618), angularInset: 1.5).cornerRadius(5).foregroundStyle(by: .value("名", $0.0)) }
                    .chartLegend(position: .trailing, alignment: .center)
            }
        }
    }
}
private struct RectanglesPage: View {
    var body: some View {
        Page {
            Titled("热图", height: 240) {
                Chart {
                    ForEach(0..<7, id: \.self) { day in
                        ForEach(0..<12, id: \.self) { hour in
                            RectangleMark(x: .value("时", "\(hour * 2)"), y: .value("日", Sale.days[day]), width: .ratio(1), height: .ratio(1)).foregroundStyle(by: .value("次数", noise(day * 12 + hour) * 40))
                        }
                    }
                }
            }
            Titled("开盘与收盘") {
                Chart(0..<20, id: \.self) { day in
                    let open = 50 + noise(day) * 20, close = 50 + noise(day + 1) * 20
                    RuleMark(x: .value("日", day), yStart: .value("低", min(open, close) - 4), yEnd: .value("高", max(open, close) + 4)).foregroundStyle(open < close ? .green : .red)
                    RectangleMark(x: .value("日", day), yStart: .value("开", open), yEnd: .value("收", close), width: 6).foregroundStyle(open < close ? .green : .red)
                }
                .chartYScale(domain: .automatic(includesZero: false))
            }
            Titled("甘特图") {
                Chart(0..<5, id: \.self) { index in
                    BarMark(xStart: .value("始", index * 3), xEnd: .value("终", index * 3 + 4 + index), y: .value("任务", "任务 \(index + 1)"))
                }
            }
        }
    }
}
private struct DatesPage: View {
    var body: some View {
        Page {
            Titled("一天的每小时") { Chart(0..<24, id: \.self) { BarMark(x: .value("时", Date.at(2024, 3, 5, $0), unit: .hour), y: .value("步", noise($0) * 900)) } }
            Titled("一个月的每天") { Chart(1..<32, id: \.self) { BarMark(x: .value("日", Date.at(2024, 5, $0), unit: .day), y: .value("步", 2000 + noise($0) * 9000)) } }
            Titled("一年的每月") { Chart(1..<13, id: \.self) { BarMark(x: .value("月", Date.at(2024, $0, 1), unit: .month), y: .value("步", 100_000 + noise($0) * 90000)) } }
            Titled("许多年") { Chart(1990..<2025, id: \.self) { LineMark(x: .value("年", Date.at($0, 1, 1)), y: .value("人", 1_100_000 + Double($0 - 1990) * 9000)) } }
        }
    }
}
private struct AxesPage: View {
    private var chart: some View { Chart(Sale.oneCity) { LineMark(x: .value("日", $0.date), y: .value("销量", $0.count)) } }
    var body: some View {
        Page {
            Titled("每天一格") {
                chart.chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                    }
                }
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
            }
            Titled("自己的标签") {
                chart.chartYAxis {
                    AxisMarks(values: [0, 50, 100, 150]) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 3])).foregroundStyle(.orange)
                        AxisValueLabel { if let count = value.as(Int.self) { Text("\(count) 件").foregroundStyle(count == 150 ? .red : .primary) } }
                    }
                }
            }
            Titled("坐标轴的名称") { chart.chartXAxisLabel("三月的日子").chartYAxisLabel("卖出的件数") }
            Titled("没有坐标轴", height: 80) { chart.chartXAxis(.hidden).chartYAxis(.hidden) }
            Titled("图的底色") { chart.chartPlotStyle { $0.background(.blue.opacity(0.08)).border(.blue.opacity(0.4)) } }
        }
    }
}
private struct ScalesPage: View {
    var body: some View {
        Page {
            Titled("对数") { Chart(0..<9, id: \.self) { LineMark(x: .value("x", $0), y: .value("y", pow(3, Double($0)))) }.chartYScale(type: .log) }
            Titled("定下的范围") { Chart(Sale.oneCity) { PointMark(x: .value("日", $0.day), y: .value("销量", $0.count)) }.chartXScale(domain: 0...8).chartYScale(domain: 20...140) }
            Titled("两端留白") { Chart(Sale.oneCity) { LineMark(x: .value("日", $0.day), y: .value("销量", $0.count)).symbol(.circle) }.chartXScale(range: .plotDimension(padding: 24)) }
            Titled("定下的颜色") {
                Chart(Sale.all) { BarMark(x: .value("日", $0.weekday), y: .value("销量", $0.count)).foregroundStyle(by: .value("城市", $0.city)) }
                    .chartForegroundStyleScale(["北京": Color.red, "上海": .mint, "广州": .brown])
            }
        }
    }
}
private struct AnnotationsPage: View {
    var body: some View {
        Page {
            Titled("条形上的数") {
                Chart(Sale.oneCity) { sale in BarMark(x: .value("日", sale.weekday), y: .value("销量", sale.count)).annotation(position: .top) { Text("\(sale.count)").font(.caption2).foregroundStyle(.secondary) } }
            }
            Titled("平均线") {
                Chart {
                    ForEach(Sale.oneCity) { BarMark(x: .value("日", $0.weekday), y: .value("销量", $0.count)).foregroundStyle(.gray.opacity(0.4)) }
                    RuleMark(y: .value("平均", 73)).foregroundStyle(.red).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3])).annotation(position: .top, alignment: .leading) { Text("平均 73").font(.caption).foregroundStyle(.red) }
                }
            }
            Titled("选中的一天") {
                Chart {
                    ForEach(Sale.oneCity) { LineMark(x: .value("日", $0.date, unit: .day), y: .value("销量", $0.count)) }
                    RuleMark(x: .value("选中", Date.at(2024, 3, 7), unit: .day)).foregroundStyle(.gray.opacity(0.5)).offset(yStart: -10).zIndex(-1)
                        .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            Text("3 月 7 日\n96 件").font(.caption).padding(6).background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                        }
                }
                .padding(.top, 40)
            }
            Titled("环里的字", height: 220) {
                Chart([5, 3, 2], id: \.self) { SectorMark(angle: .value("份", $0), innerRadius: .ratio(0.6)).foregroundStyle(by: .value("名", "\($0) 份")).annotation(position: .overlay) { Text("好").foregroundStyle(.white) } }
                    .chartBackground { proxy in GeometryReader { space in if let frame = proxy.plotFrame { Text("共 10 份").position(x: space[frame].midX, y: space[frame].midY) } } }
            }
        }
    }
}
private struct ScrollingPage: View {
    @State private var position = Date.at(2024, 3, 10)
    var body: some View {
        Page {
            Titled("一次看七天") {
                Chart(1..<61, id: \.self) { BarMark(x: .value("日", Date.at(2024, 3, $0), unit: .day), y: .value("步", 2000 + noise($0) * 9000)) }
                    .chartScrollableAxes(.horizontal).chartXVisibleDomain(length: 3600 * 24 * 7).chartScrollPosition(x: $position)
                    .chartScrollTargetBehavior(.valueAligned(matching: DateComponents(hour: 0), majorAlignment: .matching(DateComponents(day: 1))))
            }
            Text(position, format: .dateTime.month().day()).font(.footnote).foregroundStyle(.secondary)
        }
    }
}
private struct FunctionsPage: View {
    var body: some View {
        Page {
            Titled("函数") {
                Chart {
                    LinePlot(x: "x", y: "sin x") { sin($0) }.foregroundStyle(.blue)
                    LinePlot(x: "x", y: "cos x") { cos($0) }.foregroundStyle(.orange)
                }
                .chartXScale(domain: -6...6).chartYScale(domain: -1.5...1.5)
            }
            Titled("函数之间") { Chart { AreaPlot(x: "x", yStart: "低", yEnd: "高", domain: 0...10) { (yStart: sin($0), yEnd: sin($0) + 2) }.foregroundStyle(.teal.opacity(0.4)) } }
            Titled("一次给出数据") { Chart { BarPlot(Sale.all, x: .value("日", \.weekday), y: .value("销量", \.count)).foregroundStyle(by: .value("城市", \.city)) } }
        }
    }
}
