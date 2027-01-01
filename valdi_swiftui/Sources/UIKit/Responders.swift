import CoreGraphics
@_exported import struct FoundationAdditions.Selector
import FoundationAdditions
import HostServices

/// What can hear the keyboard and what happens.
@preconcurrency @MainActor open class UIResponder: NSObject {
    nonisolated public override init() {}
    /// Who is asked after this one.
    open var next: UIResponder? { nil }

    /// The one of the app's own that has the keyboard. A field of SwiftUI's has it as well, and is none of these.
    fileprivate static weak var first: UIResponder?
    open var isFirstResponder: Bool { Self.first === self }
    open var canBecomeFirstResponder: Bool { false }
    open var canResignFirstResponder: Bool { true }
    @discardableResult open func becomeFirstResponder() -> Bool {
        guard !isFirstResponder else { return true }
        guard canBecomeFirstResponder, Self.first?.resignFirstResponder() ?? true else { return false }
        Self.first = self
        return true
    }
    @discardableResult open func resignFirstResponder() -> Bool {
        guard isFirstResponder else { return true }
        guard canResignFirstResponder else { return false }
        Self.first = nil
        return true
    }
}
/// A field that the app knows nothing of: that of a SwiftUI view.
private final class FieldOfOthers: UIResponder {
    override func resignFirstResponder() -> Bool {
        UIWindow._endEditing()
        return true
    }
}
/// What happened that a control tells of. A page's events are not handed on, so an app is never given one.
@preconcurrency @MainActor open class UIEvent: NSObject {
    override init() {}
}

extension UIApplication {
    /// Calls a method of `target`, or of whoever has the keyboard, or of those after it. An app that sends `resignFirstResponder` to nobody ends the typing.
    @discardableResult open func sendAction(_ action: Selector, to target: Any?, from sender: Any?, for event: UIEvent?) -> Bool {
        if let target { return action._call(target, [sender]) }
        var asked: UIResponder? = UIResponder.first ?? FieldOfOthers()
        while let one = asked {
            if action._call(one, [sender]) { return true }
            asked = one.next
        }
        return action._call(self, [sender])
    }
}

// MARK: The keyboard on the screen

extension UIResponder {
    public nonisolated static let keyboardWillShowNotification = NSNotification.Name("UIKeyboardWillShowNotification"), keyboardDidShowNotification = NSNotification.Name("UIKeyboardDidShowNotification")
    public nonisolated static let keyboardWillHideNotification = NSNotification.Name("UIKeyboardWillHideNotification"), keyboardDidHideNotification = NSNotification.Name("UIKeyboardDidHideNotification")
    public nonisolated static let keyboardWillChangeFrameNotification = NSNotification.Name("UIKeyboardWillChangeFrameNotification")
    public nonisolated static let keyboardDidChangeFrameNotification = NSNotification.Name("UIKeyboardDidChangeFrameNotification")
    public nonisolated static let keyboardFrameBeginUserInfoKey = "UIKeyboardFrameBeginUserInfoKey", keyboardFrameEndUserInfoKey = "UIKeyboardFrameEndUserInfoKey"
    public nonisolated static let keyboardAnimationDurationUserInfoKey = "UIKeyboardAnimationDurationUserInfoKey", keyboardAnimationCurveUserInfoKey = "UIKeyboardAnimationCurveUserInfoKey"
    public nonisolated static let keyboardIsLocalUserInfoKey = "UIKeyboardIsLocalUserInfoKey"
}
/// Says what the keyboard on the screen covers. A browser tells it once it is there, so what will be and what is come together.
@MainActor final class KeyboardTeller {
    private var call: HostCall?, height = CGFloat.zero
    func listen() {
        struct Said: Decodable { let height: Double }
        call = call ?? HostServices.call("keyboard.changes", heard: { [weak self] event in
            if case .came(let answer) = event, let said = try? answer.read(Said.self) { self?.become(CGFloat(said.height)) }
        })
    }
    private func become(_ new: CGFloat) {
        guard new != height else { return }
        let screen = UIScreen.main.bounds
        // One that is away is below the screen.
        func place(_ height: CGFloat) -> NSValue { NSValue(cgRect: CGRect(x: 0, y: screen.maxY - height, width: screen.width, height: height > 0 ? height : max(new, self.height))) }
        let said: [AnyHashable: Any] = [UIResponder.keyboardFrameBeginUserInfoKey: place(height), UIResponder.keyboardFrameEndUserInfoKey: place(new),
                                        UIResponder.keyboardAnimationDurationUserInfoKey: NSNumber(value: 0.25), UIResponder.keyboardAnimationCurveUserInfoKey: NSNumber(value: 7), UIResponder.keyboardIsLocalUserInfoKey: NSNumber(value: true)]
        let (isComing, isGoing) = (height == 0, new == 0)
        height = new
        func post(_ name: NSNotification.Name) { NotificationCenter.default.post(name: name, object: nil, userInfo: said) }
        post(UIResponder.keyboardWillChangeFrameNotification)
        if isComing { post(UIResponder.keyboardWillShowNotification) }
        if isGoing { post(UIResponder.keyboardWillHideNotification) }
        post(UIResponder.keyboardDidChangeFrameNotification)
        if isComing { post(UIResponder.keyboardDidShowNotification) }
        if isGoing { post(UIResponder.keyboardDidHideNotification) }
    }
}

#if !canImport(Darwin)
/// What an Objective-C collection or a notification holds these as.
extension NSValue {
    public convenience init(cgRect rect: CGRect) { self.init(rect: rect) }
    public convenience init(cgPoint point: CGPoint) { self.init(point: point) }
    public convenience init(cgSize size: CGSize) { self.init(size: size) }
    public var cgRectValue: CGRect { rectValue }
    public var cgPointValue: CGPoint { pointValue }
    public var cgSizeValue: CGSize { sizeValue }
}
#endif
