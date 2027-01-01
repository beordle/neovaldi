import Foundation
import Testing
@testable import Charts
@testable import SceneKit
@testable import SwiftUI

/// Charts in space: what is where, what a finger does and what is read of them.
@MainActor struct SpaceTests {
    @Observable final class Model {
        var pose = Chart3DPose.default
        var given = Chart3DPose.front
        var x: Double?
        var z: Double?
        var count = 3
        var height = 1.0
        var isPerspective = false
        var isStyled = false
        var hidesAxis = false
    }
    private struct Live<Content: View>: View {
        let content: () -> Content
        var body: some View { content() }
    }
    private func shown<V: View>(_ size: CGSize = CGSize(width: 300, height: 300), @ViewBuilder _ view: @escaping () -> V) -> Screen { Screen(size) { Live(content: view) } }
    private func read(_ screen: Screen) -> [(label: String, value: String, place: CGRect)] {
        screen.all.filter { $0.attributes["accessibilityNavigation"] as? String == "leaf" && $0.isRead }.compactMap { node in
            (node.attributes["accessibilityLabel"] as? String).map { ($0, node.attributes["accessibilityValue"] as? String ?? "", node.place) }
        }.filter { $0.label != "视角" }
    }
    private func model(@Chart3DContentBuilder _ content: () -> some Chart3DContent, _ change: (inout ChartSettings) -> Void = { _ in }) -> ChartModel {
        var settings = ChartSettings()
        change(&settings)
        return ChartModel(space: content(), settings)
    }
    private func solids(_ model: ChartModel) -> Solids {
        Solids(model, x: model.plan(.x, length: 300), y: model.plan(.y, length: 300), z: model.plan(.z, length: 300), box: SpaceBox(Direction.allCases.map { model[$0] }), in: EnvironmentValues())
    }
    private func corners(@Chart3DContentBuilder _ content: () -> some Chart3DContent) -> some View {
        Chart3D(content: content).chartXScale(domain: 0...10).chartYScale(domain: 0...10).chartZScale(domain: 0...10)
    }

    @Test func pointsAreReadWhereTheyAreSeen() {
        func places(_ pose: Chart3DPose) -> [CGRect] {
            let screen = shown { [self] in
                corners {
                    PointMark(x: .value("x", 0), y: .value("y", 0), z: .value("z", 10))
                    PointMark(x: .value("x", 10), y: .value("y", 5), z: .value("z", 0)).foregroundStyle(by: .value("Kind", "a"))
                }.chart3DPose(pose).chartLegend(.hidden)
            }
            let all = read(screen)
            #expect(all.map(\.label) == ["x, 0", "x, 10"] && all.map(\.value) == ["y, 0, z, 10", "y, 5, z, 0, Kind, a"])
            return all.map(\.place)
        }
        let front = places(.front), back = places(.back), right = places(.right), left = places(.left), top = places(.top), bottom = places(.bottom)
        // From the front as in a flat chart, whatever is nearer.
        #expect(abs(front[0].midX + front[1].midX - 300) < 0.01 && front[0].midX < 150 && front[0].midY > front[1].midY && abs(front[1].midY - 150) < 0.01)
        #expect(back[0].midX > back[1].midX && right[0].midX < right[1].midX && left[0].midX > left[1].midX)
        // From above, what is in front is below.
        #expect(top[0].midY > 200 && top[1].midY < 100 && top[0].midX < top[1].midX && bottom[0].midY < bottom[1].midY)
    }
    @Test func theEyeOfTheChartIsThatOfTheScene() {
        let box = SpaceBox([])
        for isPerspective in [false, true] {
            for (azimuth, inclination) in [(0.0, 0.0), (30, 20), (-100, 50), (180, -30), (10, 90), (0, -90)] {
                let size = CGSize(width: 320, height: 240), sight = Sight(azimuth: azimuth, inclination: inclination, isPerspective: isPerspective, box: box, size: size, margin: 20)
                let view = SCNView(frame: .zero), stage = SpacePicture.Stage()
                view.frame = CGRect(origin: .zero, size: size)
                view.scene = stage.scene
                view.pointOfView = stage.eye
                stage.show(solids(model {}), sight)
                for place in [SIMD3(0.5, 0.5, 0.5), SIMD3(-0.5, 0.2, 0.1), SIMD3(0, -0.5, -0.5), .zero] {
                    let there = view.projectPoint(SCNVector3(place)), mine = sight.point(place).at
                    #expect(abs(CGFloat(there.x) - mine.x) < 0.1 && abs(CGFloat(there.y) - mine.y) < 0.1 && there.z > 0 && there.z < 1)
                }
                // All of it is seen.
                #expect(CGRect(origin: .zero, size: size).contains(sight.points(box.low, box.high)))
                // What is behind is farther than what is in front.
                #expect(sight.point(sight.back).depth <= sight.point(sight.front).depth)
            }
        }
    }
    @Test func aFingerTurnsIt() {
        let model = Model()
        func bound() -> some View { corners { PointMark(x: .value("x", 5), y: .value("y", 5), z: .value("z", 10)) }.chart3DPose(Binding { model.pose } set: { model.pose = $0 }) }
        let screen = shown { bound() }
        screen.drag([CGPoint(x: 150, y: 150), CGPoint(x: 170, y: 150), CGPoint(x: 210, y: 130)])
        #expect(abs(model.pose.azimuth.degrees - 0) < 6 && abs(model.pose.inclination.degrees - 10) < 6, "\(model.pose)")
        // Not over the top.
        screen.drag([CGPoint(x: 150, y: 50), CGPoint(x: 150, y: 80), CGPoint(x: 150, y: 600)])
        #expect(model.pose.inclination.degrees == 90)
        // Without a place to keep the pose the chart keeps it, until the app gives another.
        let own = shown { [self] in corners { PointMark(x: .value("x", 5), y: .value("y", 5), z: .value("z", 10)) }.chart3DPose(model.given) }
        let start = read(own)[0].place
        #expect(abs(start.midX - 150) < 0.01)
        own.drag([CGPoint(x: 150, y: 150), CGPoint(x: 170, y: 150), CGPoint(x: 210, y: 150)])
        #expect(read(own)[0].place.midX > start.midX + 10, "What is in front goes with the finger")
        model.given = .right
        own.session.update()
        #expect(read(own)[0].place.midX < 100)
        // Without a finger it is turned as well.
        let angle = own.all.first { $0.attributes["accessibilityLabel"] as? String == "视角" }
        #expect(angle?.attributes["accessibilityValue"] as? String == "方位 90°，倾斜 0°")
    }
    @Test func aPoseThatChangesIsReachedOnAWay() {
        let model = Model()
        let screen = shown { [self] in corners { PointMark(x: .value("x", 5), y: .value("y", 5), z: .value("z", 10)) }.chart3DPose(model.given) }
        let start = read(screen)[0].place.midX
        screen.clock.isWatched = true
        withAnimation(.linear(duration: 1)) { model.given = .right }
        screen.pass(0.01)
        screen.pass(0.5)
        let half = read(screen)[0].place.midX
        screen.settle()
        let end = read(screen)[0].place.midX
        #expect(half < start - 10 && half > end + 5, "\(start) \(half) \(end)")
    }
    @Test func aTapSelects() {
        let model = Model()
        let screen = shown { [self] in
            corners { ForEach([1.0, 9.0], id: \.self) { PointMark(x: .value("x", $0), y: .value("y", 5), z: .value("z", 10 - $0)) } }
                .chart3DPose(.front).chartXSelection(value: Binding { model.x } set: { model.x = $0 }).chartZSelection(value: Binding { model.z } set: { model.z = $0 })
        }
        let places = read(screen).map(\.place)
        screen.drag([CGPoint(x: places[1].midX + 6, y: places[1].midY)])
        #expect(model.x == 9 && model.z == 1)
        screen.drag([CGPoint(x: 150, y: 150)])
        #expect(model.x == nil && model.z == nil)
        // On a surface it is the place that was met.
        let plane = shown { [self] in corners { SurfacePlot(x: "x", y: "y", z: "z") { x, _ in x } }.chart3DPose(.top).chartXSelection(value: Binding { model.x } set: { model.x = $0 }).chartZSelection(value: Binding { model.z } set: { model.z = $0 }) }
        plane.drag([CGPoint(x: 150, y: 150)])
        #expect(abs((model.x ?? 0) - 5) < 0.01 && abs((model.z ?? 0) - 5) < 0.01)
    }

    // MARK: Shapes

    /// What a closed shape holds, if all of its sides face outwards.
    private func volume(_ mesh: Solids.Mesh) -> Float {
        stride(from: 0, to: mesh.corners.count, by: 3).reduce(Float(0)) { sum, start in
            let numbers = mesh.corners[start..<start + 3].map(Int.init), c = numbers.map { mesh.places[$0] }, normals = numbers.map { mesh.normals[$0] }
            let out = cross(c[1] - c[0], c[2] - c[0])
            #expect(dot(out, normals[0] + normals[1] + normals[2]) > 0)
            return sum + dot(c[0], cross(c[1], c[2])) / 6
        }
    }
    @Test func symbolsFillTheirBox() {
        for (figure, wanted) in [(BasicChart3DSymbolShape.Figure.sphere, Float.pi / 6), (.cube, 1), (.cylinder, .pi / 4), (.cone, .pi / 12)] {
            let mesh = Solids.Mesh.symbol(figure, segments: 24)
            #expect(abs(volume(mesh) / wanted - 1) < 0.03, "\(figure) \(volume(mesh))")
            #expect(mesh.places.allSatisfy { max(abs($0.x), abs($0.y), abs($0.z)) <= 0.50001 } && mesh.normals.allSatisfy { abs(length($0) - 1) < 0.001 })
        }
        for axis in 0..<3 {
            var end = SIMD3<Double>.zero
            end[axis] = 0.8
            let rule = Solids.Mesh.rule(from: .zero, to: end, along: axis)
            #expect(volume(rule) > 0 && abs(rule.places.map { $0[axis] }.max()! - 0.8) < 1e-5 && rule.places.map { $0[(axis + 1) % 3] }.max()! < 0.01)
        }
    }
    @Test func marksTakePointsAndRanges() {
        let model = model {
            PointMark(x: .value("x", 0), y: .value("y", 0), z: .value("z", 10)).symbolSize(0.1).symbol(.cube)
            PointMark(x: .value("x", 10), y: .value("y", 10), z: .value("z", 0)).symbolSize(0.1).symbol(.cube)
            RuleMark(x: .value("x", 5), y: .value("y", 2..<6), z: .value("z", 5))
            RectangleMark(x: .value("x", 0..<10), y: .value("y", 5), z: .value("z", 5..<10)).foregroundStyle(.red)
            // Neither is a point, a line or a plane.
            RectangleMark(x: .value("x", 0), y: .value("y", 5), z: .value("z", 5..<10))
            RuleMark(x: .value("x", 0..<5), y: .value("y", 5..<6), z: .value("z", 5))
        }
        let made = solids(model)
        #expect(made.extents.keys.sorted() == [0, 1, 2, 3])
        #expect(length(SIMD3<Float>((made.extents[0]!.low + made.extents[0]!.high) / 2) - SIMD3(-0.5, -0.5, 0.5)) < 1e-6)
        #expect(abs(made.extents[2]!.low.y + 0.3) < 1e-9 && abs(made.extents[2]!.high.y - 0.1) < 1e-9 && made.extents[2]!.low.x == 0)
        #expect(made.extents[3]!.low == SIMD3(-0.5, 0, 0) && made.extents[3]!.high == SIMD3(0.5, 0, 0.5))
        // What looks alike is drawn at once: the points with the rule, and the plane.
        #expect(made.parts.count == 2 && made.parts[1].look.isThin)
    }
    @Test func scalesSayWhereTheChartReaches() {
        func points(_ change: (inout ChartSettings) -> Void) -> [SIMD3<Double>] {
            let model = model({ PointMark(x: .value("x", 160), y: .value("y", 2), z: .value("z", 30)); PointMark(x: .value("x", 240), y: .value("y", 7), z: .value("z", 60)) }, change)
            let made = solids(model)
            return [0, 1].map { (made.extents[$0]!.low + made.extents[$0]!.high) / 2 }
        }
        let own = points { $0.x = PositionSettings(domain: (160.0...240.0)._domain, range: (CGFloat(-1)...1)._range); $0.z = PositionSettings(domain: (30.0...60.0)._domain, range: PlotDimensionScaleRange.plotDimension(padding: 0.1)._range) }
        #expect(abs(own[0].x + 1) < 1e-9 && abs(own[1].x - 1) < 1e-9 && abs(own[0].z + 0.4) < 1e-9 && abs(own[1].z - 0.4) < 1e-9)
        #expect(SpaceBox([Dimension(scale: PositionScale(.linear), isAutomatic: false, places: (-1, 1), isUpwards: false), nil, nil]).high == SIMD3(1, 0.5, 0.5))
        // Names stand in the middle of their share.
        let names = solids(model { ForEach(["a", "b"], id: \.self) { PointMark(x: .value("x", $0), y: .value("y", 1), z: .value("z", 1)) } })
        #expect(abs(names.extents[0]!.low.x + names.extents[0]!.high.x + 0.5) < 1e-9)
    }

    // MARK: Surfaces

    @Test func aSurfaceHasTheScalesOfItsChart() {
        // Alone on both sides of zero, and as high as it is.
        let alone = model { SurfacePlot(x: "x", y: "y", z: "z") { x, z in x * z } }
        #expect(alone.x?.scale.lower == -1 && alone.x?.scale.upper == 1 && alone.z?.scale.upper == 1 && abs(alone.y!.scale.upper - 1) < 1e-9 && abs(alone.y!.scale.lower + 1) < 1e-9)
        let others = model { SurfacePlot(x: "x", y: "y", z: "z") { x, _ in x }; PointMark(x: .value("x", 20), y: .value("y", 1), z: .value("z", 3)) }
        #expect(others.x?.scale.upper == 20 && abs(others.y!.scale.upper - 20) < 1e-9)
        let mesh = solids(alone).surfaces[0]!
        #expect(mesh.corners.count == 96 * 96 * 6 && mesh.normals.allSatisfy { $0.y > 0 })
        // It is read like a mark.
        let screen = shown { Chart3D { SurfacePlot(x: "East", y: "Height", z: "North") { x, z in x * z } } }
        #expect(read(screen).map(\.label) == ["East, -1 – 1"] && read(screen)[0].value.hasPrefix("Height, -1 – 1, North, -1 – 1"))
    }
    @Test func whereAFunctionIsNoNumberIsAHole() {
        func grid(_ height: @escaping @Sendable (Double, Double) -> Double) -> SurfaceGrid {
            let all = model { SurfacePlot(x: "x", y: "y", z: "z", function: height) }
            return SurfaceGrid(SurfaceFunction(labels: (.string("x"), .string("y"), .string("z")), height: height), x: all.x!.inSpace, z: all.z!.inSpace, cells: 10)
        }
        // At one place it is only written so that it is none there.
        let sinc = grid { x, z in let h = hypot(x, z) * 10; return sin(h) / h }
        #expect(abs(sinc.heights[60] - 1) < 0.01 && sinc.heights.allSatisfy(\.isFinite))
        #expect(!grid { x, z in 1 / (x * x + z * z) }.heights[60].isFinite && !grid { x, z in 1 / x }.heights[60].isFinite)
        let half = grid { x, _ in x < 0 ? .nan : 1 }
        #expect(half.heights.count { $0.isFinite } == 66)
        let nothing = model { SurfacePlot(x: "x", y: "y", z: "z") { _, _ in .nan } }
        #expect(solids(nothing).parts.isEmpty)
    }
    @Test func aSurfaceEndsWhereItsChartDoes() {
        let model = model({ SurfacePlot(x: "x", y: "y", z: "z") { x, _ in x * 4 } }) { $0.y = PositionSettings(domain: (-1.0...1.0)._domain) }
        let mesh = solids(model).surfaces[0]!
        #expect(abs(mesh.places.map(\.y).max()! - 0.5) < 1e-4 && abs(mesh.places.map(\.x).max()! - 0.125) < 1e-4 && abs(mesh.places.map(\.x).min()! + 0.125) < 1e-4)
    }
    @Test func stylesGoByHeightDirectionAndPlace() {
        func colors(_ style: some Chart3DSurfaceStyle, _ function: @escaping @Sendable (Double, Double) -> Double) -> (Solids.Mesh, Solids.Look) {
            let part = solids(model { SurfacePlot(x: "x", y: "y", z: "z", function: function).foregroundStyle(style).foregroundStyle(.red) }).parts[0]
            return (part.mesh, part.look)
        }
        let ramp = Gradient(colors: [.black, .white]), (mesh, look) = colors(.heightBased(ramp)) { x, _ in x }
        let low = mesh.places.indices.min { mesh.places[$0].y < mesh.places[$1].y }!, high = mesh.places.indices.max { mesh.places[$0].y < mesh.places[$1].y }!
        #expect(look.isPainted && mesh.colors[low].x < 0.001 && mesh.colors[high].x > 0.999)
        // Of a part of the values only: beyond it all has the last color.
        let (part, _) = colors(.heightBased(ramp, yRange: 0...0.5)) { x, _ in x }
        #expect(zip(part.places, part.colors).allSatisfy { $0.y <= 0.0001 ? $1.x < 0.001 : $0.y < 0.249 || $1.x > 0.98 })
        let (flat, _) = colors(.normalBased) { _, _ in 0 }
        #expect(flat.colors.allSatisfy { $0.y == 1 && abs($0.x - $0.z) < 1e-6 && $0.x < 0.3 })
        // A gradient lies on it as seen from above.
        let across = solids(model { SurfacePlot(x: "x", y: "y", z: "z") { _, _ in 0 }.foregroundStyle(LinearGradient(colors: [.black, .white], startPoint: .top, endPoint: .bottom)) }).parts[0].mesh
        #expect(zip(across.places, across.colors).allSatisfy { ($0.z < -0.499) == ($1.x < 0.0001) })
        // What shines through is drawn after all else.
        let clear = solids(model { PointMark(x: .value("x", 1), y: .value("y", 1), z: .value("z", 1)).foregroundStyle(.blue.opacity(0.5)); PointMark(x: .value("x", 1), y: .value("y", 1), z: .value("z", 1)) })
        #expect(clear.parts.map { $0.look.number } == [0, nil])
    }
    @Test func gradientsAtTheirPoints() {
        let environment = EnvironmentValues(), size = CGSize(width: 100, height: 50)
        func red(_ style: some ShapeStyle, _ x: CGFloat, _ y: CGFloat) -> Double { (_SampledStyle(style, in: environment, size: size)[CGPoint(x: x, y: y)].x * 100).rounded() / 100 }
        let ramp = Gradient(colors: [.black, .white])
        let linear = LinearGradient(gradient: ramp, startPoint: .leading, endPoint: .trailing)
        #expect(red(linear, -5, 0) == 0 && red(linear, 25, 0) == 0.25 && red(linear, 200, 0) == 1)
        #expect(red(RadialGradient(gradient: ramp, center: .center, startRadius: 0, endRadius: 50), 50, 0) == 0.5)
        #expect(red(EllipticalGradient(gradient: ramp), 50, 0) == 1 && red(EllipticalGradient(gradient: ramp), 75, 25) == 0.5)
        #expect(red(AngularGradient(gradient: ramp, center: .center), 50, 50) == 0.25)
    }

    // MARK: Changes

    private func changing(_ model: Model) -> some View {
        Chart3D {
            ForEach(0..<model.count, id: \.self) { PointMark(x: .value("x", $0), y: .value("y", Double($0) * model.height), z: .value("z", 1)).foregroundStyle(by: .value("Kind", $0 % 2 == 0 ? "even" : "odd")) }
            if model.isStyled { SurfacePlot(x: "x", y: "y", z: "z") { [height = model.height] x, z in x * z * height }.foregroundStyle(.heightBased) } else { RuleMark(x: .value("x", 0..<2), y: .value("y", 1), z: .value("z", 1)) }
        }
        .chart3DPose(Binding { model.pose } set: { model.pose = $0 })
        .chart3DCameraProjection(model.isPerspective ? .perspective : .automatic)
        .chartZAxis(model.hidesAxis ? .hidden : .automatic).chartZAxisLabel("depth")
        .chartXSelection(value: Binding { model.x } set: { model.x = $0 })
    }
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return state ^ (state >> 29) }
    }
    /// Whatever it went through, it is the chart that is made anew of the same data, and nothing that is gone is held.
    @Test(arguments: 1...6) func aChangedChartIsAsOneMadeAnew(seed: Int) {
        var random = Dice(state: UInt64(seed)), held = HeldViews()
        let model = Model()
        func open() -> Screen { shown { [self] in changing(model) } }
        func described(_ screen: Screen) -> [String] {
            func describe(_ node: RecordingBackend.Node) -> [String] { ["\(node.name) \(node.attributes.filter { $0.key != "externalTextureId" }.sorted { $0.key < $1.key })"] + node.children.flatMap(describe) }
            screen.settle()
            return describe(screen.backend.root!)
        }
        let screen = open()
        for step in 0..<10 {
            func change() {
                switch Int.random(in: 0..<7, using: &random) {
                case 0: model.count = Int.random(in: 0..<6, using: &random)
                case 1: model.height = Double(Int.random(in: 1..<5, using: &random))
                case 2: model.isPerspective.toggle()
                case 3: model.isStyled.toggle()
                case 4: model.hidesAxis.toggle()
                case 5: screen.drag([CGPoint(x: 150, y: 150), CGPoint(x: 170, y: 160), CGPoint(x: CGFloat.random(in: 0...300, using: &random), y: 100)])
                default: model.pose = [.front, .top, .default, .left].randomElement(using: &random)!
                }
            }
            if Bool.random(using: &random) { withAnimation { change() } } else { change() }
            screen.session.update()
            var window = Optional(open())
            #expect(described(screen) == described(window!), "Step \(step)")
            if let problem = held.problem(screen) ?? HeldViews.problem(closing: &window) { Issue.record("Step \(step): \(problem)"); return }
        }
    }
    /// Space is where the camera has it, whichever way the language is read: a value stands at the point that has it, and the picture is the same.
    @Test func aChartInSpaceIsNotTurnedAroundByTheLanguage() {
        func places(_ direction: LayoutDirection) -> (points: [CGRect], values: [String: CGRect], turned: Double) {
            let model = Model(), screen = shown { [self] in
                corners { PointMark(x: .value("x", 0), y: .value("y", 0), z: .value("z", 10)); PointMark(x: .value("x", 10), y: .value("y", 5), z: .value("z", 0)) }
                    .chart3DPose(Binding(get: { model.pose }, set: { model.pose = $0 })).environment(\.layoutDirection, direction)
            }
            var values: [String: CGRect] = [:]
            for (index, node) in screen.all.filter({ $0.name == "label" }).enumerated() { values["\(index) \(node.attributes["value"] as? String ?? "")"] = node.place }
            let points = read(screen).map(\.place), before = model.pose.azimuth.degrees, view = screen.all.last { $0.attributes["onDrag"] != nil }!
            // The engine counts the way as the language of the view is read, which here is always to the right.
            for (state, x) in [(0, 0), (1, 40), (1, 60)] { screen.session.event(element: view.id, name: "onDrag", arguments: "[{\"state\":\(state),\"deltaX\":\(x),\"deltaY\":0,\"x\":\(100 + x),\"y\":100,\"absoluteX\":\(100 + x),\"absoluteY\":100}]") }
            screen.session.update()
            return (points, values, model.pose.azimuth.degrees - before)
        }
        let left = places(.leftToRight), right = places(.rightToLeft)
        #expect(left.points == right.points && left.values == right.values && left.points.count == 2 && left.values.count > 6)
        #expect(left.turned != 0 && left.turned == right.turned)
    }
}
