import Foundation

/// What is said of all texts in a view.
private enum TextStyleKey: EnvironmentKey { static let defaultValue = TextRunStyle() }
private enum ScaleFactorKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
private enum TruncationKey: EnvironmentKey { static let defaultValue = Text.TruncationMode.tail }
private enum TextCaseKey: EnvironmentKey { static let defaultValue: Text.Case? = nil }
private enum SelectableKey: EnvironmentKey { static let defaultValue = false }
private enum NoMarkKey: EnvironmentKey { static let defaultValue = false }
private enum FillsLinesKey: EnvironmentKey { static let defaultValue = false }
private enum TighteningKey: EnvironmentKey { static let defaultValue = false }
private enum LineSpacingKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private enum LineHeightKey: EnvironmentKey { static let defaultValue: AttributedString.LineHeight? = nil }
private enum LegibilityWeightKey: EnvironmentKey { static let defaultValue: LegibilityWeight? = nil }

/// Whether the user wants letters bolder.
public enum LegibilityWeight: Hashable, Sendable { case regular, bold }

extension EnvironmentValues {
    /// How small a text may become before it is cut.
    public var minimumScaleFactor: CGFloat { get { self[ScaleFactorKey.self] } set { self[ScaleFactorKey.self] = newValue } }
    public var truncationMode: Text.TruncationMode { get { self[TruncationKey.self] } set { self[TruncationKey.self] = newValue } }
    public var textCase: Text.Case? { get { self[TextCaseKey.self] } set { self[TextCaseKey.self] = newValue } }
    public var allowsTightening: Bool { get { self[TighteningKey.self] } set { self[TighteningKey.self] = newValue } }
    public var lineSpacing: CGFloat { get { self[LineSpacingKey.self] } set { self[LineSpacingKey.self] = newValue } }
    public var lineHeight: AttributedString.LineHeight? { get { self[LineHeightKey.self] } set { self[LineHeightKey.self] = newValue } }
    public var legibilityWeight: LegibilityWeight? { get { self[LegibilityWeightKey.self] } set { self[LegibilityWeightKey.self] = newValue } }
    var textStyle: TextRunStyle { get { self[TextStyleKey.self] } set { self[TextStyleKey.self] = newValue } }
    /// Whether the end of a text that has no room is left out without an ellipsis.
    var leavesNoMark: Bool { get { self[NoMarkKey.self] } set { self[NoMarkKey.self] = newValue } }
    /// Whether the lines of a text's paragraphs stand between the edges of the room that it has.
    var fillsLines: Bool { get { self[FillsLinesKey.self] } set { self[FillsLinesKey.self] = newValue } }
    var isTextSelectable: Bool { get { self[SelectableKey.self] } set { self[SelectableKey.self] = newValue } }
}

public protocol TextSelectability { static var allowsSelection: Bool { get } }
public struct EnabledTextSelectability: TextSelectability { public static let allowsSelection = true }
public struct DisabledTextSelectability: TextSelectability { public static let allowsSelection = false }
extension TextSelectability where Self == EnabledTextSelectability { public static var enabled: EnabledTextSelectability { EnabledTextSelectability() } }
extension TextSelectability where Self == DisabledTextSelectability { public static var disabled: DisabledTextSelectability { DisabledTextSelectability() } }

extension View {
    nonisolated public func minimumScaleFactor(_ factor: CGFloat) -> some View { environment(\.minimumScaleFactor, factor) }
    nonisolated public func truncationMode(_ mode: Text.TruncationMode) -> some View { environment(\.truncationMode, mode) }
    nonisolated public func textCase(_ textCase: Text.Case?) -> some View { environment(\.textCase, textCase) }
    /// A line that does not fit may have its letters stand closer.
    nonisolated public func allowsTightening(_ flag: Bool) -> some View { environment(\.allowsTightening, flag) }
    nonisolated public func lineSpacing(_ lineSpacing: CGFloat) -> some View { environment(\.lineSpacing, lineSpacing) }
    nonisolated public func lineHeight(_ lineHeight: AttributedString.LineHeight?) -> some View { environment(\.lineHeight, lineHeight) }
    nonisolated public func textSelection<S: TextSelectability>(_ selectability: S) -> some View { environment(\.isTextSelectable, S.allowsSelection) }
    /// The digits of the engine's font are all of one width.
    nonisolated public func monospacedDigit() -> some View { self }

    nonisolated public func fontWidth(_ width: Font.Width?) -> some View { environment(\.textStyle.width, width) }
    nonisolated public func italic(_ isActive: Bool = true) -> some View { environment(\.textStyle.isItalic, isActive) }
    nonisolated public func underline(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View {
        environment(\.textStyle.underline, isActive ? .some(Text.LineStyle(pattern: pattern, color: color)) : .some(nil))
    }
    nonisolated public func strikethrough(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View {
        environment(\.textStyle.strikethrough, isActive ? .some(Text.LineStyle(pattern: pattern, color: color)) : .some(nil))
    }
    nonisolated public func kerning(_ kerning: CGFloat) -> some View { environment(\.textStyle.kerning, kerning) }
    nonisolated public func tracking(_ tracking: CGFloat) -> some View { environment(\.textStyle.tracking, tracking) }
    nonisolated public func baselineOffset(_ baselineOffset: CGFloat) -> some View { environment(\.textStyle.baselineOffset, baselineOffset) }
    nonisolated public func textScale(_ scale: Text.Scale, isEnabled: Bool = true) -> some View {
        modifier(EnvironmentModifier(value: isEnabled ? scale.factor : nil) { if let factor = $1 { $0.textStyle.scale = Text.Scale(factor: factor) } })
    }
}
