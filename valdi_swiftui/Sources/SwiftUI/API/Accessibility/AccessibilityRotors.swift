import Foundation

/// Places that a screen reader's user goes through one by one, beside the order in which everything is read. On a page they are a list
/// of buttons after the view, under the name of the rotor.
extension AccessibilityAttachmentModifier {
    struct Rotor: Equatable {
        enum Label { case text(Text), system(AccessibilitySystemRotor) }
        let label: Label
        let entries: [_RotorEntry]
        static func == (a: Self, b: Self) -> Bool { false }
        func name(in environment: EnvironmentValues) -> String {
            switch label {
            case .text(let text): text.spoken(in: environment)
            case .system(let rotor): environment.locale.word(rotor.chinese, rotor.english)
            }
        }
    }
}

/// The rotors that every reader knows by its own name.
public struct AccessibilitySystemRotor: Sendable {
    fileprivate let chinese, english: String
    private init(_ chinese: String, _ english: String) { (self.chinese, self.english) = (chinese, english) }
    public static var links: AccessibilitySystemRotor { .init("链接", "Links") }
    public static func links(visited: Bool) -> AccessibilitySystemRotor { visited ? .init("访问过的链接", "Visited Links") : .init("未访问的链接", "Unvisited Links") }
    public static var headings: AccessibilitySystemRotor { .init("标题", "Headings") }
    public static func headings(level: AccessibilityHeadingLevel) -> AccessibilitySystemRotor { level.number.map { .init("\($0) 级标题", "Level \($0) Headings") } ?? headings }
    public static var boldText: AccessibilitySystemRotor { .init("粗体文本", "Bold Text") }
    public static var italicText: AccessibilitySystemRotor { .init("斜体文本", "Italic Text") }
    public static var underlineText: AccessibilitySystemRotor { .init("下划线文本", "Underlined Text") }
    public static var misspelledWords: AccessibilitySystemRotor { .init("拼写错误的字词", "Misspelled Words") }
    public static var images: AccessibilitySystemRotor { .init("图像", "Images") }
    public static var textFields: AccessibilitySystemRotor { .init("文本栏", "Text Fields") }
    public static var tables: AccessibilitySystemRotor { .init("表格", "Tables") }
    public static var lists: AccessibilitySystemRotor { .init("列表", "Lists") }
    public static var landmarks: AccessibilitySystemRotor { .init("地标", "Landmarks") }
}

public struct _RotorEntry {
    let label: Text?
    /// None for a part of the text that the rotor is on.
    let place: SpokenGoal.Place?
    let textRange: Range<String.Index>?
    let prepare: () -> Void
    /// What it says, or the words that it leads to.
    func name(in environment: EnvironmentValues, of text: String) -> String {
        label?.spoken(in: environment) ?? range(in: text).map { String(decoding: Array(text.utf16)[$0], as: UTF16.self) } ?? ""
    }
    /// As a browser counts. An app may have a range from before the text changed.
    func range(in text: String) -> Range<Int>? {
        textRange.map { range in
            let ends = [range.lowerBound, range.upperBound].map { min($0.utf16Offset(in: text), text.utf16.count) }
            return ends[0]..<max(ends[0], ends[1])
        }
    }
}

/// The entries of a rotor, and what an app puts together from them.
@MainActor @preconcurrency public protocol AccessibilityRotorContent {
    associatedtype Body: AccessibilityRotorContent
    @AccessibilityRotorContentBuilder var body: Body { get }
    var _rotorEntries: [_RotorEntry] { get }
}
extension AccessibilityRotorContent { public var _rotorEntries: [_RotorEntry] { PartStorage.installed(self).body._rotorEntries } }
extension AccessibilityRotorContent where Body == Never { public var body: Never { fatalError() } }
extension Never: AccessibilityRotorContent { public var _rotorEntries: [_RotorEntry] { fatalError() } }

public struct AccessibilityRotorEntry<ID: Hashable>: AccessibilityRotorContent {
    public typealias Body = Never
    nonisolated(unsafe) private let entry: _RotorEntry
    public var _rotorEntries: [_RotorEntry] { [entry] }
    private init(_ label: Text?, _ place: SpokenGoal.Place?, _ textRange: Range<String.Index>?, _ prepare: @escaping () -> Void) {
        entry = _RotorEntry(label: label, place: place, textRange: textRange, prepare: prepare)
    }

    /// Leads to the view with this identity, in a scroll view or a `ForEach`. `prepare` runs first: it can have the view made that is meant.
    public init(_ label: Text, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.init(label, .identity(id), textRange, prepare) }
    public init(_ labelKey: LocalizedStringKey, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.init(Text(labelKey), id: id, textRange: textRange, prepare: prepare) }
    @_disfavoredOverload
    public init(_ label: LocalizedStringResource, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.init(Text(label), id: id, textRange: textRange, prepare: prepare) }
    @_disfavoredOverload
    public init<L: StringProtocol>(_ label: L, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.init(Text(label), id: id, textRange: textRange, prepare: prepare) }

    /// Leads to the view that `accessibilityRotorEntry(id:in:)` names so.
    public init(_ label: Text, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.init(label, .name(id, namespace), textRange, prepare) }
    public init(_ labelKey: LocalizedStringKey, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(Text(labelKey), id: id, in: namespace, textRange: textRange, prepare: prepare)
    }
    @_disfavoredOverload
    public init(_ label: LocalizedStringResource, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(Text(label), id: id, in: namespace, textRange: textRange, prepare: prepare)
    }
    @_disfavoredOverload
    public init<L: StringProtocol>(_ label: L, _ id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) {
        self.init(Text(label), id: id, in: namespace, textRange: textRange, prepare: prepare)
    }
}
extension AccessibilityRotorEntry where ID == Never {
    /// Leads to a part of the text that the rotor is on.
    public init(_ label: Text? = nil, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) { self.init(label, nil, textRange, prepare) }
    public init(_ labelKey: LocalizedStringKey, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) { self.init(Text(labelKey), textRange: textRange, prepare: prepare) }
    @_disfavoredOverload
    public init(_ label: LocalizedStringResource, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) { self.init(Text(label), textRange: textRange, prepare: prepare) }
    @_disfavoredOverload
    public init<L: StringProtocol>(_ label: L, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) { self.init(Text(label), textRange: textRange, prepare: prepare) }
}

@resultBuilder public struct AccessibilityRotorContentBuilder {
    public static func buildExpression<Content: AccessibilityRotorContent>(_ content: Content) -> Content { content }
    public static func buildBlock<Content: AccessibilityRotorContent>(_ content: Content) -> some AccessibilityRotorContent { content }
    public static func buildBlock<each Content: AccessibilityRotorContent>(_ content: repeat each Content) -> some AccessibilityRotorContent {
        RotorParts {
            var entries: [_RotorEntry] = [], index = 0
            for part in repeat each content {
                entries += PartStorage.within(index) { part._rotorEntries }
                index += 1
            }
            return entries
        }
    }
    // Those that choose, as Apple's builder for all kinds of content has them.
    public static func buildEither<TrueContent: AccessibilityRotorContent, FalseContent: AccessibilityRotorContent>(first: TrueContent) -> _ConditionalContent<TrueContent, FalseContent> { _ConditionalContent(.yes(first)) }
    public static func buildEither<TrueContent: AccessibilityRotorContent, FalseContent: AccessibilityRotorContent>(second: FalseContent) -> _ConditionalContent<TrueContent, FalseContent> { _ConditionalContent(.no(second)) }
    public static func buildIf<Content: AccessibilityRotorContent>(_ content: Content?) -> some AccessibilityRotorContent { RotorParts { content?._rotorEntries ?? [] } }
}
/// Asked for their entries only at the view's place: what has a body needs the state and the environment of that.
private struct RotorParts: AccessibilityRotorContent {
    typealias Body = Never
    nonisolated(unsafe) let make: @MainActor () -> [_RotorEntry]
    nonisolated init(_ make: @escaping @MainActor () -> [_RotorEntry]) { self.make = make }
    var _rotorEntries: [_RotorEntry] { make() }
}
extension ForEach: AccessibilityRotorContent where Content: AccessibilityRotorContent {
    public typealias Body = Never
    public var _rotorEntries: [_RotorEntry] { data.flatMap { element in PartStorage.within(id(element)) { content(element)._rotorEntries } } }
    nonisolated public init(_ data: Data, @AccessibilityRotorContentBuilder content: @escaping (Data.Element) -> Content) where ID == Data.Element.ID, Data.Element: Identifiable { self.init(data: data, content: content) { $0.id } }
    nonisolated public init(_ data: Data, id: KeyPath<Data.Element, ID>, @AccessibilityRotorContentBuilder content: @escaping (Data.Element) -> Content) { self.init(data: data, content: content) { $0[keyPath: id] } }
    nonisolated public init(_ data: Range<Int>, @AccessibilityRotorContentBuilder content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int { self.init(data: data, content: content) { $0 } }
}
extension _ConditionalContent: AccessibilityRotorContent where TrueContent: AccessibilityRotorContent, FalseContent: AccessibilityRotorContent {
    public typealias Body = Never
    public var _rotorEntries: [_RotorEntry] {
        switch storage {
        case .yes(let content): PartStorage.within(true) { content._rotorEntries }
        case .no(let content): PartStorage.within(false) { content._rotorEntries }
        }
    }
}
extension Group: AccessibilityRotorContent where Content: AccessibilityRotorContent {
    public typealias Body = Never
    public var _rotorEntries: [_RotorEntry] { content._rotorEntries }
    nonisolated public init(@AccessibilityRotorContentBuilder content: () -> Content) { self.init(content: content()) }
}

/// Makes the entries at the view's place, where what they read is known, and again when that changes.
private struct RotorModifier<Entries: AccessibilityRotorContent>: ViewModifier {
    nonisolated(unsafe) let label: AccessibilityAttachmentModifier.Rotor.Label
    nonisolated(unsafe) let entries: () -> Entries
    nonisolated init(label: AccessibilityAttachmentModifier.Rotor.Label, entries: @escaping () -> Entries) { (self.label, self.entries) = (label, entries) }
    func body(content: Content) -> some View { content.modifier(AccessibilityAttachmentModifier(.rotor(.init(label: label, entries: entries()._rotorEntries)))) }
}
extension View {
    nonisolated private func rotor<Content: AccessibilityRotorContent>(_ label: AccessibilityAttachmentModifier.Rotor.Label, _ entries: @escaping () -> Content) -> some View { modifier(RotorModifier(label: label, entries: entries)) }
    nonisolated private func rotor<EntryModel, ID: Hashable>(_ label: AccessibilityAttachmentModifier.Rotor.Label, _ entries: [EntryModel], _ id: KeyPath<EntryModel, ID>, _ entryLabel: KeyPath<EntryModel, String>) -> some View {
        rotor(label) { ForEach(entries, id: id) { AccessibilityRotorEntry($0[keyPath: entryLabel], id: $0[keyPath: id]) } }
    }
    nonisolated private func rotor(_ label: AccessibilityAttachmentModifier.Rotor.Label, _ textRanges: [Range<String.Index>]) -> some View {
        rotor(label) { ForEach(textRanges.indices, id: \.self) { AccessibilityRotorEntry(textRange: textRanges[$0]) } }
    }

    nonisolated public func accessibilityRotor<Content: AccessibilityRotorContent>(_ label: Text, @AccessibilityRotorContentBuilder entries: @escaping () -> Content) -> some View { rotor(.text(label), entries) }
    nonisolated public func accessibilityRotor<Content: AccessibilityRotorContent>(_ labelKey: LocalizedStringKey, @AccessibilityRotorContentBuilder entries: @escaping () -> Content) -> some View { accessibilityRotor(Text(labelKey), entries: entries) }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<Content: AccessibilityRotorContent>(_ label: LocalizedStringResource, @AccessibilityRotorContentBuilder entries: @escaping () -> Content) -> some View { accessibilityRotor(Text(label), entries: entries) }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<L: StringProtocol, Content: AccessibilityRotorContent>(_ label: L, @AccessibilityRotorContentBuilder entries: @escaping () -> Content) -> some View { accessibilityRotor(Text(label), entries: entries) }
    nonisolated public func accessibilityRotor<Content: AccessibilityRotorContent>(_ systemRotor: AccessibilitySystemRotor, @AccessibilityRotorContentBuilder entries: @escaping () -> Content) -> some View { rotor(.system(systemRotor), entries) }

    nonisolated public func accessibilityRotor<EntryModel: Identifiable>(_ rotorLabel: Text, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>) -> some View { rotor(.text(rotorLabel), entries, \.id, entryLabel) }
    nonisolated public func accessibilityRotor<EntryModel: Identifiable>(_ rotorLabelKey: LocalizedStringKey, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>) -> some View { rotor(.text(Text(rotorLabelKey)), entries, \.id, entryLabel) }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<EntryModel: Identifiable>(_ rotorLabelResource: LocalizedStringResource, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>) -> some View { rotor(.text(Text(rotorLabelResource)), entries, \.id, entryLabel) }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<L: StringProtocol, EntryModel: Identifiable>(_ rotorLabel: L, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>) -> some View { rotor(.text(Text(rotorLabel)), entries, \.id, entryLabel) }
    nonisolated public func accessibilityRotor<EntryModel: Identifiable>(_ systemRotor: AccessibilitySystemRotor, entries: [EntryModel], entryLabel: KeyPath<EntryModel, String>) -> some View { rotor(.system(systemRotor), entries, \.id, entryLabel) }

    nonisolated public func accessibilityRotor<EntryModel, ID: Hashable>(_ rotorLabel: Text, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View { rotor(.text(rotorLabel), entries, entryID, entryLabel) }
    nonisolated public func accessibilityRotor<EntryModel, ID: Hashable>(_ rotorLabelKey: LocalizedStringKey, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View {
        rotor(.text(Text(rotorLabelKey)), entries, entryID, entryLabel)
    }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<EntryModel, ID: Hashable>(_ rotorLabelResource: LocalizedStringResource, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View {
        rotor(.text(Text(rotorLabelResource)), entries, entryID, entryLabel)
    }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<L: StringProtocol, EntryModel, ID: Hashable>(_ rotorLabel: L, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View {
        rotor(.text(Text(rotorLabel)), entries, entryID, entryLabel)
    }
    nonisolated public func accessibilityRotor<EntryModel, ID: Hashable>(_ systemRotor: AccessibilitySystemRotor, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View {
        rotor(.system(systemRotor), entries, entryID, entryLabel)
    }

    /// Leads to parts of the text that is in the view.
    nonisolated public func accessibilityRotor(_ label: Text, textRanges: [Range<String.Index>]) -> some View { rotor(.text(label), textRanges) }
    nonisolated public func accessibilityRotor(_ labelKey: LocalizedStringKey, textRanges: [Range<String.Index>]) -> some View { rotor(.text(Text(labelKey)), textRanges) }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor(_ label: LocalizedStringResource, textRanges: [Range<String.Index>]) -> some View { rotor(.text(Text(label)), textRanges) }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<L: StringProtocol>(_ label: L, textRanges: [Range<String.Index>]) -> some View { rotor(.text(Text(label)), textRanges) }
    nonisolated public func accessibilityRotor(_ systemRotor: AccessibilitySystemRotor, textRanges: [Range<String.Index>]) -> some View { rotor(.system(systemRotor), textRanges) }

    /// Entries of rotors lead here by this name.
    nonisolated public func accessibilityRotorEntry<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View { saying(.goal(.name(id, namespace))) }

    // MARK: Views that belong together

    /// The label of a pair is the name of its content.
    nonisolated public func accessibilityLabeledPair<ID: Hashable>(role: AccessibilityLabeledPairRole, id: ID, in namespace: Namespace.ID) -> some View { saying(.belongs(role == .label ? .label : .content, .name(id, namespace))) }
    /// From each of the views of a group, a screen reader goes on to the next, wherever that is.
    nonisolated public func accessibilityLinkedGroup<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View { saying(.belongs(.group, .name(id, namespace))) }
    /// Where a screen reader is to begin in this view. A page has it go there once it knows of one, unless it was taken somewhere else.
    nonisolated public func accessibilityDefaultFocus<Value: Hashable>(_ binding: AccessibilityFocusState<Value>.Binding, _ value: Value) -> some View { modifier(DefaultAccessibilityFocus(binding: binding, value: value)) }
}
@frozen public enum AccessibilityLabeledPairRole: Hashable, Sendable { case label, content }

private struct DefaultAccessibilityFocus<Value: Hashable>: ViewModifier {
    nonisolated(unsafe) let binding: AccessibilityFocusState<Value>.Binding
    nonisolated(unsafe) let value: Value
    @Environment(\.accessibilityEnabled) private var isAssisted
    nonisolated init(binding: AccessibilityFocusState<Value>.Binding, value: Value) { (self.binding, self.value) = (binding, value) }
    func body(content: Content) -> some View {
        content.onAppear { if isAssisted { begin() } }.onChange(of: isAssisted) { if isAssisted { begin() } }
    }
    private func begin() { if binding.wrappedValue == binding.value.none { binding.wrappedValue = value } }
}
