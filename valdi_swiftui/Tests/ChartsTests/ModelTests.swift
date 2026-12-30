import Foundation
import SwiftUI
import Testing
@testable import Charts

/// What a chart makes of its marks: which axis is for what, stacks, groups, scales and looks.
@MainActor struct ModelTests {
    private let size = CGSize(width: 400, height: 200)
    private func boxes(_ content: some ChartContent, _ settings: ChartSettings = ChartSettings()) -> [CGRect] {
        let geometry = geometry(ChartModel(content, settings))
        return geometry.model.marks.indices.compactMap { if case .rect(let rect)? = geometry.form($0) { CGRect(x: rect.minX.rounded(), y: rect.minY.rounded(), width: rect.width.rounded(), height: rect.height.rounded()) } else { nil } }
    }
    private func geometry(_ model: ChartModel) -> PlotGeometry { PlotGeometry(model, size, x: model.plan(.horizontal, length: size.width)?.dimension, y: model.plan(.vertical, length: size.height)?.dimension) }
    private func marks(_ model: ChartModel, _ axis: Axis, _ length: CGFloat = 200) -> [Double] {
        model.plan(axis, length: length)?.groups.flatMap { $0.values.filter { !$0.isEnd }.compactMap { if case .number(let value) = $0.value.datum { value } else { nil } } } ?? []
    }
    private let days = ["Mon", "Tue", "Wed", "Thu"]

    @Test func barsStandInTheMiddleOfTheirNames() {
        let content = ForEach(Array(zip(days, [10, 20, 40, 5]).enumerated()), id: \.offset) { BarMark(x: .value("Day", $0.element.0), y: .value("Sales", $0.element.1)) }
        #expect(boxes(content) == [CGRect(x: 15, y: 150, width: 70, height: 50), CGRect(x: 115, y: 100, width: 70, height: 100), CGRect(x: 215, y: 0, width: 70, height: 200), CGRect(x: 315, y: 175, width: 70, height: 25)])
        #expect(marks(ChartModel(content), .vertical) == [0, 10, 20, 30, 40])
    }
    @Test func lyingBarsGoFromTheTop() {
        let content = ForEach(Array(zip(["a", "b"], [30, 60]).enumerated()), id: \.offset) { BarMark(x: .value("Sales", $0.element.1), y: .value("Kind", $0.element.0)) }
        #expect(boxes(content) == [CGRect(x: 0, y: 15, width: 200, height: 70), CGRect(x: 0, y: 115, width: 400, height: 70)])
        #expect(ChartModel(content).valueAxes == [.horizontal, .horizontal])
    }
    private func pair(_ stacking: MarkStackingMethod, _ values: [Int]) -> ForEach<[(offset: Int, element: Int)], Int, some ChartContent> {
        ForEach(Array(values.enumerated()), id: \.offset) { BarMark(x: .value("Day", "Mon"), y: .value("Sales", $0.element), stacking: stacking).foregroundStyle(by: .value("City", "\($0.offset)")) }
    }
    @Test func stacks() {
        func ends(_ stacking: MarkStackingMethod, _ values: [Int]) -> [[Double]] { ChartModel(pair(stacking, values)).stacked.map { [$0!.0, $0!.1] } }
        #expect(ends(.standard, [10, 30, 20]) == [[0, 10], [10, 40], [40, 60]])
        // What is below zero goes down from there.
        #expect(ends(.standard, [10, -5, 20, -7]) == [[0, 10], [0, -5], [10, 30], [-5, -12]])
        #expect(ends(.normalized, [10, 30]) == [[0, 0.25], [0.25, 1]] && ends(.normalized, [0, 0]) == [[0, 0], [0, 0]])
        #expect(ends(.center, [10, 30]) == [[-20, -10], [-10, 20]])
        #expect(ends(.unstacked, [10, 30]) == [[0, 10], [0, 30]])
        #expect(marks(ChartModel(pair(.standard, [10, -5, 20, -7])), .vertical) == [-20, -10, 0, 10, 20, 30])
    }
    @Test func groupsStandBesideEachOther() {
        let content = ForEach(0..<4) { BarMark(x: .value("Day", $0 < 2 ? "Mon" : "Tue"), y: .value("Sales", 10)).position(by: .value("City", $0 % 2 == 0 ? "A" : "B")) }
        let all = boxes(content)
        #expect(all.map(\.minY) == [0, 0, 0, 0], "Beside, not on each other")
        #expect(all[0].maxX <= all[1].minX && all[1].maxX < 200 && all[2].minX > 200)
        // All together take as much of their name as one bar would, and each as much of its part.
        #expect(all[0].width == 49 && all[1].minX - all[0].minX == 70)
        let lying = ForEach(0..<2) { BarMark(x: .value("Sales", 10), y: .value("Day", "Mon")).position(by: .value("City", $0)) }
        #expect(boxes(lying)[0].maxY <= boxes(lying)[1].minY)
    }
    @Test func zeroIsInTheScaleUnlessAnAppSaysOtherwise() {
        let points = ForEach([42.0, 57], id: \.self) { PointMark(x: .value("x", $0), y: .value("y", $0)) }
        #expect(marks(ChartModel(points), .vertical).first == 0)
        var settings = ChartSettings()
        settings.y.domain = AutomaticScaleDomain.automatic(includesZero: false)._domain
        #expect(marks(ChartModel(points, settings), .vertical).first == 40)
        settings.y.domain = AutomaticScaleDomain.automatic(includesZero: false, reversed: true)._domain
        let reversed = geometry(ChartModel(points, settings))
        #expect(reversed.y!.lower > reversed.y!.upper)
        // What the app says is taken as it is.
        settings.y.domain = (0...100)._domain
        let model = geometry(ChartModel(points, settings))
        #expect(model.y!.lower == 0 && model.y!.upper == 100 && model.y!.position(50) == 100)
        settings.y.domain = [100, 0]._domain
        #expect(geometry(ChartModel(points, settings)).y!.position(100) == 200)
        settings.y.domain = AutomaticScaleDomain.automatic(dataType: Double.self) { $0.append(500) }._domain
        #expect(marks(ChartModel(points, settings), .vertical).last! >= 500)
    }
    @Test func aRangeThatLeavesRoom() {
        var settings = ChartSettings()
        settings.x.range = PlotDimensionScaleRange.plotDimension(startPadding: 10, endPadding: 30)._range
        settings.x.domain = (0...10)._domain
        let points = ForEach([0, 10], id: \.self) { PointMark(x: .value("x", $0), y: .value("y", $0)) }
        let scale = geometry(ChartModel(points, settings)).x!
        #expect(scale.position(0) == 10 && scale.position(10) == 370)
        settings.x.range = (CGFloat(50)...CGFloat(150))._range
        #expect(geometry(ChartModel(points, settings)).x!.position(10) == 150)
    }
    @Test func nothingAndOneAndTheSame() {
        let nothing = ChartModel(ForEach([Int](), id: \.self) { BarMark(x: .value("x", $0), y: .value("y", $0)) })
        #expect(nothing.x == nil && nothing.y == nil && geometry(nothing).pieces().isEmpty)
        let one = geometry(ChartModel(LineMark(x: .value("x", 5), y: .value("y", 5))))
        #expect(one.pieces().isEmpty && one.form(0)!.box.minX.isFinite)
        let same = geometry(ChartModel(ForEach(0..<3) { PointMark(x: .value("x", $0), y: .value("y", 7)) }))
        #expect(Set((0..<3).map { same.form($0)!.box.minY }).count == 1)
        let zeros = ChartModel(ForEach(days, id: \.self) { BarMark(x: .value("Day", $0), y: .value("Sales", 0)) })
        #expect(marks(zeros, .vertical) == [0, 0.5, 1] || marks(zeros, .vertical) == [0, 1], "\(marks(zeros, .vertical))")
        let day = ChartModel(PointMark(x: .value("Day", Date(timeIntervalSinceReferenceDate: 0)), y: .value("y", 1)))
        #expect(geometry(day).form(0)!.box.minX == 200)
    }
    /// The engine draws what is large coarser, so a long line is in parts: as many whatever its values are, and the same line.
    @Test func aLongLineIsInParts() {
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 50), CGPoint(x: 600, y: 10), CGPoint(x: 1000, y: 90)]
        for method in [InterpolationMethod.linear, .monotone, .stepCenter] {
            let whole = Curve(points, method)!, parts = whole.parts(160, isUpright: false), other = Curve(points.map { CGPoint(x: $0.x, y: 100 - 2 * $0.y) }, method)!.parts(160, isUpright: false)
            #expect(parts.count > 6 && parts.map(\.steps.count) == other.map(\.steps.count))
            #expect(parts.first!.start == points[0] && parts.allSatisfy { part in Path { part.add(to: &$0) }.boundingRect.width <= 161 })
            let shape = Path { whole.add(to: &$0) }.boundingRect, all = parts.map { part in Path { part.add(to: &$0) }.boundingRect }.reduce(CGRect.null) { $0.union($1) }
            #expect(abs(shape.width - all.width) < 0.01 && abs(shape.height - all.height) < 0.5, "\(shape) \(all)")
        }
    }
    /// `stepStart`: a point is where its step starts. `stepEnd`: where it ends.
    @Test func stepsHoldTheirValues() {
        func heights(_ method: InterpolationMethod) -> [CGFloat] {
            let curve = Curve([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 5), CGPoint(x: 20, y: 0)], method)!
            var at = curve.start, heights: [CGFloat] = []
            for case .line(let end) in curve.steps { if end.x > at.x { heights += Array(repeating: at.y, count: Int(end.x - at.x) / 5) }; at = end }
            return heights
        }
        #expect(heights(.stepStart) == [0, 0, 5, 5] && heights(.stepEnd) == [5, 5, 0, 0] && heights(.stepCenter) == [0, 5, 5, 0])
    }
    @Test func numbersThatStandLikeNames() {
        var settings = ChartSettings()
        settings.x.type = .category
        let content = ForEach([3, 7, 40], id: \.self) { BarMark(x: .value("Size", $0), y: .value("Sales", $0)) }
        let model = ChartModel(content, settings)
        #expect(model.x!.scale.kind == .category && model.valueAxes == [.vertical, .vertical, .vertical] && marks(model, .horizontal) == [3, 7, 40])
        #expect(zip(boxes(content, settings), [67, 200, 333]).allSatisfy { abs($0.midX - $1) <= 1 }, "\(boxes(content, settings))")
        #expect(geometry(model).x!.datum(at: 150) == .number(7) && geometry(model).x!.domain == [.number(3), .number(7), .number(40)])
        let calendar = ScaleTests.calendar("America/New_York"), dates = ForEach([1, 9], id: \.self) { BarMark(x: .value("Day", calendar.date(from: DateComponents(year: 2024, month: 3, day: $0))!, unit: .day, calendar: calendar), y: .value("Sales", $0)) }
        let days = ChartModel(dates, settings)
        #expect(boxes(dates, settings).map(\.midX) == [100, 300] && days.plan(.horizontal, length: 400)!.dimension.scale.unit?.component == .day)
    }
    /// The points of a rectangle and of a rule are counted from the same edge, also where an annotation has the scales begin later.
    @Test func pointsAreCountedFromTheEdgeOfThePlot() {
        let model = ChartModel(Plot { RectangleMark(xStart: 20, xEnd: 40, yStart: 20, yEnd: 50); RuleMark(xStart: 20, xEnd: 40, y: .value("y", 1)); PointMark(x: .value("x", 0), y: 30) })
        let inner = PlotGeometry(model, CGSize(width: 340, height: 180), x: model.x, y: model.y, plot: CGRect(x: -60, y: -20, width: 400, height: 200))
        #expect(inner.form(0)!.box == CGRect(x: -40, y: 0, width: 20, height: 30) && inner.form(1)!.box.minX == -40 && inner.form(1)!.box.maxX == -20 && inner.form(2)!.box.midY == 10)
    }
    /// However long a chart is, its axis goes on to the end; and one that is seen at once has not more than it can show.
    @Test func longAxes() {
        let content = ForEach([0, 1_000_000], id: \.self) { PointMark(x: .value("x", $0), y: .value("y", 1)) }
        var settings = ChartSettings()
        settings.xAxis.groups = [_AxisGroup(preset: .automatic, position: .automatic, values: .stride(by: 1))]
        let model = ChartModel(content, settings)
        func values(_ share: Double) -> [Double] { model.plan(.horizontal, length: 400, share: share)!.groups[0].values.compactMap { if case .number(let value) = $0.value.datum { value } else { nil } } }
        #expect(values(1).count > 500 && values(1).count <= 1002 && values(1).last! > 990_000)
        #expect(values(0.05).count > 10_000 && values(0.05).count <= 20_002)
    }
    @Test func linesThatEndFlatAreBoxes() {
        func boxes(_ style: StrokeStyle, _ a: CGPoint, _ b: CGPoint) -> [CGRect]? {
            style.boxes(from: a, to: b).map { path in
                var starts: [CGRect] = [], box = CGRect.null
                path.forEach { if case .move(let point) = $0 { if !box.isNull { starts.append(box) }; box = CGRect(origin: point, size: .zero) } else if case .line(let point) = $0 { box = box.union(CGRect(origin: point, size: .zero)) } }
                return starts + (box.isNull ? [] : [box])
            }
        }
        #expect(boxes(StrokeStyle(lineWidth: 2), CGPoint(x: 10, y: 5), CGPoint(x: 0, y: 5)) == [CGRect(x: 0, y: 4, width: 10, height: 2)])
        #expect(boxes(StrokeStyle(lineWidth: 2, dash: [4, 3]), CGPoint(x: 0, y: 5), CGPoint(x: 10, y: 5)) == [CGRect(x: 0, y: 4, width: 4, height: 2), CGRect(x: 7, y: 4, width: 3, height: 2)])
        #expect(boxes(StrokeStyle(lineWidth: 2, dash: [4, 3], dashPhase: 2), CGPoint(x: 5, y: 10), CGPoint(x: 5, y: 0))?.first == CGRect(x: 4, y: 8, width: 2, height: 2), "From where it starts")
        #expect(boxes(StrokeStyle(lineWidth: 2), .zero, CGPoint(x: 3, y: 4)) == nil && boxes(StrokeStyle(lineWidth: 2, lineCap: .round), .zero, CGPoint(x: 3, y: 0)) == nil)
    }
    @Test func whatIsNoNumberIsLeftOut() {
        let values = [1.0, 2, .nan, 4, 5, .infinity, 7, 8]
        let line = geometry(ChartModel(ForEach(Array(values.enumerated()), id: \.offset) { LineMark(x: .value("x", $0.offset), y: .value("y", $0.element)) }))
        #expect(line.y!.upper == 8 && line.form(2) == nil && line.form(5) == nil)
        let starts = line.pieces().reduce(0) { count, piece in
            guard case .path(let path, _, _) = piece.content else { return count }
            var starts = 0
            path.forEach { if case .move = $0 { starts += 1 } }
            return count + starts
        }
        #expect(starts == 3, "A gap at each")
        #expect(boxes(ForEach(Array(values.enumerated()), id: \.offset) { BarMark(x: .value("x", $0.offset), y: .value("y", $0.element)) }).count == 6)
        let angles = ChartModel(ForEach([1, .nan, 3, -2], id: \.self) { SectorMark(angle: .value("Share", $0)) })
        #expect(angles.angleTotal == 4 && angles.turns[1] == nil && angles.turns[3] == nil)
    }
    @Test func whatMeetsDoesAtPixels() {
        var drawn = geometry(ChartModel(ForEach(0..<7) { BarMark(x: .value("x", "a"), y: .value("y", 3.3 + Double($0) / 7)).foregroundStyle(by: .value("s", "\($0)")) }))
        drawn.pixel = 0.5
        let boxes = drawn.pieces().compactMap { piece in if case .path(let path, _, _) = piece.content { path.boundingRect } else { nil } }
        #expect(boxes.count == 7 && zip(boxes, boxes.dropFirst()).allSatisfy { $0.minY == $1.maxY } && boxes.allSatisfy { ($0.minY * 2).rounded() == $0.minY * 2 })
        var map = geometry(ChartModel(ForEach(0..<7) { RectangleMark(x: .value("x", "\($0)"), y: .value("y", "a"), width: .ratio(1)) }))
        map.pixel = 0.5
        let cells = map.pieces().compactMap { piece in if case .path(let path, _, _) = piece.content { path.boundingRect } else { nil } }
        #expect(cells.reduce(CGRect.null) { $0.union($1) }.width == size.width && cells.allSatisfy { ($0.minX * 2).rounded() == $0.minX * 2 && ($0.maxX * 2).rounded() == $0.maxX * 2 })
    }
    @Test func hugeNumbers() {
        let content = ForEach([Int64(5_000_000_000), 9_000_000_000_000], id: \.self) { BarMark(x: .value("n", "\($0)"), y: .value("Bytes", $0)) }
        let model = ChartModel(content)
        #expect(marks(model, .vertical).last! >= 9e12 && marks(model, .vertical).count < 9)
        #expect(boxes(content).allSatisfy { $0.maxY <= 200 && $0.height >= 0 })
        #expect(boxes(ForEach([1e300, -1e300, .greatestFiniteMagnitude], id: \.self) { BarMark(x: .value("n", "\($0)"), y: .value("v", $0)) }).allSatisfy { $0.minY.isFinite })
    }
    @Test func daysThatDoNotTakeTheSameTime() {
        let calendar = ScaleTests.calendar("America/New_York")
        let content = ForEach(8..<13) { BarMark(x: .value("Day", calendar.date(from: DateComponents(year: 2024, month: 3, day: $0, hour: 12))!, unit: .day, calendar: calendar), y: .value("Steps", 5)) }
        let all = boxes(content)
        #expect(all.count == 5 && zip(all, all.dropFirst()).allSatisfy { $0.maxX < $1.minX } && all[2].width < all[1].width && all[0].width == 56)
    }
    @Test func aBarOfNumbersIsAsWideAsTheyAreClose() {
        let all = boxes(ForEach([0, 1, 2, 4], id: \.self) { BarMark(x: .value("x", $0), y: .value("y", 1)) })
        // The first and the last stand at the ends of the plot, and reach beyond it: as wide as if all steps had to share it.
        #expect(all.map(\.midX) == [0, 100, 200, 400] && all.allSatisfy { $0.width == 56 }, "\(all)")
        #expect(boxes(BarMark(x: .value("x", 3), y: .value("y", 1), width: 30))[0].width == 30)
        #expect(boxes(BarMark(x: .value("x", "a"), y: .value("y", 1), width: .ratio(0.5)))[0].width == 200)
        #expect(boxes(BarMark(x: .value("x", "a"), y: .value("y", 1), width: .inset(15)))[0].width == 370)
    }
    /// Each corner of the outline of a bar that stands at 0, 0: whether it is round.
    @Test func barsAreRoundWhereTheirStackEnds() {
        func rounds(_ values: [Double], _ stacking: MarkStackingMethod = .standard) -> [[Bool]] {
            let model = ChartModel(ForEach(Array(values.enumerated()), id: \.offset) { BarMark(x: .value("x", "a"), y: .value("y", $0.element), stacking: stacking).foregroundStyle(by: .value("Kind", "\($0.offset)")) })
            let geometry = geometry(model)
            return geometry.pieces().compactMap {
                guard case .path(let path, _, _) = $0.content else { return nil }
                let box = path.boundingRect
                return [box.minY, box.maxY].map { y in !path.contains(CGPoint(x: box.minX + 0.2, y: y == box.minY ? y + 0.2 : y - 0.2)) }
            }
        }
        #expect(rounds([5]) == [[true, false]], "Not where it stands on zero")
        #expect(rounds([5, 5, 5]) == [[false, false], [false, false], [true, false]])
        #expect(rounds([5, -5]) == [[true, false], [false, true]])
        #expect(rounds([5, 5], .center) == [[false, true], [true, false]])
        let span = geometry(ChartModel(BarMark(x: .value("x", "a"), yStart: .value("y", 2), yEnd: .value("y", 5)))).pieces()
        guard case .path(let path, _, _)? = span.first?.content else { Issue.record(); return }
        #expect(!path.contains(CGPoint(x: path.boundingRect.minX + 0.2, y: path.boundingRect.maxY - 0.2)))
        // What an app says holds for all four.
        guard case .path(let square, _, _)? = geometry(ChartModel(BarMark(x: .value("x", "a"), y: .value("y", 5)).cornerRadius(0))).pieces().first?.content else { Issue.record(); return }
        #expect(square.contains(CGPoint(x: square.boundingRect.minX + 0.2, y: 0.2)))
    }
    /// A line is not seen within a ring or a clear point on it, and is all there below one that covers it.
    @Test func linesEndAtTheirSymbols() {
        func gap(_ mark: some ChartContent) -> CGRect {
            let pieces = geometry(ChartModel(ForEach([1, 2, 3], id: \.self) { _ in mark })).pieces()
            return pieces.first!.gap.boundingRect
        }
        let line = LineMark(x: .value("x", 1), y: .value("y", 1))
        #expect(gap(line).isNull && gap(line.symbol(.circle)).isNull)
        #expect(gap(line.symbol(Circle().strokeBorder(lineWidth: 2)).symbolSize(CGSize(width: 10, height: 8))).size == CGSize(width: 8, height: 8))
        #expect(gap(line.symbol(AnyChartSymbolShape(Circle().strokeBorder(lineWidth: 2))).symbolSize(CGSize(width: 10, height: 8))).size == CGSize(width: 8, height: 8), "Wrapped up it is the same")
        #expect(gap(line.symbol(.circle).symbolSize(CGSize(width: 10, height: 8)).foregroundStyle(.red.opacity(0.5))).size == CGSize(width: 10, height: 8))
    }
    /// However many there are, two clear points on each other are darker where they meet.
    @Test func clearPointsShineThroughEachOther() {
        func layers(_ opacity: Double) -> Int { geometry(ChartModel(ForEach(0..<900, id: \.self) { PointMark(x: .value("x", $0 / 3), y: .value("y", 5)).opacity(opacity) })).pieces().count }
        #expect(layers(1) == 1 && layers(0.5) >= 3 && layers(0.5) <= 16)
        // Many at one place are no more than some layers: beyond these one more is not seen.
        let heap = geometry(ChartModel(ForEach(0..<4000, id: \.self) { PointMark(x: .value("x", Double($0 % 7) / 100), y: .value("y", 5 + Double($0 % 11) / 100)).opacity(0.5) })).pieces()
        #expect(heap.count == 16)
    }
    /// Which marks there are does not change where a scale ends, however wide they are; an app makes room with a padding.
    @Test func aScaleGoesByItsDataAndNotByTheirMarks() {
        func ends(_ content: some ChartContent) -> [Double] { let scale = ChartModel(content).plan(.horizontal, length: 400)!.dimension.scale; return [scale.lower, scale.upper] }
        #expect(ends(ForEach([1, 2], id: \.self) { BarMark(x: .value("x", $0), y: .value("y", 1)) }) == [0, 2])
        #expect(ends(ForEach([1, 2], id: \.self) { PointMark(x: .value("x", $0), y: .value("y", 1)) }) == [0, 2])
        var settings = ChartSettings()
        settings.x.range = PlotDimensionScaleRange.plotDimension(padding: 60)._range
        #expect(boxes(ForEach([0, 1, 2], id: \.self) { BarMark(x: .value("x", $0), y: .value("y", 1)) }, settings).allSatisfy { $0.minX >= 0 && $0.maxX <= 400 })
    }
    @Test func aHiddenAxisDoesNotRoundItsScale() {
        let content = ForEach([3, 57], id: \.self) { BarMark(x: .value("x", $0), y: .value("y", $0)) }
        var settings = ChartSettings()
        #expect(ChartModel(content, settings).plan(.vertical, length: 200)?.dimension.scale.upper == 60)
        settings.yAxis.isHidden = true
        #expect(ChartModel(content, settings).plan(.vertical, length: 200)?.dimension.scale.upper == 57)
        let around = ChartModel(pair(.center, [87, 125]), settings).plan(.vertical, length: 200)!.dimension.scale
        #expect(around.lower == -106 && around.upper == 106)
    }
    @Test func wholeNumbersOfAnAxis() {
        #expect(AxisValue(datum: .number(1.8), index: 0, count: 1).as(Int.self) == 1 && AxisValue(datum: .number(-0.2), index: 0, count: 1).as(Int.self) == 0)
        #expect(AxisValue(datum: .category("a"), index: 0, count: 1).as(Int.self) == nil)
    }
    @Test func looksComeInTheOrderOfTheData() {
        let content = ForEach(["b", "a", "c", "b"], id: \.self) { PointMark(x: .value("x", 1), y: .value("y", 1)).foregroundStyle(by: .value("Kind", $0)).symbol(by: .value("Kind", $0)) }
        let model = ChartModel(content), geometry = geometry(model)
        #expect(model.colors!.categories == [.category("b"), .category("a"), .category("c")])
        #expect(model.marks.map { geometry.style($0).style as? Color } == [.blue, .green, .orange, .blue])
        var settings = ChartSettings()
        settings.colors = LookSettings(domain: ["a", "b"]._domain, range: [Color.red, .mint].map(StyleBox.init))
        let own = self.geometry(ChartModel(content, settings))
        #expect(own.style(own.model.marks[0]).style as? Color == .mint && own.style(own.model.marks[1]).style as? Color == .red)
        // What is said next to a mark counts before what is said around it.
        let near = ChartModel(Plot { PointMark(x: .value("x", 1), y: .value("y", 1)).foregroundStyle(.red).opacity(0.5) }.foregroundStyle(.green).opacity(0.5))
        #expect(near.marks[0].style?.style as? Color == .red && near.marks[0].opacity == 0.25)
    }
    @Test func contentThatIsBuilt() {
        func content(_ isOn: Bool, _ value: Int?) -> some ChartContent {
            Plot {
                if isOn { PointMark(x: .value("x", 1), y: .value("y", 1)) } else { RuleMark(y: .value("y", 1)) }
                if let value { BarMark(x: .value("x", value), y: .value("y", 1)) }
                switch value { case 1: LineMark(x: .value("x", 1), y: .value("y", 1)); case nil: AreaMark(x: .value("x", 1), y: .value("y", 1)); default: RectangleMark() }
                if #available(iOS 99, *) { SectorMark(angle: .value("a", 1)) }
            }
        }
        #expect(ChartModel(content(true, 1)).marks.map(\.kind) == [.point, .bar, .line, .sector])
        #expect(ChartModel(content(false, nil)).marks.map(\.kind) == [.rule, .area, .sector])
        #expect(ChartModel(content(false, 2)).marks.map(\.kind) == [.rule, .bar, .rectangle, .sector])
    }
    @Test func aCircleIsShared() {
        let geometry = geometry(ChartModel(ForEach([10, 30, 60], id: \.self) { SectorMark(angle: .value("Share", $0), innerRadius: .ratio(0.5), outerRadius: .inset(10)) }))
        #expect(geometry.model.turns.map { [$0!.0, $0!.1] } == [[0, 0.1], [0.1, 0.4], [0.4, 1]])
        guard case .sector(let sector)? = geometry.form(1) else { Issue.record("No sector"); return }
        #expect(sector.outer == 90 && sector.inner == 45 && sector.center == CGPoint(x: 200, y: 100))
    }
    @Test func aFunctionIsDrawnWhereItIsDefined() {
        var settings = ChartSettings()
        settings.x.domain = (-2...2)._domain
        let geometry = geometry(ChartModel(LinePlot(x: "x", y: "1/x") { $0 == 0 ? .nan : 1 / $0 }, settings))
        #expect(geometry.model.marks.count == 257 && geometry.form(0)!.box.minX == 0 && geometry.form(128) == nil)
        let part = ChartModel(AreaPlot(x: "x", y: "y", domain: 0...3) { $0 * $0 })
        #expect(part.x!.scale.upper == 3 && part.y!.scale.upper == 9)
    }
    struct Row { var name: String, count: Int, color: Color }
    @Test func dataGivenAtOnce() {
        let rows = [Row(name: "a", count: 3, color: .red), Row(name: "b", count: 5, color: .green)]
        let one = ChartModel(ForEach(rows, id: \.name) { BarMark(x: .value("Name", $0.name), y: .value("Count", $0.count)).foregroundStyle($0.color) })
        let all = ChartModel(BarPlot(rows, x: .value("Name", \.name), y: .value("Count", \.count)).foregroundStyle(\.color))
        #expect((0..<2).map { geometry(one).form($0)!.box } == (0..<2).map { geometry(all).form($0)!.box } && all.marks.map { $0.style?.style as? Color } == [.red, .green])
    }
    /// Thousands of marks are one path, and are made in less time than anyone notices.
    @Test func manyMarksAreOnePicture() {
        let count = 20_000, start = Date()
        let points = geometry(ChartModel(ForEach(0..<count) { PointMark(x: .value("x", $0), y: .value("y", ($0 * 7919) % 1000)) })).pieces()
        let lines = geometry(ChartModel(ForEach(0..<count) { LineMark(x: .value("x", $0), y: .value("y", ($0 * 7919) % 1000)).foregroundStyle(by: .value("s", $0 % 3)) })).pieces()
        #expect(points.count == 1 && lines.count == 1 || lines.count == 3)
        #expect(-start.timeIntervalSinceNow < 6, "\(-start.timeIntervalSinceNow)")
    }
}
