import Foundation

/// How large the user has text shown.
public enum DynamicTypeSize: Comparable, CaseIterable, Hashable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5
    public var isAccessibilitySize: Bool { self >= .accessibility1 }
}
private enum DynamicTypeSizeKey: EnvironmentKey { static let defaultValue = DynamicTypeSize.large }
private enum LargeContentKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    public var dynamicTypeSize: DynamicTypeSize {
        get { self[DynamicTypeSizeKey.self] }
        set {
            self[DynamicTypeSizeKey.self] = newValue
            if newValue.isAccessibilitySize { self[LargeContentKey.self] = true }
        }
    }
    /// Whether what stays small is shown large under a long touch: for who has text shown at one of the sizes for accessibility, also
    /// in a part of the app that keeps to a smaller one.
    public var accessibilityLargeContentViewerEnabled: Bool { self[LargeContentKey.self] }
}

/// The same as older code calls it. The sizes are in the same order, so the two stand for one another.
public enum ContentSizeCategory: Hashable, CaseIterable, Sendable {
    case extraSmall, small, medium, large, extraLarge, extraExtraLarge, extraExtraExtraLarge
    case accessibilityMedium, accessibilityLarge, accessibilityExtraLarge, accessibilityExtraExtraLarge, accessibilityExtraExtraExtraLarge
    init(_ size: DynamicTypeSize) { self = Self.allCases[DynamicTypeSize.allCases.firstIndex(of: size)!] }
    var dynamicTypeSize: DynamicTypeSize { DynamicTypeSize.allCases[Self.allCases.firstIndex(of: self)!] }
    public var isAccessibilityCategory: Bool { dynamicTypeSize.isAccessibilitySize }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.dynamicTypeSize < rhs.dynamicTypeSize }
    public static func <= (lhs: Self, rhs: Self) -> Bool { lhs.dynamicTypeSize <= rhs.dynamicTypeSize }
    public static func > (lhs: Self, rhs: Self) -> Bool { lhs.dynamicTypeSize > rhs.dynamicTypeSize }
    public static func >= (lhs: Self, rhs: Self) -> Bool { lhs.dynamicTypeSize >= rhs.dynamicTypeSize }
}
extension EnvironmentValues {
    /// Another name for `dynamicTypeSize`: a change of the one is a change of the other.
    public var sizeCategory: ContentSizeCategory { get { ContentSizeCategory(dynamicTypeSize) } set { dynamicTypeSize = newValue.dynamicTypeSize } }
}

extension Font.TextStyle {
    /// How large it is in points, for each size of text that a user can choose.
    func size(_ size: DynamicTypeSize) -> CGFloat {
        let sizes: [CGFloat] = switch self {
        case .largeTitle: [31, 32, 33, 34, 36, 38, 40, 44, 48, 52, 56, 60]
        case .title: [25, 26, 27, 28, 30, 32, 34, 38, 43, 48, 53, 58]
        case .title2: [19, 20, 21, 22, 24, 26, 28, 34, 39, 44, 50, 56]
        case .title3: [17, 18, 19, 20, 22, 24, 26, 31, 37, 43, 49, 55]
        case .headline, .body: [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53]
        case .callout: [13, 14, 15, 16, 18, 20, 22, 26, 32, 38, 44, 51]
        case .subheadline: [12, 13, 14, 15, 17, 19, 21, 25, 30, 36, 42, 49]
        case .footnote: [12, 12, 12, 13, 15, 17, 19, 23, 27, 33, 38, 44]
        case .caption: [11, 11, 11, 12, 14, 16, 18, 22, 26, 32, 37, 43]
        case .caption2: [11, 11, 11, 11, 13, 15, 17, 20, 24, 29, 34, 40]
        }
        return sizes[DynamicTypeSize.allCases.firstIndex(of: size)!]
    }
}

/// A length that grows with the text.
@propertyWrapper public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    private let value: Value
    private let textStyle: Font.TextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    public init(wrappedValue: Value, relativeTo textStyle: Font.TextStyle) {
        value = wrappedValue
        self.textStyle = textStyle
    }
    public init(wrappedValue: Value) { self.init(wrappedValue: wrappedValue, relativeTo: .body) }
    public var wrappedValue: Value { dynamicTypeSize == .large ? value : value * Value(textStyle.scale(dynamicTypeSize)) }
}
extension ScaledMetric: Sendable where Value: Sendable {}

extension View {
    nonisolated public func dynamicTypeSize(_ size: DynamicTypeSize) -> some View { environment(\.dynamicTypeSize, size) }
    /// The size around it, or the nearest that is in the range.
    nonisolated public func dynamicTypeSize<T: RangeExpression>(_ range: T) -> some View where T.Bound == DynamicTypeSize {
        modifier(EnvironmentModifier(value: DynamicTypeSize.allCases.filter(range.contains)) { environment, allowed in
            guard let first = allowed.first, let last = allowed.last else { return }
            environment.dynamicTypeSize = min(max(environment.dynamicTypeSize, first), last)
        })
    }
}
