import Foundation

extension UserDefaults {
    /// As key-value coding calls them, which only Apple's `NSObject` has.
    public func value(forKey key: String) -> Any? { object(forKey: key) }
    public func setValue(_ value: Any?, forKey key: String) { set(value, forKey: key) }
}
