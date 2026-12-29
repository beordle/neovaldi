import Foundation

/// Runs a task for as long as the view shows and the value stays.
private struct TaskModifier<ID: Equatable>: ViewModifier {
    nonisolated(unsafe) let id: ID
    let priority: TaskPriority
    let action: @Sendable () async -> Void
    @State private var running: Task<Void, Never>?
    nonisolated init(id: ID, priority: TaskPriority, action: @escaping @Sendable () async -> Void) {
        self.id = id
        self.priority = priority
        self.action = action
    }
    func body(content: Content) -> some View {
        content.onAppear(perform: start).onDisappear {
            running?.cancel()
            running = nil
        }.onChange(of: id) { if running != nil { start() } }
    }
    private func start() {
        running?.cancel()
        running = Task(priority: priority, operation: action)
    }
}
extension View {
    nonisolated public func task(priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(TaskModifier(id: 0, priority: priority, action: action))
    }
    nonisolated public func task<T: Equatable>(id value: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(TaskModifier(id: value, priority: priority, action: action))
    }
}
