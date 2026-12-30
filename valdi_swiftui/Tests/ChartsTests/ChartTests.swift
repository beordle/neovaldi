import Foundation
import Testing
@testable import Charts
@testable import SwiftUI

/// A chart on the screen: what is read and seen of it, what a finger does, and what changes.
@MainActor struct ChartTests {
    struct Sale { var day: String, count: Double, city = "Lisbon" }
    private let sales = [Sale(day: "Mon", count: 3), Sale(day: "Tue", count: 7), Sale(day: "Wed", count: 5)]
    private func shown<V: View>(_ size: CGSize = CGSize(width: 340, height: 220), @ViewBuilder _ view: @escaping () -> V) -> Screen { Screen(size) { Live(content: view) } }
    /// What its content reads has it made again.
    private struct Live<Content: View>: View {
        let content: () -> Content
        var body: some View { content() }
    }
    /// What a screen reader or a test finds: label, value and place.
    private func read(_ screen: Screen) -> [(label: String, value: String, place: CGRect)] {
        screen.all.filter { $0.attributes["accessibilityNavigation"] as? String == "leaf" && $0.isRead }.compactMap { node in
            (node.attributes["accessibilityLabel"] as? String).map { ($0, node.attributes["accessibilityValue"] as? String ?? "", node.place) }
        }
    }
    private func shapes(_ screen: Screen, _ color: Color) -> [RecordingBackend.Node] { screen.all.filter { $0.name == "shape" && $0.attributes["fillColor"] as? String == color.resolved(in: EnvironmentValues()).css } }

    @Test func marksAreRead() {
        let screen = shown { [sales] in Chart(sales, id: \.day) { BarMark(x: .value("Day", $0.day), y: .value("Sales", $0.count)).foregroundStyle(by: .value("City", $0.city)) } }
        let all = read(screen)
        #expect(all.map(\.label) == ["Day, Mon", "Day, Tue", "Day, Wed"] && all.map(\.value) == ["Sales, 3, City, Lisbon", "Sales, 7, City, Lisbon", "Sales, 5, City, Lisbon"])
        #expect(all[1].place.height > all[2].place.height && all[0].place.maxY == all[1].place.maxY)
        #expect(screen.texts.contains("Lisbon"), "The legend")
        #expect(screen.boxes(.blue).count == 4, "Three bars, and the symbol of the legend")
        let own = shown { Chart { PointMark(x: .value("x", 1), y: .value("y", 2)).accessibilityLabel("here").accessibilityValue("there").accessibilityIdentifier("dot"); PointMark(x: .value("x", 1), y: .value("y", 3)).accessibilityHidden(true) } }
        #expect(read(own).map(\.label) == ["here"] && read(own)[0].value == "there" && own.all.contains { $0.attributes["accessibilityId"] as? String == "dot" })
        func value(_ value: Double) -> String { read(shown { Chart { PointMark(x: .value("x", 1), y: .value("y", value)) } })[0].value }
        #expect(value(0.0004) == "y, 0.0004" && value(1e-7) != "y, 0" && value(1_234_567.891) == "y, 1,234,567.891" && value(0) == "y, 0" && value(-0.012345) == "y, -0.0123")
        #expect(read(shown { Chart(0..<5000, id: \.self) { PointMark(x: .value("x", $0), y: .value("y", $0)) } }).count == 100, "Nobody listens to thousands")
    }
    @Test func labelsStandAtTheirValues() {
        let screen = shown { [sales] in Chart(sales, id: \.day) { BarMark(x: .value("Day", $0.day), y: .value("Sales", $0.count)) } }
        for (day, bar) in zip(["Mon", "Tue", "Wed"], read(screen)) { #expect(abs(screen.text(day).midX - bar.place.midX) < 0.01 && screen.text(day).minY > bar.place.maxY) }
        // Beside the plot, at the end of a line of text.
        #expect(screen.text("0").minX > read(screen)[2].place.maxX && screen.text("0").maxX <= 340)
        // The topmost stands in the middle of its line, which is at the edge of the chart.
        #expect(abs(screen.text("8").midY) < 0.01)
        #expect(abs(screen.text("0").midY - read(screen)[0].place.maxY) < 0.6)
        let mirrored = shown { [sales] in Chart(sales, id: \.day) { BarMark(x: .value("Day", $0.day), y: .value("Sales", $0.count)) }.environment(\.layoutDirection, .rightToLeft) }
        #expect(mirrored.text("Mon").minX > mirrored.text("Wed").maxX && mirrored.text("0").maxX < mirrored.text("Wed").minX)
    }
    /// Measured on Apple's system, in points.
    @Test func partsOfAChartHaveTheirDistances() {
        let screen = shown(CGSize(width: 300, height: 200)) {
            Chart(0..<9, id: \.self) { LineMark(x: .value("x", $0), y: .value("y", $0)).foregroundStyle(by: .value("Kind", $0 < 5 ? "aa" : "bb")) }.chartXScale(domain: 0...8).chartYScale(domain: 0...8)
        }
        let labels = screen.all.filter { $0.name == "label" }, y = labels.first { $0.place.minX > 280 && $0.attributes["value"] as? String == "0" }!.place, legend = screen.text("aa")
        // Labels at the side are as wide as they are, 4 from the plot, and all of the axis takes whole points.
        let plot = CGRect(x: 0, y: 0, width: y.minX - 4, height: y.midY)
        #expect(plot.width == 300 - 10 && screen.all.contains { $0.attributes["font"] as? String == "system 11.0" })
        // Below the plot 4 to the labels, each 4 beside its line; then 6 to the legend, whose entries are 8 apart.
        let x = labels.map(\.place).filter { $0.minY > plot.maxY && $0.maxY < legend.minY - 1 }.sorted { $0.minX < $1.minX }
        #expect(x.first?.minX == 4 && x.allSatisfy { $0.minY == plot.maxY + 4 } && legend.minY == plot.maxY + 15 + 6 && legend.maxY == 200)
        #expect(legend.height == 11 && screen.text("bb").minX - legend.maxX == 8 + 8 + 5)
    }
    /// Whatever is said of where it stands.
    @Test func aLegendStaysHidden() {
        @MainActor func texts(_ change: @escaping (AnyView) -> some View) -> [String] {
            shown { change(AnyView(Chart { BarMark(x: .value("x", 1)).foregroundStyle(by: .value("Kind", "own")) }.chartXAxis(.hidden).chartYAxis(.hidden))) }.texts
        }
        #expect(texts { $0.chartLegend(position: .bottom, spacing: 8) } == ["own"])
        #expect(texts { $0.chartLegend(position: .bottom, spacing: 8).chartLegend(.hidden) } == [])
        #expect(texts { $0.chartLegend(.hidden).chartLegend(position: .top) } == [])
        #expect(texts { $0.chartLegend(position: .top) { Text(verbatim: "mine") }.chartLegend(.hidden) } == [])
    }
    @Test func anAxisStaysHidden() {
        func texts(_ change: @escaping (AnyView) -> some View) -> [String] { shown { change(AnyView(Chart { PointMark(x: .value("x", "a"), y: .value("y", 5)) }.chartLegend(.hidden))) }.texts }
        #expect(texts { $0.chartXAxis { AxisMarks { _ in AxisValueLabel("own") } }.chartXAxis(.hidden).chartYAxis(.hidden) } == [])
        #expect(texts { $0.chartXAxis(.hidden).chartXAxis { AxisMarks { _ in AxisValueLabel("own") } }.chartYAxis(.hidden) } == [])
    }
    @Test func axesAsAnAppWantsThem() {
        let screen = shown { [sales] in
            Chart(sales, id: \.day) { BarMark(x: .value("Day", $0.day), y: .value("Sales", $0.count)) }
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 5, 10]) { value in
                        AxisGridLine()
                        AxisValueLabel { Text(verbatim: "\(value.as(Int.self)!) of \(value.index + 1)/\(value.count)") }
                    }
                }
                .chartXAxisLabel("Days")
        }
        #expect(screen.texts == ["0 of 1/3", "5 of 2/3", "10 of 3/3", "Days"])
        #expect(screen.text("0 of 1/3").maxX < read(screen)[0].place.minX)
        // An axis that marks more than the data have makes the scale as long.
        #expect(abs(read(screen)[1].place.height / (screen.text("0 of 1/3").midY - screen.text("10 of 3/3").midY) - 0.7) < 0.01)
        let formatted = shown { Chart(0..<5, id: \.self) { LineMark(x: .value("x", $0), y: .value("Share", Double($0) / 4)) }.chartYAxis { AxisMarks(format: FloatingPointFormatStyle<Double>.Percent(), values: [0, 0.5, 1]) } }
        #expect(formatted.texts.contains("50%"))
    }
    @Test func labelsThatDoNotFitAreLeftOut() {
        let screen = shown(CGSize(width: 200, height: 200)) {
            Chart(0..<10, id: \.self) { LineMark(x: .value("x", $0), y: .value("y", $0)) }
                .chartXAxis { AxisMarks(values: Array(0..<10)) { value in AxisValueLabel { Text(verbatim: "label \(value.index)") } } }
        }
        let labels = screen.all.filter { ($0.attributes["value"] as? String)?.hasPrefix("label") == true }.map(\.place).sorted { $0.minX < $1.minX }
        #expect(labels.count > 1 && labels.count < 10 && zip(labels, labels.dropFirst()).allSatisfy { $0.maxX < $1.minX } && labels.allSatisfy { $0.minX >= 0 && $0.maxX <= 200 })
    }
    /// Every label is within the chart, but for half of one at the side, and the marks keep some room, however large the text and however long the names are.
    @Test func thePlotKeepsItsRoom() {
        let names = ["Beijing Chaoyang", "Shanghai", "Guangzhou Tianhe", "Shenzhen", "Chengdu", "Hangzhou"]
        func check(_ size: DynamicTypeSize, _ what: String, _ least: CGFloat, @ViewBuilder _ chart: @escaping () -> some View) {
            let screen = shown(CGSize(width: 361, height: 200)) { chart().dynamicTypeSize(size) }
            let texts = screen.all.filter { $0.name == "label" }.map(\.place), bars = read(screen).map(\.place)
            #expect(texts.allSatisfy { $0.minX > -0.5 && $0.maxX < 361.5 && $0.minY > -0.5 - ($0.minX > 300 ? $0.height / 2 : 0) && $0.maxY < 200.5 }, "\(what) \(size): \(texts)")
            for (index, text) in texts.enumerated() { #expect(!texts.dropFirst(index + 1).contains { $0.insetBy(dx: 0.5, dy: 0.5).intersects(text.insetBy(dx: 0.5, dy: 0.5)) }, "\(what) \(size)") }
            let plot = bars.reduce(CGRect.null) { $0.union($1) }
            #expect(min(plot.width, plot.height) > least, "\(what) \(size): \(plot)")
        }
        for size in [DynamicTypeSize.large, .xxxLarge, .accessibility3, .accessibility5] {
            check(size, "legend", 45) { Chart(names, id: \.self) { BarMark(x: .value("Day", $0.count % 2 == 0 ? "a" : "b"), y: .value("n", 5)).foregroundStyle(by: .value("City", $0)) }.chartXAxisLabel("Day").chartYAxisLabel("Sales") }
            check(size, "names below", 80) { Chart(names, id: \.self) { BarMark(x: .value("City", $0), y: .value("n", 5)) } }
            check(size, "names beside", 150) { Chart(names, id: \.self) { BarMark(x: .value("n", 5), y: .value("City", $0 + " and a rather long description of this place")) } }
        }
        // Of too narrow bars some have no name, and none is cut at the edge.
        let screen = shown(CGSize(width: 361, height: 200)) { Chart(0..<18, id: \.self) { BarMark(x: .value("x", "Category \($0)"), y: .value("y", 1)) } }
        #expect(screen.text("Category 0").minX >= 0 && screen.text("Category 0").width > 40 && screen.texts.filter { $0.hasPrefix("Category") }.count > 2)
    }
    @Test func thousandsOfMarksAreFewElements() {
        for isBar in [true, false] {
            let screen = shown { Chart(0..<10_000, id: \.self) { if isBar { BarMark(x: .value("x", $0), y: .value("y", $0 % 97)) } else { PointMark(x: .value("x", $0), y: .value("y", $0 % 97)) } } }
            #expect(screen.all.count < 500 && screen.all.filter { $0.name == "ExternalTextureView" }.count == 1, "\(screen.all.count)")
        }
    }
    /// What is written at the marks that others are cut to cuts them as well.
    @Test func aMaskHasItsNotes() {
        let screen = shown {
            Chart {
                RectangleMark().foregroundStyle(.red).mask { PointMark(x: .value("x", 5), y: .value("y", 5)).symbolSize(20).annotation(spacing: 0) { Text(verbatim: "note") } }
            }
            .chartXScale(domain: 0...10).chartYScale(domain: 0...10).chartXAxis(.hidden).chartYAxis(.hidden)
        }
        let note = screen.text("note")
        // Above all of the point, which is 5 high.
        #expect(abs(note.midX - 170) < 0.6 && abs(note.maxY - 107.5) < 0.6, "\(note)")
    }
    /// Without a size to go by it is as wide as it is high.
    @Test func aChartHasASize() {
        let screen = shown { Chart { PointMark(x: .value("x", 5), y: .value("y", 5)) }.aspectRatio(contentMode: .fit).background(.red) }
        #expect(screen.boxes(.red).map(\.size) == [CGSize(width: 220, height: 220)])
    }
    @Test func aLegendAndNone() {
        func texts(_ change: @escaping (AnyView) -> some View) -> [String] {
            shown { change(AnyView(Chart(["a", "b"], id: \.self) { SectorMark(angle: .value("n", 1)).foregroundStyle(by: .value("Kind", $0)) })) }.texts
        }
        #expect(texts { $0 } == ["a", "b"] && texts { $0.chartLegend(.hidden) } == [] && texts { $0.chartLegend { Text(verbatim: "own") } } == ["own"])
        let beside = shown { Chart(["a", "b"], id: \.self) { SectorMark(angle: .value("n", 1)).foregroundStyle(by: .value("Kind", $0)) }.chartLegend(position: .trailing) }
        #expect(beside.text("a").minX > 300)
    }

    // MARK: The proxy

    @MainActor final class Box { var proxy: ChartProxy?, frame = CGRect.zero }
    private func scatter(_ box: Box) -> some View {
        Chart { PointMark(x: .value("x", 2), y: .value("y", 5)); PointMark(x: .value("x", 10), y: .value("y", 10)) }
            .chartXScale(domain: 0...10).chartYScale(domain: 0...10)
            .chartOverlay { proxy in GeometryReader { space in
                let _ = (box.proxy, box.frame) = (proxy, proxy.plotFrame.map { space[$0] } ?? .zero)
                if let place = proxy.position(for: (x: 2, y: 5)), let frame = proxy.plotFrame { Color.red.frame(width: 2, height: 2).position(x: place.x + space[frame].minX, y: place.y + space[frame].minY) }
            } }
    }
    @Test func whatLiesWhere() {
        let box = Box(), screen = shown { [self] in scatter(box) }
        let point = read(screen)[0].place, proxy = box.proxy!
        #expect(abs(screen.boxes(.red)[0].midX - point.midX) < 0.01 && abs(screen.boxes(.red)[0].midY - point.midY) < 0.01)
        #expect(proxy.plotSize.width == box.frame.width && box.frame.maxX < 335 && proxy.position(forX: 10.0) == proxy.plotSize.width && proxy.position(forY: 0) == proxy.plotSize.height)
        #expect(proxy.value(atX: proxy.plotSize.width / 2, as: Double.self) == 5 && proxy.value(atY: 0, as: Int.self) == 10 && proxy.xDomain(dataType: Int.self) == [0, 10])
        #expect(proxy.value(at: CGPoint(x: 0, y: 0), as: (Double, Double).self)! == (0, 10))
        #expect(proxy.position(forX: "a") == nil && proxy.plotContainerFrame != nil)
        #expect(proxy.angle(at: CGPoint(x: proxy.plotSize.width, y: proxy.plotSize.height / 2)) == .degrees(90))
        screen.session.resize(CGSize(width: 500, height: 300), safeArea: EdgeInsets())
        screen.settle()
        #expect(box.proxy!.plotSize.width > 450 && abs(screen.boxes(.red)[0].midX - read(screen)[0].place.midX) < 0.01, "It follows the size")
    }

    // MARK: Fingers

    @Observable final class Model { var day: String?; var range: ClosedRange<Int>?; var angle: Double?; var start = 10; var bonus = 0.0; var names = ["a", "b"] }
    private func drag(_ screen: Screen, _ points: [CGPoint], ends: Bool = true) {
        let node = screen.touched(at: points[0]).last { $0.attributes["onTouch"] != nil || $0.attributes["onDrag"] != nil }!, name = node.attributes["onTouch"] != nil ? "onTouch" : "onDrag"
        for (index, point) in (points + (ends ? [points.last!] : [])).enumerated() {
            screen.clock.time += 0.05
            let state = index == 0 ? 0 : index < points.count ? 1 : 2
            screen.session.event(element: node.id, name: name, arguments: """
            [{"state": \(state), "x": \(point.x - node.place.minX), "y": \(point.y - node.place.minY), "absoluteX": \(point.x), "absoluteY": \(point.y), "deltaX": \(point.x - points[0].x), "deltaY": \(point.y - points[0].y), "eventTime": \(screen.clock.time), "pointerLocations": [{"x": \(point.x - node.place.minX), "y": \(point.y - node.place.minY)}]}]
            """)
            screen.session.update()
        }
    }
    @Test func aFingerSelects() {
        let model = Model()
        var heard: [String?] = []
        let screen = shown { [sales] in
            Chart(sales, id: \.day) { BarMark(x: .value("Day", $0.day), y: .value("Sales", $0.count)) }.chartXSelection(value: Binding { model.day } set: { model.day = $0; heard.append($0) })
        }
        let bars = read(screen).map(\.place)
        drag(screen, [CGPoint(x: bars[0].midX, y: 50), CGPoint(x: bars[1].midX, y: 60), CGPoint(x: 1000, y: 60)])
        #expect(heard == ["Mon", "Tue", "Wed", nil], "\(heard)")
    }
    @Test func aFingerSelectsARangeAndAPart() {
        let model = Model()
        let screen = shown { Chart(0..<10, id: \.self) { BarMark(x: .value("x", $0), y: .value("y", 5)) }.chartXSelection(range: Binding { model.range } set: { model.range = $0 }) }
        let bars = read(screen).map(\.place)
        drag(screen, [CGPoint(x: bars[7].midX, y: 50), CGPoint(x: bars[2].midX, y: 50)], ends: false)
        #expect(model.range == 2...7)
        let ring = shown(CGSize(width: 200, height: 200)) { Chart([1.0, 3], id: \.self) { SectorMark(angle: .value("n", $0)) }.chartAngleSelection(value: Binding { model.angle } set: { model.angle = $0 }) }
        drag(ring, [CGPoint(x: 150, y: 100)])
        #expect(abs(model.angle! - 1) < 1e-6, "It stays when the finger is gone")
    }
    private func scrolling(_ model: Model) -> some View {
        Chart(0..<100, id: \.self) { BarMark(x: .value("x", $0), y: .value("y", 5)) }
            .chartXScale(domain: 0...100).chartScrollableAxes(.horizontal).chartXVisibleDomain(length: 20)
            .chartScrollPosition(x: Binding { model.start } set: { model.start = $0 })
            .chartXSelection(value: Binding { model.angle } set: { model.angle = $0 })
    }
    @Test func aLongChartScrolls() {
        let model = Model(), screen = shown { [self] in scrolling(model) }
        let scroll = screen.all.first { $0.name == "scroll" }!, page = scroll.place.width
        let bars = read(screen).map(\.place)
        #expect(abs(bars[30].midX - bars[10].midX - page) < 0.5, "So many are seen at once")
        #expect(scroll.number("contentOffsetX") > 0 && abs(scroll.number("contentOffsetX") - page / 2) < 0.6, "\(scroll.attributes)")
        #expect(screen.text("4").minX > scroll.place.maxX, "The other axis stays")
        screen.scroll(to: CGPoint(x: page * 2, y: 0))
        #expect(model.start == 40)
        let before = screen.all.first { $0.name == "scroll" }!.number("contentOffsetX")
        for step in 1...6 {
            screen.scroll(to: CGPoint(x: page * 2 + CGFloat(step) * 7, y: 0))
            screen.session.update()
            screen.settle()
            let sent = screen.all.first { $0.name == "scroll" }!.number("contentOffsetX")
            #expect(sent == before && model.start == Int((40 + Double(step) * 7 * 20 / page).rounded()), "It is not brought back from where the user has it: \(sent)")
        }
        model.start = 0
        screen.session.update()
        screen.settle()
        #expect(screen.all.first { $0.name == "scroll" }!.number("contentOffsetX") == 0)
    }
    /// However long it is, its axis is there where one looks, and costs no more for what lies elsewhere.
    @Test func theAxisOfAVeryLongChart() {
        let calendar = ScaleTests.calendar("America/New_York"), first = calendar.date(from: DateComponents(year: 2021, month: 1, day: 1))!
        let screen = shown {
            Chart(0..<1200, id: \.self) { BarMark(x: .value("Day", calendar.date(byAdding: .day, value: $0, to: first)!, unit: .day, calendar: calendar), y: .value("n", $0 % 7)) }
                .chartScrollableAxes(.horizontal).chartXVisibleDomain(length: 7 * 86400)
                .chartXAxis { AxisMarks(values: .stride(by: .day)) { value in AxisGridLine(); AxisValueLabel { Text(verbatim: "d\(value.index)") } } }
                .environment(\.calendar, calendar)
        }
        func seen() -> [String] {
            let scroll = screen.all.first { $0.name == "scroll" }!, from = scroll.number("contentOffsetX")
            return screen.all.filter { ($0.attributes["value"] as? String)?.hasPrefix("d") == true && $0.isRead }.sorted { $0.place.minX < $1.place.minX }.filter { $0.place.minX - scroll.place.minX >= at(from) - 1 && $0.place.maxX - scroll.place.minX <= at(from) + scroll.place.width + 1 }.map { $0.attributes["value"] as! String }
        }
        var labels: Int { screen.texts.filter { $0.hasPrefix("d") }.count }
        var place: CGFloat?
        func at(_ sent: CGFloat) -> CGFloat { place ?? sent }
        #expect(seen().first == "d0" && seen().count >= 6 && labels < 60, "\(seen()) \(labels)")
        let page = screen.all.first { $0.name == "scroll" }!.place.width
        place = page * 150
        screen.scroll(to: CGPoint(x: page * 150, y: 0))
        #expect(seen().count >= 6 && seen().first == "d1050" && labels < 60, "\(seen())")
    }
    /// Each path is drawn from where it begins: in a frame as long as the whole chart the engine drew no line at all.
    @Test func theLineOfALongChartIsDrawnInItsOwnPlace() {
        let screen = shown {
            Chart(0..<8760, id: \.self) { LineMark(x: .value("x", $0), y: .value("y", $0 % 7)) }.chartScrollableAxes(.horizontal).chartXVisibleDomain(length: 3)
        }
        let lines = screen.all.filter { $0.name == "shape" && $0.attributes["strokeColor"] as? String == Color.blue.resolved(in: EnvironmentValues()).css }
        #expect(lines.contains { $0.place.minX > 100_000 } && lines.allSatisfy { $0.place.width < 5000 }, "\(lines.count) \(lines.map(\.place.width).max() ?? 0)")
    }
    @Test func asMuchIsSeenAsIsAskedFor() {
        var dimension = Dimension(scale: PositionScale(.date), isAutomatic: true, isUpwards: false)
        (dimension.scale.lower, dimension.scale.upper) = (0, 365 * 86400)
        var settings = ChartSettings.AxisSettings()
        settings.visibleLength = 3600
        #expect(Scrolling.times(dimension, settings, 340) == 8760)
    }
    /// The first bar is seen whole when the chart opens at it, as when it is brought back there.
    @Test func aChartOpensWithAllOfItsFirstBar() {
        for first in [0, 1, 30] {
            let model = Model()
            model.start = first
            let screen = shown { Chart(first..<100, id: \.self) { BarMark(x: .value("x", $0), y: .value("y", 5)) }.chartXScale(domain: .automatic(includesZero: false)).chartScrollableAxes(.horizontal).chartXVisibleDomain(length: 20).chartScrollPosition(x: Binding { model.start } set: { model.start = $0 }) }
            let scroll = screen.all.first { $0.name == "scroll" }!, bar = read(screen)[0].place
            #expect(bar.minX - scroll.place.minX >= scroll.number("contentOffsetX") - 0.5 && model.start == first, "\(first): \(bar) \(scroll.number("contentOffsetX"))")
        }
    }
    @Test func scrollingComesToRestAtValues() {
        var scale = PositionScale(.linear)
        (scale.lower, scale.upper, scale.start, scale.end) = (0, 100, 0, 1000)
        let units = ValueAlignedChartScrollTargetBehavior(unit: 5, majorAlignment: .unit(20), limitBehavior: .never)
        func stop(_ offset: CGFloat, _ start: CGFloat, _ limited: Bool = false) -> CGFloat { ValueAlignedChartScrollTargetBehavior.stop(offset, from: start, 200, scale, units.x, limited) }
        #expect(stop(73, 50) == 50 && stop(78, 50) == 100 && stop(430, 0) == 400 && stop(430, 0, true) == 200 && stop(5000, 700) == 800)
        let calendar = ScaleTests.calendar("America/New_York")
        var days = PositionScale(.date)
        (days.lower, days.upper) = (calendar.date(from: DateComponents(year: 2024, month: 3, day: 9))!.timeIntervalSinceReferenceDate, calendar.date(from: DateComponents(year: 2024, month: 3, day: 12))!.timeIntervalSinceReferenceDate)
        (days.start, days.end, days.calendar) = (0, 71, calendar)
        // The second of these days has 23 hours.
        #expect(abs(ValueStops.matching(DateComponents(hour: 0)).nearest(45, days) - 47) < 0.01 && abs(ValueStops.matching(DateComponents(hour: 0)).nearest(26, days) - 24) < 0.01)
    }

    // MARK: Changes

    private func changing(_ model: Model) -> some View {
        Chart(model.names, id: \.self) { name in
            BarMark(x: .value("Name", name), y: .value("Count", (name == "a" ? 5 : 10) + model.bonus)).foregroundStyle(by: .value("Name", name))
                .annotation { if model.day != nil { Text(verbatim: "top of \(name)") } }
            if let day = model.day { RuleMark(x: .value("Name", day)).foregroundStyle(.red) }
        }
        .chartYScale(domain: 0...40)
    }
    @Test func numbersThatChangeMove() {
        let model = Model(), screen = shown { [self] in changing(model) }
        func ids() -> [UInt32] { screen.all.filter { $0.attributes["background"] as? String == Color.blue.resolved(in: EnvironmentValues()).css }.map(\.id) }
        let before = ids()
        #expect(screen.animates { withAnimation(.linear(duration: 1)) { model.bonus = 20 } }.contains { $0.hasSuffix("height") })
        screen.settle()
        #expect(!before.isEmpty && ids() == before, "The same bar, elsewhere")
    }
    @Observable final class Curve { var values = [1.0, 1, 1, 1]; var width = 2.0 }
    /// A line and the area below it, whatever each is painted with and however thick the line is.
    @Test func aLineAndItsAreaMoveTogether() {
        let curve = Curve(), screen = shown {
            Chart(0..<4, id: \.self) {
                AreaMark(x: .value("x", $0), y: .value("y", curve.values[$0])).foregroundStyle(Gradient(colors: [.blue, .red])).interpolationMethod(.cardinal)
                LineMark(x: .value("x", $0), y: .value("y", curve.values[$0])).lineStyle(StrokeStyle(lineWidth: curve.width)).foregroundStyle(.green).interpolationMethod(.cardinal)
            }
            .chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(domain: 0...100)
        }
        /// Where the line and the area begin at the left, down from the top of the chart.
        func tops() -> (line: CGFloat, area: CGFloat) {
            func points(_ paint: String) -> [CGPoint] {
                let node = screen.all.first { $0.name == "shape" && $0.attributes[paint] != nil }!, numbers = node.attributes["path"] as! [Double]
                var points: [CGPoint] = []
                Path(numbers: numbers).forEach { switch $0 { case .move(let to), .line(let to), .curve(let to, _, _), .quadCurve(let to, _): points.append(to); case .closeSubpath: break } }
                return points.map { CGPoint(x: node.place.minX + $0.x * node.place.width / numbers[0], y: node.place.minY + $0.y * node.place.height / numbers[1]) }
            }
            let line = points("fillColor").sorted { $0.x < $1.x }.prefix(2)
            return (line.map(\.y).reduce(0, +) / 2, points("fillGradient")[0].y)
        }
        #expect(abs(tops().line - tops().area) < 0.1)
        screen.clock.isWatched = true
        // One after the other, each while the last is still on its way, and then all are lifted once more.
        for index in 0..<4 {
            withAnimation(.interactiveSpring(response: 0.8, dampingFraction: 0.8)) { curve.values[index] = 80 }
            for _ in 0..<3 {
                screen.pass(0.02)
                // The line begins across its first way, and so a little beside it.
                #expect(abs(tops().line - tops().area) < 4, "\(tops())")
            }
        }
        #expect(tops().line > 60 && tops().line < 210, "On its way")
        screen.settle()
        #expect(abs(tops().line - 44) < 0.5 && abs(tops().area - 44) < 0.5)
    }
    /// Numbers that look random, and are the same each time.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
    /// Whatever a chart went through, it is the one that is made anew of the same data.
    @Test(arguments: 1...(ProcessInfo.processInfo.environment["REBUILD_SEEDS"].flatMap(Int.init) ?? 6)) func aChangedChartIsAsOneMadeAnew(seed: Int) {
        var random = Dice(state: UInt64(seed)), last = ""
        let model = Model()
        func open() -> Screen { shown(CGSize(width: 340, height: 600)) { [self] in VStack { changing(model); scrolling(model); scatter(Box()) } } }
        func described(_ screen: Screen) -> [String] {
            func describe(_ node: RecordingBackend.Node, _ depth: Int) -> [String] {
                let attributes = node.attributes.filter { $0.key != "contentOffsetAnimated" && !($0.key.hasPrefix("contentOffset") && node.number($0.key) == 0) }.sorted { $0.key < $1.key }.map { $0.key == "contentOffsetX" ? "\($0.key)=\(node.number($0.key).rounded())" : "\($0.key)=\($0.value)" }.joined(separator: " ")
                return ["\(String(repeating: " ", count: depth))\(node.name) \(attributes)"] + node.children.flatMap { describe($0, depth + 1) }
            }
            screen.settle()
            return describe(screen.backend.root!, 0)
        }
        let screen = open()
        for step in 0..<12 {
            func change() {
                let kind = Int.random(in: 0..<5, using: &random)
                switch kind {
                case 0: model.names = Array(["a", "b", "c", "d"].shuffled(using: &random).prefix(Int.random(in: 0...4, using: &random)))
                case 1: model.bonus = Double(Int.random(in: 0..<30, using: &random))
                case 2: model.day = [nil, "a", "z"].randomElement(using: &random)!
                case 3: model.start = Int.random(in: 0..<80, using: &random)
                default: model.angle = Double.random(in: 0..<9, using: &random)
                }
                last += " \(kind)"
            }
            if Bool.random(using: &random) { last += "~"; withAnimation { change() } } else { change() }
            screen.session.update()
            if Bool.random(using: &random) { screen.pass(0.1) }
            let there = described(screen), wanted = described(open())
            guard there == wanted else {
                let line = zip(there, wanted).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? 0
                Issue.record("Step \(step) of\(last), names \(model.names), day \(model.day ?? "-"), bonus \(model.bonus), start \(model.start): \(there.count) and \(wanted.count)\n\(there[max(line - 3, 0)..<min(line + 3, there.count)].joined(separator: "\n"))\nwanted\n\(wanted[max(line - 3, 0)..<min(line + 3, wanted.count)].joined(separator: "\n"))")
                return
            }
        }
    }
    /// A number that changes does not have the other charts of a page made again, and asks for no text again that it does not change.
    @Test func whatAChangeCosts() {
        let model = Model()
        let screen = shown(CGSize(width: 340, height: 660)) { [self] in VStack { changing(model); scatter(Box()); scatter(Box()) } }
        screen.settle()
        model.bonus = 3
        screen.session.update()
        #expect(screen.backend.created == 0 && screen.backend.changed < 20, "\(screen.backend.created) made, \(screen.backend.changed) changed")
    }
}
