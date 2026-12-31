import SwiftUI

/// What a chart in space shows.
@MainActor @preconcurrency public protocol Chart3DContent {
    associatedtype Body: Chart3DContent
    @Chart3DContentBuilder @MainActor @preconcurrency var body: Self.Body { get }
    func _collectInSpace(into marks: _MarkCollector)
}
extension Chart3DContent {
    public func _collectInSpace(into marks: _MarkCollector) { body._collectInSpace(into: marks) }
}
extension Never: Chart3DContent {
    public func _collectInSpace(into marks: _MarkCollector) {}
}
extension PointMark: Chart3DContent { public func _collectInSpace(into marks: _MarkCollector) { marks.marks.append(mark) } }
extension RuleMark: Chart3DContent { public func _collectInSpace(into marks: _MarkCollector) { marks.marks.append(mark) } }
extension RectangleMark: Chart3DContent { public func _collectInSpace(into marks: _MarkCollector) { marks.marks.append(mark) } }

/// The surface that a function of `x` and `z` makes. Where that is not a number, there is a hole.
@MainActor @preconcurrency public struct SurfacePlot: Chart3DContent, Sendable {
    private nonisolated(unsafe) let mark: Mark
    nonisolated private init(_ x: PlotLabel, _ y: PlotLabel, _ z: PlotLabel, _ function: @escaping @Sendable (Double, Double) -> Double) {
        var mark = Mark(.surface)
        mark.surface = SurfaceFunction(labels: (x, y, z), height: function)
        self.mark = mark
    }
    nonisolated public init(x: Text, y: Text, z: Text, function: @escaping @Sendable (Double, Double) -> Double) { self.init(.text(x), .text(y), .text(z), function) }
    nonisolated public init(x: LocalizedStringKey, y: LocalizedStringKey, z: LocalizedStringKey, function: @escaping @Sendable (Double, Double) -> Double) {
        self.init(.key(x), .key(y), .key(z), function)
    }
    @_disfavoredOverload nonisolated public init(x: LocalizedStringResource, y: LocalizedStringResource, z: LocalizedStringResource, function: @escaping @Sendable (Double, Double) -> Double) {
        self.init(.resource(x), .resource(y), .resource(z), function)
    }
    @_disfavoredOverload nonisolated public init(x: some StringProtocol, y: some StringProtocol, z: some StringProtocol, function: @escaping @Sendable (Double, Double) -> Double) {
        self.init(.string(String(x)), .string(String(y)), .string(String(z)), function)
    }
    public var body: Never { fatalError() }
    public func _collectInSpace(into marks: _MarkCollector) { marks.marks.append(mark) }
}

// MARK: Several contents

@resultBuilder public struct Chart3DContentBuilder {
    public static func buildExpression<Content: Chart3DContent>(_ expression: Content) -> Content { expression }
    public static func buildBlock() -> some Chart3DContent { SeveralSolids([]) }
    public static func buildBlock<Content: Chart3DContent>(_ components: Content) -> Content { components }
    @_disfavoredOverload public static func buildBlock<each Content: Chart3DContent>(_ content: repeat each Content) -> some Chart3DContent {
        var all: [any Chart3DContent] = []
        repeat all.append(each content)
        return SeveralSolids(all)
    }
    public static func buildOptional<Content: Chart3DContent>(_ component: Content) -> Content { component }
    public static func buildEither<C1: Chart3DContent, C2: Chart3DContent>(first component: C1) -> BuilderConditional<C1, C2> { BuilderConditional(.yes(component)) }
    public static func buildEither<C1: Chart3DContent, C2: Chart3DContent>(second component: C2) -> BuilderConditional<C1, C2> { BuilderConditional(.no(component)) }
    public static func buildLimitedAvailability<Content: Chart3DContent>(_ components: Content) -> some Chart3DContent { SeveralSolids([components]) }
}
struct SeveralSolids: Chart3DContent {
    nonisolated(unsafe) let contents: [any Chart3DContent]
    nonisolated init(_ contents: [any Chart3DContent]) { self.contents = contents }
    var body: Never { fatalError() }
    func _collectInSpace(into marks: _MarkCollector) { for content in contents { content._collectInSpace(into: marks) } }
}
extension BuilderConditional: Chart3DContent where TrueContent: Chart3DContent, FalseContent: Chart3DContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public func _collectInSpace(into marks: _MarkCollector) {
        switch storage {
        case .yes(let content): content._collectInSpace(into: marks)
        case .no(let content): content._collectInSpace(into: marks)
        }
    }
}
extension Optional: Chart3DContent where Wrapped: Chart3DContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public func _collectInSpace(into marks: _MarkCollector) { self?._collectInSpace(into: marks) }
}
extension ForEach: Chart3DContent where Content: Chart3DContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public func _collectInSpace(into marks: _MarkCollector) { for element in data { content(element)._collectInSpace(into: marks) } }

    // What marks of both kinds of charts are in is of a flat one, where nothing else says which it is.
    @_disfavoredOverload nonisolated public init(_ data: Data, @Chart3DContentBuilder content: @escaping (Data.Element) -> Content) where Data.Element: Identifiable, ID == Data.Element.ID {
        self.init(data: data, content: content) { $0.id }
    }
    @_disfavoredOverload nonisolated public init(_ data: Data, id: KeyPath<Data.Element, ID>, @Chart3DContentBuilder content: @escaping (Data.Element) -> Content) { self.init(data: data, content: content) { $0[keyPath: id] } }
    @_disfavoredOverload nonisolated public init(_ data: Range<Int>, @Chart3DContentBuilder content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int { self.init(data: data, content: content) { $0 } }
}

// MARK: Looks

/// A chart's content with something done to each of its marks.
struct ChangedSolids<Content: Chart3DContent>: Chart3DContent {
    nonisolated(unsafe) let content: Content
    nonisolated(unsafe) let change: (inout Mark) -> Void
    nonisolated init(_ content: Content, _ change: @escaping (inout Mark) -> Void) { (self.content, self.change) = (content, change) }
    var body: Never { fatalError() }
    func _collectInSpace(into marks: _MarkCollector) {
        let start = marks.marks.count
        content._collectInSpace(into: marks)
        for index in start..<marks.marks.count { change(&marks.marks[index]) }
    }
}
// As in a flat chart, what is said next to a mark counts before what is said around it.
extension Chart3DContent {
    nonisolated private func changed(_ change: @escaping (inout Mark) -> Void) -> ChangedSolids<Self> { ChangedSolids(self, change) }

    nonisolated public func foregroundStyle(_ surfaceStyle: some Chart3DSurfaceStyle) -> some Chart3DContent {
        let style = surfaceStyle as? BasicChart3DSurfaceStyle
        return changed { if $0.style == nil, $0.solid.style == nil { $0.solid.style = style } }
    }
    nonisolated public func foregroundStyle(_ style: some ShapeStyle) -> some Chart3DContent {
        let box = StyleBox(style)
        return changed { if $0.style == nil, $0.solid.style == nil { $0.style = box } }
    }
    nonisolated public func foregroundStyle<D: Plottable>(by value: PlottableValue<D>) -> some Chart3DContent { changed { $0.styleValue = $0.styleValue ?? value.encoded } }
    /// 1 for a metal, 0 for all else.
    nonisolated public func metalness(_ ratio: Double) -> some Chart3DContent { changed { $0.solid.metalness = $0.solid.metalness ?? ratio } }
    /// How far light is spread that comes back: 0 is a mirror.
    nonisolated public func roughness(_ ratio: Double) -> some Chart3DContent { changed { $0.solid.roughness = $0.solid.roughness ?? ratio } }
    nonisolated public func symbol<S: Chart3DSymbolShape>(_ symbol: S) -> some Chart3DContent {
        let symbol = symbol as? BasicChart3DSymbolShape
        return changed { $0.solid.symbol = $0.solid.symbol ?? symbol }
    }
    nonisolated public func symbolRotation(_ rotation: Rotation3D) -> some Chart3DContent { changed { $0.solid.rotation = $0.solid.rotation ?? rotation } }
    /// As a part of the chart's space, whose sides are 1.
    nonisolated public func symbolSize(_ size: CGFloat) -> some Chart3DContent { changed { $0.solid.size = $0.solid.size ?? size } }
}

public protocol Chart3DSymbolShape {}
public struct BasicChart3DSymbolShape: Chart3DSymbolShape, Hashable, Sendable {
    enum Figure: Hashable, Sendable { case sphere, cube, cylinder, cone }
    let figure: Figure
}
extension Chart3DSymbolShape where Self == BasicChart3DSymbolShape {
    public static var cone: BasicChart3DSymbolShape { Self(figure: .cone) }
    public static var cube: BasicChart3DSymbolShape { Self(figure: .cube) }
    public static var cylinder: BasicChart3DSymbolShape { Self(figure: .cylinder) }
    public static var sphere: BasicChart3DSymbolShape { Self(figure: .sphere) }
}

/// A style that goes by the shape of what has it.
public protocol Chart3DSurfaceStyle: Hashable {}
public struct BasicChart3DSurfaceStyle: Chart3DSurfaceStyle, @unchecked Sendable {
    enum Kind: Hashable { case height(Gradient, ClosedRange<CGFloat>?), normal }
    let kind: Kind
    /// From the lowest to the highest.
    static let heights = Gradient(colors: [.indigo, .blue, .cyan, .green, .yellow, .orange, .red])
}
extension Chart3DSurfaceStyle where Self == BasicChart3DSurfaceStyle {
    /// By how high each point is.
    public static var heightBased: BasicChart3DSurfaceStyle { Self(kind: .height(BasicChart3DSurfaceStyle.heights, nil)) }
    /// By where the surface faces at each point.
    public static var normalBased: BasicChart3DSurfaceStyle { Self(kind: .normal) }
    /// The gradient goes over these values of `y`, or over all that the chart has.
    public static func heightBased(_ gradient: Gradient, yRange: ClosedRange<CGFloat>? = nil) -> Self { Self(kind: .height(gradient, yRange)) }
    public static func heightBased(yRange: ClosedRange<CGFloat>) -> Self { Self(kind: .height(BasicChart3DSurfaceStyle.heights, yRange)) }
}

/// From where a chart in space is seen: `azimuth` around it, to the right of its front, and `inclination` above it.
public struct Chart3DPose: Equatable, Hashable, Sendable {
    public let azimuth: Angle2D, inclination: Angle2D
    public init(azimuth: Angle2D, inclination: Angle2D) { (self.azimuth, self.inclination) = (azimuth, inclination) }
    private init(_ azimuth: Double, _ inclination: Double) { self.init(azimuth: .degrees(azimuth), inclination: .degrees(inclination)) }
    public static let `default` = Chart3DPose(30, 20)
    public static let front = Chart3DPose(0, 0), back = Chart3DPose(180, 0), left = Chart3DPose(-90, 0), right = Chart3DPose(90, 0), top = Chart3DPose(0, 90), bottom = Chart3DPose(0, -90)
}
public struct Chart3DCameraProjection: Equatable, Hashable, Sendable {
    enum Kind: Hashable { case automatic, orthographic, perspective }
    let kind: Kind
    /// Orthographic.
    public static let automatic = Chart3DCameraProjection(kind: .automatic)
    /// What is far is as large as what is near.
    public static let orthographic = Chart3DCameraProjection(kind: .orthographic)
    public static let perspective = Chart3DCameraProjection(kind: .perspective)
}
