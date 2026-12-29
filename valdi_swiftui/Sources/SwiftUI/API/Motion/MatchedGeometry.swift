import Foundation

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
}

nonisolated struct MatchKey: Hashable { let id: AnyHashable; let namespace: Namespace.ID }

/// Where the views are in a window that others take their place from.
@MainActor final class Matches {
    private struct Source { weak var item: LayoutItem?; var place: WindowPlace }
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
                there = here.isPart ? here.stand : here.parent
            }
            return false
        }
    }
    /// Where the source is; whether it is another one than this.
    func frame(_ key: MatchKey) -> CGRect? {
        let frame = sources[key].flatMap { $0.item == nil ? nil : $0.place.now.frame }
        taken[key] = .some(frame)
        return frame
    }
    func isSource(_ item: LayoutItem, _ key: MatchKey) -> Bool { sources[key]?.item === item }
    fileprivate func put(_ key: MatchKey, _ item: LayoutItem, _ place: WindowPlace) { sources[key] = Source(item: item, place: place) }
    /// Whether a view took a place that turned out to be another one; those of the next try begin with what is known now.
    func isStale() -> Bool {
        defer { taken = [:] }
        return taken.contains { key, frame in sources[key]?.place.now.frame != frame }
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
        let place = pass.place(of: frame), own = place.now.frame, number = graph.transactionNumber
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
        let there = modifier.properties.contains(.position) ? pass.window.inside(target) : frame
        inner.render(CGRect(x: there.minX + anchor.x * (there.width - size.width), y: there.minY + anchor.y * (there.height - size.height), width: size.width, height: size.height), offered, &pass)
    }
    override func unmount() {
        super.unmount()
        graph.matches.leave(node, self)
    }
}
