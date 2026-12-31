import CoreGraphics

/// The system's font in a size and a weight.
open class UIFont: NSObject, @unchecked Sendable {
    private let mark = AttributeMark()
    public struct Weight: Hashable, Sendable, RawRepresentable {
        public var rawValue: CGFloat
        public init(rawValue: CGFloat) { self.rawValue = rawValue }
        public static let ultraLight = Weight(rawValue: -0.8), thin = Weight(rawValue: -0.6), light = Weight(rawValue: -0.4)
        public static let regular = Weight(rawValue: 0), medium = Weight(rawValue: 0.23), semibold = Weight(rawValue: 0.3)
        public static let bold = Weight(rawValue: 0.4), heavy = Weight(rawValue: 0.56), black = Weight(rawValue: 0.62)
        static let all: [Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]
        /// The nearest that there is, from 0 on.
        public var _step: Int { Self.all.indices.min { abs(Self.all[$0].rawValue - rawValue) < abs(Self.all[$1].rawValue - rawValue) }! }
        /// As the web counts them.
        var css: Int { (_step + 1) * 100 }
    }
    /// What a text is for, by which the size goes.
    public struct TextStyle: Hashable, RawRepresentable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let largeTitle = TextStyle(rawValue: "UICTFontTextStyleTitle0"), title1 = TextStyle(rawValue: "UICTFontTextStyleTitle1"), title2 = TextStyle(rawValue: "UICTFontTextStyleTitle2")
        public static let title3 = TextStyle(rawValue: "UICTFontTextStyleTitle3"), headline = TextStyle(rawValue: "UICTFontTextStyleHeadline"), subheadline = TextStyle(rawValue: "UICTFontTextStyleSubhead")
        public static let body = TextStyle(rawValue: "UICTFontTextStyleBody"), callout = TextStyle(rawValue: "UICTFontTextStyleCallout"), footnote = TextStyle(rawValue: "UICTFontTextStyleFootnote")
        public static let caption1 = TextStyle(rawValue: "UICTFontTextStyleCaption1"), caption2 = TextStyle(rawValue: "UICTFontTextStyleCaption2")
        fileprivate static let sizes: [TextStyle: CGFloat] = [.largeTitle: 34, .title1: 28, .title2: 22, .title3: 20, .headline: 17, .subheadline: 15, .callout: 16, .footnote: 13, .caption1: 12, .caption2: 11]
    }
    /// Which of the system's fonts it is.
    public enum _Kind: Sendable { case plain, italic, monospaced, monospacedDigit }
    public let pointSize: CGFloat
    public let _weight: Weight, _kind: _Kind
    /// What it is for, if it was asked for by that: its size is the user's.
    public let _textStyle: TextStyle?
    /// What its glyphs are changed by. Only who asks for their outlines sees it.
    public let _matrix: CGAffineTransform
    init(size: CGFloat, weight: Weight, kind: _Kind = .plain, style: TextStyle? = nil) { (pointSize, _weight, _kind, _textStyle, _matrix) = (size, weight, kind, style, .identity) }
    public init(_size: CGFloat, weight: Weight, kind: _Kind, matrix: CGAffineTransform) { (pointSize, _weight, _kind, _textStyle, _matrix) = (_size, weight, kind, nil, matrix) }
    /// Those of the system, by the names that iOS has for them. The engine has no others, and so no other name gives a font.
    public convenience init?(name fontName: String, size fontSize: CGFloat) {
        guard let (weight, kind) = Self.names[fontName] else { return nil }
        // No size is that of a text that no size was said for.
        self.init(size: fontSize > 0 ? fontSize : Self.systemFontSize, weight: weight, kind: kind)
    }
    private static let names: [String: (Weight, _Kind)] = {
        let words = ["Ultralight", "Thin", "Light", "Regular", "Medium", "Semibold", "Bold", "Heavy", "Black"]
        return Dictionary(uniqueKeysWithValues: zip(words, Weight.all).flatMap { word, weight in
            [(".SFUI-\(word)", (weight, .plain)), (".AppleSystemUIFontMonospaced-\(word)", (weight, .monospaced))]
        } + [(".SFUI-RegularItalic", (.regular, .italic))])
    }()
    open var fontName: String { Self.names.first { $0.value == (_weight, _kind) }?.key ?? ".SFUI-Regular" }
    /// The fonts that an app may choose by name: none, for the engine only has the system's, and that is not among them.
    open class var familyNames: [String] { [] }
    open class func fontNames(forFamilyName familyName: String) -> [String] { [] }
    open func withSize(_ fontSize: CGFloat) -> UIFont { UIFont(size: fontSize, weight: _weight, kind: _kind) }

    open class var labelFontSize: CGFloat { 17 }
    open class var buttonFontSize: CGFloat { 18 }
    open class var smallSystemFontSize: CGFloat { 12 }
    open class var systemFontSize: CGFloat { 14 }
    open class func systemFont(ofSize fontSize: CGFloat, weight: Weight) -> UIFont { UIFont(size: fontSize, weight: weight) }
    open class func systemFont(ofSize fontSize: CGFloat) -> UIFont { systemFont(ofSize: fontSize, weight: .regular) }
    open class func boldSystemFont(ofSize fontSize: CGFloat) -> UIFont { systemFont(ofSize: fontSize, weight: .bold) }
    open class func italicSystemFont(ofSize fontSize: CGFloat) -> UIFont { UIFont(size: fontSize, weight: .regular, kind: .italic) }
    open class func monospacedSystemFont(ofSize fontSize: CGFloat, weight: Weight) -> UIFont { UIFont(size: fontSize, weight: weight, kind: .monospaced) }
    open class func monospacedDigitSystemFont(ofSize fontSize: CGFloat, weight: Weight) -> UIFont { UIFont(size: fontSize, weight: weight, kind: .monospacedDigit) }
    open class func preferredFont(forTextStyle style: TextStyle) -> UIFont { UIFont(size: TextStyle.sizes[style] ?? 17, weight: style == .headline ? .semibold : .regular, style: style) }

    /// How far the letters of a line, the capitals and the small ones reach above the baseline, and how far below. Of the font that the engine writes English in.
    open var ascender: CGFloat { pointSize * 0.96875 }
    open var descender: CGFloat { pointSize * -0.2412109375 }
    open var capHeight: CGFloat { pointSize * 0.7275390625 }
    open var xHeight: CGFloat { pointSize * 0.5458984375 }
    open var lineHeight: CGFloat { ascender - descender }
    open var leading: CGFloat { 0 }

    open override func isEqual(_ object: Any?) -> Bool { (object as? UIFont).map { ($0.pointSize, $0._weight, $0._kind, $0._matrix) == (pointSize, _weight, _kind, _matrix) } ?? false }
    open override var hash: Int { pointSize.hashValue ^ _weight.hashValue }
}
/// The one is the other, as on iOS.
public typealias CTFont = UIFont
extension NSString {
    /// Draws into the picture that is being made.
    public func draw(at point: CGPoint, withAttributes attrs: [NSAttributedString.Key: Any]? = nil) {
        let font = attrs?[.font] as? UIFont ?? .systemFont(ofSize: 12), color = attrs?[.foregroundColor] as? UIColor ?? .black
        UIGraphicsImageRenderer.current.last?._drawText(String(describing: self), at: point, color.cgColor, size: font.pointSize, weight: font._weight.css)
    }
}

public final class UIGraphicsImageRendererContext {
    public let cgContext: CGContext
    init(_ context: CGContext) { cgContext = context }
}
open class UIGraphicsRendererFormat: NSObject {}
open class UIGraphicsImageRendererFormat: UIGraphicsRendererFormat {
    /// Pixels to a point.
    open var scale: CGFloat = 1
    open var opaque = false
}
public final class UIGraphicsImageRenderer: NSObject {
    nonisolated(unsafe) static var current: [CGContext] = []
    private let bounds: CGRect
    public convenience init(size: CGSize) { self.init(bounds: CGRect(origin: .zero, size: size)) }
    public convenience init(size: CGSize, format: UIGraphicsImageRendererFormat) { self.init(bounds: CGRect(origin: .zero, size: size), format: format) }
    /// For a picture of this part of what is drawn.
    public init(bounds: CGRect) { self.bounds = bounds }
    public init(bounds: CGRect, format: UIGraphicsImageRendererFormat) {
        precondition(format.scale == 1, "Pictures are made with one pixel to a point")
        self.bounds = bounds
    }
    public func image(actions: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let context = CGContext(_pictureOf: bounds)
        Self.current.append(context)
        defer { Self.current.removeLast() }
        actions(UIGraphicsImageRendererContext(context))
        return UIImage(cgImage: context.makeImage()!)
    }
}
