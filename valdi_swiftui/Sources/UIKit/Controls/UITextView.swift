import CoreGraphics

/// A page that is read, or that the user types in. Typed text has one look: the browser's field that it is typed into knows no other.
open class UITextView: UIScrollView, _TypingOwner {
    public override init(frame: CGRect) { super.init(frame: frame) }
    private var textDelegate: (any UITextViewDelegate)? { delegate as? any UITextViewDelegate }
    private var typed = "", styled: NSAttributedString?
    open var text: String! {
        get { typed }
        set {
            guard typed != newValue ?? "" || styled != nil else { return }
            (typed, styled) = (newValue ?? "", nil)
            selected = NSRange(location: typed.utf16.count, length: 0)
            textChanged()
        }
    }
    /// Its styles are seen while it cannot be edited; the font and the color at its start are those of what is typed.
    open var attributedText: NSAttributedString! {
        get { styled ?? NSAttributedString(string: typed, attributes: [.font: font ?? .systemFont(ofSize: 12), .foregroundColor: textColor ?? .label]) }
        set {
            let new = newValue?.copy() as? NSAttributedString ?? NSAttributedString(string: "")
            (typed, styled) = (new.string, new)
            if new.length > 0 {
                let first = new.attributes(at: 0, effectiveRange: nil)
                if let font = first[.font] as? UIFont { self.font = font }
                if let color = first[.foregroundColor] as? UIColor { textColor = color }
            }
            styled = new
            selected = NSRange(location: typed.utf16.count, length: 0)
            textChanged()
        }
    }
    open var hasText: Bool { !typed.isEmpty }
    open var font: UIFont? = .systemFont(ofSize: 12) { didSet { restyle(.font, font) } }
    open var textColor: UIColor? = .label { didSet { restyle(.foregroundColor, textColor) } }
    open var textAlignment = NSTextAlignment.natural { didSet { textChanged() } }
    private func restyle(_ name: NSAttributedString.Key, _ value: Any?) {
        if let styled, let value {
            let all = NSMutableAttributedString(attributedString: styled)
            all.addAttribute(name, value: value, range: NSRange(location: 0, length: all.length))
            self.styled = all
        }
        textChanged()
    }
    open var isEditable = true { didSet { textChanged() } }
    open var isSelectable = true { didSet { textChanged() } }
    /// How far the text stands from the edges, but for the 5 points on each side that lines keep.
    open var textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0) { didSet { textChanged() } }
    open var keyboardType = UIKeyboardType.default { didSet { _changed() } }
    open var returnKeyType = UIReturnKeyType.default { didSet { _changed() } }
    open var textContentType: UITextContentType! { didSet { _changed() } }
    open var autocapitalizationType = UITextAutocapitalizationType.sentences { didSet { _changed() } }
    open var autocorrectionType = UITextAutocorrectionType.default { didSet { _changed() } }
    private func textChanged() {
        _changed()
        if !isScrollEnabled { invalidateIntrinsicContentSize() }
    }
    open override var isScrollEnabled: Bool { didSet { invalidateIntrinsicContentSize() } }

    private var selected = NSRange(location: 0, length: 0), isSelectionWanted = false
    open var selectedRange: NSRange {
        get { selected }
        set {
            let most = typed.utf16.count, start = min(max(newValue.location, 0), most)
            selected = NSRange(location: start, length: min(max(newValue.length, 0), most - start))
            isSelectionWanted = true
            _changed()
            textDelegate?.textViewDidChangeSelection(self)
        }
    }
    public var _typing: _Typing {
        _Typing(kind: .page, text: typed, font: font ?? .systemFont(ofSize: 12), color: textColor ?? .label, tint: tintColor, alignment: textAlignment, keyboard: keyboardType, content: textContentType,
                capitals: autocapitalizationType, corrects: autocorrectionType != .no, returns: returnKeyType, selection: isSelectionWanted ? selected : nil, isFocused: isFirstResponder, owner: self)
    }
    private var wanted: _ViewContents { isEditable ? .typing(_typing) : .reading(attributedText, isSelectable: isSelectable, scrolls: isScrollEnabled, alignment: textAlignment) }
    private var inset: UIEdgeInsets { UIEdgeInsets(top: textContainerInset.top, left: textContainerInset.left + 5, bottom: textContainerInset.bottom, right: textContainerInset.right + 5) }
    open override func _contents() -> (contents: _ViewContents, place: CGRect)? { (wanted, CGRect(origin: .zero, size: bounds.size).inset(by: inset)) }
    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let sides = inset.left + inset.right, ends = inset.top + inset.bottom, room = size.width > 0 && size.width.isFinite ? max(size.width - sides, 0) : nil
        guard let needed = UIDisplay._measure(self, wanted, room, nil)?.size else { return size }
        return CGSize(width: needed.width + sides, height: needed.height + ends)
    }
    /// One that does not scroll is as high as its text.
    open override var intrinsicContentSize: CGSize {
        guard !isScrollEnabled else { return super.intrinsicContentSize }
        return CGSize(width: Self.noIntrinsicMetric, height: sizeThatFits(CGSize(width: bounds.width, height: 0)).height)
    }

    // MARK: Typing

    open override var canBecomeFirstResponder: Bool { isEditable }
    @discardableResult open override func becomeFirstResponder() -> Bool {
        if isFirstResponder { return true }
        guard textDelegate?.textViewShouldBeginEditing(self) ?? true, super.becomeFirstResponder() else { return false }
        _changed()
        textDelegate?.textViewDidBeginEditing(self)
        NotificationCenter.default.post(name: Self.textDidBeginEditingNotification, object: self)
        return true
    }
    @discardableResult open override func resignFirstResponder() -> Bool {
        guard isFirstResponder else { return true }
        guard textDelegate?.textViewShouldEndEditing(self) ?? true, super.resignFirstResponder() else { return false }
        _changed()
        textDelegate?.textViewDidEndEditing(self)
        NotificationCenter.default.post(name: Self.textDidEndEditingNotification, object: self)
        return true
    }
    public func _focused(_ isFocused: Bool) { if isFocused { becomeFirstResponder() } else { resignFirstResponder() } }
    public func _typed(_ text: String) { type(text, caret: nil) }
    private func type(_ text: String, caret: Int?) {
        guard text != typed else { return }
        let change = replacement(from: typed, to: text)
        // The app may put in something else itself, and refuse this.
        guard textDelegate?.textView(self, shouldChangeTextIn: change.range, replacementText: change.text) ?? true else { return _changed() }
        (typed, styled, isSelectionWanted) = (text, nil, caret != nil)
        selected = NSRange(location: caret ?? change.range.location + change.text.utf16.count, length: 0)
        textChanged()
        textDelegate?.textViewDidChange(self)
        NotificationCenter.default.post(name: Self.textDidChangeNotification, object: self)
    }
    public func _selected(_ range: NSRange) {
        guard range != selected else { return }
        (selected, isSelectionWanted) = (range, false)
        textDelegate?.textViewDidChangeSelection(self)
    }
    public func _returned() {}
    /// In place of what is selected, as if it were typed.
    open func insertText(_ text: String) {
        let units = Array(typed.utf16)
        type(String(decoding: units[..<selected.location] + Array(text.utf16) + units[(selected.location + selected.length)...], as: UTF16.self), caret: selected.location + text.utf16.count)
    }
    open func deleteBackward() {
        let units = Array(typed.utf16)
        var gone = selected
        if gone.length == 0 {
            guard gone.location > 0 else { return }
            let before = String(decoding: units[..<gone.location], as: UTF16.self), last = String(before.last!).utf16.count
            gone = NSRange(location: gone.location - last, length: last)
        }
        type(String(decoding: units[..<gone.location] + units[(gone.location + gone.length)...], as: UTF16.self), caret: gone.location)
    }
    public nonisolated static let textDidBeginEditingNotification = NSNotification.Name("UITextViewTextDidBeginEditingNotification"), textDidEndEditingNotification = NSNotification.Name("UITextViewTextDidEndEditingNotification")
    public nonisolated static let textDidChangeNotification = NSNotification.Name("UITextViewTextDidChangeNotification")
}
@preconcurrency @MainActor public protocol UITextViewDelegate: UIScrollViewDelegate {
    func textViewShouldBeginEditing(_ textView: UITextView) -> Bool
    func textViewShouldEndEditing(_ textView: UITextView) -> Bool
    func textViewDidBeginEditing(_ textView: UITextView)
    func textViewDidEndEditing(_ textView: UITextView)
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool
    func textViewDidChange(_ textView: UITextView)
    func textViewDidChangeSelection(_ textView: UITextView)
}
// All are optional in Objective-C.
extension UITextViewDelegate {
    public func textViewShouldBeginEditing(_ textView: UITextView) -> Bool { true }
    public func textViewShouldEndEditing(_ textView: UITextView) -> Bool { true }
    public func textViewDidBeginEditing(_ textView: UITextView) {}
    public func textViewDidEndEditing(_ textView: UITextView) {}
    public func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool { true }
    public func textViewDidChange(_ textView: UITextView) {}
    public func textViewDidChangeSelection(_ textView: UITextView) {}
}
