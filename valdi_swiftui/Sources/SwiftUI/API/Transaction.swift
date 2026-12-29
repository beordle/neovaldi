import Foundation

/// What goes along with a change of state to the views that it changes.
public struct Transaction {
    /// How what changes gets to its new place; at once without one.
    public var animation: Animation? {
        didSet { isSet = true }
    }
    /// Whether `animation(_:value:)` brings none in.
    public var disablesAnimations = false { didSet { isSet = true } }
    /// Whether the change is one of a row of them, as those of a finger on a slider.
    public var isContinuous = false { didSet { isSet = true } }
    /// Whether to remember how fast things change, for the animation that comes next to begin with.
    public var tracksVelocity = false { didSet { isSet = true } }
    private var values: [ObjectIdentifier: Any] = [:]
    var completions: [AnimationCompletion] = []
    /// Whether it says anything at all.
    private(set) var isSet = false

    public init() {}
    public init(animation: Animation?) {
        self.animation = animation
        isSet = true
    }
    public subscript<K: TransactionKey>(key: K.Type) -> K.Value {
        get { values[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set {
            values[ObjectIdentifier(key)] = newValue
            isSet = true
        }
    }
    /// The action runs once: after the animations that this transaction starts, or right away where it starts none.
    public mutating func addAnimationCompletion(criteria: AnimationCompletionCriteria = .logicallyComplete, _ completion: @escaping () -> Void) {
        completions.append(MainActor.assumeIsolated { [box = UncheckedBox(completion)] in UncheckedBox(AnimationCompletion(criteria, box.value)) }.value)
        isSet = true
    }

    /// Takes over what a later change of the same update says.
    mutating func merge(_ later: Transaction) {
        guard later.isSet else { return }
        let before = self
        self = later
        // Of two changes that are shown together, an animation of either is that of both.
        if later.animation == nil, !later.disablesAnimations { animation = before.animation }
        values = before.values.merging(later.values) { $1 }
        completions = before.completions + later.completions.filter { new in !before.completions.contains { $0 === new } }
    }
    @MainActor static var current = Transaction()
}

public protocol TransactionKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

public struct AnimationCompletionCriteria: Hashable, Sendable {
    private let number: Int
    public static let logicallyComplete = AnimationCompletionCriteria(number: 0), removed = AnimationCompletionCriteria(number: 1)
}

/// What is to happen after the animations of a change. It counts them.
@MainActor final class AnimationCompletion {
    let criteria: AnimationCompletionCriteria
    private var action: (() -> Void)?
    private var running = 0
    /// Whether views changed by it: they then say when all of its animations have begun.
    var isAwaited = false
    private var isComplete = false

    init(_ criteria: AnimationCompletionCriteria, _ action: @escaping () -> Void) {
        self.criteria = criteria
        self.action = action
    }
    func begin() { running += 1 }
    func end() {
        running -= 1
        runIfOver()
    }
    /// No more animations come to it.
    func close() {
        isComplete = true
        runIfOver()
    }
    private func runIfOver() {
        guard isComplete, running == 0, let action else { return }
        self.action = nil
        // Its own change is another one than that which it waited for.
        withTransaction(Transaction(), action)
    }
}

/// Runs a change of state whose effects move to their new places.
public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
    try withTransaction(\.animation, animation, body)
}
public func withAnimation<Result>(_ animation: Animation? = .default, completionCriteria: AnimationCompletionCriteria = .logicallyComplete,
                                  _ body: () throws -> Result, completion: @escaping () -> Void) rethrows -> Result {
    var transaction = MainActor.assumeIsolated { UncheckedBox(Transaction.current) }.value
    transaction.animation = animation
    transaction.addAnimationCompletion(criteria: completionCriteria, completion)
    return try withTransaction(transaction, body)
}

public func withTransaction<Result>(_ transaction: Transaction, _ body: () throws -> Result) rethrows -> Result {
    let boxed = UncheckedBox(transaction)
    let previous = MainActor.assumeIsolated {
        let previous = Transaction.current
        Transaction.current = boxed.value
        return UncheckedBox(previous)
    }
    defer {
        MainActor.assumeIsolated {
            Transaction.current = previous.value
            if boxed.value.isSet { ViewGraph.changesMayContain(boxed.value) }
            // One that changed nothing that shows has no animation to wait for.
            for completion in boxed.value.completions where !completion.isAwaited && !previous.value.completions.contains(where: { $0 === completion }) { completion.close() }
        }
    }
    return try body()
}
public func withTransaction<R, V>(_ keyPath: WritableKeyPath<Transaction, V>, _ value: V, _ body: () throws -> R) rethrows -> R {
    var transaction = MainActor.assumeIsolated { UncheckedBox(Transaction.current) }.value
    transaction[keyPath: keyPath] = value
    return try withTransaction(transaction, body)
}
