import Foundation

#if !canImport(Darwin)
/// Where a function that answers yes or no puts why it is no: `canEvaluatePolicy(policy, error: &error)`.
public typealias NSErrorPointer = UnsafeMutablePointer<NSError?>?
#endif
