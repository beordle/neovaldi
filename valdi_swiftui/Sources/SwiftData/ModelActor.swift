import Dispatch

/// Where the work of an actor is done that has a context.
public protocol ModelExecutor: Executor { var modelContext: ModelContext { get } }
public protocol SerialModelExecutor: ModelExecutor, SerialExecutor {}

/// One piece of work after the other, beside what the user does where the system has threads.
public final class DefaultSerialModelExecutor: SerialModelExecutor, @unchecked Sendable {
    public let modelContext: ModelContext
    private let queue = DispatchQueue(label: "SwiftData.ModelActor")
    public init(modelContext: ModelContext) { self.modelContext = modelContext }
    public func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedSerialExecutor()) }
    }
    public func asUnownedSerialExecutor() -> UnownedSerialExecutor { UnownedSerialExecutor(ordinary: self) }
}

/// An actor with a context of its own. `@ModelActor` makes one.
public protocol ModelActor: Actor {
    nonisolated var modelContainer: ModelContainer { get }
    nonisolated var modelExecutor: any ModelExecutor { get }
}
extension ModelActor {
    public nonisolated var unownedExecutor: UnownedSerialExecutor { (modelExecutor as! any SerialExecutor).asUnownedSerialExecutor() }
    public var modelContext: ModelContext { modelExecutor.modelContext }
    public subscript<T: PersistentModel>(id: PersistentIdentifier, as type: T.Type) -> T? {
        container(id).flatMap { modelContext.record($0, id.key)?.model as? T }
    }
    private func container(_ id: PersistentIdentifier) -> ModelKind? { modelContainer.schema.kind(id.entityName) }
}
