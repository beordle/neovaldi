import CoreGraphics

public enum UIReturnKeyType: Int, Sendable { case `default` = 0, go, google, join, next, route, search, send, yahoo, done, emergencyCall, `continue` }
public enum UITextAutocorrectionType: Int, Sendable { case `default` = 0, no, yes }

/// What is typed in, as SwiftUI shows it. Only what is the same is equal, so that it is laid out again when anything changes.
public struct _Typing: Equatable {
    public enum Kind: Equatable, Sendable { case line, secret, page }
    public var kind: Kind, text: String
    public var placeholder = "", font: UIFont, color: UIColor, tint: UIColor, alignment = NSTextAlignment.natural, isEnabled = true
    public var keyboard = UIKeyboardType.default, content: UITextContentType?, capitals = UITextAutocapitalizationType.sentences, corrects = true, returns = UIReturnKeyType.default
    /// What is selected, in UTF-16 units; nil if only the user says so.
    public var selection: NSRange?
    /// Whether it is to have the keyboard.
    public var isFocused = false
    /// What it fits in, on a line of its own.
    public var hasBorder = false
    public weak var owner: (any _TypingOwner)?
    public static func == (a: Self, b: Self) -> Bool {
        (a.kind, a.text, a.placeholder, a.font, a.color, a.tint) == (b.kind, b.text, b.placeholder, b.font, b.color, b.tint) && (a.alignment, a.isEnabled, a.keyboard, a.content, a.capitals, a.corrects) == (b.alignment, b.isEnabled, b.keyboard, b.content, b.capitals, b.corrects)
            && (a.returns, a.selection, a.isFocused, a.hasBorder) == (b.returns, b.selection, b.isFocused, b.hasBorder) && a.owner === b.owner
    }
}
/// What is told of what the user types.
@MainActor public protocol _TypingOwner: AnyObject {
    /// The whole text, which may be refused.
    func _typed(_ text: String)
    func _selected(_ range: NSRange)
    func _focused(_ isFocused: Bool)
    func _returned()
}
/// What became of a text: which part of the old one, in UTF-16 units, has another in its place.
func replacement(from old: String, to new: String) -> (range: NSRange, text: String) {
    let (old, new) = (Array(old.utf16), Array(new.utf16))
    var start = 0, end = 0
    while start < min(old.count, new.count), old[start] == new[start] { start += 1 }
    while end < min(old.count, new.count) - start, old[old.count - 1 - end] == new[new.count - 1 - end] { end += 1 }
    // Both halves of a letter that takes two.
    if start > 0, UTF16.isLeadSurrogate(new.indices.contains(start - 1) ? new[start - 1] : 0) { start -= 1 }
    if end > 0, UTF16.isTrailSurrogate(new[new.count - end]) { end -= 1 }
    return (NSRange(location: start, length: old.count - start - end), String(decoding: new[start..<new.count - end], as: UTF16.self))
}
