@_exported import SwiftUI

@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query() = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")
@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query<Element: PersistentModel>(_ descriptor: FetchDescriptor<Element>, transaction: Transaction? = nil) = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")
@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query<Element: PersistentModel>(_ descriptor: FetchDescriptor<Element>, animation: Animation) = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")
@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query<Element: PersistentModel>(filter: Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], transaction: Transaction? = nil) = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")
@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query<Element: PersistentModel>(filter: Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], animation: Animation) = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")
@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query<Value: Comparable, Element: PersistentModel>(filter: Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortOrder = .forward, transaction: Transaction? = nil) = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")
@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query<Value: Comparable, Element: PersistentModel>(filter: Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortOrder = .forward, animation: Animation) = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")
@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query<Value: Comparable, Element: PersistentModel>(filter: Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortOrder = .forward, transaction: Transaction? = nil) = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")
@attached(accessor) @attached(peer, names: prefixed(`_`))
public macro Query<Value: Comparable, Element: PersistentModel>(filter: Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortOrder = .forward, animation: Animation) = #externalMacro(module: "SwiftUIMacros", type: "QueryMacro")

/// Finds models for a view, which is shown again when others would be found.
@MainActor @preconcurrency public struct Query<Element: PersistentModel, Result>: DynamicProperty {
    private let descriptor: FetchDescriptor<Element>, transaction: Transaction?
    @Environment(\.modelContext) public var modelContext: ModelContext
    @State private var finder = Finder<Element>()

    nonisolated private init(_ descriptor: FetchDescriptor<Element>, _ transaction: Transaction?) where Result == [Element] { (self.descriptor, self.transaction) = (descriptor, transaction) }
    nonisolated public init() where Result == [Element] { self.init(FetchDescriptor(), nil) }
    nonisolated public init(_ descriptor: FetchDescriptor<Element>, transaction: Transaction? = nil) where Result == [Element] { self.init(descriptor, transaction) }
    nonisolated public init(_ descriptor: FetchDescriptor<Element>, animation: Animation) where Result == [Element] { self.init(descriptor, Transaction(animation: animation)) }
    nonisolated public init(filter: Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], transaction: Transaction? = nil) where Result == [Element] {
        self.init(FetchDescriptor(predicate: filter, sortBy: descriptors), transaction)
    }
    nonisolated public init(filter: Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], animation: Animation) where Result == [Element] {
        self.init(FetchDescriptor(predicate: filter, sortBy: descriptors), Transaction(animation: animation))
    }
    nonisolated public init<Value: Comparable>(filter: Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortOrder = .forward, transaction: Transaction? = nil) where Result == [Element] {
        self.init(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), transaction)
    }
    nonisolated public init<Value: Comparable>(filter: Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortOrder = .forward, animation: Animation) where Result == [Element] {
        self.init(filter: filter, sort: keyPath, order: order, transaction: Transaction(animation: animation))
    }
    nonisolated public init<Value: Comparable>(filter: Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortOrder = .forward, transaction: Transaction? = nil) where Result == [Element] {
        self.init(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), transaction)
    }
    nonisolated public init<Value: Comparable>(filter: Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortOrder = .forward, animation: Animation) where Result == [Element] {
        self.init(filter: filter, sort: keyPath, order: order, transaction: Transaction(animation: animation))
    }

    public var wrappedValue: Result { finder.found(descriptor, in: modelContext) as! Result }
    /// Why nothing was found, where something went wrong.
    public var fetchError: (any Error)? {
        _ = finder.found(descriptor, in: modelContext)
        return finder.error
    }
    public mutating func update() {
        finder.transaction = transaction
        finder.forget()
    }
}

/// What a query found the last time it looked.
@MainActor private final class Finder<Element: PersistentModel> {
    private var models: [Element]?, seen = -1
    private(set) var error: (any Error)?
    var transaction: Transaction?
    private let changes = Changes()
    @Observable final class Changes { var count = 0 }
    private weak var context: ModelContext?
    private var watch: UUID?
    nonisolated init() {}
    deinit {
        nonisolated(unsafe) let (context, watch) = (context, watch)
        if let watch { MainActor.assumeIsolated { context?.unwatch(watch) } }
    }

    /// The view has another query, perhaps.
    func forget() { models = nil }
    func found(_ descriptor: FetchDescriptor<Element>, in context: ModelContext) -> [Element] {
        if self.context !== context {
            if let watch { self.context?.unwatch(watch) }
            self.context = context
            models = nil
            watch = context.watch { [weak self] in MainActor.assumeIsolated { self?.changed() } }
        }
        let count = changes.count
        if let models, seen == count { return models }
        seen = count
        do { (models, error) = (try context.fetch(descriptor), nil) } catch { (models, self.error) = ([], error) }
        return models!
    }
    private func changed() {
        // It has not been asked since the last change.
        guard seen == changes.count else { return }
        if let transaction { withTransaction(transaction) { changes.count += 1 } } else { changes.count += 1 }
    }
}

// MARK: In the environment

private enum ModelContextKey: EnvironmentKey { static var defaultValue: ModelContext? { nil } }
/// For views that were given none: with no kinds of models, so that it has nothing and takes nothing.
@MainActor private let noContext = ModelContext(try! ModelContainer(for: Schema([]), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]))
extension EnvironmentValues {
    /// That which queries look in. `modelContainer(_:)` sets it.
    public var modelContext: ModelContext {
        get { self[ModelContextKey.self] ?? MainActor.assumeIsolated { noContext } }
        set { self[ModelContextKey.self] = newValue }
    }
}

/// A container that is made with the view, once.
private struct OwnContainer: ViewModifier {
    final class Made { var result: Result<ModelContainer, any Error>? }
    @State private var made = Made()
    @Environment(\.undoManager) private var undoManager
    let types: [any PersistentModel.Type], inMemory, isAutosaveEnabled, isUndoEnabled: Bool, onSetup: (Result<ModelContainer, any Error>) -> Void
    nonisolated init(types: [any PersistentModel.Type], inMemory: Bool, isAutosaveEnabled: Bool, isUndoEnabled: Bool, onSetup: @escaping (Result<ModelContainer, any Error>) -> Void) {
        (self.types, self.inMemory, self.isAutosaveEnabled, self.isUndoEnabled, self.onSetup) = (types, inMemory, isAutosaveEnabled, isUndoEnabled, onSetup)
    }
    private var container: ModelContainer? {
        if let result = made.result { return try? result.get() }
        let result = Result { try ModelContainer(for: Schema(types), configurations: [ModelConfiguration(isStoredInMemoryOnly: inMemory)]) }
        made.result = result
        if case .success(let container) = result {
            container.mainContext.autosaveEnabled = isAutosaveEnabled
            if isUndoEnabled { container.mainContext.undoManager = undoManager }
        } else if case .failure(let error) = result { FileHandle.standardError.write(Data("modelContainer: \(error)\n".utf8)) }
        onSetup(result)
        return try? result.get()
    }
    func body(content: Content) -> some View { content.modifier(SavesWhenLeft(context: container?.mainContext)).transformEnvironment(\.modelContext) { if let container { $0 = container.mainContext } } }
}
/// What is changed is saved before the user goes to another app.
private struct SavesWhenLeft: ViewModifier {
    let context: ModelContext?
    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in context?.autosaveNow() }
    }
}
private struct GivenContainer: ViewModifier {
    let container: ModelContainer
    nonisolated init(container: ModelContainer) { self.container = container }
    func body(content: Content) -> some View { content.modifier(SavesWhenLeft(context: container.mainContext)).environment(\.modelContext, container.mainContext) }
}
extension View {
    nonisolated public func modelContainer(_ container: ModelContainer) -> some View { modifier(GivenContainer(container: container)) }
    nonisolated public func modelContainer(for modelType: any PersistentModel.Type, inMemory: Bool = false, isAutosaveEnabled: Bool = true, isUndoEnabled: Bool = false,
                                           onSetup: @escaping (Result<ModelContainer, any Error>) -> Void = { _ in }) -> some View {
        modelContainer(for: [modelType], inMemory: inMemory, isAutosaveEnabled: isAutosaveEnabled, isUndoEnabled: isUndoEnabled, onSetup: onSetup)
    }
    nonisolated public func modelContainer(for modelTypes: [any PersistentModel.Type], inMemory: Bool = false, isAutosaveEnabled: Bool = true, isUndoEnabled: Bool = false,
                                           onSetup: @escaping (Result<ModelContainer, any Error>) -> Void = { _ in }) -> some View {
        modifier(OwnContainer(types: modelTypes, inMemory: inMemory, isAutosaveEnabled: isAutosaveEnabled, isUndoEnabled: isUndoEnabled, onSetup: onSetup))
    }
    nonisolated public func modelContext(_ modelContext: ModelContext) -> some View { environment(\.modelContext, modelContext) }
}
extension Scene {
    nonisolated public func modelContainer(_ container: ModelContainer) -> some Scene { _changingRoot { AnyView($0.modelContainer(container)) } }
    nonisolated public func modelContainer(for modelType: any PersistentModel.Type, inMemory: Bool = false, isAutosaveEnabled: Bool = true, isUndoEnabled: Bool = false,
                                           onSetup: @escaping (Result<ModelContainer, any Error>) -> Void = { _ in }) -> some Scene {
        modelContainer(for: [modelType], inMemory: inMemory, isAutosaveEnabled: isAutosaveEnabled, isUndoEnabled: isUndoEnabled, onSetup: onSetup)
    }
    nonisolated public func modelContainer(for modelTypes: [any PersistentModel.Type], inMemory: Bool = false, isAutosaveEnabled: Bool = true, isUndoEnabled: Bool = false,
                                           onSetup: @escaping (Result<ModelContainer, any Error>) -> Void = { _ in }) -> some Scene {
        _changingRoot { AnyView($0.modelContainer(for: modelTypes, inMemory: inMemory, isAutosaveEnabled: isAutosaveEnabled, isUndoEnabled: isUndoEnabled, onSetup: onSetup)) }
    }
    nonisolated public func modelContext(_ modelContext: ModelContext) -> some Scene { _changingRoot { AnyView($0.modelContext(modelContext)) } }
}
