import CoreGraphics

/// What a view of the system shows that is drawn as SwiftUI draws it: writing, and pictures.
public enum _ViewContents: Equatable {
    case writing(_Writing), picture(_Showing), typing(_Typing)
    /// A page to read.
    case reading(NSAttributedString, isSelectable: Bool, scrolls: Bool, alignment: NSTextAlignment)
}
/// How large the contents of a view are in some room, and where the baselines of its first and its last line are, from the top.
public struct _ContentsSize {
    public var size: CGSize, firstBaseline, lastBaseline: CGFloat?
    public init(size: CGSize, firstBaseline: CGFloat? = nil, lastBaseline: CGFloat? = nil) { (self.size, self.firstBaseline, self.lastBaseline) = (size, firstBaseline, lastBaseline) }
}
extension UIDisplay {
    /// How wide a text is written in a font, with that of the browser where the engine has none for it. Set by what shows the views.
    public static var _width: (String, UIFont) -> CGFloat? = { _, _ in nil }
    /// Measures the contents of a view in as much room as there is; no width is that of one line. Set by what shows the views.
    /// While that is not there yet, nothing is known of a writing.
    public static var _measure: (UIView, _ViewContents, _ width: CGFloat?, _ height: CGFloat?) -> _ContentsSize? = { _, _, _, _ in nil }
}

/// What a label writes, and how.
public struct _Writing: Equatable {
    public struct Shadow: Equatable { public var color: UIColor, offset: CGSize }
    /// With the font and the color of every part of it.
    public var text: NSAttributedString
    public var alignment: NSTextAlignment, breakMode: NSLineBreakMode
    /// 0 for as many as there are.
    public var lines: Int
    /// How small it may become, and how it stands then.
    public var leastScale: CGFloat = 1, adjustment = UIBaselineAdjustment.alignBaselines, tightens = false
    public var isEnabled = true, shadow: Shadow?
    /// Whether its fonts grow with the size that the user has chosen while it is shown.
    public var growsWithUser = false
    init(text: NSAttributedString, alignment: NSTextAlignment, breakMode: NSLineBreakMode, lines: Int, leastScale: CGFloat, adjustment: UIBaselineAdjustment, tightens: Bool, isEnabled: Bool, shadow: Shadow?, growsWithUser: Bool) {
        (self.text, self.alignment, self.breakMode, self.lines) = (text, alignment, breakMode, lines)
        (self.leastScale, self.adjustment, self.tightens, self.isEnabled, self.shadow, self.growsWithUser) = (leastScale, adjustment, tightens, isEnabled, shadow, growsWithUser)
    }
    public init(text: NSAttributedString, alignment: NSTextAlignment, breakMode: NSLineBreakMode, lines: Int) { (self.text, self.alignment, self.breakMode, self.lines) = (text, alignment, breakMode, lines) }
}
