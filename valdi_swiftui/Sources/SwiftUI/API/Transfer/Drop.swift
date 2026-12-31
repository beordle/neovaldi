import Foundation

public enum DropOperation: Hashable, Sendable {
    case cancel, forbidden, copy, move
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let cancel = Set(rawValue: 1), forbidden = Set(rawValue: 2), copy = Set(rawValue: 4), move = Set(rawValue: 8)
    }
}
public struct DropProposal: Sendable {
    public let operation: DropOperation
    public let operationOutsideApplication: DropOperation?
    public init(operation: DropOperation) { (self.operation, operationOutsideApplication) = (operation, nil) }
    public init(withinApplication: DropOperation, outsideApplication: DropOperation) { (operation, operationOutsideApplication) = (withinApplication, outsideApplication) }
}

/// What is over a view, and where on it.
public struct DropInfo {
    public let location: CGPoint
    let drag: Drags.Drag
    let size: CGSize
    let phase: DropSession.Phase
    private var providers: [NSItemProvider] { MainActor.assumeIsolated { UncheckedBox(drag.providers) }.value }
    public func hasItemsConforming(to contentTypes: [UTType]) -> Bool { !itemProviders(for: contentTypes).isEmpty }
    public func itemProviders(for contentTypes: [UTType]) -> [NSItemProvider] { providers.filter { provider in contentTypes.contains(where: provider._conforms) } }
}

/// Decides what becomes of things that are dragged over a view.
@MainActor @preconcurrency public protocol DropDelegate {
    func validateDrop(info: DropInfo) -> Bool
    func performDrop(info: DropInfo) -> Bool
    func dropEntered(info: DropInfo)
    func dropUpdated(info: DropInfo) -> DropProposal?
    func dropExited(info: DropInfo)
}
extension DropDelegate {
    public func validateDrop(info: DropInfo) -> Bool { true }
    public func dropEntered(info: DropInfo) {}
    public func dropUpdated(info: DropInfo) -> DropProposal? { nil }
    public func dropExited(info: DropInfo) {}
}

/// Things that are over a view, from when they come to when they were taken or went.
@MainActor public struct DropSession {
    public struct ID: Hashable, Sendable { let number: UUID }
    public enum Phase: Equatable, Sendable { case entering, active, exiting, ended(DropOperation), dataTransferCompleted }
    /// What is known of things that come from this app.
    @MainActor public struct LocalSession {
        let items: [AnyHashable]
        public func draggedItemIDs<ItemID: Hashable>(for type: ItemID.Type) -> [ItemID] { items.compactMap { $0.base as? ItemID } }
    }
    public let id: ID
    public let phase: Phase
    public var localSession: LocalSession?
    public var suggestedOperations: DropOperation.Set
    public var itemsCount: Int
    public var location: CGPoint
    public var size: CGSize
    init(_ info: DropInfo, _ phase: Phase? = nil) {
        (id, self.phase, localSession) = (ID(number: info.drag.id), phase ?? info.phase, LocalSession(items: info.drag.items))
        (suggestedOperations, itemsCount, location, size) = (info.drag.allowed, info.drag.providers.count, info.location, info.size)
    }
}
public struct DropConfiguration: Sendable {
    public let operation: DropOperation
    public init(operation: DropOperation) { self.operation = operation }
}
private enum DropConfigurationKey: EnvironmentKey { static var defaultValue: ((DropSession) -> DropConfiguration)? { nil } }
private enum DropUpdateKey: EnvironmentKey { static var defaultValue: ((DropSession) -> Void)? { nil } }
extension EnvironmentValues {
    fileprivate var dropConfiguration: ((DropSession) -> DropConfiguration)? { get { self[DropConfigurationKey.self] } set { self[DropConfigurationKey.self] = newValue } }
    fileprivate var onDropUpdate: ((DropSession) -> Void)? { get { self[DropUpdateKey.self] } set { self[DropUpdateKey.self] = newValue } }
}

private struct DropModifier: PrimitiveModifier {
    let isEnabled: Bool
    let delegate: @MainActor (EnvironmentValues) -> any DropDelegate
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { DropItem(self, inner, node) }
}
@MainActor private final class DropItem: ModifierItem<DropModifier>, DropReceiver {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        // Before those in it, which are nearer to the finger.
        let isUsed = modifier.isEnabled && node.environment.isEnabled, target = Drags.Target(receiver: self, place: pass.place(of: frame)), first = pass.elements.count
        if isUsed { node.graph.drags.targets.append(target) }
        inner.render(frame, proposal, &pass)
        place = target.place
        // While something is carried without a finger, each place that takes it can be told to.
        guard isUsed, node.graph.drags.offers(target), first < pass.elements.count else { return }
        let index = pass.elements.indices[first...].first { pass.elements[$0].spokenText != nil } ?? first
        var details = SpokenDetails()
        details.dropPoints = pass.elements[index].takePoints(\.dropPoints)
        details.drop = SpokenDrag(name: node.environment.locale.word("放在这里", "Drop Here")) { [weak self] point in
            guard let self, let target = self.place.map({ Drags.Target(receiver: self, place: $0) }) else { return }
            let place = target.place.now
            node.graph.drags.letGo(on: target, at: place.coordinates.outside(CGPoint(x: point.x * place.frame.width, y: point.y * place.frame.height)))
        }
        pass.elements[index].describe([:], details)
    }
    /// As it was laid out last.
    private var place: WindowPlace?
    private var delegate: any DropDelegate { modifier.delegate(node.environment) }
    func canTake(_ info: DropInfo) -> Bool { delegate.validateDrop(info: info) }
    func entered(_ info: DropInfo) { delegate.dropEntered(info: info) }
    func moved(_ info: DropInfo) -> DropOperation? { delegate.dropUpdated(info: info)?.operation }
    func exited(_ info: DropInfo) { delegate.dropExited(info: info) }
    func take(_ info: DropInfo) -> Bool { delegate.performDrop(info: info) }
}

/// Tells whether something is over the view, and hands over what is let go of.
private struct TypesDelegate: DropDelegate {
    let types: [UTType]
    let isTargeted: Binding<Bool>?
    let action: ([NSItemProvider], CGPoint) -> Bool
    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: types) }
    func dropEntered(info: DropInfo) { isTargeted?.wrappedValue = true }
    func dropExited(info: DropInfo) { isTargeted?.wrappedValue = false }
    func performDrop(info: DropInfo) -> Bool {
        isTargeted?.wrappedValue = false
        return action(info.itemProviders(for: types), info.location)
    }
}
/// The same for items of one type of the app.
private struct ItemsDelegate<T: Transferable>: DropDelegate {
    let environment: EnvironmentValues
    var isTargeted: (Bool) -> Void = { _ in }
    let action: @MainActor ([T], DropInfo) -> Bool
    private func loadable(_ info: DropInfo) -> [NSItemProvider] { info.drag.providers.filter { $0._canLoad(T.self) } }
    func validateDrop(info: DropInfo) -> Bool { !loadable(info).isEmpty }
    func dropEntered(info: DropInfo) {
        isTargeted(true)
        environment.onDropUpdate?(DropSession(info))
    }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        environment.onDropUpdate?(DropSession(info))
        return environment.dropConfiguration.map { DropProposal(operation: $0(DropSession(info)).operation) }
    }
    func dropExited(info: DropInfo) {
        isTargeted(false)
        environment.onDropUpdate?(DropSession(info))
    }
    func performDrop(info: DropInfo) -> Bool {
        isTargeted(false)
        environment.onDropUpdate?(DropSession(info))
        let providers = loadable(info), there = providers.compactMap { $0._item as? T }
        // What is an item of that type already is there at once; of anything else one is made first.
        if there.count == providers.count {
            let isTaken = action(there, info)
            environment.onDropUpdate?(DropSession(info, .dataTransferCompleted))
            return isTaken
        }
        info.drag.load {
            var items: [T] = []
            for provider in providers { if let item = try? await provider._load(T.self) { items.append(item) } }
            if !items.isEmpty { _ = action(items, info) }
            environment.onDropUpdate?(DropSession(info, .dataTransferCompleted))
        }
        return true
    }
}

extension View {
    nonisolated public func dropDestination<T: Transferable>(for type: T.Type = T.self, isEnabled: Bool = true, action: @escaping ([T], DropSession) -> Void) -> some View {
        modifier(DropModifier(isEnabled: isEnabled) { ItemsDelegate<T>(environment: $0) { action($0, DropSession($1)); return true } })
    }
    @_disfavoredOverload
    nonisolated public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T], CGPoint) -> Bool, isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View {
        modifier(DropModifier(isEnabled: true) { ItemsDelegate<T>(environment: $0, isTargeted: isTargeted) { action($0, $1.location) } })
    }
    /// What becomes of the things that are over a `dropDestination` in the view.
    nonisolated public func dropConfiguration(_ configuration: @escaping (DropSession) -> DropConfiguration) -> some View { modifier(EnvironmentModifier(value: configuration) { $0.dropConfiguration = $1 }) }
    nonisolated public func onDropSessionUpdated(_ onUpdate: @escaping (DropSession) -> Void) -> some View { modifier(EnvironmentModifier(value: onUpdate) { $0.onDropUpdate = $1 }) }

    nonisolated public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider]) -> Bool) -> some View {
        onDrop(of: supportedContentTypes, isTargeted: isTargeted) { providers, _ in action(providers) }
    }
    nonisolated public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider], CGPoint) -> Bool) -> some View {
        modifier(DropModifier(isEnabled: true) { _ in TypesDelegate(types: supportedContentTypes, isTargeted: isTargeted, action: action) })
    }
    nonisolated public func onDrop(of supportedContentTypes: [UTType], delegate: any DropDelegate) -> some View {
        let delegate = UncheckedBox(delegate)
        return modifier(DropModifier(isEnabled: true) { _ in OfTypes(types: supportedContentTypes, base: delegate.value) })
    }
}
/// The app's delegate, asked only about what is of the types that it is for.
private struct OfTypes: DropDelegate {
    let types: [UTType]
    let base: any DropDelegate
    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: types) && base.validateDrop(info: info) }
    func performDrop(info: DropInfo) -> Bool { base.performDrop(info: info) }
    func dropEntered(info: DropInfo) { base.dropEntered(info: info) }
    func dropUpdated(info: DropInfo) -> DropProposal? { base.dropUpdated(info: info) }
    func dropExited(info: DropInfo) { base.dropExited(info: info) }
}
