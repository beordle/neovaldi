import Foundation

/// Where the models of a schema are kept, and how.
public struct ModelConfiguration: Hashable, Identifiable, Sendable {
    /// A folder that several apps of one author share. A web page has none, so what is asked for is the app's own.
    public struct GroupContainer: Hashable, Sendable {
        public static let automatic = GroupContainer(), none = GroupContainer()
    }
    /// The user's iCloud, which an app that does not say so has nothing to do with.
    public struct CloudKitDatabase: Hashable, Sendable {
        public static let automatic = CloudKitDatabase(), none = CloudKitDatabase()
    }
    public private(set) var name: String
    public var schema: Schema?
    public private(set) var url: URL
    public private(set) var isStoredInMemoryOnly, allowsSave: Bool
    public let groupContainer: GroupContainer, cloudKitDatabase: CloudKitDatabase
    public var id: String { name + url.path }

    public init(_ name: String? = nil, schema: Schema? = nil, isStoredInMemoryOnly: Bool = false, allowsSave: Bool = true, groupContainer: GroupContainer = .automatic, cloudKitDatabase: CloudKitDatabase = .automatic) {
        let file = isStoredInMemoryOnly ? URL(fileURLWithPath: "/dev/null") : URL.applicationSupportDirectory.appendingPathComponent((name ?? "default") + ".store")
        (self.name, self.schema, url, self.isStoredInMemoryOnly, self.allowsSave) = (name ?? "default", schema, file, isStoredInMemoryOnly, allowsSave)
        (self.groupContainer, self.cloudKitDatabase) = (groupContainer, cloudKitDatabase)
    }
    public init(_ name: String? = nil, schema: Schema? = nil, url: URL, allowsSave: Bool = true, cloudKitDatabase: CloudKitDatabase = .automatic) {
        (self.name, self.schema, self.url, self.isStoredInMemoryOnly, self.allowsSave) = (name ?? url.deletingPathExtension().lastPathComponent, schema, url, url.path == "/dev/null", allowsSave)
        (groupContainer, self.cloudKitDatabase) = (.automatic, cloudKitDatabase)
    }
    public init(isStoredInMemoryOnly: Bool) { self.init(nil, isStoredInMemoryOnly: isStoredInMemoryOnly) }
    public init(for types: any PersistentModel.Type..., isStoredInMemoryOnly: Bool = false) { self.init(schema: Schema(types), isStoredInMemoryOnly: isStoredInMemoryOnly) }
}

/// The models of an app, and the stores that they are saved in.
public final class ModelContainer: Equatable, @unchecked Sendable {
    public let schema: Schema
    public let configurations: Set<ModelConfiguration>
    public let migrationPlan: (any SchemaMigrationPlan.Type)?
    private let stores: [(names: Set<String>?, store: Store)]
    /// That of the user interface. It saves by itself.
    @MainActor public private(set) lazy var mainContext: ModelContext = {
        let context = ModelContext(self)
        context.autosaveEnabled = true
        return context
    }()

    public init(for schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil, configurations: [ModelConfiguration]) throws {
        (self.schema, self.migrationPlan) = (schema, migrationPlan)
        let all = configurations.isEmpty ? [ModelConfiguration(schema: schema)] : configurations
        self.configurations = Set(all)
        stores = try all.map { configuration in
            do {
                let store = try Self.open(configuration, schema)
                try migrate(store, to: configuration.schema ?? schema, by: migrationPlan)
                return (configuration.schema.map { Set($0.kinds.map(\.name)) }, store)
            } catch let error as SwiftDataError { throw error } catch { throw SwiftDataError(.loadIssueModelContainer, "\(error)") }
        }
    }
    public convenience init(for types: any PersistentModel.Type..., migrationPlan: (any SchemaMigrationPlan.Type)? = nil, configurations: ModelConfiguration...) throws {
        try self.init(for: Schema(types), migrationPlan: migrationPlan, configurations: configurations)
    }
    public convenience init(for schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil, configurations: ModelConfiguration...) throws {
        try self.init(for: schema, migrationPlan: migrationPlan, configurations: configurations)
    }
    /// One that is there while a store is brought to another form.
    init(_ schema: Schema, _ store: Store) { (self.schema, configurations, migrationPlan, stores) = (schema, [], nil, [(nil, store)]) }

    /// Two containers with one file have one store.
    private static let lock = NSLock()
    private struct Known { weak var store: Store? }
    private nonisolated(unsafe) static var open: [String: Known] = [:]
    private static func open(_ configuration: ModelConfiguration, _ schema: Schema) throws -> Store {
        try lock.withLock {
            let path = configuration.isStoredInMemoryOnly ? nil : configuration.url.standardizedFileURL.path
            let store = try path.flatMap { open[$0]?.store } ?? Store(at: path == nil ? nil : configuration.url, allowsSave: configuration.allowsSave)
            if let path { open[path] = Known(store: store) }
            store.outsideNames.formUnion((configuration.schema ?? schema).kinds.flatMap { kind in kind.attributes.filter(\.isOutside).map { [kind.name, $0.name] } })
            return store
        }
    }
    func store(of kind: ModelKind) -> Store { (stores.first { $0.names?.contains(kind.name) ?? true } ?? stores[0]).store }
    var allStores: [Store] { stores.map(\.store) }

    /// Takes every model away, and the files that they were in. Contexts that there are hear of it.
    public func deleteAllData() { try? erase() }
    public func erase() throws {
        try allStores.forEach { try $0.erase() }
        contexts.forEach { $0.forgetAll() }
    }
    public static func == (a: ModelContainer, b: ModelContainer) -> Bool { a === b }

    // MARK: Contexts

    private struct WeakContext { weak var context: ModelContext? }
    private let lock = NSLock()
    private var known: [WeakContext] = []
    func add(_ context: ModelContext) { lock.withLock { known = known.filter { $0.context != nil } + [WeakContext(context: context)] } }
    var contexts: [ModelContext] { lock.withLock { known.compactMap(\.context) } }
}

// MARK: Migration

/// The versions of an app's data, and the ways from one to the next.
public protocol SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { get }
    static var stages: [MigrationStage] { get }
}
public enum MigrationStage {
    /// New variables have their defaults, and those with an `originalName` the values that they had.
    case lightweight(fromVersion: any VersionedSchema.Type, toVersion: any VersionedSchema.Type)
    /// The app changes its models before, as they were, or afterwards, as they are.
    case custom(fromVersion: any VersionedSchema.Type, toVersion: any VersionedSchema.Type, willMigrate: ((ModelContext) throws -> Void)?, didMigrate: ((ModelContext) throws -> Void)?)
    fileprivate var ends: (from: any VersionedSchema.Type, to: any VersionedSchema.Type) {
        switch self { case .lightweight(let from, let to), .custom(let from, let to, _, _): (from, to) }
    }
}
private func migrate(_ store: Store, to schema: Schema, by plan: (any SchemaMigrationPlan.Type)?) throws {
    if let plan, let version = store.version, version != schema.version {
        guard version < schema.version else { throw SwiftDataError.backwardMigration }
        guard var at = plan.schemas.first(where: { $0.versionIdentifier == version }) else { throw SwiftDataError.unknownSchema }
        while at.versionIdentifier != schema.version, let stage = plan.stages.first(where: { $0.ends.from.versionIdentifier == at.versionIdentifier }) {
            let next = stage.ends.to
            if case .custom(_, _, let before?, _) = stage { try before(ModelContext(ModelContainer(Schema(versionedSchema: at), store))) }
            try store.bring(to: Schema(versionedSchema: next))
            if case .custom(_, _, _, let after?) = stage { try after(ModelContext(ModelContainer(Schema(versionedSchema: next), store))) }
            at = next
        }
    }
    try store.bring(to: schema)
}
