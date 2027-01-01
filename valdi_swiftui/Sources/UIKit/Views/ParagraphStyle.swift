import CoreGraphics

/// Where the lines of a text stand between its edges. `natural` is where the language begins.
public enum NSTextAlignment: Int, Sendable { case left, center, right, justified, natural }
/// What becomes of a line that is too long.
public enum NSLineBreakMode: Int, Sendable { case byWordWrapping, byCharWrapping, byClipping, byTruncatingHead, byTruncatingTail, byTruncatingMiddle }
public enum NSWritingDirection: Int, Sendable { case natural = -1, leftToRight, rightToLeft }

/// Stands first in every class whose objects a text has as attributes. Where Foundation is not Apple's, an attributed string compares the attributes of
/// parts that lie side by side, and takes what stands there for the kind of the object: 0 is none, and ends the app.
struct AttributeMark { private let kind: UInt64 = 0x100 }

/// How a paragraph of a text is laid out.
open class NSParagraphStyle: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    private let mark = AttributeMark()
    public struct _Values: Equatable, Sendable {
        public init() {}
        public var alignment = NSTextAlignment.natural, lineBreakMode = NSLineBreakMode.byWordWrapping, baseWritingDirection = NSWritingDirection.natural
        public var lineSpacing: CGFloat = 0, paragraphSpacing: CGFloat = 0, paragraphSpacingBefore: CGFloat = 0
        public var firstLineHeadIndent: CGFloat = 0, headIndent: CGFloat = 0, tailIndent: CGFloat = 0
        public var minimumLineHeight: CGFloat = 0, maximumLineHeight: CGFloat = 0, lineHeightMultiple: CGFloat = 0
    }
    public fileprivate(set) var _values = _Values()
    public override init() {}
    convenience init(_ values: _Values) {
        self.init()
        _values = values
    }
    open class var `default`: NSParagraphStyle { NSParagraphStyle() }
    open var alignment: NSTextAlignment { _values.alignment }
    open var lineBreakMode: NSLineBreakMode { _values.lineBreakMode }
    open var baseWritingDirection: NSWritingDirection { _values.baseWritingDirection }
    /// Between the bottom of one line and the top of the next.
    open var lineSpacing: CGFloat { _values.lineSpacing }
    open var paragraphSpacing: CGFloat { _values.paragraphSpacing }
    open var paragraphSpacingBefore: CGFloat { _values.paragraphSpacingBefore }
    open var firstLineHeadIndent: CGFloat { _values.firstLineHeadIndent }
    open var headIndent: CGFloat { _values.headIndent }
    /// From the edge where lines begin, or, if it is less than 0, from the one where they end.
    open var tailIndent: CGFloat { _values.tailIndent }
    open var minimumLineHeight: CGFloat { _values.minimumLineHeight }
    open var maximumLineHeight: CGFloat { _values.maximumLineHeight }
    open var lineHeightMultiple: CGFloat { _values.lineHeightMultiple }

    open func copy(with zone: NSZone? = nil) -> Any { NSParagraphStyle(_values) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = NSMutableParagraphStyle()
        copy._values = _values
        return copy
    }
    open override func isEqual(_ object: Any?) -> Bool { (object as? NSParagraphStyle)?._values == _values }
    open override var hash: Int { _values.alignment.hashValue ^ _values.lineBreakMode.hashValue &* 3 ^ _values.lineSpacing.hashValue ^ _values.headIndent.hashValue &* 5 }
}
open class NSMutableParagraphStyle: NSParagraphStyle, @unchecked Sendable {
    open override var alignment: NSTextAlignment { get { _values.alignment } set { _values.alignment = newValue } }
    open override var lineBreakMode: NSLineBreakMode { get { _values.lineBreakMode } set { _values.lineBreakMode = newValue } }
    open override var baseWritingDirection: NSWritingDirection { get { _values.baseWritingDirection } set { _values.baseWritingDirection = newValue } }
    open override var lineSpacing: CGFloat { get { _values.lineSpacing } set { _values.lineSpacing = newValue } }
    open override var paragraphSpacing: CGFloat { get { _values.paragraphSpacing } set { _values.paragraphSpacing = newValue } }
    open override var paragraphSpacingBefore: CGFloat { get { _values.paragraphSpacingBefore } set { _values.paragraphSpacingBefore = newValue } }
    open override var firstLineHeadIndent: CGFloat { get { _values.firstLineHeadIndent } set { _values.firstLineHeadIndent = newValue } }
    open override var headIndent: CGFloat { get { _values.headIndent } set { _values.headIndent = newValue } }
    open override var tailIndent: CGFloat { get { _values.tailIndent } set { _values.tailIndent = newValue } }
    open override var minimumLineHeight: CGFloat { get { _values.minimumLineHeight } set { _values.minimumLineHeight = newValue } }
    open override var maximumLineHeight: CGFloat { get { _values.maximumLineHeight } set { _values.maximumLineHeight = newValue } }
    open override var lineHeightMultiple: CGFloat { get { _values.lineHeightMultiple } set { _values.lineHeightMultiple = newValue } }
    open func setParagraphStyle(_ obj: NSParagraphStyle) { _values = obj._values }
}

/// A line under a text or through it. One line, whole or in parts.
public struct NSUnderlineStyle: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let single = NSUnderlineStyle(rawValue: 1)
    public static let patternDot = NSUnderlineStyle(rawValue: 0x100), patternDash = NSUnderlineStyle(rawValue: 0x200)
    public static let patternDashDot = NSUnderlineStyle(rawValue: 0x300), patternDashDotDot = NSUnderlineStyle(rawValue: 0x400)
}

extension NSAttributedString.Key {
    public static let font = NSAttributedString.Key("NSFont"), foregroundColor = NSAttributedString.Key("NSColor"), backgroundColor = NSAttributedString.Key("NSBackgroundColor")
    public static let paragraphStyle = NSAttributedString.Key("NSParagraphStyle")
    /// Points between letters, which `tracking` also is, and counts where both are said.
    public static let kern = NSAttributedString.Key("NSKern"), tracking = NSAttributedString.Key("CTTracking")
    public static let underlineStyle = NSAttributedString.Key("NSUnderline"), underlineColor = NSAttributedString.Key("NSUnderlineColor")
    public static let strikethroughStyle = NSAttributedString.Key("NSStrikethrough"), strikethroughColor = NSAttributedString.Key("NSStrikethroughColor")
    public static let baselineOffset = NSAttributedString.Key("NSBaselineOffset"), link = NSAttributedString.Key("NSLink")
}
