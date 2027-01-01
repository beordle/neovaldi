import Foundation

#if os(WASI)
/// Foundation has none on a web page.
public typealias Progress = _Progress
public protocol ProgressReporting: NSObjectProtocol { var progress: Progress { get } }
#endif

#if !canImport(ObjectiveC)
/// How far something has come. What changes may be observed, as with Apple's.
open class _Progress: NSObject, _KeyValueObserved, @unchecked Sendable {
    private let lock = NSLock()
    private var total: Int64, completed: Int64 = 0, cancelled = false, whenCancelled: (@Sendable () -> Void)?

    public init(totalUnitCount unitCount: Int64) { total = unitCount }
    open var totalUnitCount: Int64 {
        get { lock.withLock { total } }
        set { change { total = newValue } }
    }
    open var completedUnitCount: Int64 {
        get { lock.withLock { completed } }
        set { change { completed = newValue } }
    }
    open var fractionCompleted: Double { lock.withLock { total > 0 ? Double(completed) / Double(total) : 0 } }
    open var isFinished: Bool { lock.withLock { total > 0 && completed >= total } }
    private func change(_ change: () -> Void) {
        lock.withLock(change)
        for path: PartialKeyPath<_Progress> in [\.totalUnitCount, \.completedUnitCount, \.fractionCompleted, \.isFinished] { announce(path) }
    }
    // `Self` of a class that others may inherit is not this one.
    private func announce(_ path: PartialKeyPath<_Progress>) { (self as _Progress)._announce(path) }

    open var isCancelled: Bool { lock.withLock { cancelled } }
    /// Called when somebody wants it to stop.
    open var cancellationHandler: (@Sendable () -> Void)? {
        get { lock.withLock { whenCancelled } }
        set { lock.withLock { whenCancelled = newValue } }
    }
    open func cancel() {
        let handler: (@Sendable () -> Void)?? = lock.withLock {
            guard !cancelled else { return nil }
            cancelled = true
            return .some(whenCancelled)
        }
        guard let handler else { return }
        announce(\.isCancelled)
        handler?()
    }
}
#endif
