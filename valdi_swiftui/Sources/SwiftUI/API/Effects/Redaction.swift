import Foundation

/// Why what a view shows is not to be read.
public struct RedactionReasons: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// It is not there yet: what stands for it is as large.
    public static let placeholder = RedactionReasons(rawValue: 1)
    /// It is private, and another person may be looking.
    public static let privacy = RedactionReasons(rawValue: 2)
    /// It is no longer true, and what is comes soon.
    public static let invalidated = RedactionReasons(rawValue: 4)
}
private enum RedactionKey: EnvironmentKey { static let defaultValue: RedactionReasons = [] }
private enum PrivateKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    public var redactionReasons: RedactionReasons { get { self[RedactionKey.self] } set { self[RedactionKey.self] = newValue } }
    var isPrivate: Bool { get { self[PrivateKey.self] } set { self[PrivateKey.self] = newValue } }
    /// Whether texts and pictures are only shown as where they are.
    var isRedacted: Bool { redactionReasons.contains(.placeholder) || isPrivate && redactionReasons.contains(.privacy) }
}
extension View {
    /// Adds to the reasons that there are.
    nonisolated public func redacted(reason: RedactionReasons) -> some View { modifier(EnvironmentModifier(value: reason) { $0.redactionReasons.formUnion($1) }) }
    nonisolated public func unredacted() -> some View { environment(\.redactionReasons, []) }
    nonisolated public func privacySensitive(_ sensitive: Bool = true) -> some View { environment(\.isPrivate, sensitive) }
}
extension LayoutItem {
    /// A bar for each line of a text, or a box for a picture. A screen reader is told nothing of what they stand for.
    final func drawPlaceholder(_ lines: Int?, _ style: _ResolvedStyle, _ frame: CGRect, _ pass: inout RenderPass) {
        let faint = Color.RGBA(red: style.paint.color.red, green: style.paint.color.green, blue: style.paint.color.blue, opacity: style.paint.color.opacity * 0.16), count = lines ?? 1
        for index in 0..<count {
            let height = frame.height / CGFloat(count), inset = lines == nil ? 0 : height * 0.12
            // The last line of several does not go to the end, as one seldom does.
            let width = index == count - 1 && count > 1 ? frame.width * 0.6 : frame.width
            let bar = CGRect(x: frame.minX, y: frame.minY + CGFloat(index) * height + inset, width: width, height: height - 2 * inset)
            let corner = min(bar.height, bar.width) * 0.25
            pass.add(elementID("placeholder \(index)"), "view", bar, cornerAttributes(min(corner, 6)).merging(["background": .string(faint.css), "accessibilityNavigation": .string("ignored")]) { a, _ in a })
        }
    }
}
