import Dispatch
import Foundation

/// Work in the order in which it comes. A page has one thread, so that no more than one operation runs at a time.
open class OperationQueue: @unchecked Sendable {
    public static let main = OperationQueue(underlyingQueue: .main)
    public static let defaultMaxConcurrentOperationCount = -1
    open var maxConcurrentOperationCount = OperationQueue.defaultMaxConcurrentOperationCount
    open var name: String?
    open var underlyingQueue: DispatchQueue?
    private let queue: DispatchQueue
    public init() { queue = DispatchQueue(label: "OperationQueue") }
    private init(underlyingQueue: DispatchQueue) { queue = underlyingQueue }
    open func addOperation(_ block: @Sendable @escaping () -> Void) { (underlyingQueue ?? queue).async(execute: block) }
}
