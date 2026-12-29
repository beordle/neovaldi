import Foundation

/// How a view comes. It goes at once: the element of a view that is gone is gone with it.
public struct AnyTransition: Sendable {
    enum Part: Sendable { case opacity, scale(CGFloat), move(Edge) }
    let parts: [Part]
    public static let identity = AnyTransition(parts: []), opacity = AnyTransition(parts: [.opacity])
    public static var scale: AnyTransition { AnyTransition(parts: [.scale(0.001)]) }
    public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> AnyTransition { AnyTransition(parts: [.scale(scale)]) }
    public static func move(edge: Edge) -> AnyTransition { AnyTransition(parts: [.move(edge)]) }
    public static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> AnyTransition { insertion }
    public func combined(with other: AnyTransition) -> AnyTransition { AnyTransition(parts: parts + other.parts) }

    func entering(_ size: CGSize) -> [String: AttributeValue] {
        var attributes: [String: AttributeValue] = [:]
        for part in parts {
            switch part {
            case .opacity: attributes["opacity"] = .number(0)
            case .scale(let scale): attributes["scaleX"] = .number(Double(scale)); attributes["scaleY"] = .number(Double(scale))
            case .move(.top): attributes["translationY"] = .number(-Double(size.height))
            case .move(.bottom): attributes["translationY"] = .number(Double(size.height))
            case .move(.leading): attributes["translationX"] = .number(-Double(size.width))
            case .move(.trailing): attributes["translationX"] = .number(Double(size.width))
            }
        }
        return attributes
    }
}
private struct TransitionModifier: PrimitiveModifier {
    let transition: AnyTransition
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { TransitionItem(self, inner, node) }
}
@MainActor private final class TransitionItem: ModifierItem<TransitionModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        pass.add(elementID("view"), "view", frame, entering: modifier.transition.entering(frame.size)) { inside in
            inner.render(CGRect(origin: .zero, size: frame.size), proposal, &inside)
        }
    }
}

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
    nonisolated public func transition(_ t: AnyTransition) -> some View { modifier(TransitionModifier(transition: t)) }
    nonisolated public func task(priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(TaskModifier(id: 0, priority: priority, action: action))
    }
    nonisolated public func task<T: Equatable>(id value: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(TaskModifier(id: value, priority: priority, action: action))
    }
}
