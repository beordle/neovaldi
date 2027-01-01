import Foundation

extension UserDefaults {
    /// As key-value coding calls them, which only Apple's `NSObject` has.
    public func value(forKey key: String) -> Any? { object(forKey: key) }
    public func setValue(_ value: Any?, forKey key: String) { set(value, forKey: key) }
}

extension UserDefaults {
    /// Nobody has defaults by this name. To write those of an app that it has not opened, Foundation writes all that it has open, of
    /// whatever name; those of one that it has would be written alone.
    private static let noOne = "FoundationAdditions.NoOne"
    /// Writes what was set in any defaults of the app and is not in their files yet. Apple's do that by themselves, a while after a change.
    public static func _writeAll() { UserDefaults(suiteName: noOne)?.synchronize() }
}
