import Foundation

/// What a drag does once it has begun.
public struct DragSession {
    public struct ID: Hashable, Sendable { let number: UUID }
    public enum Phase: Equatable, Sendable { case initial, active, ending(DropOperation), ended(DropOperation), dataTransferCompleted }
    public let id: ID
    public let phase: Phase
    /// Of the finger, in the window.
    public var location: CGPoint
    /// Which of those that go together the finger is on.
    public let draggedItemIndex: Int
    let items: [AnyHashable]
    public func draggedItemIDs<ItemID: Hashable>(for type: ItemID.Type) -> [ItemID] { items.compactMap { $0.base as? ItemID } }
}

/// What may be done with what is dragged.
public struct DragConfiguration: Sendable {
    public struct OperationsWithinApp: Sendable {
        let allowsMove: Bool
        public init(allowMove: Bool = false) { allowsMove = allowMove }
    }
    /// Nothing leaves the app here, as on a phone: this is kept for whoever asks for it.
    public struct OperationsOutsideApp: Sendable {
        let allowsCopy: Bool
        public init(allowCopy: Bool = true) { allowsCopy = allowCopy }
    }
    public var operationsWithinApp: OperationsWithinApp
    public var operationsOutsideApp: OperationsOutsideApp
    public init(operationsWithinApp: OperationsWithinApp = .init(), operationsOutsideApp: OperationsOutsideApp = .init()) {
        (self.operationsWithinApp, self.operationsOutsideApp) = (operationsWithinApp, operationsOutsideApp)
    }
    public init(allowMove: Bool) { self.init(operationsWithinApp: OperationsWithinApp(allowMove: allowMove)) }
}

/// Where the things are that some views only say the identifier of.
struct DragContainer {
    let provide: ([AnyHashable]) -> [NSItemProvider]
}
private enum DragContainersKey: EnvironmentKey { static var defaultValue: [Namespace.ID?: DragContainer] { [:] } }
private enum DragSelectionsKey: EnvironmentKey { static var defaultValue: [Namespace.ID?: () -> [AnyHashable]] { [:] } }
private enum DragConfigurationKey: EnvironmentKey { static let defaultValue = DragConfiguration() }
private enum DragUpdateKey: EnvironmentKey { static var defaultValue: ((DragSession) -> Void)? { nil } }
extension EnvironmentValues {
    fileprivate var dragContainers: [Namespace.ID?: DragContainer] { get { self[DragContainersKey.self] } set { self[DragContainersKey.self] = newValue } }
    fileprivate var dragSelections: [Namespace.ID?: () -> [AnyHashable]] { get { self[DragSelectionsKey.self] } set { self[DragSelectionsKey.self] = newValue } }
    fileprivate var dragConfiguration: DragConfiguration { get { self[DragConfigurationKey.self] } set { self[DragConfigurationKey.self] = newValue } }
    fileprivate var onDragUpdate: ((DragSession) -> Void)? { get { self[DragUpdateKey.self] } set { self[DragUpdateKey.self] = newValue } }
}

/// A view that a long touch lifts.
private struct DragModifier: PrimitiveModifier {
    /// Nothing, where there is nothing to drag now.
    let payload: (EnvironmentValues) -> (providers: [NSItemProvider], items: [AnyHashable])
    let preview: any View
    /// Whether that is the view itself, which it then is as large as.
    let isItself: Bool
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { DragItem(self, inner, node) }
}
@MainActor private final class DragItem: ModifierItem<DragModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        // What is carried is let go of also when the view goes out of use meanwhile.
        let isUsed = node.environment.isEnabled || node.graph.drags.current?.source === node
        wrap(frame, proposal, &pass, [:], handlers: isUsed ? ["onLongPress": { [weak self] in self?.press($0, frame.size) }] : [:])
    }
    private func press(_ event: ElementEvent, _ size: CGSize) {
        let finger = CGPoint(x: event.number("absoluteX"), y: event.number("absoluteY")), drags = node.graph.drags
        switch event.state {
        case 0:
            let environment = node.environment
            guard environment.isEnabled else { return }
            let (providers, items) = modifier.payload(environment)
            guard !providers.isEmpty else { return }
            let id = DragSession.ID(number: UUID()), index = 0
            drags.begin(Drags.Drag(providers: providers, items: items, allowed: environment.dragConfiguration.operationsWithinApp.allowsMove ? [.copy, .move] : .copy, source: node,
                                   preview: modifier.preview, size: modifier.isItself ? size : nil, start: finger,
                                   grip: CGSize(width: size.width / 2 - event.location.x, height: size.height / 2 - event.location.y)) { phase, location in
                environment.onDragUpdate?(DragSession(id: id, phase: phase, location: location, draggedItemIndex: index, items: items))
            })
        case 2: if drags.current?.source === node { drags.end() }
        default: if drags.current?.source === node { drags.move(to: finger) }
        }
    }
    override func unmount() {
        super.unmount()
        node.graph.drags.sourceWent(node)
    }
}

private func provider<T: Transferable>(_ item: T) -> NSItemProvider {
    let provider = NSItemProvider()
    provider.register(item)
    return provider
}
extension View {
    nonisolated private func lifted(_ preview: (any View)? = nil, _ payload: @escaping (EnvironmentValues) -> (providers: [NSItemProvider], items: [AnyHashable])) -> some View {
        modifier(DragModifier(payload: payload, preview: preview ?? self, isItself: preview == nil))
    }

    /// Lifts an item that has an identifier. With others that are chosen in the container around it, those go along.
    nonisolated private func lifted<Item: Transferable, ItemID: Hashable>(_ preview: (any View)? = nil, id: KeyPath<Item, ItemID>, in namespace: Namespace.ID?, _ payload: @escaping () -> Item?) -> some View {
        lifted(preview) { environment in
            guard let item = payload() else { return ([], []) }
            let mine = AnyHashable(item[keyPath: id])
            guard let container = environment.dragContainers[namespace], let chosen = environment.dragSelections[namespace]?(), chosen.contains(mine) else { return ([provider(item)], [mine]) }
            return (container.provide(chosen), chosen)
        }
    }

    /// A long touch lifts the view, to be let go of over a `dropDestination`.
    nonisolated public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some View { lifted { _ in ([provider(payload())], []) } }
    nonisolated public func draggable<V: View, T: Transferable>(_ payload: @autoclosure @escaping () -> T, @ViewBuilder preview: () -> V) -> some View { lifted(preview()) { _ in ([provider(payload())], []) } }
    nonisolated public func draggable<Item: Transferable & Identifiable>(_ item: @autoclosure @escaping () -> Item) -> some View where Item.ID: Sendable {
        lifted(id: \.id, in: nil, item)
    }
    nonisolated public func draggable<Item: Transferable & Identifiable, Preview: View>(_ item: @autoclosure @escaping () -> Item, @ViewBuilder preview: () -> Preview) -> some View where Item.ID: Sendable {
        lifted(preview(), id: \.id, in: nil, item)
    }
    nonisolated public func draggable<Item: Transferable & Identifiable>(_ item: @autoclosure @escaping () -> Item, containerNamespace: Namespace.ID) -> some View where Item.ID: Sendable {
        lifted(id: \.id, in: containerNamespace, item)
    }
    nonisolated public func draggable<Item: Transferable & Identifiable, Preview: View>(_ item: @autoclosure @escaping () -> Item, containerNamespace: Namespace.ID, @ViewBuilder preview: () -> Preview) -> some View
    where Item.ID: Sendable { lifted(preview(), id: \.id, in: containerNamespace, item) }
    nonisolated public func draggable<Item: Transferable & Identifiable>(_ itemType: Item.Type = Item.self, item: @autoclosure @escaping () -> Item?, containerNamespace: Namespace.ID? = nil) -> some View where Item.ID: Sendable {
        lifted(id: \.id, in: containerNamespace, item)
    }
    nonisolated public func draggable<Item: Transferable, ItemID: Hashable & Sendable>(_ itemType: Item.Type = Item.self, id: KeyPath<Item, ItemID>, item: @autoclosure @escaping () -> Item?, containerNamespace: Namespace.ID? = nil) -> some View {
        lifted(id: id, in: containerNamespace, item)
    }
    nonisolated public func draggable<Item: Transferable & Identifiable>(_ itemType: Item.Type = Item.self, containerNamespace: Namespace.ID? = nil, _ item: @escaping () -> Item?) -> some View where Item.ID: Sendable {
        lifted(id: \.id, in: containerNamespace, item)
    }
    nonisolated public func draggable<Item: Transferable, ItemID: Hashable & Sendable>(_ itemType: Item.Type = Item.self, id: KeyPath<Item, ItemID>, containerNamespace: Namespace.ID? = nil, _ payload: @escaping () -> Item?) -> some View {
        lifted(id: id, in: containerNamespace, payload)
    }
    /// The container knows the item. Of several that are chosen there, each brings the others along.
    nonisolated public func draggable<ItemID: Hashable & Sendable>(containerItemID: ItemID, containerNamespace: Namespace.ID? = nil) -> some View {
        lifted { environment in
            guard let container = environment.dragContainers[containerNamespace] else { return ([], []) }
            let mine = AnyHashable(containerItemID), chosen = environment.dragSelections[containerNamespace]?() ?? [], all = chosen.contains(mine) ? chosen : [mine]
            return (container.provide(all), all)
        }
    }
    nonisolated public func dragContainer<Item: Transferable & Identifiable, Data: Collection>(for itemType: Item.Type = Item.self, in namespace: Namespace.ID? = nil, _ payload: @escaping ([Item.ID]) -> Data) -> some View
    where Item == Data.Element, Item.ID: Sendable { dragContainer(for: itemType, itemID: \.id, in: namespace, payload) }
    nonisolated public func dragContainer<ItemID: Hashable & Sendable, Item: Transferable, Data: Collection>(for itemType: Item.Type = Item.self, itemID: KeyPath<Item, ItemID>, in namespace: Namespace.ID? = nil,
                                                                                                             _ payload: @escaping ([ItemID]) -> Data) -> some View where Item == Data.Element {
        modifier(EnvironmentModifier(value: DragContainer { ids in payload(ids.compactMap { $0.base as? ItemID }).map { provider($0) } }) { $0.dragContainers[namespace] = $1 })
    }
    nonisolated public func dragContainerSelection<ItemID: Hashable & Sendable>(_ selection: @autoclosure @escaping () -> [ItemID], containerNamespace: Namespace.ID? = nil) -> some View {
        modifier(EnvironmentModifier(value: { selection().map { AnyHashable($0) } }) { $0.dragSelections[containerNamespace] = $1 })
    }
    nonisolated public func dragConfiguration(_ configuration: DragConfiguration) -> some View { modifier(EnvironmentModifier(value: configuration) { $0.dragConfiguration = $1 }) }
    nonisolated public func onDragSessionUpdated(_ onUpdate: @escaping (DragSession) -> Void) -> some View { modifier(EnvironmentModifier(value: onUpdate) { $0.onDragUpdate = $1 }) }

    nonisolated public func onDrag(_ data: @escaping () -> NSItemProvider) -> some View { lifted { _ in ([data()], []) } }
    nonisolated public func onDrag<V: View>(_ data: @escaping () -> NSItemProvider, @ViewBuilder preview: () -> V) -> some View { lifted(preview()) { _ in ([data()], []) } }
}
