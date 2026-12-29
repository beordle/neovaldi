import Foundation

/// Names that are a view's own, for views that belong together.
@propertyWrapper public struct Namespace: DynamicProperty, Sendable {
    public struct ID: Hashable, Sendable { let number: Int }
    private var id = ID(number: 0)
    public init() {}
    public var wrappedValue: ID { id }
}
extension Namespace: BuiltinDynamicProperty {
    private final class Slot { let id: ID; init(_ id: ID) { self.id = id } }
    @MainActor private static var last = 0
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        if slot == nil {
            Self.last += 1
            slot = Slot(ID(number: Self.last))
        }
        id = (slot as! Slot).id
    }
}

public struct MatchedGeometryProperties: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let position = MatchedGeometryProperties(rawValue: 1), size = MatchedGeometryProperties(rawValue: 2)
    public static let frame: MatchedGeometryProperties = [.position, .size]
}

extension View {
    nonisolated public func matchedGeometryEffect<ID: Hashable>(id: ID, in namespace: Namespace.ID, properties: MatchedGeometryProperties = .frame,
                                                                 anchor: UnitPoint = .center, isSource: Bool = true) -> some View {
        modifier(MatchedModifier(key: .init(id: AnyHashable(id), namespace: namespace), properties: properties, anchor: anchor, isSource: isSource))
    }
    /// What is in the view moves with it, and not each part by itself.
    nonisolated public func geometryGroup() -> some View { modifier(GroupModifier()) }
}
private struct GroupModifier: PrimitiveModifier, Equatable {
    nonisolated init() {}
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { GroupItem(self, inner, node) }
}
@MainActor private final class GroupItem: ModifierItem<GroupModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { wrap(frame, proposal, &pass, [:]) }
}

nonisolated struct MatchKey: Hashable { let id: AnyHashable; let namespace: Namespace.ID }

/// Where a view is in the window by now: what scrolls around it moves it without a layout.
@MainActor private struct MatchedPlace {
    let place: WindowPlace, size: CGSize
    init(_ frame: CGRect, _ pass: RenderPass) { (place, size) = (WindowPlace(frame, pass), frame.size) }
    var now: CGRect { CGRect(origin: place.now, size: size) }
}

/// Where the views are in a window that others take their place from.
@MainActor final class Matches {
    private struct Source { weak var item: LayoutItem?; var place: MatchedPlace }
    private var sources: [MatchKey: Source] = [:]
    /// The places that were taken in this layout.
    private var taken: [MatchKey: CGRect?] = [:]
    private var members: [ObjectIdentifier: WeakNode] = [:]
    private struct WeakNode { weak var node: _ViewNode? }

    func join(_ node: _ViewNode) { members[ObjectIdentifier(node)] = WeakNode(node: node) }
    func leave(_ node: _ViewNode, _ item: LayoutItem) {
        members[ObjectIdentifier(node)] = nil
        for (key, source) in sources where source.item === item { sources[key] = nil }
    }
    /// Whether something in this view takes its place from another.
    func isAny(in node: _ViewNode) -> Bool {
        members.values.contains { member in
            var there = member.node
            while let here = there {
                if here === node { return true }
                there = here.parent
            }
            return false
        }
    }
    /// Where the source is; whether it is another one than this.
    func frame(_ key: MatchKey) -> CGRect? {
        let frame = sources[key].flatMap { $0.item == nil ? nil : $0.place.now }
        taken[key] = .some(frame)
        return frame
    }
    func isSource(_ item: LayoutItem, _ key: MatchKey) -> Bool { sources[key]?.item === item }
    fileprivate func put(_ key: MatchKey, _ item: LayoutItem, _ place: MatchedPlace) { sources[key] = Source(item: item, place: place) }
    /// Whether a view took a place that turned out to be another one; those of the next try begin with what is known now.
    func isStale() -> Bool {
        defer { taken = [:] }
        return taken.contains { key, frame in sources[key]?.place.now != frame }
    }
}

private struct MatchedModifier: PrimitiveModifier, Equatable {
    nonisolated(unsafe) let key: MatchKey
    let properties: MatchedGeometryProperties
    let anchor: UnitPoint
    let isSource: Bool
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { MatchedItem(self, inner, node) }
}
@MainActor private final class MatchedItem: ModifierItem<MatchedModifier> {
    /// Where the source was that it takes the place of, the update it came with, and what goes along with its way to its own place.
    private var arrival: (from: CGRect, number: Int, transaction: Transaction)?
    private var isShown = false

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        graph.matches.join(node)
        let place = MatchedPlace(frame, pass), own = place.now, number = graph.transactionNumber
        var target: CGRect?
        if modifier.isSource, !node.isLeaving {
            if !isShown, pass.transaction.animation != nil, !graph.matches.isSource(self, modifier.key), let from = graph.matches.frame(modifier.key) {
                arrival = (from, number, pass.transaction)
                graph.ghosts.arrive(node)
            }
            graph.matches.put(modifier.key, self, place)
            if arrival?.number == number { target = arrival?.from }
        } else {
            target = graph.matches.frame(modifier.key)
        }
        isShown = true
        let outer = pass.transaction
        if let arrival, arrival.number == number - 1 { pass.transaction = arrival.transaction }
        defer { pass.transaction = outer }
        guard let target, target != own else { return inner.render(frame, proposal, &pass) }
        let anchor = modifier.anchor
        var size = frame.size, offered = proposal
        if modifier.properties.contains(.size) {
            offered = ProposedViewSize(target.size)
            size = inner.measure(offered)
        }
        let there = modifier.properties.contains(.position) ? target.offsetBy(dx: frame.minX - own.minX, dy: frame.minY - own.minY) : frame
        inner.render(CGRect(x: there.minX + anchor.x * (there.width - size.width), y: there.minY + anchor.y * (there.height - size.height), width: size.width, height: size.height), offered, &pass)
    }
    override func unmount() {
        super.unmount()
        graph.matches.leave(node, self)
    }
}
