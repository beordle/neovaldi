@_spi(Reflection) import Swift

/// The dynamic properties of a view at one place in the tree, by where they stand in the view's value.
///
/// The fields are written in the value itself, so that the same view value at two places has the state of each.
@MainActor struct PropertyStorage {
    private var slots: [Int: AnyObject] = [:]

    mutating func install<T>(in value: inout T, of node: _ViewNode) {
        guard Self.mayHoldProperties(T.self) else { return }
        withUnsafeMutablePointer(to: &value) { install(at: UnsafeMutableRawPointer($0), type: T.self, base: 0, node) }
    }

    private mutating func install(at pointer: UnsafeMutableRawPointer, type: Any.Type, base: Int, _ node: _ViewNode) {
        for field in Fields.of(type) {
            let place = pointer + field.offset
            if let builtin = field.type as? any BuiltinDynamicProperty.Type {
                bind(builtin, at: place, key: base + field.offset, node)
            } else {
                // A property made of others: they are bound first, then it is told.
                install(at: place, type: field.type, base: base + field.offset, node)
                update(field.type, at: place)
            }
        }
    }

    private mutating func bind<P: BuiltinDynamicProperty>(_: P.Type, at place: UnsafeMutableRawPointer, key: Int, _ node: _ViewNode) {
        place.assumingMemoryBound(to: P.self).pointee.bind(&slots[key], node)
    }

    private func update(_ type: any DynamicProperty.Type, at place: UnsafeMutableRawPointer) {
        func open<P: DynamicProperty>(_: P.Type) { place.assumingMemoryBound(to: P.self).pointee.update() }
        open(type)
    }

    func unmount() {
        for case let slot as any UnmountableSlot in slots.values { slot.unmount() }
    }

    static func mayHoldProperties(_ type: Any.Type) -> Bool { !Fields.of(type).isEmpty }
}

/// The properties of what a view is made of that is no view itself, but has a body: contents of a toolbar, tabs, columns.
/// They belong to the node that asks for the body.
@MainActor final class PartStorage {
    private struct Place: Hashable { let type: ObjectIdentifier; let path: [AnyHashable]; let index: Int }
    private var kept: [Place: PropertyStorage] = [:], used: Set<Place> = [], counts: [Place: Int] = [:]
    /// Which of several the running one is, from the outside in.
    private static var path: [AnyHashable] = []

    /// The same part with its properties, during the evaluation of a node.
    static func installed<P>(_ part: P) -> P {
        guard let node = ViewGraph.evaluating.last, PropertyStorage.mayHoldProperties(P.self) else { return part }
        let storage = node.parts ?? PartStorage()
        node.parts = storage
        return storage.install(part, node)
    }
    /// Parts in there are told from those of another `id`.
    static func within<T>(_ id: AnyHashable, _ make: () -> T) -> T {
        path.append(id)
        defer { path.removeLast() }
        return make()
    }
    private func install<P>(_ part: P, _ node: _ViewNode) -> P {
        let kind = Place(type: ObjectIdentifier(P.self), path: Self.path, index: 0), index = counts[kind, default: 0]
        counts[kind] = index + 1
        let place = Place(type: kind.type, path: kind.path, index: index)
        used.insert(place)
        var part = part
        kept[place, default: PropertyStorage()].install(in: &part, of: node)
        return part
    }
    func begin() { (used, counts) = ([], [:]) }
    func end() {
        for (place, storage) in kept where !used.contains(place) {
            storage.unmount()
            kept[place] = nil
        }
    }
    func unmount() { kept.values.forEach { $0.unmount() } }
}

/// A part whose body is a view: it keeps its properties at its place in the tree, as a view does.
struct PartView<Part>: View {
    var part: Part
    let content: (Part) -> AnyView
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { PartNode(view, context) }
}
private final class PartNode<Part>: _TypedNode<PartView<Part>> {
    private var child: _TypedNode<AnyView>?
    private var properties = PropertyStorage()
    override init(_ view: PartView<Part>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { child?.items ?? [] }
    override var children: [_ViewNode] { child.map { [$0] } ?? [] }
    override func evaluate() {
        properties.install(in: &view.part, of: self)
        let content = view.content(view.part)
        if let child { child.update(content, environment) } else {
            child = AnyView._makeNode(content, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
    override func unmount() {
        super.unmount()
        properties.unmount()
    }
}

/// A slot that holds on to something outside the tree.
@MainActor protocol UnmountableSlot: AnyObject { func unmount() }

/// A property that the runtime gives its storage.
@MainActor protocol BuiltinDynamicProperty: DynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode)
}

/// The dynamic properties among the fields of a type.
@MainActor private enum Fields {
    struct Field { let offset: Int; let type: any DynamicProperty.Type }
    private static var known: [ObjectIdentifier: [Field]] = [:]

    static func of(_ type: Any.Type) -> [Field] {
        if let fields = known[ObjectIdentifier(type)] { return fields }
        var fields: [Field] = []
        _forEachField(of: type) { _, offset, type, _ in
            if let type = type as? any DynamicProperty.Type { fields.append(Field(offset: offset, type: type)) }
            return true
        }
        known[ObjectIdentifier(type)] = fields
        return fields
    }
}

/// Where a value lives that views read and write. Whoever reads it while being evaluated is evaluated again
/// when it changes.
@MainActor final class Location<Value> {
    private var value: Value
    private var readers: [ObjectIdentifier: WeakNode] = [:]
    private struct WeakNode { weak var node: _ViewNode? }

    init(_ value: Value) { self.value = value }

    func read() -> Value {
        if let node = ViewGraph.evaluating.last { readers[ObjectIdentifier(node)] = WeakNode(node: node) }
        return value
    }

    func write(_ new: Value) {
        let same = isSameValue(new, value)
        value = new
        if same { return }
        let told = readers.values
        readers = [:]
        for reader in told { reader.node.map { $0.graph.invalidate($0) } }
    }
}
