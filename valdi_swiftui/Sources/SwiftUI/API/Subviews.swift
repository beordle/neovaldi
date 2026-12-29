import Foundation

public protocol ContainerValueKey {
    associatedtype Value
    static var defaultValue: Self.Value { get }
}

/// What a view says to the container that it is right in, and to none around that.
public struct ContainerValues {
    private var values: [ObjectIdentifier: Any] = [:]
    fileprivate var tag: AnyHashable?
    init() {}
    @MainActor init(of item: LayoutItem) {
        self = item.trait(ObjectIdentifier(ContainerValues.self)) as? ContainerValues ?? ContainerValues()
        tag = item.tag()
    }
    public subscript<Key: ContainerValueKey>(key: Key.Type) -> Key.Value {
        get { values[ObjectIdentifier(key)] as? Key.Value ?? Key.defaultValue }
        set { values[ObjectIdentifier(key)] = newValue }
    }
    public func tag<V: Hashable>(for type: V.Type) -> V? { tag?.base as? V }
    public func hasTag<V: Hashable>(_ tag: V) -> Bool { self.tag == AnyHashable(tag) }
}
extension ContainerValues: @unchecked Sendable {}

private struct ContainerValueModifier<Value>: PrimitiveModifier {
    let keyPath: WritableKeyPath<ContainerValues, Value>
    let value: Value
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ContainerValueItem(self, inner, node) }
    func change(_ section: inout SectionPiece) -> Bool {
        section.values[keyPath: keyPath] = value
        return true
    }
}
@MainActor private final class ContainerValueItem<Value>: ModifierItem<ContainerValueModifier<Value>> {
    override var spacer: SpacerItem? { inner.spacer }
    override func trait(_ key: ObjectIdentifier) -> Any? {
        guard key == ObjectIdentifier(ContainerValues.self) else { return inner.trait(key) }
        var values = inner.trait(key) as? ContainerValues ?? ContainerValues()
        values[keyPath: modifier.keyPath] = modifier.value
        return values
    }
}
extension View {
    nonisolated public func containerValue<V>(_ keyPath: WritableKeyPath<ContainerValues, V>, _ value: V) -> some View { modifier(ContainerValueModifier(keyPath: keyPath, value: value)) }
}
extension LayoutSubview {
    public var containerValues: ContainerValues { MainActor.assumeIsolated { ContainerValues(of: item) } }
}

// MARK: The views in a view

/// One of the views that another is made of, to be put somewhere else. It keeps its state, and is at one place at a time.
public struct Subview: View, Identifiable {
    public struct ID: Hashable {
        private let item: ObjectIdentifier
        fileprivate init(_ item: LayoutItem) { self.item = ObjectIdentifier(item) }
    }
    let item: LayoutItem
    let node: _ViewNode
    /// The environment of those who took the views apart.
    let around: EnvironmentValues
    public nonisolated var id: Subview.ID { ID(item) }
    public var containerValues: ContainerValues { ContainerValues(of: item) }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { SubviewNode(view, context) }
}
extension Subview.ID: @unchecked Sendable {}

private final class SubviewNode: _TypedNode<Subview> {
    override init(_ view: Subview, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] {
        guard isMounted, view.node.isMounted else { return [] }
        if view.item.holder?.isMounted != true { view.item.holder = self }
        return view.item.holder === self ? [view.item] : []
    }
    /// What the way here put into the environment holds for the view too.
    override func evaluate() { view.node.overlay(EnvironmentOverlay(from: view.around, to: environment)) }
    override func gather<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?) { view.node.gather(key, &value) }
    override func unmount() {
        super.unmount()
        if view.item.holder === self { view.item.holder = nil }
    }
}

public struct SubviewsCollection: View, RandomAccessCollection {
    let views: [Subview]
    public nonisolated var startIndex: Int { 0 }
    public nonisolated var endIndex: Int { views.count }
    public nonisolated subscript(index: Int) -> Subview { views[index] }
    public nonisolated subscript(bounds: Range<Int>) -> SubviewsCollectionSlice { SubviewsCollectionSlice(views: views[bounds]) }
    public var body: some View { ForEach(views) { $0 } }
}
public struct SubviewsCollectionSlice: View, RandomAccessCollection {
    let views: ArraySlice<Subview>
    public nonisolated var startIndex: Int { views.startIndex }
    public nonisolated var endIndex: Int { views.endIndex }
    public nonisolated subscript(index: Int) -> Subview { views[index] }
    public nonisolated subscript(bounds: Range<Int>) -> SubviewsCollectionSlice { SubviewsCollectionSlice(views: views[bounds]) }
    public var body: some View { ForEach(views) { $0 } }
}

public struct SectionConfiguration: Identifiable {
    public struct ID: Hashable {
        fileprivate let place: ObjectIdentifier?
    }
    public let id: SectionConfiguration.ID
    public let containerValues: ContainerValues
    public let header, content, footer: SubviewsCollection
}
extension SectionConfiguration.ID: @unchecked Sendable {}

/// The sections of a view. Views that stand in none make one of their own, for as long as they are together.
public struct SectionCollection: RandomAccessCollection {
    let sections: [SectionConfiguration]
    public var startIndex: Int { 0 }
    public var endIndex: Int { sections.count }
    public subscript(index: Int) -> SectionConfiguration { sections[index] }
}

@MainActor private func subviews(_ pieces: [Piece], _ environment: EnvironmentValues) -> [Subview] {
    pieces.flatMap { piece -> [Subview] in
        switch piece {
        case .item(let item, let node): return [Subview(item: item, node: node, around: environment)]
        case .unmade(let unmade): return subviews(unmade.make(), environment)
        case .section(let section): return subviews(section.header + section.content + section.footer, environment)
        }
    }
}
@MainActor private func sections(_ pieces: [Piece], _ environment: EnvironmentValues) -> [SectionConfiguration] {
    var sections: [SectionConfiguration] = [], loose: [Subview] = []
    func close() {
        guard let first = loose.first else { return }
        sections.append(SectionConfiguration(id: .init(place: ObjectIdentifier(first.item)), containerValues: ContainerValues(), header: .init(views: []), content: .init(views: loose), footer: .init(views: [])))
        loose = []
    }
    func add(_ pieces: [Piece]) {
        for piece in pieces {
            switch piece {
            case .item: loose += subviews([piece], environment)
            case .unmade(let unmade): add(unmade.make())
            case .section(let section):
                close()
                func views(_ pieces: [Piece]) -> SubviewsCollection { SubviewsCollection(views: subviews(pieces, environment)) }
                sections.append(SectionConfiguration(id: .init(place: ObjectIdentifier(section.node)), containerValues: section.values, header: views(section.header), content: views(section.content), footer: views(section.footer)))
            }
        }
    }
    add(pieces)
    close()
    if sections.isEmpty { sections.append(SectionConfiguration(id: .init(place: nil), containerValues: ContainerValues(), header: .init(views: []), content: .init(views: []), footer: .init(views: []))) }
    return sections
}

/// Makes a view, takes it apart, and shows what another is made of the parts.
final class PiecesNode<V: View>: _TypedNode<V> {
    private let base: (V) -> any View, result: (V, [Piece], EnvironmentValues) -> any View
    private var parts: _ViewNode!, shown: _ViewNode?
    /// The parts that were seen, and how often anything in them was evaluated until then.
    private var seen: ([ObjectIdentifier], Int) = ([], -1)

    init(_ view: V, _ context: _NodeContext, base: @escaping (V) -> any View, result: @escaping (V, [Piece], EnvironmentValues) -> any View) {
        (self.base, self.result) = (base, result)
        super.init(view, context)
        graph.evaluate(self)
    }
    override var isMadeLazily: Bool { false }
    override func evaluate() {
        let view = base(view)
        if parts?.update(any: view, environment) != true {
            parts?.unmount()
            parts = makeNode(view, _NodeContext(graph: graph, parent: self, environment: environment))
        }
        put()
    }
    private func put() {
        let view = result(view, parts.pieces, environment)
        if shown?.update(any: view, environment) != true {
            shown?.unmount()
            shown = makeNode(view, _NodeContext(graph: graph, parent: self, environment: environment))
        }
        seen = state
    }
    private var state: ([ObjectIdentifier], Int) {
        func count(_ node: _ViewNode) -> Int { node.children.reduce(node.evaluations) { $0 + count($1) } }
        return (parts.items.map(ObjectIdentifier.init), count(parts))
    }
    /// A part may have changed on its own since: then there are other parts, or they say something else.
    private func refresh() {
        for _ in 0..<4 where state != seen { graph.make { graph.track(self) { put() } } }
    }
    override var items: [LayoutItem] {
        refresh()
        return shown?.items ?? []
    }
    override var pieces: [Piece] {
        refresh()
        return shown?.pieces ?? []
    }
    override var children: [_ViewNode] { [parts, shown].compactMap { $0 } }
    /// The parts say it where they are shown.
    override func gather<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?) { shown?.gather(key, &value) }
}

/// The views that somebody has already taken apart are not wrapped once more.
private protocol KnownSubviews { nonisolated var known: [Subview] { get } }
extension SubviewsCollection: KnownSubviews { fileprivate nonisolated var known: [Subview] { views } }
extension SubviewsCollectionSlice: KnownSubviews { fileprivate nonisolated var known: [Subview] { Array(views) } }
extension Subview: KnownSubviews { fileprivate nonisolated var known: [Subview] { [self] } }

public struct GroupElementsOfContent<Subviews: View, Content: View>: View {
    nonisolated(unsafe) let subviews: Subviews
    nonisolated(unsafe) let content: (SubviewsCollection) -> Content
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        PiecesNode(view, context) { view -> any View in
            if view.subviews is any KnownSubviews { EmptyView() } else { view.subviews }
        } result: { view, pieces, environment in
            view.content(SubviewsCollection(views: (view.subviews as? any KnownSubviews)?.known ?? SwiftUI.subviews(pieces, environment)))
        }
    }
}
public struct GroupSectionsOfContent<Sections: View, Content: View>: View {
    nonisolated(unsafe) let sections: Sections
    nonisolated(unsafe) let content: (SectionCollection) -> Content
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        PiecesNode(view, context) { $0.sections } result: { view, pieces, environment in view.content(SectionCollection(sections: SwiftUI.sections(pieces, environment))) }
    }
}
extension Group {
    nonisolated public init<Base: View, Result: View>(subviews view: Base, @ViewBuilder transform: @escaping (SubviewsCollection) -> Result) where Content == GroupElementsOfContent<Base, Result> {
        content = GroupElementsOfContent(subviews: view, content: transform)
    }
    nonisolated public init<Base: View, Result: View>(sections view: Base, @ViewBuilder transform: @escaping (SectionCollection) -> Result) where Content == GroupSectionsOfContent<Base, Result> {
        content = GroupSectionsOfContent(sections: view, content: transform)
    }
}

/// The data of a `ForEach` that goes over the parts of a view, which are known once that is made.
@MainActor protocol PieceSource {
    var base: any View { get }
    var isResolved: Bool { get }
    func resolved(_ pieces: [Piece], _ environment: EnvironmentValues) -> Self
}
public struct ForEachSubviewCollection<Content: View>: RandomAccessCollection, PieceSource {
    let base: any View
    fileprivate var views: [Subview]?
    var isResolved: Bool { views != nil }
    public var startIndex: Int { 0 }
    public var endIndex: Int { views?.count ?? 0 }
    public subscript(index: Int) -> Subview { views![index] }
    func resolved(_ pieces: [Piece], _ environment: EnvironmentValues) -> Self { Self(base: base, views: subviews(pieces, environment)) }
}
public struct ForEachSectionCollection<Content: View>: RandomAccessCollection, PieceSource {
    let base: any View
    fileprivate var sections: [SectionConfiguration]?
    var isResolved: Bool { sections != nil }
    public var startIndex: Int { 0 }
    public var endIndex: Int { sections?.count ?? 0 }
    public subscript(index: Int) -> SectionConfiguration { sections![index] }
    func resolved(_ pieces: [Piece], _ environment: EnvironmentValues) -> Self { Self(base: base, sections: SwiftUI.sections(pieces, environment)) }
}
extension ForEach where Content: View {
    public init<V: View>(subviews: V, @ViewBuilder content: @escaping (Subview) -> Content) where Data == ForEachSubviewCollection<Content>, ID == Subview.ID {
        self.init(data: ForEachSubviewCollection(base: subviews, views: (subviews as? any KnownSubviews)?.known), content: content) { $0.id }
    }
    public init<V: View>(sections: V, @ViewBuilder content: @escaping (SectionConfiguration) -> Content) where Data == ForEachSectionCollection<Content>, ID == SectionConfiguration.ID {
        self.init(data: ForEachSectionCollection(base: sections, sections: nil), content: content) { $0.id }
    }
}
