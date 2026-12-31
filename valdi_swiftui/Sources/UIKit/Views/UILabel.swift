import CoreGraphics

/// Where a text that was made smaller to fit stands.
public enum UIBaselineAdjustment: Int, Sendable { case alignBaselines, alignCenters, none }

/// Writing in a view.
open class UILabel: UIView {
    public override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }

    // MARK: Text

    /// With a style of its own, or none.
    private var styled: NSAttributedString?
    private var plain: String?
    open var text: String? {
        get { styled?.string ?? plain }
        set {
            guard newValue != plain || styled != nil else { return }
            (plain, styled) = (newValue, nil)
            changed()
        }
    }
    open var attributedText: NSAttributedString? {
        get { styled ?? plain.map { NSAttributedString(string: $0, attributes: [.font: ownFont, .foregroundColor: ownColor, .paragraphStyle: paragraph]) } }
        set {
            guard newValue != styled || newValue == nil && plain != nil else { return }
            plain = nil
            styled = newValue.map { $0.copy() as? NSAttributedString ?? $0 }
            // What it is at its start is what the label is said to be.
            if let styled, styled.length > 0 {
                let first = styled.attributes(at: 0, effectiveRange: nil)
                if let font = first[.font] as? UIFont { ownFont = font }
                if let color = first[.foregroundColor] as? UIColor { ownColor = color }
                if let style = first[.paragraphStyle] as? NSParagraphStyle { (ownAlignment, ownBreakMode) = (style.alignment, style.lineBreakMode) }
            }
            changed()
        }
    }
    /// Said of the label, it is said of all of its text.
    private func restyle(_ name: NSAttributedString.Key, _ value: Any) {
        if let styled {
            let all = NSMutableAttributedString(attributedString: styled)
            all.addAttribute(name, value: value, range: NSRange(location: 0, length: all.length))
            self.styled = all
        }
        changed()
    }
    private func restyleParagraphs(_ change: (NSMutableParagraphStyle) -> Void) {
        if let styled {
            let all = NSMutableAttributedString(attributedString: styled)
            styled.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: all.length), options: []) { value, range, _ in
                let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
                if value == nil { (style.alignment, style.lineBreakMode) = (ownAlignment, ownBreakMode) }
                change(style)
                all.addAttribute(.paragraphStyle, value: style, range: range)
            }
            self.styled = all
        }
        changed()
    }
    private var paragraph: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        (style.alignment, style.lineBreakMode) = (ownAlignment, ownBreakMode)
        return style
    }

    private var ownFont = UIFont.systemFont(ofSize: UIFont.labelFontSize), ownColor = UIColor.label
    private var ownAlignment = NSTextAlignment.natural, ownBreakMode = NSLineBreakMode.byTruncatingTail
    open var font: UIFont! {
        get { ownFont }
        set { ownFont = newValue ?? .systemFont(ofSize: UIFont.labelFontSize); restyle(.font, ownFont) }
    }
    open var textColor: UIColor! {
        get { ownColor }
        set { ownColor = newValue ?? .label; restyle(.foregroundColor, ownColor) }
    }
    open var textAlignment: NSTextAlignment {
        get { ownAlignment }
        set { ownAlignment = newValue; restyleParagraphs { $0.alignment = newValue } }
    }
    open var lineBreakMode: NSLineBreakMode {
        get { ownBreakMode }
        set { ownBreakMode = newValue; restyleParagraphs { $0.lineBreakMode = newValue } }
    }

    // MARK: Look

    open var numberOfLines = 1 { didSet { if numberOfLines != oldValue { changed() } } }
    open var isEnabled = true { didSet { if isEnabled != oldValue { repaint() } } }
    open var highlightedTextColor: UIColor? { didSet { if highlightedTextColor != oldValue { repaint() } } }
    open var isHighlighted = false { didSet { if isHighlighted != oldValue { repaint() } } }
    open var shadowColor: UIColor? { didSet { if shadowColor != oldValue { repaint() } } }
    open var shadowOffset = CGSize(width: 0, height: -1) { didSet { if shadowOffset != oldValue { repaint() } } }
    /// Whether a text that is too long is written smaller, down to `minimumScaleFactor` of its size.
    open var adjustsFontSizeToFitWidth = false { didSet { if adjustsFontSizeToFitWidth != oldValue { changed() } } }
    open var minimumScaleFactor: CGFloat = 0 { didSet { if minimumScaleFactor != oldValue { changed() } } }
    open var allowsDefaultTighteningForTruncation = false { didSet { if allowsDefaultTighteningForTruncation != oldValue { changed() } } }
    open var baselineAdjustment = UIBaselineAdjustment.alignBaselines { didSet { if baselineAdjustment != oldValue { repaint() } } }
    /// Whether a font that was asked for by what it is for grows with the size that the user chooses.
    open var adjustsFontForContentSizeCategory = false { didSet { if adjustsFontForContentSizeCategory != oldValue { changed() } } }
    /// Where the text goes on in another line when its place is worked out by constraints; 0 for the width that these give.
    open var preferredMaxLayoutWidth: CGFloat = 0 { didSet { if preferredMaxLayoutWidth != oldValue { changed() } } }

    private func changed() {
        invalidateIntrinsicContentSize()
        repaint()
    }
    private func repaint() {
        known = nil
        _changed()
    }

    private var known: _Writing?
    private var writing: _Writing {
        if let known { return known }
        let text: NSMutableAttributedString
        if let styled {
            text = NSMutableAttributedString(attributedString: styled)
            let all = NSRange(location: 0, length: text.length)
            // What a part does not say, the label does.
            for (name, value) in [(NSAttributedString.Key.font, ownFont as Any), (.foregroundColor, ownColor), (.paragraphStyle, paragraph)] {
                styled.enumerateAttribute(name, in: all, options: []) { there, range, _ in if there == nil { text.addAttribute(name, value: value, range: range) } }
            }
        } else { text = NSMutableAttributedString(attributedString: attributedText ?? NSAttributedString(string: "")) }
        if isHighlighted, let highlightedTextColor { text.addAttribute(.foregroundColor, value: highlightedTextColor, range: NSRange(location: 0, length: text.length)) }
        var writing = _Writing(text: NSAttributedString(attributedString: text), alignment: ownAlignment, breakMode: ownBreakMode, lines: numberOfLines)
        if adjustsFontSizeToFitWidth, minimumScaleFactor > 0 { writing.leastScale = min(minimumScaleFactor, 1) }
        (writing.adjustment, writing.tightens, writing.isEnabled, writing.growsWithUser) = (baselineAdjustment, allowsDefaultTighteningForTruncation, isEnabled, adjustsFontForContentSizeCategory)
        writing.shadow = shadowColor.map { _Writing.Shadow(color: $0, offset: shadowOffset) }
        known = writing
        return writing
    }

    // MARK: Place

    private static let endless: CGFloat = 100_000
    private func measure(_ size: CGSize, lines: Int) -> _ContentsSize {
        var writing = writing
        writing.lines = lines
        func room(_ length: CGFloat) -> CGFloat? { length < Self.endless ? max(length, 0) : nil }
        return UIDisplay._measure(self, .writing(writing), room(size.width), room(size.height)) ?? _ContentsSize(size: .zero)
    }
    /// Whether the text begins on the right, ends there, or is in the middle: how much of the free room is left of it.
    private var share: CGFloat {
        switch ownAlignment {
        case .left, .justified: 0
        case .center: 0.5
        case .right: 1
        case .natural: _isRightToLeft ? 1 : 0
        }
    }
    /// Where in these bounds the text is, with no more lines than these.
    open func textRect(forBounds bounds: CGRect, limitedToNumberOfLines numberOfLines: Int) -> CGRect {
        let size = measure(bounds.size, lines: numberOfLines).size
        func start(_ from: CGFloat, _ length: CGFloat, _ own: CGFloat, _ share: CGFloat) -> CGFloat { length < Self.endless ? from + (length - own) * share : from }
        return CGRect(x: start(bounds.minX, bounds.width, size.width, share), y: start(bounds.minY, bounds.height, size.height, 0.5), width: size.width, height: size.height)
    }
    /// The rectangle that `super` was asked to write in, by a subclass or by nobody.
    private var place: CGRect?
    /// Writes the text in the middle of the height of `rect`.
    open func drawText(in rect: CGRect) { place = rect }
    private func place(in bounds: CGRect) -> CGRect? {
        place = nil
        drawText(in: bounds)
        return place
    }
    open override func _contents() -> (contents: _ViewContents, place: CGRect)? {
        guard let place = place(in: bounds), place.width > 0, place.height > 0 else { return nil }
        return (.writing(writing), place)
    }

    override var _wrapsWriting: Bool { numberOfLines != 1 && preferredMaxLayoutWidth <= 0 }
    open override var intrinsicContentSize: CGSize {
        let width = preferredMaxLayoutWidth > 0 ? preferredMaxLayoutWidth : _widthOfLines ?? .greatestFiniteMagnitude
        return textRect(forBounds: CGRect(x: 0, y: 0, width: numberOfLines == 1 ? .greatestFiniteMagnitude : width, height: .greatestFiniteMagnitude), limitedToNumberOfLines: numberOfLines).size
    }
    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let width = numberOfLines == 1 || size.width <= 0 ? .greatestFiniteMagnitude : size.width
        return textRect(forBounds: CGRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude), limitedToNumberOfLines: numberOfLines).size
    }
    override var _baselines: (fromTop: CGFloat, fromBottom: CGFloat)? {
        let size = intrinsicContentSize
        guard let place = place(in: CGRect(origin: .zero, size: size)) else { return nil }
        let text = measure(place.size, lines: numberOfLines)
        guard let first = text.firstBaseline, let last = text.lastBaseline else { return nil }
        let top = place.minY + (place.height - text.size.height) / 2
        return (top + first, size.height - top - last)
    }
    override var _lineHeight: CGFloat? { ownFont.lineHeight }

    open override var accessibilityLabel: String? { get { super.accessibilityLabel ?? text } set { super.accessibilityLabel = newValue } }
}
