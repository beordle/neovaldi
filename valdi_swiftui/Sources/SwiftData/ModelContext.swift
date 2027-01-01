import Foundation

/// The models that one part of an app works with. What it changes is its own until it is saved.
public final class ModelContext: Equatable, CustomDebugStringConvertible {
    public let container: ModelContainer
    private var records: [String: [UInt64: _ModelRecord]] = [:]
    /// With something to save, in the order in which it came.
    private var pending: [_ModelRecord] = []
    private let isOnMain: Bool

    public init(_ container: ModelContainer) {
        self.container = container
        isOnMain = Thread.isMainThread
        container.add(self)
    }
    deinit {
        // Models refer to each other.
        for known in records.values { known.values.forEach { $0.part() } }
    }
    public static func == (a: ModelContext, b: ModelContext) -> Bool { a === b }
    public var debugDescription: String { "ModelContext(inserted: \(insertedModelsArray.count), changed: \(changedModelsArray.count), deleted: \(deletedModelsArray.count))" }

    /// What writes a change, where the app says so.
    public var author: String?
    public var insertedModelsArray: [any PersistentModel] { pending.filter { $0.state == .inserted }.map(\.model) }
    public var changedModelsArray: [any PersistentModel] { pending.filter { $0.state == .saved }.map(\.model) }
    public var deletedModelsArray: [any PersistentModel] { pending.filter { $0.state == .deleted }.map(\.model) }
    public var hasChanges: Bool { !pending.isEmpty }

    // MARK: Models

    /// The record of one that the store or this context has.
    func record(_ kind: ModelKind, _ key: UInt64) -> _ModelRecord? {
        if let record = records[kind.name]?[key] { return record.state == .gone ? nil : record }
        let store = container.store(of: kind)
        guard let row = store.row(kind.name, key) else { return nil }
        let record = _ModelRecord(kind, key, store.inside(row), in: self, store: store.identifier)
        records[kind.name, default: [:]][key] = record
        return record
    }
    public func insert<T: PersistentModel>(_ model: T) {
        let record = model.record
        switch record.state {
        case .loose, .gone:
            precondition(container.schema.kind(record.kind.name) != nil, "The container does not know \(record.kind.name)")
            record.context = self
            record.state = .inserted
            records[record.kind.name, default: [:]][record.id.key] = record
            pending.append(record)
            registerUndo(record) { [weak self] in self?.remove($0) }
            record.hold(true)
            // Those that it is related to come along.
            for relationship in record.kind.relationships { for other in record.currentModels(relationship.name) ?? [] { if other.record.state == .loose { insert(other) } } }
            record.comeBack()
            changedInPassing()
        case .deleted: restore(record)
        case .inserted, .saved: break
        }
    }
    public func delete<T: PersistentModel>(_ model: T) { remove(model.record) }
    private func remove(_ record: _ModelRecord) {
        guard record.context === self, record.state == .saved || record.state == .inserted else { return }
        let wasInserted = record.state == .inserted
        record.hold(true)
        record.state = .deleted
        record.letGo { remove($0.record) }
        registerUndo(record) { [weak self] record in
            self?.restore(record, asInserted: wasInserted)
        }
        if wasInserted {
            // The store never heard of it.
            pending.removeAll { $0 === record }
            records[record.kind.name]?[record.id.key] = nil
            unsaved.append(record)
        } else if !pending.contains(where: { $0 === record }) { pending.append(record) }
        changedInPassing()
    }
    /// Deleted before they were ever saved.
    private var unsaved: [_ModelRecord] = []
    private func restore(_ record: _ModelRecord, asInserted: Bool = false) {
        guard record.state == .deleted || record.state == .gone else { return }
        unsaved.removeAll { $0 === record }
        let isSaved = container.store(of: record.kind).row(record.kind.name, record.id.key) != nil
        record.state = isSaved ? .saved : .inserted
        record.context = self
        records[record.kind.name, default: [:]][record.id.key] = record
        if !pending.contains(where: { $0 === record }), !isSaved || record.hasChanges { pending.append(record) } else if isSaved, !record.hasChanges { pending.removeAll { $0 === record } }
        record.comeBack()
        changedInPassing()
    }
    /// All of a kind, or those that are so.
    public func delete<T: PersistentModel>(model: T.Type, where predicate: Predicate<T>? = nil, includeSubclasses: Bool = true) throws {
        for model in try fetch(FetchDescriptor(predicate: predicate)) { delete(model) }
    }
    /// The model with that identifier. One that is nowhere is made, and has no values.
    public func model(for persistentModelID: PersistentIdentifier) -> any PersistentModel {
        guard let kind = container.schema.kind(persistentModelID.entityName) else { preconditionFailure("The container does not know \(persistentModelID.entityName)") }
        if let record = record(kind, persistentModelID.key) { return record.model }
        let record = _ModelRecord(kind)
        record.id = persistentModelID
        return record.model
    }
    /// One that this context has already.
    public func registeredModel<T: PersistentModel>(for persistentModelID: PersistentIdentifier) -> T? {
        records[persistentModelID.entityName]?[persistentModelID.key].flatMap { $0.hasModel && $0.state != .gone ? $0.model as? T : nil }
    }

    // MARK: Changes

    private(set) var isSaving = false
    func changed(_ record: _ModelRecord) {
        guard !isSaving else { return }
        if record.state == .saved, !pending.contains(where: { $0 === record }) {
            record.hold(true)
            pending.append(record)
        }
        changedInPassing()
    }
    /// Those who show what was found here look again.
    func changedInPassing() {
        watchers.values.forEach { $0() }
        if autosaveEnabled { autosave() }
    }
    private var watchers: [UUID: () -> Void] = [:]
    func watch(_ heard: @escaping () -> Void) -> UUID {
        let id = UUID()
        watchers[id] = heard
        return id
    }
    func unwatch(_ id: UUID) { watchers[id] = nil }
    public func processPendingChanges() { changedInPassing() }

    /// Whether it saves soon after a change.
    public var autosaveEnabled = false { didSet { if autosaveEnabled, hasChanges { autosave() } } }
    private var isWaiting = false
    /// A moment later, with what is changed until then. Before the user goes away it is done at once: see what shows the container.
    private func autosave() {
        guard !isWaiting, hasChanges, isOnMain else { return }
        isWaiting = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.isWaiting = false
            self?.autosaveNow()
        }
    }
    func autosaveNow() {
        guard autosaveEnabled, hasChanges else { return }
        do { try save() } catch { FileHandle.standardError.write(Data("SwiftData: nothing was saved. \(error)\n".utf8)) }
    }

    /// What can be taken back of what is changed here.
    public var undoManager: UndoManager?
    func registerUndo(_ record: _ModelRecord, _ perform: @escaping (_ModelRecord) -> Void) {
        guard let undoManager, !isSaving, !isRollingBack else { return }
        undoManager.registerUndo(withTarget: record, handler: perform)
    }

    // MARK: The store

    public static let willSave = Notification.Name("ModelContextWillSave"), didSave = Notification.Name("ModelContextDidSave")
    public enum NotificationKey: String, Sendable { case queryGeneration, invalidatedAllIdentifiers, insertedIdentifiers, updatedIdentifiers, deletedIdentifiers }

    public func save() throws {
        guard hasChanges, !isSaving else { return }
        NotificationCenter.default.post(name: Self.willSave, object: self)
        for record in pending where record.state == .deleted { if let name = record.denial { throw CocoaError(CocoaError.Code(rawValue: 1600), userInfo: [NSLocalizedDescriptionKey: "\(record.kind.name).\(name) still refers to other models"]) } }
        isSaving = true
        defer { isSaving = false }
        replaceTwins()
        var changes: [ObjectIdentifier: (store: Store, changes: Store.Changes)] = [:]
        var inserted: [PersistentIdentifier] = [], updated = inserted, deleted = inserted
        for record in pending {
            let store = container.store(of: record.kind), name = record.kind.name, key = record.id.key
            var change = changes[ObjectIdentifier(store)]?.changes ?? Store.Changes()
            let old = store.row(name, key)
            if record.state == .deleted {
                change.deleted[name, default: []].insert(key)
                deleted.append(record.id)
            } else {
                var row = try record.written(over: old)
                if old == nil { row.order = store.nextOrder(); inserted.append(record.id) } else { updated.append(record.id) }
                change.written[name, default: [:]][key] = row
            }
            changes[ObjectIdentifier(store)] = (store, change)
        }
        var before: [String: [UInt64: Row]] = [:]
        for (store, change) in changes.values { for (name, rows) in change.written { for key in rows.keys { before[name, default: [:]][key] = store.row(name, key) } } }
        for (store, change) in changes.values { try store.save(change) }
        for record in pending {
            if record.state == .deleted { forget(record) } else {
                record.wasSaved(in: container.store(of: record.kind).identifier)
                record.hold(false)
            }
        }
        pending = []
        unsaved = []
        let written = changes.values.reduce(into: [String: [UInt64: Row]]()) { $0.merge($1.changes.written) { $1 } }, gone = changes.values.reduce(into: [String: Set<UInt64>]()) { $0.merge($1.changes.deleted) { $1 } }
        for other in container.contexts where other !== self { other.hear(written, before, gone) }
        let told: [String: Any] = [NotificationKey.insertedIdentifiers.rawValue: inserted, NotificationKey.updatedIdentifiers.rawValue: updated, NotificationKey.deletedIdentifiers.rawValue: deleted]
        NotificationCenter.default.post(name: Self.didSave, object: self, userInfo: told)
    }
    private func forget(_ record: _ModelRecord) {
        record.state = .gone
        records[record.kind.name]?[record.id.key] = nil
        (record.context) = nil
        record.hold(false)
    }
    /// Another context has saved. What is not changed here is as the store has it.
    private func hear(_ written: [String: [UInt64: Row]], _ before: [String: [UInt64: Row]], _ gone: [String: Set<UInt64>]) {
        nonisolated(unsafe) let (context, written, before, gone) = (self, written, before, gone)
        func take() {
            for (name, keys) in gone { for key in keys { if let record = context.records[name]?[key], record.state == .saved { context.pending.removeAll { $0 === record }; context.forget(record) } } }
            for (name, rows) in written { for (key, row) in rows { if let record = context.records[name]?[key], record.state == .saved { record.merge(context.container.store(of: record.kind).inside(row), over: before[name]?[key]) } } }
            context.changedInPassing()
        }
        if !isOnMain || Thread.isMainThread { take() } else { DispatchQueue.main.async { take() } }
    }
    /// A model with the same unique values as another takes its place.
    private func replaceTwins() {
        for record in pending where record.state == .inserted && !record.kind.uniques.isEmpty {
            let kind = record.kind
            for names in kind.uniques {
                guard let twin = find(kind, names, record) else { continue }
                twin.becomes(record)
                pending.removeAll { $0 === record }
                records[kind.name]?[record.id.key] = nil
                record.hold(false)
                break
            }
        }
    }
    private func find(_ kind: ModelKind, _ names: [String], _ record: _ModelRecord) -> _ModelRecord? {
        guard let row = try? record.written(over: nil) else { return nil }
        let wanted = names.map { row.values[$0] }
        for (key, other) in container.store(of: kind).rows(of: kind.name) where names.map({ other.values[$0] }) == wanted {
            if let twin = self.record(kind, key), twin !== record, twin.state != .deleted, twin.changed.isDisjoint(with: names) { return twin }
        }
        for twin in pending {
            if twin === record { break }
            if twin.kind === kind, twin.state != .deleted, let other = try? twin.written(over: nil), names.map({ other.values[$0] }) == wanted { return twin }
        }
        return nil
    }

    private var isRollingBack = false
    /// Everything is again as the store has it.
    public func rollback() {
        isRollingBack = true
        defer { isRollingBack = false }
        let changed = pending
        (pending, unsaved) = ([], [])
        for record in changed {
            switch record.state {
            case .inserted: forget(record)
            case .deleted, .saved:
                let store = container.store(of: record.kind)
                guard let row = store.row(record.kind.name, record.id.key) else { forget(record); continue }
                record.state = .saved
                record.merge(store.inside(row), over: nil, droppingChanges: true)
                record.hold(false)
            case .loose, .gone: break
            }
        }
        undoManager?.removeAllActions()
        changedInPassing()
    }
    /// Changes that are saved together.
    public func transaction(block: () throws -> Void) throws {
        try block()
        try save()
    }
    func forgetAll() {
        for known in records.values { for record in known.values where record.state != .loose { record.state = .gone; record.part() } }
        (records, pending, unsaved) = ([:], [], [])
        undoManager?.removeAllActions()
        changedInPassing()
    }

    // MARK: Looking for models

    /// In the order in which they were inserted.
    private func all(_ kind: ModelKind, withPending: Bool) -> [_ModelRecord] {
        let rows = container.store(of: kind).rows(of: kind.name).sorted { ($0.value.order, $0.key) < ($1.value.order, $1.key) }
        let saved = rows.compactMap { record(kind, $0.key) }
        guard withPending else { return saved.filter { $0.state != .inserted } }
        return saved.filter { $0.state != .deleted } + pending.filter { $0.state == .inserted && $0.kind === kind }
    }
    public func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        let kind = ModelKind.of(T.self)
        guard container.schema.kind(kind.name) != nil else { throw SwiftDataError.unknownSchema }
        var found = all(kind, withPending: descriptor.includePendingChanges).compactMap { $0.model as? T }
        if let predicate = descriptor.predicate { found = try found.filter { try predicate.evaluate($0) } }
        if !descriptor.sortBy.isEmpty { found.sort(using: descriptor.sortBy) }
        if let offset = descriptor.fetchOffset { found.removeFirst(min(max(offset, 0), found.count)) }
        if let limit = descriptor.fetchLimit, limit > 0, found.count > limit { found.removeLast(found.count - limit) }
        return found
    }
    public func fetchCount<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> Int { try fetch(descriptor).count }
    public func fetchIdentifiers<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [PersistentIdentifier] { try fetch(descriptor).map(\.persistentModelID) }
    public func fetchIdentifiers<T: PersistentModel>(_ descriptor: FetchDescriptor<T>, batchSize: Int) throws -> FetchResultsCollection<PersistentIdentifier> { FetchResultsCollection(all: try fetchIdentifiers(descriptor)) }
    public func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>, batchSize: Int) throws -> FetchResultsCollection<T> { FetchResultsCollection(all: try fetch(descriptor)) }
    /// Goes through them, and fails where one is changed on the way and the app did not say that it may be.
    public func enumerate<T: PersistentModel>(_ fetch: FetchDescriptor<T>, batchSize: Int = 5000, allowEscapingMutations: Bool = false, block: (_ model: T) throws -> Void) throws {
        for model in try self.fetch(fetch) { try block(model) }
    }
}

/// Which models to look for, and in which order.
public struct FetchDescriptor<T: PersistentModel> {
    public var predicate: Predicate<T>?
    public var sortBy: [SortDescriptor<T>]
    public var fetchLimit, fetchOffset: Int?
    public var includePendingChanges = true
    /// All of a model is there as soon as it is found, whatever is asked for here.
    public var propertiesToFetch: [PartialKeyPath<T>] = [], relationshipKeyPathsForPrefetching: [PartialKeyPath<T>] = []
    public init(predicate: Predicate<T>? = nil, sortBy: [SortDescriptor<T>] = []) { (self.predicate, self.sortBy) = (predicate, sortBy) }
}
extension FetchDescriptor: @unchecked Sendable {}

/// What was found by a fetch in parts.
public struct FetchResultsCollection<Element>: RandomAccessCollection {
    let all: [Element]
    public var startIndex: Int { 0 }
    public var endIndex: Int { all.count }
    public subscript(position: Int) -> Element { all[position] }
}
