/// What a view is to those who do not see it.
public struct UIAccessibilityTraits: OptionSet, Sendable {
    public let rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    public static let none: UIAccessibilityTraits = []
    public static let button = Self(rawValue: 1 << 0), link = Self(rawValue: 1 << 1), image = Self(rawValue: 1 << 2), selected = Self(rawValue: 1 << 3), playsSound = Self(rawValue: 1 << 4)
    public static let keyboardKey = Self(rawValue: 1 << 5), staticText = Self(rawValue: 1 << 6), summaryElement = Self(rawValue: 1 << 7), notEnabled = Self(rawValue: 1 << 8)
    public static let updatesFrequently = Self(rawValue: 1 << 9), searchField = Self(rawValue: 1 << 10), startsMediaSession = Self(rawValue: 1 << 11), adjustable = Self(rawValue: 1 << 12)
    public static let allowsDirectInteraction = Self(rawValue: 1 << 13), header = Self(rawValue: 1 << 16), tabBar = Self(rawValue: 1 << 17), toggleButton = Self(rawValue: 1 << 53)
}
