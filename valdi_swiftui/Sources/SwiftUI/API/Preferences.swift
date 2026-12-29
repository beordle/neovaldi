import Foundation

/// What views say to those around them. There is one way for it: a value is gathered from the tree of views, in their order.
public protocol PreferenceKey {
    associatedtype Value
    static var defaultValue: Self.Value { get }
    static func reduce(value: inout Self.Value, nextValue: () -> Self.Value)
}
extension PreferenceKey where Value: ExpressibleByNilLiteral {
    public static var defaultValue: Self.Value { nil }
}
extension PreferenceKey {
    static func add(_ next: Value, to value: inout Value?) {
        guard var sum = value else { return value = next }
        reduce(value: &sum) { next }
        value = sum
    }
}
/// `value` as that of `K`, if it is the key that is asked for.
private func changing<K: PreferenceKey, Asked: PreferenceKey>(_: K.Type, _: Asked.Type, _ value: inout Asked.Value?, _ body: (inout K.Value?) -> Void) {
    guard K.self == Asked.self else { return }
    var own = value.map { $0 as! K.Value }
    body(&own)
    value = own.map { $0 as! Asked.Value }
}

private struct PreferenceModifier<Key: PreferenceKey>: PrimitiveModifier {
    nonisolated(unsafe) let body: (inout Key.Value?) -> Void
    var hasItem: Bool { false }
    var changesPreferences: Bool { true }
    func change<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?, _ node: _ViewNode) { changing(Key.self, key, &value, body) }
}

// MARK: Anchors

/// A place that one view tells of and another asks for: `proxy[anchor]` says where it is in that view's own coordinates.
@frozen public struct Anchor<Value> {
    let resolve: (WindowFrame) -> Value
    /// In the window, by which two are told apart.
    var absolute: Value { resolve(WindowFrame(frame: CGRect(x: 0, y: 0, width: 1, height: 1))) }

    @frozen public struct Source {
        /// For where the view lies and where the one that asks does.
        let make: (WindowFrame) -> (WindowFrame) -> Value
    }
}
extension Anchor: @unchecked Sendable where Value: Sendable {}
extension Anchor.Source: @unchecked Sendable where Value: Sendable {}
extension Anchor: Equatable where Value: Equatable {
    public static func == (a: Self, b: Self) -> Bool { a.absolute == b.absolute }
}
extension Anchor: Hashable where Value: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(absolute) }
}
extension Anchor.Source where Value == CGRect {
    public static func rect(_ r: CGRect) -> Anchor<CGRect>.Source {
        .init { own in
            let place = own.coordinates.outside(r)
            return { $0.coordinates.inside(place) }
        }
    }
    public static var bounds: Anchor<CGRect>.Source { .init { own in { $0.coordinates.inside(own.frame) } } }
}
extension Anchor.Source where Value == CGPoint {
    private static func at(_ point: @escaping (CGSize) -> CGPoint) -> Anchor<CGPoint>.Source {
        .init { own in
            let place = own.coordinates.outside(point(own.frame.size))
            return { $0.coordinates.inside(place) }
        }
    }
    public static func point(_ p: CGPoint) -> Anchor<CGPoint>.Source { at { _ in p } }
    public static func unitPoint(_ p: UnitPoint) -> Anchor<CGPoint>.Source { at { CGPoint(x: p.x * $0.width, y: p.y * $0.height) } }
    public static var topLeading: Anchor<CGPoint>.Source { unitPoint(.topLeading) }
    public static var top: Anchor<CGPoint>.Source { unitPoint(.top) }
    public static var topTrailing: Anchor<CGPoint>.Source { unitPoint(.topTrailing) }
    public static var leading: Anchor<CGPoint>.Source { unitPoint(.leading) }
    public static var center: Anchor<CGPoint>.Source { unitPoint(.center) }
    public static var trailing: Anchor<CGPoint>.Source { unitPoint(.trailing) }
    public static var bottomLeading: Anchor<CGPoint>.Source { unitPoint(.bottomLeading) }
    public static var bottom: Anchor<CGPoint>.Source { unitPoint(.bottom) }
    public static var bottomTrailing: Anchor<CGPoint>.Source { unitPoint(.bottomTrailing) }
}
extension Anchor.Source {
    public init<T>(_ array: [Anchor<T>.Source]) where Value == [T] {
        self.init { own in
            let parts = array.map { $0.make(own) }
            return { asker in parts.map { $0(asker) } }
        }
    }
    public init<T>(_ anchor: Anchor<T>.Source?) where Value == T? {
        self.init { own in
            let part = anchor?.make(own)
            return { asker in part?(asker) }
        }
    }
}

private struct AnchorModifier<A, Key: PreferenceKey>: PrimitiveModifier {
    let source: Anchor<A>.Source
    nonisolated(unsafe) let body: (inout Key.Value?, Anchor<A>) -> Void
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { NotedItem(self, inner, node) }
    var changesPreferences: Bool { true }
    func change<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?, _ node: _ViewNode) {
        // Before it was laid out it lies nowhere, and says so by an empty place.
        let anchor = Anchor<A>(resolve: source.make(node.place ?? WindowFrame()))
        changing(Key.self, key, &value) { body(&$0, anchor) }
    }
}
/// Notes where the view is shown.
@MainActor private final class NotedItem<M: ViewModifier>: ModifierItem<M> {
    override var spacer: SpacerItem? { inner.spacer }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        node.place = pass.inWindow(frame)
        pass.scrolls.forEach { $0.isWatched = true }
        inner.render(frame, proposal, &pass)
    }
}

// MARK: Those who listen

private struct PreferenceActionModifier<Key: PreferenceKey>: ViewModifier where Key.Value: Equatable {
    typealias Body = Never
    nonisolated(unsafe) let action: (Key.Value) -> Void
    static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> {
        PreferenceActionNode(view, context)
    }
}
private final class PreferenceActionNode<V: View, Key: PreferenceKey>: _TypedNode<ModifiedContent<V, PreferenceActionModifier<Key>>> where Key.Value: Equatable {
    private var content: _TypedNode<V>!
    private var told: Key.Value?

    override init(_ view: ModifiedContent<V, PreferenceActionModifier<Key>>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
        graph.watchLayouts { [weak self] in self?.tell() ?? false }
    }
    override var items: [LayoutItem] { content.items }
    override var pieces: [Piece] { own(content.pieces) }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override func evaluate() {
        if let content { content.update(view.content, environment) } else { content = V._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment)) }
    }
    /// Once for the first value, whichever that is, and then for each other one.
    private func tell() -> Bool {
        guard isMounted else { return false }
        var value: Key.Value?
        gather(Key.self, &value)
        let now = value ?? Key.defaultValue
        if now != told {
            told = now
            afterUpdate { [weak self] in self?.view.modifier.action(now) }
        }
        return true
    }
}

/// A view made of what the content says, behind it or before it.
private struct PreferenceSideModifier<Key: PreferenceKey>: PrimitiveModifier {
    let alignment: Alignment
    let isBehind: Bool
    nonisolated(unsafe) let transform: (Key.Value) -> any View
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { PreferenceSideItem(self, inner, node) }
}
@MainActor private final class PreferenceSideItem<Key: PreferenceKey>: ModifierItem<PreferenceSideModifier<Key>> {
    private let side = SideView()
    private var last: (value: Key.Value, evaluations: Int, version: Int)?
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        // The content goes first also where it lies in front: only then it is known where its anchors are.
        let start = pass.elements.count
        inner.render(frame, proposal, &pass)
        let middle = pass.elements.count
        var gathered: Key.Value?
        node.children.forEach { $0.gather(Key.self, &gathered) }
        let value = gathered ?? Key.defaultValue
        if last == nil || last!.evaluations != node.evaluations || !isSameValue(value, last!.value) { last = (value, node.evaluations, (last?.version ?? 0) + 1) }
        let transform = modifier.transform
        side.render(graph.track(node) { transform(value) }, modifier.alignment, node, token: last!.version, in: frame, &pass)
        if modifier.isBehind {
            let content = pass.elements[start..<middle]
            pass.elements.removeSubrange(start..<middle)
            pass.elements += content
        }
    }
    override func unmount() { side.unmount() }
}
extension SideView {
    /// Offers a view the size of what it lies beside, and shows it there.
    func render(_ view: @autoclosure () -> any View, _ alignment: Alignment, _ owner: _ViewNode, token: AnyHashable? = nil, in frame: CGRect, _ pass: inout RenderPass) {
        let item = item(view(), alignment, owner, token: token), inside = ProposedViewSize(frame.size)
        let content = item.dimensions(inside), box = ViewDimensions(item: LayoutItem(owner.graph), size: frame.size, proposal: inside)
        let origin = CGPoint(x: frame.minX + box[alignment.horizontal] - content[alignment.horizontal], y: frame.minY + box[alignment.vertical] - content[alignment.vertical])
        item.render(CGRect(origin: origin, size: content.size), inside, &pass)
    }
}

extension View {
    nonisolated public func preference<K: PreferenceKey>(key: K.Type = K.self, value: K.Value) -> some View { modifier(PreferenceModifier<K> { $0 = value }) }
    nonisolated public func transformPreference<K: PreferenceKey>(_ key: K.Type = K.self, _ callback: @escaping (inout K.Value) -> Void) -> some View {
        modifier(PreferenceModifier<K> { given in
            var value = given ?? K.defaultValue
            callback(&value)
            given = value
        })
    }
    nonisolated public func onPreferenceChange<K: PreferenceKey>(_ key: K.Type = K.self, perform action: @escaping (K.Value) -> Void) -> some View where K.Value: Equatable {
        modifier(PreferenceActionModifier<K>(action: action))
    }
    nonisolated public func anchorPreference<A, K: PreferenceKey>(key _: K.Type = K.self, value: Anchor<A>.Source, transform: @escaping (Anchor<A>) -> K.Value) -> some View {
        modifier(AnchorModifier<A, K>(source: value) { $0 = transform($1) })
    }
    nonisolated public func transformAnchorPreference<A, K: PreferenceKey>(key _: K.Type = K.self, value: Anchor<A>.Source, transform: @escaping (inout K.Value, Anchor<A>) -> Void) -> some View {
        modifier(AnchorModifier<A, K>(source: value) { given, anchor in
            var value = given ?? K.defaultValue
            transform(&value, anchor)
            given = value
        })
    }
    nonisolated public func overlayPreferenceValue<Key: PreferenceKey, T: View>(_ key: Key.Type = Key.self, @ViewBuilder _ transform: @escaping (Key.Value) -> T) -> some View {
        modifier(PreferenceSideModifier<Key>(alignment: .center, isBehind: false, transform: transform))
    }
    nonisolated public func overlayPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type, alignment: Alignment = .center, @ViewBuilder _ transform: @escaping (K.Value) -> V) -> some View {
        modifier(PreferenceSideModifier<K>(alignment: alignment, isBehind: false, transform: transform))
    }
    nonisolated public func backgroundPreferenceValue<Key: PreferenceKey, T: View>(_ key: Key.Type = Key.self, @ViewBuilder _ transform: @escaping (Key.Value) -> T) -> some View {
        modifier(PreferenceSideModifier<Key>(alignment: .center, isBehind: true, transform: transform))
    }
    nonisolated public func backgroundPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type, alignment: Alignment = .center, @ViewBuilder _ transform: @escaping (K.Value) -> V) -> some View {
        modifier(PreferenceSideModifier<K>(alignment: alignment, isBehind: true, transform: transform))
    }
}
