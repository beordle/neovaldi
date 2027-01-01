import CoreGraphics

/// A line that the user types in.
open class UITextField: UIControl, _TypingOwner {
    public enum BorderStyle: Int, Sendable { case none = 0, line, bezel, roundedRect }
    public override init(frame: CGRect) { super.init(frame: frame) }
    open weak var delegate: (any UITextFieldDelegate)?
    private var typed = ""
    /// Set by the app, it tells neither the delegate nor the targets.
    open var text: String? {
        get { typed }
        set {
            guard typed != newValue ?? "" else { return }
            (typed, selected) = (newValue ?? "", nil)
            _changed()
        }
    }
    open var hasText: Bool { !typed.isEmpty }
    open var placeholder: String? { didSet { _changed() } }
    open var font: UIFont? = .systemFont(ofSize: 17) { didSet { _changed() } }
    open var textColor: UIColor? = .label { didSet { _changed() } }
    open var textAlignment = NSTextAlignment.natural { didSet { _changed() } }
    open var borderStyle = BorderStyle.none { didSet { _changed() } }
    open var clearsOnBeginEditing = false
    open var keyboardType = UIKeyboardType.default { didSet { _changed() } }
    open var returnKeyType = UIReturnKeyType.default { didSet { _changed() } }
    open var textContentType: UITextContentType! { didSet { _changed() } }
    open var autocapitalizationType = UITextAutocapitalizationType.sentences { didSet { _changed() } }
    open var autocorrectionType = UITextAutocorrectionType.default { didSet { _changed() } }
    open var isSecureTextEntry = false { didSet { _changed() } }

    private var selected: NSRange?
    public var _typing: _Typing {
        _Typing(kind: isSecureTextEntry ? .secret : .line, text: typed, placeholder: placeholder ?? "", font: font ?? .systemFont(ofSize: 17), color: textColor ?? .label, tint: tintColor, alignment: textAlignment, isEnabled: isEnabled,
                keyboard: keyboardType, content: textContentType, capitals: autocapitalizationType, corrects: autocorrectionType != .no, returns: returnKeyType, isFocused: isFirstResponder, hasBorder: borderStyle != .none, owner: self)
    }
    /// How far the text stands from the border.
    private var inset: CGSize { borderStyle == .none ? .zero : CGSize(width: 7, height: 6) }
    open func textRect(forBounds bounds: CGRect) -> CGRect { bounds.insetBy(dx: inset.width, dy: 0) }
    open func editingRect(forBounds bounds: CGRect) -> CGRect { textRect(forBounds: bounds) }
    open override func _contents() -> (contents: _ViewContents, place: CGRect)? { (.typing(_typing), editingRect(forBounds: bounds)) }
    open override var intrinsicContentSize: CGSize {
        var typing = _typing
        // As wide as what is in it, or would be.
        if !typed.isEmpty { typing.placeholder = typed }
        guard let size = UIDisplay._measure(self, .typing(typing), nil, nil)?.size else { return super.intrinsicContentSize }
        return CGSize(width: size.width + inset.width * 2, height: max(size.height + inset.height * 2, borderStyle == .none ? 0 : 34))
    }
    open override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    // MARK: Typing

    open private(set) var isEditing = false
    open override var canBecomeFirstResponder: Bool { isEnabled }
    @discardableResult open override func becomeFirstResponder() -> Bool {
        if isFirstResponder { return true }
        guard delegate?.textFieldShouldBeginEditing(self) ?? true, super.becomeFirstResponder() else { return false }
        if clearsOnBeginEditing { text = "" }
        isEditing = true
        _changed()
        delegate?.textFieldDidBeginEditing(self)
        sendActions(for: .editingDidBegin)
        return true
    }
    @discardableResult open override func resignFirstResponder() -> Bool {
        guard isFirstResponder else { return true }
        guard delegate?.textFieldShouldEndEditing(self) ?? true, super.resignFirstResponder() else { return false }
        isEditing = false
        _changed()
        delegate?.textFieldDidEndEditing(self, reason: .committed)
        sendActions(for: .editingDidEnd)
        return true
    }
    public func _focused(_ isFocused: Bool) { if isFocused { becomeFirstResponder() } else { resignFirstResponder() } }
    public func _typed(_ text: String) {
        guard text != typed else { return }
        let change = replacement(from: typed, to: text)
        // The app may put in something else itself, and refuse this.
        guard delegate?.textField(self, shouldChangeCharactersIn: change.range, replacementString: change.text) ?? true else { return _changed() }
        typed = text
        _changed()
        sendActions(for: .editingChanged)
    }
    public func _selected(_ range: NSRange) {
        guard range != selected else { return }
        selected = range
        delegate?.textFieldDidChangeSelection(self)
    }
    public func _returned() {
        guard delegate?.textFieldShouldReturn(self) ?? true else { return }
        sendActions(for: [.editingDidEndOnExit, .primaryActionTriggered])
        // On a device it stays unless somebody hears of the end.
        if !allControlEvents.isDisjoint(with: [.editingDidEndOnExit, .primaryActionTriggered]) { resignFirstResponder() }
    }
    open func insertText(_ text: String) {
        let units = Array(typed.utf16), at = selected ?? NSRange(location: units.count, length: 0)
        _typed(String(decoding: units[..<at.location] + Array(text.utf16) + units[(at.location + at.length)...], as: UTF16.self))
    }
    open func deleteBackward() { if !typed.isEmpty { _typed(String(typed.dropLast())) } }
    public nonisolated static let textDidBeginEditingNotification = NSNotification.Name("UITextFieldTextDidBeginEditingNotification"), textDidEndEditingNotification = NSNotification.Name("UITextFieldTextDidEndEditingNotification")
    public nonisolated static let textDidChangeNotification = NSNotification.Name("UITextFieldTextDidChangeNotification")
    open override func sendActions(for controlEvents: UIControl.Event) {
        super.sendActions(for: controlEvents)
        for (event, name) in [(Event.editingDidBegin, Self.textDidBeginEditingNotification), (.editingChanged, Self.textDidChangeNotification), (.editingDidEnd, Self.textDidEndEditingNotification)] where controlEvents.contains(event) {
            NotificationCenter.default.post(name: name, object: self)
        }
    }
}
@preconcurrency @MainActor public protocol UITextFieldDelegate: NSObjectProtocol {
    func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool
    func textFieldDidBeginEditing(_ textField: UITextField)
    func textFieldShouldEndEditing(_ textField: UITextField) -> Bool
    func textFieldDidEndEditing(_ textField: UITextField)
    func textFieldDidEndEditing(_ textField: UITextField, reason: UITextField.DidEndEditingReason)
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool
    func textFieldDidChangeSelection(_ textField: UITextField)
    func textFieldShouldReturn(_ textField: UITextField) -> Bool
}
extension UITextField { public enum DidEndEditingReason: Int, Sendable { case committed = 0 } }
// All are optional in Objective-C.
extension UITextFieldDelegate {
    public func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool { true }
    public func textFieldDidBeginEditing(_ textField: UITextField) {}
    public func textFieldShouldEndEditing(_ textField: UITextField) -> Bool { true }
    public func textFieldDidEndEditing(_ textField: UITextField) {}
    /// One that says this is asked instead of the one without a reason.
    public func textFieldDidEndEditing(_ textField: UITextField, reason: UITextField.DidEndEditingReason) { textFieldDidEndEditing(textField) }
    public func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool { true }
    public func textFieldDidChangeSelection(_ textField: UITextField) {}
    public func textFieldShouldReturn(_ textField: UITextField) -> Bool { true }
}
