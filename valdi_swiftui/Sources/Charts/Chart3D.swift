import SceneKit
import SwiftUI

/// A chart in space, which the user turns.
@MainActor @preconcurrency public struct Chart3D<Content: Chart3DContent>: View, Sendable {
    nonisolated(unsafe) let content: Content
    @Environment(\.chart) private var settings
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar

    public init(@Chart3DContentBuilder content: () -> Content) { self.content = content() }
    nonisolated public init<Data: RandomAccessCollection, C: Chart3DContent>(_ data: Data, @Chart3DContentBuilder content: @escaping (Data.Element) -> C) where Content == ForEach<Data, Data.Element.ID, C>, Data.Element: Identifiable {
        self.content = ForEach(data, content: content)
    }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, C: Chart3DContent>(_ data: Data, id: KeyPath<Data.Element, ID>, @Chart3DContentBuilder content: @escaping (Data.Element) -> C) where Content == ForEach<Data, ID, C> {
        self.content = ForEach(data, id: id, content: content)
    }
    public var body: some View { SpaceFrame(model: ChartModel(space: content, settings, locale: locale, calendar: calendar)) }
}

/// The space with the legend beside it.
struct SpaceFrame: View {
    let model: ChartModel
    var body: some View {
        let legend = model.settings.legend
        ChartLayout(model: model, x: nil, y: nil, room: ChartRoom()) {
            GeometryReader(waitsForLayout: true) { space in
                if space.size.width > 0, space.size.height > 0 { SpaceMarks(model: model, size: space.size) }
            }
            .layoutValue(key: Role.self, value: .plot)
            if legend.visibility != .hidden, legend.content != nil || Legend.isNeeded(model) {
                Legend(model: model).layoutValue(key: Role.self, value: .legend(legend.position, legend.alignment, legend.spacing))
            }
        }
        .accessibilityElement(children: .contain)
    }
}
/// Makes the solids once, however often they are turned.
private struct SpaceMarks: View {
    let model: ChartModel
    let size: CGSize
    @Environment(\.self) private var environment
    var body: some View {
        let box = SpaceBox(Direction.allCases.map { model[$0] })
        // How many values an axis marks does not depend on how it is turned.
        let axes = Direction.allCases.map { model.plan($0, length: max(min(size.width, size.height) * 1.2, 1)) }
        SpaceTurning(model: model, size: size, axes: axes, solids: Solids(model, x: axes[0], y: axes[1], z: axes[2], box: box, in: environment), box: box)
    }
}
/// The space as the user turns it. To the right in it is where the camera has it, whichever way the language is read: its lines, its values and the finger go by
/// the picture, and only the words among them by the language.
private struct SpaceTurning: View {
    let model: ChartModel
    let size: CGSize
    let axes: [PlannedAxis?]
    let solids: Solids
    let box: SpaceBox
    /// Where the user turned a chart that keeps no pose for it.
    @State private var turned: Chart3DPose?
    /// The pose when the finger came.
    @State private var start: Chart3DPose?
    @Environment(\.layoutDirection) private var direction
    private var pose: Chart3DPose { model.settings.setPose?.wrappedValue ?? turned ?? model.settings.pose }

    var body: some View {
        SpaceView(model: model, azimuth: pose.azimuth.degrees, inclination: pose.inclination.degrees, size: size, axes: axes, solids: solids, box: box) { turn(pose, by: CGSize(width: $0, height: 0)) }
            .contentShape(Rectangle())
            .gesture(DragGesture().onChanged { drag in
                let from = start ?? pose
                if start == nil { start = from }
                // The chart follows the finger: what is in front goes along with it.
                turn(from, by: CGSize(width: -drag.translation.width * Self.degreesPerPoint, height: drag.translation.height * Self.degreesPerPoint))
            }.onEnded { _ in start = nil })
            .onChange(of: model.settings.pose) { turned = nil }
            .environment(\.layoutDirection, .leftToRight)
            .environment(\.directionOfWords, direction)
    }
    private static let degreesPerPoint = 0.5
    /// Around as far as it likes, but not over the top.
    private func turn(_ from: Chart3DPose, by degrees: CGSize) {
        let new = Chart3DPose(azimuth: (from.azimuth + .degrees(degrees.width)).normalized, inclination: .degrees(min(max(from.inclination.degrees + degrees.height, -90), 90)))
        if let pose = model.settings.setPose { pose.wrappedValue = new } else { turned = new }
    }
}

/// How the space becomes a picture: from where it is seen, and how large.
struct Sight: Equatable {
    /// Of the picture, in its space: to the right, up, and out of it towards the eye.
    let right, up, toEye: SIMD3<Double>
    let box: SpaceBox
    let size: CGSize
    /// Radians.
    let azimuth, inclination: Double
    /// Half of how high a part of the space is seen, where its middle is.
    let half: Double
    /// How far the eye is; nil without perspective.
    let distance: Double?
    /// The vertical angle of what is seen with perspective, in degrees.
    static let angle = 30.0
    private let pointsPerUnit: Double

    /// `margin` is what stays free beside the chart for its values, however it is turned.
    init(azimuth: Double, inclination: Double, isPerspective: Bool, box: SpaceBox, size: CGSize, margin: CGFloat) {
        (self.azimuth, self.inclination) = (azimuth * .pi / 180, inclination * .pi / 180)
        (self.box, self.size) = (box, size)
        let (a, i) = (self.azimuth, self.inclination)
        toEye = SIMD3(sin(a) * cos(i), sin(i), cos(a) * cos(i))
        right = SIMD3(cos(a), 0, -sin(a))
        up = SIMD3(-sin(a) * sin(i), cos(i), -cos(a) * sin(i))
        let sides = box.high - box.low, across = hypot(sides.x, sides.z) / 2, all = (sides * sides).sum().squareRoot() / 2
        // What is nearer than the middle looks larger with perspective.
        let nearer = isPerspective ? 1 + all * tan(Self.angle * .pi / 360) : 1
        let width = Double(max(size.width - 2 * margin, size.width / 3)), height = Double(max(size.height - 1.5 * margin, size.height / 3))
        pointsPerUnit = max(min(width / 2 / across, height / 2 / all) / nearer, 1e-6)
        half = Double(size.height) / 2 / pointsPerUnit
        distance = isPerspective ? half / tan(Self.angle * .pi / 360) : nil
    }
    /// Where a place is seen, and how near it is: more is nearer.
    func point(_ place: SIMD3<Double>) -> (at: CGPoint, depth: Double) {
        let way = place - box.middle, depth = (way * toEye).sum(), scale = distance.map { pointsPerUnit * $0 / max($0 - depth, $0 / 100) } ?? pointsPerUnit
        return (CGPoint(x: size.width / 2 + (way * right).sum() * scale, y: size.height / 2 - (way * up).sum() * scale), depth)
    }
    func points(_ low: SIMD3<Double>, _ high: SIMD3<Double>) -> CGRect {
        var frame = CGRect.null
        for corner in 0..<8 {
            let at = point(SIMD3(corner & 1 == 0 ? low.x : high.x, corner & 2 == 0 ? low.y : high.y, corner & 4 == 0 ? low.z : high.z)).at
            frame = frame.union(CGRect(origin: at, size: .zero))
        }
        return frame
    }
    /// The sides of the box that are behind all that is in it. Of one that is seen edge-on, the lower.
    var back: SIMD3<Double> { box.low.replacing(with: box.high, where: toEye .< -1e-9) }
    var front: SIMD3<Double> { box.high.replacing(with: box.low, where: toEye .< -1e-9) }
    /// The edge of the box where the values of an axis stand, outside of the picture of the box.
    func edge(_ axis: Int) -> (from: SIMD3<Double>, to: SIMD3<Double>) {
        var place = front
        switch axis {
        // Those of the floor along its front.
        case 0: place = SIMD3(0, back.y, front.z)
        case 2: place = SIMD3(front.x, back.y, 0)
        // Upright where the picture ends, on the right.
        default: place = [SIMD3(back.x, 0, front.z), SIMD3(front.x, 0, back.z)].max { point($0).at.x < point($1).at.x }!
        }
        var (from, to) = (place, place)
        (from[axis], to[axis]) = (box.low[axis], box.high[axis])
        return (from, to)
    }
    /// The edge of an axis in the picture, and the way out of it: away from the middle of the picture, square to the edge.
    func outwards(_ axis: Int) -> (from: CGPoint, to: CGPoint, out: CGVector)? {
        let edge = self.edge(axis), a = point(edge.from).at, b = point(edge.to).at, long = hypot(b.x - a.x, b.y - a.y)
        // Seen from its end, an axis has no room for its values.
        guard long > 24 else { return nil }
        let middle = point(box.middle).at
        var out = CGVector(dx: (b.y - a.y) / long, dy: (a.x - b.x) / long)
        if out.dx * ((a.x + b.x) / 2 - middle.x) + out.dy * ((a.y + b.y) / 2 - middle.y) < 0 { out = CGVector(dx: -out.dx, dy: -out.dy) }
        return (a, b, out)
    }
}

/// The space from one side, on its way from one to another where that is animated.
struct SpaceView: View, Animatable {
    let model: ChartModel
    var azimuth, inclination: Double
    let size: CGSize
    let axes: [PlannedAxis?]
    let solids: Solids
    let box: SpaceBox
    let turn: (CGFloat) -> Void
    @Environment(\.locale) private var locale
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(azimuth, inclination) }
        set { (azimuth, inclination) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let settings = model.settings
        let isShown = Direction.allCases.contains { model[$0] != nil && !settings.axis($0).isHidden }
        let sight = Sight(azimuth: azimuth, inclination: inclination, isPerspective: settings.projection == .perspective, box: box, size: size, margin: isShown ? 24 : 4)
        ZStack(alignment: .topLeading) {
            SpaceLines(sight: sight, axes: axes)
            SpacePicture(solids: solids, sight: sight).allowsHitTesting(false)
            SpaceAxes(model: model, sight: sight, axes: axes)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .modifier(SpaceSelecting(model: model, solids: solids, sight: sight))
        .accessibilityHidden(true)
        .overlay(alignment: .topLeading) { MarkElements(model: model, size: size) { solids.extents[$0].map { sight.points($0.low, $0.high) } }.allowsHitTesting(false) }
        .overlay {
            // A chart that only a finger can turn is one that some cannot.
            Color.clear.accessibilityElement()
                .accessibilityLabel(Text(verbatim: isChinese ? "视角" : "Viewing angle"))
                .accessibilityValue(Text(verbatim: isChinese ? "方位 \(degrees(azimuth))，倾斜 \(degrees(inclination))" : "Azimuth \(degrees(azimuth)), inclination \(degrees(inclination))"))
                .accessibilityAdjustableAction { direction in turn(direction == .increment ? 15 : -15) }
                .allowsHitTesting(false)
        }
    }
    private var isChinese: Bool { locale.identifier.hasPrefix("zh") }
    private func degrees(_ value: Double) -> String { "\(Int(value.rounded()))°" }
}

/// The lines of the axes on the three sides behind the marks, and their ticks.
private struct SpaceLines: View {
    let sight: Sight
    let axes: [PlannedAxis?]
    @Environment(\.displayScale) private var displayScale
    private struct Line { var path: Path, stroke: StrokeStyle?, style: StyleBox? }

    private var lines: [Line] {
        // Those that look like most are one path.
        var usual = Path(), own: [Line] = []
        for (axis, planned) in axes.enumerated() {
            guard let planned else { continue }
            let scale = planned.dimension.inSpace
            for group in planned.groups {
                for value in group.values {
                    for part in value.parts {
                        var path = Path()
                        if case .tick(let isCentered, let length, let stroke) = part.kind, let (_, _, out) = sight.outwards(axis), let place = scale.place(value, isCentered: isCentered) {
                            var there = sight.edge(axis).from
                            there[axis] = Double(place)
                            let point = sight.point(there).at, long: CGFloat = if case .fixed(let points) = length.kind { points } else { 4 }
                            path.move(to: point)
                            path.addLine(to: CGPoint(x: point.x + out.dx * long, y: point.y + out.dy * long))
                            if stroke == nil, part.style == nil { usual.addPath(path) } else { own.append(Line(path: path, stroke: stroke, style: part.style)) }
                        }
                        guard case .grid(let isCentered, let stroke) = part.kind, let place = scale.place(value, isCentered: isCentered) else { continue }
                        // On each of the two sides that it crosses.
                        for along in 0..<3 where along != axis {
                            var from = sight.back
                            from[axis] = Double(place)
                            var to = from
                            to[along] = sight.front[along]
                            path.move(to: sight.point(from).at)
                            path.addLine(to: sight.point(to).at)
                        }
                        if stroke == nil, part.style == nil { usual.addPath(path) } else { own.append(Line(path: path, stroke: stroke, style: part.style)) }
                    }
                }
            }
        }
        return (usual.isEmpty ? [] : [Line(path: usual, stroke: nil, style: nil)]) + own
    }
    var body: some View {
        let width = (0.5 * max(displayScale, 1)).rounded(.up) / max(displayScale, 1)
        ZStack {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in line.path.stroke(line.style?.shown ?? AnyShapeStyle(Color.gridLine), style: line.stroke ?? StrokeStyle(lineWidth: width)) }
        }
        .frame(width: sight.size.width, height: sight.size.height)
    }
}

/// The marks, drawn by the renderer of scenes.
struct SpacePicture: UIViewRepresentable {
    let solids: Solids
    let sight: Sight

    /// The scene of a chart: its marks stay where they are, and the camera goes around them.
    @MainActor final class Stage {
        let scene = SCNScene(), eye = SCNNode(), marks = SCNNode()
        var shown: Solids?
        init() {
            let camera = SCNCamera(), all = SCNNode(), sun = SCNNode()
            eye.camera = camera
            (all.light, sun.light) = (SCNLight(), SCNLight())
            all.light!.type = .ambient
            all.light!.intensity = 640
            // Over the left shoulder of who looks.
            sun.light!.intensity = 680
            sun.eulerAngles = SCNVector3(-0.7 as Float, -0.5, 0)
            eye.addChildNode(sun)
            [eye, all, marks].forEach(scene.rootNode.addChildNode)
            scene.background.contents = UIColor.clear
        }
        func show(_ solids: Solids, _ sight: Sight) {
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            if shown != solids {
                shown = solids
                for child in marks.childNodes { child.removeFromParentNode() }
                for part in solids.parts { marks.addChildNode(node(part.look, part.mesh)) }
            }
            let box = sight.box, camera = eye.camera!, sides = box.high - box.low, radius = (sides * sides).sum().squareRoot() / 2, distance = sight.distance ?? radius * 2
            eye.position = SCNVector3(box.middle + sight.toEye * distance)
            eye.eulerAngles = SCNVector3(-sight.inclination, sight.azimuth, 0)
            // Symbols reach beyond the box.
            (camera.zNear, camera.zFar) = (max(distance - radius * 1.5, distance / 50), distance + radius * 1.5)
            camera.usesOrthographicProjection = sight.distance == nil
            camera.orthographicScale = sight.half
            camera.fieldOfView = CGFloat(Sight.angle)
            SCNTransaction.commit()
        }
        private func node(_ look: Solids.Look, _ mesh: Solids.Mesh) -> SCNNode {
            var sources = [SCNGeometrySource(vertices: mesh.places.map(SCNVector3.init)), SCNGeometrySource(normals: mesh.normals.map(SCNVector3.init))]
            if !mesh.colors.isEmpty {
                sources.append(SCNGeometrySource(data: mesh.colors.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .color, vectorCount: mesh.colors.count, usesFloatComponents: true,
                                                 componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<SIMD4<Float>>.stride))
            }
            let shape = SCNGeometry(sources: sources, elements: [SCNGeometryElement(indices: mesh.corners, primitiveType: .triangles)]), material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = look.isPainted ? UIColor.white : UIColor(red: look.color.x, green: look.color.y, blue: look.color.z, alpha: look.color.w)
            material.metalness.contents = look.metalness
            material.roughness.contents = look.roughness
            material.isDoubleSided = look.isThin
            shape.materials = [material]
            let node = SCNNode(geometry: shape)
            if look.number != nil {
                // Drawn over what shines through it, and not hiding what comes after.
                material.writesToDepthBuffer = false
                node.renderingOrder = 1
            }
            return node
        }
    }
    func makeCoordinator() -> Stage { Stage() }
    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.eye
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) { context.coordinator.show(solids, sight) }
}

private enum DirectionOfWordsKey: EnvironmentKey { static let defaultValue = LayoutDirection.leftToRight }
extension EnvironmentValues { fileprivate var directionOfWords: LayoutDirection { get { self[DirectionOfWordsKey.self] } set { self[DirectionOfWordsKey.self] = newValue } } }
/// The values of the axes, and what they are called, around the box.
private struct SpaceAxes: View {
    let model: ChartModel
    let sight: Sight
    let axes: [PlannedAxis?]
    @Environment(\.directionOfWords) private var direction

    private struct Value: Identifiable { var id: String, place: Outside.Place, view: AnyView }
    private var values: [Value] {
        var all: [Value] = []
        for (axis, direction) in Direction.allCases.enumerated() {
            guard let (from, to, out) = sight.outwards(axis) else { continue }
            let settings = model.settings.axis(direction)
            if let planned = axes[axis] {
                let scale = planned.dimension.inSpace, edge = sight.edge(axis).from
                for (number, group) in planned.groups.enumerated() {
                    for value in group.values {
                        for (part, item) in value.parts.enumerated() {
                            func at(_ isCentered: Bool) -> CGPoint? {
                                scale.place(value, isCentered: isCentered).map { place in var there = edge; there[axis] = Double(place); return sight.point(there).at }
                            }
                            let id = "\(axis) \(number) \(value.value.datum)\(value.isEnd ? " end" : "") \(part)"
                            switch item.kind {
                            case .grid, .tick: break
                            case .label(let label):
                                guard let point = at(label.isCentered ?? scale.isCategory) else { continue }
                                var isKept = false
                                if case .disabled = label.collision.way { isKept = true }
                                all.append(Value(id: id, place: .init(axis: axis, kind: isKept ? .kept : .label, at: point, out: out, offset: item.offset), view: AnyView(self.label(label, item, value.value.datum, scale))))
                            }
                        }
                    }
                }
            }
            for (number, title) in settings.titles.enumerated() {
                let part: CGFloat = (title.alignment ?? title.position.alignment).map { direction == .y ? 1 - $0.part.y : $0.part.x } ?? 0.5
                // From the left to the right, whichever way the axis goes.
                let (start, end) = direction != .y && from.x > to.x ? (to, from) : (from, to)
                let at = CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)
                all.append(Value(id: "\(axis) title \(number)", place: .init(axis: axis, kind: .title(title.spacing ?? 4), at: at, out: out), view: AnyView(title.view.font(.caption).foregroundStyle(.secondary).besidePlot())))
            }
        }
        return all
    }
    @ViewBuilder private func label(_ label: _AxisPart.Label, _ part: _AxisPart, _ datum: _Datum, _ scale: PositionScale) -> some View {
        Group {
            switch label.content {
            case .value: model.text(datum, scale)
            case .format(let format): if let text = format(datum, model.locale) { Text(verbatim: text) }
            case .view(let view): view
            }
        }
        .font(part.font ?? .caption2)
        .foregroundStyle(part.style?.shown ?? AnyShapeStyle(.secondary))
        .besidePlot()
    }
    var body: some View {
        Outside(size: sight.size) { ForEach(values) { value in value.view.environment(\.layoutDirection, direction).layoutValue(key: Outside.Key.self, value: value.place) } }.allowsHitTesting(false)
    }
}
/// Puts what stands outside of the box beside the points where it belongs, without one covering another.
struct Outside: Layout {
    struct Place { enum Kind { case label, kept, title(CGFloat) }; var axis: Int, kind: Kind, at: CGPoint, out: CGVector, offset = CGSize.zero }
    struct Key: LayoutValueKey { static var defaultValue: Place? { nil } }
    let size: CGSize
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var taken: [CGRect] = [], reach = [CGFloat](repeating: 4, count: 3)
        /// Beside a point, so far away from it that all of it is out of the way.
        func box(_ place: Place, _ size: CGSize, _ away: CGFloat) -> CGRect {
            let half = abs(place.out.dx) * size.width / 2 + abs(place.out.dy) * size.height / 2
            return CGRect(x: place.at.x + place.out.dx * (away + half) - size.width / 2 + place.offset.width, y: place.at.y + place.out.dy * (away + half) - size.height / 2 + place.offset.height, width: size.width, height: size.height)
        }
        func put(_ subview: LayoutSubview, _ box: CGRect) { subview.place(at: CGPoint(x: bounds.minX + box.minX, y: bounds.minY + box.minY), proposal: ProposedViewSize(box.size)) }
        func areApart(_ one: CGRect, _ other: CGRect) -> Bool { !one.insetBy(dx: -3, dy: 0).intersects(other) }
        for axis in 0..<3 {
            var labels: [(view: LayoutSubview, box: CGRect, isKept: Bool)] = []
            for subview in subviews {
                guard let place = subview[Key.self], place.axis == axis else { continue }
                switch place.kind {
                case .label, .kept:
                    let measured = subview.sizeThatFits(.unspecified)
                    var isKept = false
                    if case .kept = place.kind { isKept = true }
                    labels.append((subview, box(place, measured, 6), isKept))
                    reach[axis] = max(reach[axis], 6 + abs(place.out.dx) * measured.width + abs(place.out.dy) * measured.height)
                case .title: break
                }
            }
            // Where there is no room for all, every second is there, or every third: what is left out is as far apart as what stays.
            let free = labels.filter { !$0.isKept }.map(\.box)
            let step = (1...max(free.count, 1)).first { step in
                let some = stride(from: 0, to: free.count, by: step).map { free[$0] }
                return zip(some, some.dropFirst()).allSatisfy(areApart)
            } ?? 1
            var number = 0
            for label in labels {
                defer { if !label.isKept { number += 1 } }
                guard label.isKept || number % step == 0 && taken.allSatisfy({ areApart($0, label.box) }) else { label.view.leaveOut(); continue }
                taken.append(label.box)
                put(label.view, label.box)
            }
        }
        for subview in subviews {
            guard let place = subview[Key.self], case .title(let spacing) = place.kind else { continue }
            var box = box(place, subview.sizeThatFits(ProposedViewSize(width: size.width, height: nil)), reach[place.axis] + spacing)
            // Within the picture, as far as it has room.
            box.origin = CGPoint(x: max(min(box.minX, size.width - box.width), 0), y: max(min(box.minY, size.height - box.height), 0))
            put(subview, box)
        }
    }
}

/// Finds the mark that a tap meets.
struct SpaceSelecting: ViewModifier {
    let model: ChartModel, solids: Solids, sight: Sight
    func body(content: Content) -> some View {
        if Direction.allCases.contains(where: { model.settings.axis($0).select?.value != nil }) {
            content.contentShape(Rectangle()).simultaneousGesture(SpatialTapGesture().onEnded { select(at: $0.location) })
        } else { content }
    }
    private func select(at point: CGPoint) {
        let found = found(at: point)
        for direction in Direction.allCases { model.settings.axis(direction).select?.value?(found?[direction]) }
    }
    /// What stands at the nearest place that is under the finger, or almost.
    func found(at point: CGPoint) -> [Direction: _Datum]? {
        var best: (depth: Double, distance: CGFloat, values: [Direction: _Datum])?
        func offer(_ depth: Double, _ distance: CGFloat, _ values: @autoclosure () -> [Direction: _Datum]) {
            // What lies under the finger counts before what lies beside it; of those the one in front.
            if let best, (best.distance, -best.depth) <= (distance, -depth) { return }
            best = (depth, distance, values())
        }
        for (index, extent) in solids.extents where solids.surfaces[index] == nil {
            let frame = sight.points(extent.low, extent.high), mark = model.marks[index]
            let distance = hypot(max(frame.minX - point.x, point.x - frame.maxX, 0), max(frame.minY - point.y, point.y - frame.maxY, 0))
            guard distance < 16 else { continue }
            var values: [Direction: _Datum] = [:]
            for direction in Direction.allCases { if case .value(let value) = mark[direction] { values[direction] = value.original } }
            offer(sight.point((extent.low + extent.high) / 2).depth, distance, values)
        }
        for mesh in solids.surfaces.values {
            let seen = mesh.places.map { sight.point(SIMD3<Double>($0)) }
            for start in stride(from: 0, to: mesh.corners.count, by: 3) {
                let numbers = mesh.corners[start..<start + 3].map(Int.init), (a, b, c) = (seen[numbers[0]], seen[numbers[1]], seen[numbers[2]])
                let area = (b.at.x - a.at.x) * (c.at.y - a.at.y) - (c.at.x - a.at.x) * (b.at.y - a.at.y)
                guard abs(area) > 1e-9 else { continue }
                let v = Double(((point.x - a.at.x) * (c.at.y - a.at.y) - (c.at.x - a.at.x) * (point.y - a.at.y)) / area)
                let w = Double(((b.at.x - a.at.x) * (point.y - a.at.y) - (point.x - a.at.x) * (b.at.y - a.at.y)) / area)
                guard v >= 0, w >= 0, v + w <= 1 else { continue }
                let places = numbers.map { SIMD3<Double>(mesh.places[$0]) }, place = places[0] + (places[1] - places[0]) * v + (places[2] - places[0]) * w
                offer(a.depth + (b.depth - a.depth) * v + (c.depth - a.depth) * w, 0, solids.values(at: place))
            }
        }
        return best?.values
    }
}
extension Solids {
    func values(at place: SIMD3<Double>) -> [Direction: _Datum] {
        var values: [Direction: _Datum] = [:]
        for (axis, direction) in Direction.allCases.enumerated() { values[direction] = scales[axis]?.datum(at: CGFloat(place[axis])) }
        return values
    }
}
