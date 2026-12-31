import CoreLocation
import SwiftUI

/// What is on a map: markers, views, lines and areas, and what is made of them.
@MainActor @preconcurrency public protocol MapContent {
    associatedtype Body: MapContent
    @MapContentBuilder var body: Self.Body { get }
    func _collect(into items: _MapCollector)
}
extension MapContent {
    public func _collect(into items: _MapCollector) { body._collect(into: items) }
}
extension Never: MapContent {
    public func _collect(into items: _MapCollector) {}
}
/// Content that brings its items itself.
protocol MapItemSource: MapContent where Body == Never {}
extension MapItemSource { public var body: Never { fatalError() } }

/// Content that is made of data.
@MainActor @preconcurrency public protocol DynamicMapContent: MapContent {
    associatedtype Data: Collection
    var data: Self.Data { get }
}

@resultBuilder public struct MapContentBuilder {
    public static func buildExpression<Content: MapContent>(_ content: Content) -> Content { content }
    public static func buildBlock() -> EmptyMapContent { EmptyMapContent() }
    public static func buildBlock<C: MapContent>(_ content: C) -> C { content }
    @_disfavoredOverload public static func buildBlock<each Content: MapContent>(_ content: repeat each Content) -> TupleMapContent<(repeat each Content)> {
        var all: [any MapContent] = []
        repeat all.append(each content)
        return TupleMapContent((repeat each content), all)
    }
    public static func buildIf<Content: MapContent>(_ content: Content?) -> Content? { content }
    public static func buildEither<TrueContent: MapContent, FalseContent: MapContent>(first: TrueContent) -> _ConditionalMapContent<TrueContent, FalseContent> { .init(.yes(first)) }
    public static func buildEither<TrueContent: MapContent, FalseContent: MapContent>(second: FalseContent) -> _ConditionalMapContent<TrueContent, FalseContent> { .init(.no(second)) }
    public static func buildLimitedAvailability(_ content: any MapContent) -> some MapContent { AnyMapContent(erasing: content) }
}

@MainActor @preconcurrency public struct EmptyMapContent: MapContent {
    nonisolated public init() {}
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) {}
}
@MainActor @frozen @preconcurrency public struct TupleMapContent<T>: MapContent {
    public var value: T
    nonisolated(unsafe) let contents: [any MapContent]
    nonisolated init(_ value: T, _ contents: [any MapContent]) { (self.value, self.contents) = (value, contents) }
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { for (index, content) in contents.enumerated() { items.within(index) { content._collect(into: items) } } }
}
/// One of two contents, whichever a condition chose.
@MainActor @preconcurrency public struct _ConditionalMapContent<TrueContent: MapContent, FalseContent: MapContent>: MapContent {
    enum Storage { case yes(TrueContent), no(FalseContent) }
    nonisolated(unsafe) let storage: Storage
    nonisolated init(_ storage: Storage) { self.storage = storage }
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) {
        switch storage {
        case .yes(let content): items.within(true) { content._collect(into: items) }
        case .no(let content): items.within(false) { content._collect(into: items) }
        }
    }
}
extension Optional: MapContent where Wrapped: MapContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { self?._collect(into: items) }
}
@MainActor @preconcurrency public struct AnyMapContent: MapContent {
    nonisolated(unsafe) let content: any MapContent
    nonisolated public init<Content: MapContent>(_ base: Content) { self.init(erasing: base) }
    nonisolated init(erasing content: any MapContent) { self.content = (content as? AnyMapContent)?.content ?? content }
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { content._collect(into: items) }
}
extension Group: MapContent where Content: MapContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    nonisolated public init(@MapContentBuilder content: () -> Content) { self.init(content: content()) }
    public func _collect(into items: _MapCollector) { content._collect(into: items) }
}
extension ForEach: MapContent, DynamicMapContent where Content: MapContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    /// What is made of an element is selected by the element's identity, unless it has a tag.
    public func _collect(into items: _MapCollector) {
        for element in data { items.within(id(element), isTag: true) { content(element)._collect(into: items) } }
    }
    nonisolated public init(_ data: Data, @MapContentBuilder content: @escaping (Data.Element) -> Content) where Data.Element: Identifiable, ID == Data.Element.ID { self.init(data: data, content: content) { $0.id } }
    nonisolated public init(_ data: Data, id: KeyPath<Data.Element, ID>, @MapContentBuilder content: @escaping (Data.Element) -> Content) { self.init(data: data, content: content) { $0[keyPath: id] } }
    nonisolated public init(_ data: Range<Int>, @MapContentBuilder content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int { self.init(data: data, content: content) { $0 } }
}

// MARK: What it comes to

/// Which of the contents it is, by the way through the builders that led to it.
struct MapIdentity: Hashable { var steps: [AnyHashable] = [] }

/// What was said of an item by the modifiers around it. The innermost counts.
struct MapLook {
    var tint, foreground: AnyShapeStyle?
    /// What a line is drawn with, and how; nil for what was not said.
    var strokePaint: AnyShapeStyle?
    var stroke: StrokeStyle?
    var level: MKOverlayLevel?
    var titles, subtitles: Visibility?
    /// What selects it. That of a `ForEach` comes after the one that the app has given.
    var tag: AnyHashable?
    var identities: [AnyHashable] = []
}
struct MapItem: Identifiable {
    enum Content { case place(MapPlace), user(MapUserPlace), shape(MapOutline) }
    let id: MapIdentity
    let content: Content
    var look = MapLook()
    /// Nil for something that is nowhere.
    var known: MapItem? {
        switch content {
        case .place(let place): place.coordinate.isFinite ? self : nil
        case .user: self
        case .shape(let outline): MapItem(id: id, content: .shape(outline.known), look: look)
        }
    }
}
/// A marker, or a view of the app's.
struct MapPlace {
    var coordinate: CLLocationCoordinate2D
    var anchor: UnitPoint
    var isMarker: Bool
    /// The view, or what is in the balloon of a marker; nil for a marker without a picture of its own.
    var content: AnyView?
    var title: AnyView
    var subtitle: String?
    /// The color of what is in the balloon, if it is not white.
    var glyph: AnyShapeStyle?
    /// What stands over it while it is selected.
    var callout: AnyView?
    /// Whether the title has something that is read.
    var isNamed = true
    /// Nil for one that an app draws its own way.
    var opacity = 1.0
    /// What lies over a balloon.
    var over: AnyView?
    func moved(to coordinate: CLLocationCoordinate2D) -> MapPlace {
        var place = self
        place.coordinate = coordinate
        return place
    }
}
struct MapUserPlace {
    let anchor: UnitPoint
    /// Nil for the system's own.
    let content: ((UserLocation) -> AnyView)?
    /// One that is like any other mark, wherever the user is.
    var mark: MapPlace?
}

/// Goes through the content and notes what there is.
@MainActor public final class _MapCollector {
    private(set) var items: [MapItem] = []
    private var steps: [AnyHashable] = [], identities: [AnyHashable] = []
    func within(_ step: some Hashable, isTag: Bool = false, _ collect: () -> Void) {
        steps.append(AnyHashable(step))
        if isTag { identities.append(AnyHashable(step)) }
        collect()
        steps.removeLast()
        if isTag { identities.removeLast() }
    }
    func add(_ content: MapItem.Content) {
        var item = MapItem(id: MapIdentity(steps: steps), content: content)
        item.look.identities = identities.reversed()
        items.append(item)
    }
    /// What a modifier says of each item of a content.
    func change(_ content: some MapContent, _ change: (inout MapLook) -> Void) {
        let first = items.count
        content._collect(into: self)
        for index in first..<items.count { change(&items[index].look) }
    }
    static func items(of content: some MapContent) -> [MapItem] {
        let collector = _MapCollector()
        content._collect(into: collector)
        return collector.items
    }
}

struct ChangedMapContent<Content: MapContent>: MapItemSource {
    nonisolated(unsafe) let content: Content
    nonisolated(unsafe) let change: (inout MapLook) -> Void
    nonisolated init(_ content: Content, _ change: @escaping (inout MapLook) -> Void) { (self.content, self.change) = (content, change) }
    func _collect(into items: _MapCollector) { items.change(content, change) }
}
extension MapContent {
    /// What selects it, where the selection of the map has this type.
    public func tag<V: Hashable>(_ tag: V) -> some MapContent { ChangedMapContent(self) { $0.tag = $0.tag ?? AnyHashable(tag) } }
    public func tint<S: ShapeStyle>(_ tint: S) -> some MapContent { ChangedMapContent(self) { $0.tint = $0.tint ?? AnyShapeStyle(tint) } }
    public func foregroundStyle(_ content: some ShapeStyle) -> some MapContent { ChangedMapContent(self) { $0.foreground = $0.foreground ?? AnyShapeStyle(content) } }
    public func stroke(_ content: some ShapeStyle, lineWidth: CGFloat = 1) -> some MapContent { stroke(content, style: StrokeStyle(lineWidth: lineWidth)) }
    public func stroke(_ content: some ShapeStyle, style: StrokeStyle) -> some MapContent {
        ChangedMapContent(self) { ($0.strokePaint, $0.stroke) = ($0.strokePaint ?? AnyShapeStyle(content), $0.stroke ?? style) }
    }
    public func stroke(lineWidth: CGFloat = 1) -> some MapContent { strokeStyle(style: StrokeStyle(lineWidth: lineWidth)) }
    public func strokeStyle(style: StrokeStyle) -> some MapContent { ChangedMapContent(self) { $0.stroke = $0.stroke ?? style } }
    public func mapOverlayLevel(level: MKOverlayLevel) -> some MapContent { ChangedMapContent(self) { $0.level = $0.level ?? level } }
    public func annotationTitles(_ visibility: Visibility) -> some MapContent { ChangedMapContent(self) { $0.titles = $0.titles ?? visibility } }
    public func annotationSubtitles(_ visibility: Visibility) -> some MapContent { ChangedMapContent(self) { $0.subtitles = $0.subtitles ?? visibility } }
}
/// Above or below the names that the map has.
public enum MKOverlayLevel: Int, Sendable { case aboveRoads = 0, aboveLabels }
