import Foundation

public protocol CoordinateSpaceProtocol { var coordinateSpace: CoordinateSpace { get } }
public enum CoordinateSpace: Hashable {
    case global, local, named(AnyHashable)
    public var isGlobal: Bool { self == .global }
    public var isLocal: Bool { self == .local }
}
extension CoordinateSpace: @unchecked Sendable {}
public struct GlobalCoordinateSpace: CoordinateSpaceProtocol, Sendable {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .global }
}
public struct LocalCoordinateSpace: CoordinateSpaceProtocol, Sendable {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .local }
}
public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable, @unchecked Sendable {
    let name: AnyHashable
    public var coordinateSpace: CoordinateSpace { .named(name) }
}
extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace { public static var global: GlobalCoordinateSpace { GlobalCoordinateSpace() } }
extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace { public static var local: LocalCoordinateSpace { LocalCoordinateSpace() } }
extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    public static func named(_ name: some Hashable) -> NamedCoordinateSpace { NamedCoordinateSpace(name: AnyHashable(name)) }
    /// What the nearest scroll view shows, also the nearest that scrolls along an axis.
    public static var scrollView: NamedCoordinateSpace { NamedCoordinateSpace(name: AnyHashable(ScrollSpace.nearest)) }
    public static func scrollView(axis: Axis) -> Self { NamedCoordinateSpace(name: AnyHashable(ScrollSpace.along(axis))) }
}
enum ScrollSpace: Hashable { case nearest, along(Axis) }

/// Where something was laid out last, and what of that was asked for while a view was made of it.
final class GeometryPlace: @unchecked Sendable {
    /// In the window.
    private(set) var place = WindowFrame()
    private var spaces: [AnyHashable: WindowPlace] = [:]
    private(set) var insets = EdgeInsets()
    private var scrolls: [ScrollPlaces] = []
    private var readings: [() -> Bool] = []
    private var isAsked = false

    @MainActor func move(to frame: CGRect, _ pass: RenderPass) {
        place = pass.inWindow(frame)
        (spaces, scrolls) = (pass.spaces, pass.scrolls)
        insets = EdgeInsets()
        guard let safe = pass.safeArea else { return }
        // Of what lies beside the safe area, as much as touches it.
        if frame.minY <= safe.inner.minY + 0.5 { insets.top = safe.inner.minY - safe.outer.minY }
        if frame.minX <= safe.inner.minX + 0.5 { insets.leading = safe.inner.minX - safe.outer.minX }
        if frame.maxY >= safe.inner.maxY - 0.5 { insets.bottom = safe.outer.maxY - safe.inner.maxY }
        if frame.maxX >= safe.inner.maxX - 0.5 { insets.trailing = safe.outer.maxX - safe.inner.maxX }
    }
    /// Notes what `body` reads.
    func watch<Result>(_ body: () -> Result) -> Result {
        readings = []
        isAsked = true
        defer { isAsked = false }
        return body()
    }
    var isAsBefore: Bool { readings.allSatisfy { $0() } }

    private func read<Value: Equatable>(_ value: @escaping () -> Value) -> Value {
        let now = value()
        if isAsked { readings.append { value() == now } }
        return now
    }
    /// Without an equal sign to go by, it goes by where the asker lies.
    func convert<Value>(_ anchor: Anchor<Value>) -> Value {
        anchor.resolve(read { [unowned self] in self.whole })
    }
    /// Its place in the window, which each step of a scroll view around it changes.
    private var whole: WindowFrame {
        let scrolls = scrolls
        MainActor.assumeIsolated { scrolls.forEach { $0.isWatched = true } }
        return place
    }
    var size: CGSize { read { [unowned self] in place.frame.size } }
    var safeAreaInsets: EdgeInsets { read { [unowned self] in insets } }
    func frame(in space: CoordinateSpace) -> CGRect {
        read { [unowned self] in
            switch space {
            case .local: return CGRect(origin: .zero, size: place.frame.size)
            case .global: return whole.frame
            case .named(let name):
                // One that nobody has the name of is the window.
                return (spaces[name]?.laid.coordinates ?? Coordinates()).inside(whole.frame)
            }
        }
    }
    func bounds(of name: AnyHashable) -> CGRect? {
        read { [unowned self] in
            let own = whole.coordinates
            return spaces[name].map { own.inside($0.laid.frame) }
        }
    }
}

public struct GeometryProxy: Sendable {
    let place: GeometryPlace
    public var size: CGSize { place.size }
    public var safeAreaInsets: EdgeInsets { place.safeAreaInsets }
    public subscript<T>(anchor: Anchor<T>) -> T { place.convert(anchor) }
    public func frame(in coordinateSpace: some CoordinateSpaceProtocol) -> CGRect { place.frame(in: coordinateSpace.coordinateSpace) }
    @_disfavoredOverload public func frame(in coordinateSpace: CoordinateSpace) -> CGRect { place.frame(in: coordinateSpace) }
    public func bounds(of coordinateSpace: NamedCoordinateSpace) -> CGRect? { place.bounds(of: coordinateSpace.name) }
}

@frozen public struct GeometryReader<Content: View>: View {
    public nonisolated(unsafe) var content: (GeometryProxy) -> Content
    /// Its content goes by what the layouts around it find out: it is made again in the middle of each layout that follows a change, never before.
    package var waitsForLayout = false
    nonisolated public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) { self.content = content }
    package nonisolated init(waitsForLayout: Bool, @ViewBuilder content: @escaping (GeometryProxy) -> Content) { (self.content, self.waitsForLayout) = (content, waitsForLayout) }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { GeometryNode(view, context) }
}

/// Its content is made once its place is known, in the middle of a layout.
@MainActor private final class GeometryNode<Content: View>: _TypedNode<GeometryReader<Content>> {
    private var content: _TypedNode<Content>?
    private var item: GeometryItem!
    private let geometry = GeometryPlace()
    private var isPlaced = false, isWaiting = false, isLayingOut = false

    override init(_ view: GeometryReader<Content>, _ context: _NodeContext) {
        super.init(view, context)
        item = GeometryItem(graph)
        item.resolve = { [unowned self] frame, pass in contentItems(frame, pass) }
        item.made = { [unowned self] in content?.items ?? [] }
        graph.invalidateLayout()
    }
    override var items: [LayoutItem] { [item] }
    override var isMadeLazily: Bool { false }
    override var isWhole: Bool { true }
    override var children: [_ViewNode] { content.map { [$0] } ?? [] }
    override func evaluate() {
        guard isPlaced else { return }
        if view.waitsForLayout, !isLayingOut {
            isWaiting = true
            return graph.invalidateLayout()
        }
        let value = reading { geometry.watch { view.content(GeometryProxy(place: geometry)) } }
        if let content { content.update(value, environment) } else {
            content = Content._makeNode(value, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
    private func contentItems(_ frame: CGRect, _ pass: RenderPass) -> [LayoutItem] {
        guard !isLeaving || !isPlaced else { return content?.items ?? [] }
        geometry.move(to: frame, pass)
        if !isPlaced || isWaiting || !geometry.isAsBefore {
            (isPlaced, isWaiting, isLayingOut) = (true, false, true)
            graph.evaluate(self)
            isLayingOut = false
        }
        return content?.items ?? []
    }
}
@MainActor private final class GeometryItem: LayoutItem {
    var resolve: (CGRect, RenderPass) -> [LayoutItem] = { _, _ in [] }
    var made: () -> [LayoutItem] = { [] }
    override var parts: [LayoutItem] { made() }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let inside = ProposedViewSize(frame.size)
        for item in resolve(frame, pass) { item.render(CGRect(origin: frame.origin, size: item.measure(inside)), inside, &pass) }
    }
}

// MARK: Modifiers

private struct SpaceModifier: PrimitiveModifier {
    let space: NamedCoordinateSpace
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { SpaceItem(self, inner, node) }
}
@MainActor private final class SpaceItem: ModifierItem<SpaceModifier> {
    override var spacer: SpacerItem? { inner.spacer }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let around = pass.spaces
        pass.spaces[modifier.space.name] = pass.place(of: frame)
        inner.render(frame, proposal, &pass)
        pass.spaces = around
    }
}

private struct GeometryChangeModifier<T: Equatable & Sendable>: PrimitiveModifier {
    let transform: @Sendable (GeometryProxy) -> T
    nonisolated(unsafe) let action: (T, T) -> Void
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { GeometryChangeItem(self, inner, node) }
}
@MainActor private final class GeometryChangeItem<T: Equatable & Sendable>: ModifierItem<GeometryChangeModifier<T>> {
    override var spacer: SpacerItem? { inner.spacer }
    private let geometry = GeometryPlace()
    private var told: T?
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        geometry.move(to: frame, pass)
        let value = modifier.transform(GeometryProxy(place: geometry))
        if value != told {
            // The first value is told as well: then both are the same.
            let old = told ?? value
            told = value
            node.afterUpdate { [weak self] in self?.modifier.action(old, value) }
        }
        inner.render(frame, proposal, &pass)
    }
}

private struct GeometryGroupModifier: PrimitiveModifier, Equatable {
    nonisolated init() {}
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { GeometryGroupItem(self, inner, node) }
}
/// In an element of its own the content moves as one: what is in it stays where it is in there.
@MainActor private final class GeometryGroupItem: ModifierItem<GeometryGroupModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { wrap(frame, proposal, &pass, [:]) }
}

extension View {
    nonisolated public func coordinateSpace(_ name: NamedCoordinateSpace) -> some View { modifier(SpaceModifier(space: name)) }
    nonisolated public func coordinateSpace<T: Hashable>(name: T) -> some View { coordinateSpace(.named(name)) }
    @preconcurrency nonisolated public func onGeometryChange<T: Equatable & Sendable>(for type: T.Type, of transform: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (_ newValue: T) -> Void) -> some View {
        modifier(GeometryChangeModifier(transform: transform) { action($1) })
    }
    @preconcurrency nonisolated public func onGeometryChange<T: Equatable & Sendable>(for type: T.Type, of transform: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (_ oldValue: T, _ newValue: T) -> Void) -> some View {
        modifier(GeometryChangeModifier(transform: transform, action: action))
    }
    nonisolated public func geometryGroup() -> some View { modifier(GeometryGroupModifier()) }
}
