import Foundation

/// Whose corner points are told from.
public enum CoordinateSpace: Hashable, @unchecked Sendable {
    case global, local
    case named(AnyHashable)
    public var isGlobal: Bool { self == .global }
    public var isLocal: Bool { self == .local }
}
public protocol CoordinateSpaceProtocol {
    var coordinateSpace: CoordinateSpace { get }
}
public struct LocalCoordinateSpace: CoordinateSpaceProtocol, Sendable {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .local }
}
public struct GlobalCoordinateSpace: CoordinateSpaceProtocol, Sendable {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .global }
}
nonisolated public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable, @unchecked Sendable {
    let name: AnyHashable
    public var coordinateSpace: CoordinateSpace { .named(name) }
}
extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace { public static var local: LocalCoordinateSpace { LocalCoordinateSpace() } }
extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace { public static var global: GlobalCoordinateSpace { GlobalCoordinateSpace() } }
extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    public static func named(_ name: some Hashable) -> NamedCoordinateSpace { NamedCoordinateSpace(name: AnyHashable(name)) }
}

/// How far what is in a scroll view has been scrolled. Only one that is asked for it is told by the engine.
@MainActor final class ScrollOffset {
    var offset = CGPoint.zero
    var isAsked = false
}
/// Where something lies in the window: where the layout put it, less what the scroll views around it have scrolled since.
@MainActor struct WindowPlace {
    let origin: CGPoint
    let scrolls: [ScrollOffset]
    init(_ frame: CGRect, _ pass: RenderPass) {
        origin = CGPoint(x: pass.origin.x + frame.minX, y: pass.origin.y + frame.minY)
        scrolls = pass.scrolls
        scrolls.forEach { $0.isAsked = true }
    }
    var now: CGPoint { scrolls.reduce(origin) { CGPoint(x: $0.x - $1.offset.x, y: $0.y - $1.offset.y) } }
}

private struct CoordinateSpaceModifier: PrimitiveModifier, Equatable {
    nonisolated init(name: AnyHashable) { self.name = name }
    nonisolated(unsafe) let name: AnyHashable
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { CoordinateSpaceItem(self, inner, node) }
}
@MainActor private final class CoordinateSpaceItem: ModifierItem<CoordinateSpaceModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let outer = pass.spaces
        pass.spaces[modifier.name] = WindowPlace(frame, pass)
        inner.render(frame, proposal, &pass)
        pass.spaces = outer
    }
}
extension View {
    nonisolated public func coordinateSpace(_ name: NamedCoordinateSpace) -> some View { modifier(CoordinateSpaceModifier(name: name.name)) }
    nonisolated public func coordinateSpace<T: Hashable>(name: T) -> some View { modifier(CoordinateSpaceModifier(name: AnyHashable(name))) }
}
