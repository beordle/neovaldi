import Foundation

/// A font: the system's, by a size or by what a text is for, or one of the app's. How large the user has text shown
/// changes the size of those that are for a kind of text.
public struct Font: Hashable, Sendable {
    public struct Weight: Hashable, Sendable {
        let rawValue: Int
        public static let ultraLight = Weight(rawValue: 0), thin = Weight(rawValue: 1), light = Weight(rawValue: 2), regular = Weight(rawValue: 3)
        public static let medium = Weight(rawValue: 4), semibold = Weight(rawValue: 5), bold = Weight(rawValue: 6), heavy = Weight(rawValue: 7), black = Weight(rawValue: 8)
    }
    public enum Design: Hashable, Sendable { case `default`, serif, rounded, monospaced }
    /// How far lines stand from each other.
    public enum Leading: Hashable, Sendable { case standard, tight, loose }
    public enum TextStyle: CaseIterable, Hashable, Sendable {
        case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2

        /// The sizes of iOS, from the smallest text to the largest.
        private var sizes: [CGFloat] {
            switch self {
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
        }
        func size(_ dynamicTypeSize: DynamicTypeSize) -> CGFloat { sizes[dynamicTypeSize.index] }
        /// How much larger than by default something is that goes with text of this kind.
        func scale(_ dynamicTypeSize: DynamicTypeSize) -> CGFloat { dynamicTypeSize == .large ? 1 : size(dynamicTypeSize) / size(.large) }
    }

    /// While text has its default size.
    var size: CGFloat
    var weight = Weight.regular
    var isItalic = false
    /// The engine has no rounded font and none with serifs: they are the default one.
    var design = Design.default
    /// The app's own, by its name.
    var name: String?
    /// Whose size it grows with; nil for one that stays.
    var textStyle: TextStyle?
    var leading = Leading.standard
    var hasSmallLowercase = false, hasSmallUppercase = false

    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font {
        Font(size: size, weight: weight ?? .regular, design: design ?? .default)
    }
    public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font {
        Font(size: style.size(.large), weight: weight ?? (style == .headline ? .semibold : .regular), design: design ?? .default, textStyle: style)
    }
    /// A font that is not there is the system's.
    public static func custom(_ name: String, size: CGFloat) -> Font { custom(name, size: size, relativeTo: .body) }
    public static func custom(_ name: String, size: CGFloat, relativeTo textStyle: TextStyle) -> Font { Font(size: size, name: name, textStyle: textStyle) }
    public static func custom(_ name: String, fixedSize: CGFloat) -> Font { Font(size: fixedSize, name: name) }

    public static let largeTitle = system(.largeTitle), title = system(.title), title2 = system(.title2), title3 = system(.title3)
    public static let headline = system(.headline), subheadline = system(.subheadline), body = system(.body), callout = system(.callout)
    public static let footnote = system(.footnote), caption = system(.caption), caption2 = system(.caption2)
    public static var `default`: Font { body }

    private func with(_ change: (inout Font) -> Void) -> Font { var font = self; change(&font); return font }
    public func weight(_ weight: Weight) -> Font { with { $0.weight = weight } }
    public func bold() -> Font { weight(.bold) }
    public func bold(_ isActive: Bool) -> Font { with { if isActive { $0.weight = .bold } else if $0.weight.rawValue >= Weight.semibold.rawValue { $0.weight = .regular } } }
    public func italic() -> Font { italic(true) }
    public func italic(_ isActive: Bool) -> Font { with { $0.isItalic = isActive } }
    /// The digits of the engine's font are all of one width.
    public func monospacedDigit() -> Font { self }
    public func monospaced() -> Font { monospaced(true) }
    public func monospaced(_ isActive: Bool) -> Font { with { if isActive { $0.design = .monospaced } else if $0.design == .monospaced { $0.design = .default } } }
    public func smallCaps() -> Font { smallCaps(true) }
    public func smallCaps(_ isActive: Bool) -> Font { with { ($0.hasSmallLowercase, $0.hasSmallUppercase) = (isActive, isActive) } }
    public func lowercaseSmallCaps() -> Font { lowercaseSmallCaps(true) }
    public func lowercaseSmallCaps(_ isActive: Bool) -> Font { with { $0.hasSmallLowercase = isActive } }
    public func uppercaseSmallCaps() -> Font { uppercaseSmallCaps(true) }
    public func uppercaseSmallCaps(_ isActive: Bool) -> Font { with { $0.hasSmallUppercase = isActive } }
    public func leading(_ leading: Leading) -> Font { with { $0.leading = leading } }
    public func pointSize(_ size: CGFloat) -> Font { with { $0.size = size; $0.textStyle = nil } }
    public func scaled(by factor: CGFloat) -> Font { with { $0.scale *= factor } }
    /// Of its size, whichever that is.
    private var scale: CGFloat = 1

    init(size: CGFloat, weight: Weight = .regular, design: Design = .default, name: String? = nil, textStyle: TextStyle? = nil) {
        (self.size, self.weight, self.design, self.name, self.textStyle) = (size, weight, design, name, textStyle)
    }

    func pointSize(in dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        guard let textStyle else { return size * scale }
        // A size that is the system's for the style comes from its table; another grows by as much.
        return (name == nil && size == textStyle.size(.large) ? textStyle.size(dynamicTypeSize) : (size * textStyle.scale(dynamicTypeSize) * 2).rounded() / 2) * scale
    }
    /// As it is where text has another size: what is drawn needs a size that is settled.
    func settled(in environment: EnvironmentValues) -> Font {
        guard textStyle != nil || scale != 1 else { return self }
        return with { $0.size = pointSize(in: environment.dynamicTypeSize); $0.textStyle = nil; $0.scale = 1 }
    }

    /// The value of the engine's `font` attribute, for a font that is settled.
    var attribute: String {
        if let name {
            // The engine's names of fonts have no spaces.
            let heavy = name.contains("-") || weight.rawValue < Weight.semibold.rawValue ? "" : "-bold"
            return "\(name.filter { $0 != " " })\(heavy) \(Double(size))"
        }
        let family = design == .monospaced ? "monospace" : "system"
        let name = switch weight.rawValue {
        case ...Weight.regular.rawValue: family
        case Weight.medium.rawValue: "\(family)-medium"
        case Weight.semibold.rawValue: "\(family)-semibold"
        default: "\(family)-bold"
        }
        // Only the system's font has slanted names.
        guard design != .monospaced else { return "\(name) \(Double(size))" }
        return "\(name)\(isItalic ? "-italic" : "") \(Double(size))"
    }
}

extension Font {
    /// What a font needs to know of its surroundings.
    public struct Context: Hashable, Sendable {
        let dynamicTypeSize: DynamicTypeSize
    }
    /// A font as it is somewhere.
    public struct Resolved: Hashable, Sendable {
        let font: Font
        public var pointSize: CGFloat { font.size }
        public var weight: Weight { font.weight }
        public var leading: Leading { font.leading }
        public var isBold: Bool { font.weight.rawValue >= Weight.semibold.rawValue }
        public var isItalic: Bool { font.isItalic }
        public var isMonospaced: Bool { font.design == .monospaced }
        public var isSmallCaps: Bool { font.hasSmallLowercase && font.hasSmallUppercase }
        public var isLowercaseSmallCaps: Bool { font.hasSmallLowercase }
        public var isUppercaseSmallCaps: Bool { font.hasSmallUppercase }
    }
    public func resolve(in context: Context) -> Resolved {
        var environment = EnvironmentValues()
        environment.dynamicTypeSize = context.dynamicTypeSize
        return Resolved(font: settled(in: environment))
    }
}
extension EnvironmentValues { public var fontResolutionContext: Font.Context { Font.Context(dynamicTypeSize: dynamicTypeSize) } }

/// How large the user has text shown.
public enum DynamicTypeSize: Comparable, CaseIterable, Hashable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5
    public var isAccessibilitySize: Bool { self >= .accessibility1 }
    var index: Int { Self.allCases.firstIndex(of: self)! }
}
private enum DynamicTypeSizeKey: EnvironmentKey { static let defaultValue = DynamicTypeSize.large }
private enum DynamicTypeRangeKey: EnvironmentKey { static let defaultValue = DynamicTypeSize.xSmall...DynamicTypeSize.accessibility5 }
extension EnvironmentValues {
    public var dynamicTypeSize: DynamicTypeSize {
        get { min(max(self[DynamicTypeSizeKey.self], dynamicTypeRange.lowerBound), dynamicTypeRange.upperBound) }
        set { self[DynamicTypeSizeKey.self] = newValue }
    }
    /// What a view allows for everything in it.
    fileprivate var dynamicTypeRange: ClosedRange<DynamicTypeSize> { get { self[DynamicTypeRangeKey.self] } set { self[DynamicTypeRangeKey.self] = newValue } }
}
extension View {
    nonisolated public func dynamicTypeSize(_ size: DynamicTypeSize) -> some View { environment(\.dynamicTypeSize, size) }
    nonisolated public func dynamicTypeSize<T: RangeExpression>(_ range: T) -> some View where T.Bound == DynamicTypeSize {
        let allowed = DynamicTypeSize.allCases.filter(range.contains)
        return modifier(EnvironmentModifier(value: [allowed.first, allowed.last]) { environment, ends in
            guard let low = ends[0], let high = ends[1] else { return }
            // Inside of another range, it is what both allow.
            let outer = environment.dynamicTypeRange, least = max(low, outer.lowerBound), most = min(high, outer.upperBound)
            environment.dynamicTypeRange = least <= most ? least...most : low > outer.upperBound ? outer.upperBound...outer.upperBound : outer.lowerBound...outer.lowerBound
        })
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
    public var wrappedValue: Value { value * Value(textStyle.scale(dynamicTypeSize)) }
}
