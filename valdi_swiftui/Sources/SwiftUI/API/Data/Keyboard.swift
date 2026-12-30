import Foundation

// MARK: Keys

/// A key by the character that it types, or that stands for it.
public struct KeyEquivalent: Hashable, Sendable, ExpressibleByExtendedGraphemeClusterLiteral {
    public var character: Character
    public init(_ character: Character) { self.character = character }
    public init(extendedGraphemeClusterLiteral: Character) { self.init(extendedGraphemeClusterLiteral) }
    public static let upArrow = KeyEquivalent("\u{F700}"), downArrow = KeyEquivalent("\u{F701}"), leftArrow = KeyEquivalent("\u{F702}"), rightArrow = KeyEquivalent("\u{F703}")
    public static let escape = KeyEquivalent("\u{1B}"), delete = KeyEquivalent("\u{8}"), deleteForward = KeyEquivalent("\u{F728}")
    public static let home = KeyEquivalent("\u{F729}"), end = KeyEquivalent("\u{F72B}"), pageUp = KeyEquivalent("\u{F72C}"), pageDown = KeyEquivalent("\u{F72D}")
    public static let clear = KeyEquivalent("\u{F739}"), tab = KeyEquivalent("\t"), space = KeyEquivalent(" "), `return` = KeyEquivalent("\r")

    /// What a browser calls those that do not type what they are called.
    fileprivate static let names: [(KeyEquivalent, String)] = [
        (.upArrow, "ArrowUp"), (.downArrow, "ArrowDown"), (.leftArrow, "ArrowLeft"), (.rightArrow, "ArrowRight"), (.escape, "Escape"), (.delete, "Backspace"), (.deleteForward, "Delete"),
        (.home, "Home"), (.end, "End"), (.pageUp, "PageUp"), (.pageDown, "PageDown"), (.clear, "Clear"), (.tab, "Tab"), (.space, "Space"), (.return, "Enter"),
    ]
    /// Nil for a key that types nothing and has no name here, such as Shift.
    init?(name: String) {
        if let known = Self.names.first(where: { $0.1 == name }) { self = known.0 } else if name.count == 1 { self.init(name.first!) } else { return nil }
    }
    var name: String { Self.names.first { $0.0 == self }?.1 ?? String(character) }
    /// The same key, whatever Shift makes of it.
    var plain: KeyEquivalent { character.lowercased().count == 1 ? KeyEquivalent(Character(character.lowercased())) : self }
}

public struct EventModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let capsLock = EventModifiers(rawValue: 1), shift = EventModifiers(rawValue: 2), control = EventModifiers(rawValue: 4), option = EventModifiers(rawValue: 8)
    public static let command = EventModifiers(rawValue: 16), numericPad = EventModifiers(rawValue: 32), all = EventModifiers(rawValue: 63)
}

/// A key of a hardware keyboard, pressed while a view has the focus.
public struct KeyPress: Sendable, CustomDebugStringConvertible {
    public struct Phases: OptionSet, Hashable, Sendable, CustomDebugStringConvertible {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let down = Phases(rawValue: 1), `repeat` = Phases(rawValue: 2), up = Phases(rawValue: 4), all: Phases = [.down, .repeat, .up]
        public var debugDescription: String { "[" + [(Phases.down, "down"), (.repeat, "repeat"), (.up, "up")].filter { contains($0.0) }.map(\.1).joined(separator: ", ") + "]" }
    }
    public enum Result: Hashable, Sendable { case handled, ignored }
    public let phase: Phases
    public let key: KeyEquivalent
    public let characters: String
    public let modifiers: EventModifiers
    public var debugDescription: String { "KeyPress(phase: \(phase), key: \(key.name), characters: \(characters.debugDescription), modifiers: \(modifiers.rawValue))" }
}

private struct KeyPressModifier: PrimitiveModifier {
    nonisolated(unsafe) let action: (KeyPress) -> KeyPress.Result
    nonisolated init(_ action: @escaping (KeyPress) -> KeyPress.Result) { self.action = action }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { KeyPressItem(self, inner, node) }
}
@MainActor private final class KeyPressItem: ModifierItem<KeyPressModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        wrap(frame, proposal, &pass, [:])
        if node.environment.isEnabled { pass.elements[pass.elements.count - 1].hearsKey = modifier.action }
    }
}
extension View {
    /// Told of the keys that are pressed while the view, or one in it, has the focus: before anything else hears them, those farther in first.
    nonisolated public func onKeyPress(phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        modifier(KeyPressModifier { phases.contains($0.phase) ? action($0) : .ignored })
    }
    nonisolated public func onKeyPress(_ key: KeyEquivalent, action: @escaping () -> KeyPress.Result) -> some View { onKeyPress(key, phases: [.down, .repeat]) { _ in action() } }
    nonisolated public func onKeyPress(_ key: KeyEquivalent, phases: KeyPress.Phases, action: @escaping (KeyPress) -> KeyPress.Result) -> some View { onKeyPress(keys: [key], phases: phases, action: action) }
    nonisolated public func onKeyPress(keys: Set<KeyEquivalent>, phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        onKeyPress(phases: phases) { keys.contains($0.key) ? action($0) : .ignored }
    }
    /// Told of the keys that type some of these characters.
    nonisolated public func onKeyPress(characters: CharacterSet, phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        onKeyPress(phases: phases) { $0.characters.unicodeScalars.contains(where: characters.contains) ? action($0) : .ignored }
    }
}

// MARK: Focus of the keys

private enum IsFocusedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Whether the nearest view around that takes the focus for the keys has it.
    public internal(set) var isFocused: Bool { get { self[IsFocusedKey.self] } set { self[IsFocusedKey.self] = newValue } }
}
/// A view that takes the focus to hear the keys, though it is no control.
private struct FocusableModifier: ViewModifier {
    let isFocusable: Bool
    @State private var isFocused = false
    @Environment(\.focus) private var link
    nonisolated init(isFocusable: Bool) { self.isFocusable = isFocusable }
    func body(content: Content) -> some View {
        content.environment(\.isFocused, isFocused).environment(\.focus, isFocusable ? nil : link)
            .modifier(FocusTarget(link: isFocusable ? FocusLink(isFocused: link?.isFocused ?? false) { focused in
                isFocused = focused
                link?.report(focused)
            } : nil))
    }
}
private struct FocusTarget: PrimitiveModifier {
    let link: FocusLink?
    nonisolated init(link: FocusLink?) { self.link = link }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { FocusTargetItem(self, inner, node) }
}
@MainActor private final class FocusTargetItem: ModifierItem<FocusTarget> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        wrap(frame, proposal, &pass, [:])
        guard let link = modifier.link, node.environment.isEnabled else { return }
        var details = SpokenDetails()
        details.isKeyTarget = true
        details.focus = [FocusLink(isFocused: link.isFocused) { [weak node] focused in
            if let node, focused || node.graph.focusedContents.focused === node { node.graph.focusedContents.focused = focused ? node : nil }
            link.report(focused)
        }]
        pass.elements[pass.elements.count - 1].describe([:], details)
    }
}
extension View {
    /// Whether the keys can be taken to the view, though it is no control.
    nonisolated public func focusable(_ isFocusable: Bool = true) -> some View { modifier(FocusableModifier(isFocusable: isFocusable)) }
}

// MARK: Shortcuts

/// The keys that press a control, wherever in the window the focus is.
public struct KeyboardShortcut: Hashable, Sendable {
    /// What becomes of it where the lines run from right to left.
    public struct Localization: Hashable, Sendable {
        private let number: Int
        /// A key that points to one side is taken for that which points to the other.
        public static let automatic = Localization(number: 0)
        public static let withoutMirroring = Localization(number: 1), custom = Localization(number: 2)
    }
    public var key: KeyEquivalent
    public var modifiers: EventModifiers
    public var localization: Localization
    public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command) { self.init(key, modifiers: modifiers, localization: .automatic) }
    public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command, localization: Localization) { (self.key, self.modifiers, self.localization) = (key, modifiers, localization) }
    public static let defaultAction = KeyboardShortcut(.return, modifiers: []), cancelAction = KeyboardShortcut(.escape, modifiers: [])

    private static let pairs: [KeyEquivalent: KeyEquivalent] = [.leftArrow: .rightArrow, .rightArrow: .leftArrow, "[": "]", "]": "[", "{": "}", "}": "{", "(": ")", ")": "(", "<": ">", ">": "<"]
    func shown(in environment: EnvironmentValues) -> KeyboardShortcut {
        guard localization == .automatic, environment.layoutDirection == .rightToLeft, let other = Self.pairs[key] else { return self }
        return KeyboardShortcut(other, modifiers: modifiers, localization: localization)
    }
    func isPressed(_ press: KeyPress) -> Bool {
        guard key.plain == press.key.plain else { return false }
        let held = press.modifiers.subtracting([.capsLock, .numericPad]), wanted = modifiers.subtracting([.capsLock, .numericPad])
        // Some characters are only there with Shift, on some keyboards.
        return held == wanted || !key.character.isLetter && KeyEquivalent(name: key.name) == key && held == wanted.union(.shift) && key.name.count == 1 && key != .space
    }
    /// As a screen reader is told of it.
    var ariaName: String {
        [(EventModifiers.control, "Control"), (.option, "Alt"), (.shift, "Shift"), (.command, "Meta")].filter { modifiers.contains($0.0) }.map(\.1).joined(separator: "+") + (modifiers.isDisjoint(with: [.control, .option, .shift, .command]) ? "" : "+")
            + (key.name.count == 1 ? key.name.uppercased() : key.name)
    }
}
private enum ShortcutKey: EnvironmentKey { static let defaultValue: KeyboardShortcut? = nil }
extension EnvironmentValues { public internal(set) var keyboardShortcut: KeyboardShortcut? { get { self[ShortcutKey.self] } set { self[ShortcutKey.self] = newValue } } }
extension View {
    nonisolated public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command) -> some View { keyboardShortcut(KeyboardShortcut(key, modifiers: modifiers)) }
    nonisolated public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command, localization: KeyboardShortcut.Localization) -> some View {
        keyboardShortcut(KeyboardShortcut(key, modifiers: modifiers, localization: localization))
    }
    nonisolated public func keyboardShortcut(_ shortcut: KeyboardShortcut) -> some View { environment(\.keyboardShortcut, shortcut) }
    /// With nil, a control around which there is a shortcut has none.
    nonisolated public func keyboardShortcut(_ shortcut: KeyboardShortcut?) -> some View { environment(\.keyboardShortcut, shortcut) }
}

/// A control that the shortcut around it presses.
struct ShortcutTarget: PrimitiveModifier {
    let press: () -> Void
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ShortcutItem(self, inner, node) }
}
@MainActor private final class ShortcutItem: ModifierItem<ShortcutTarget> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard let shortcut = node.environment.keyboardShortcut, node.environment.isEnabled else { return inner.render(frame, proposal, &pass) }
        wrap(frame, proposal, &pass, [:])
        var details = SpokenDetails()
        details.shortcut = (shortcut.shown(in: node.environment), modifier.press)
        pass.elements[pass.elements.count - 1].describe([:], details)
    }
}
extension Element {
    /// The first control in here, in the order in which it is read, that these keys press.
    func shortcut(for press: KeyPress) -> (() -> Void)? {
        if isBehind { return nil }
        if let shortcut = details.shortcut, shortcut.keys.isPressed(press) { return shortcut.perform }
        return children.lazy.compactMap { $0.shortcut(for: press) }.first
    }
}
