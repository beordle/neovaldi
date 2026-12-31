import Foundation

// MARK: Priorities

/// Which items leave a bar first that has no room for all of them.
public struct ToolbarItemVisibilityPriority: Comparable, Hashable, Sendable {
    /// Those that the system knows are ten apart.
    private let level: Double
    private init(level: Double) { self.level = level }
    public static let low = ToolbarItemVisibilityPriority(level: -10), automatic = ToolbarItemVisibilityPriority(level: 0), high = ToolbarItemVisibilityPriority(level: 10)
    /// Halfway to the next one that the system knows, so that it never gets past that.
    public init(higherThan other: ToolbarItemVisibilityPriority) { level = other.level + ((other.level / 10).rounded(.down) * 10 + 10 - other.level) / 2 }
    public init(lowerThan other: ToolbarItemVisibilityPriority) { level = other.level + ((other.level / 10).rounded(.up) * 10 - 10 - other.level) / 2 }
    public static func < (lhs: ToolbarItemVisibilityPriority, rhs: ToolbarItemVisibilityPriority) -> Bool { lhs.level < rhs.level }
}

// MARK: The menu at the end

/// What always stands in the menu at the end of the bar.
nonisolated public struct ToolbarOverflowMenu<Content: View>: ToolbarContent, CustomizableToolbarContent {
    nonisolated(unsafe) let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public typealias Body = Never
    @MainActor public var _entries: [_ToolbarEntry] { [_ToolbarEntry(placement: .secondaryAction, view: content, isAlwaysInMenu: true)] }
}
extension View {
    nonisolated public func toolbarOverflowMenu<C: View>(@ViewBuilder content: () -> C) -> some View { modifier(BarModifier(entries: [_ToolbarEntry(placement: .secondaryAction, view: content(), isAlwaysInMenu: true)])) }
}
/// A row of that menu, or of the editor of the bar.
struct OverflowRow: Identifiable {
    let id: AnyHashable
    let view: AnyView
}
extension View {
    /// As it is where the owner stands, though it is shown elsewhere: with what is said around it there, and with what that other place says since `start`.
    func carried(from owner: EnvironmentValues, since start: EnvironmentValues) -> some View {
        modifier(EnvironmentModifier(value: (owner, start)) { values, carried in
            var all = carried.0
            all.take(values, since: carried.1)
            values = all
        })
    }
}
struct OverflowMenu: View {
    let rows: [OverflowRow]
    let editors: [ToolbarEditor]
    @State private var edited: Edited?
    @Environment(\.locale) private var locale
    private struct Edited: Identifiable { let id: String }
    var body: some View {
        let isChinese = locale.identifier.hasPrefix("zh")
        Menu {
            ForEach(rows) { $0.view }
            ForEach(editors) { editor in Section { Button(isChinese ? "自定工具栏…" : "Customize Toolbar…", systemImage: "slider.horizontal.3") { edited = Edited(id: editor.id) } } }
        } label: { Label(isChinese ? "更多" : "More", systemImage: "ellipsis") }
        .sheet(item: $edited) { edited in if let editor = editors.first(where: { $0.id == edited.id }) { ToolbarEditorPage(editor: editor) } }
    }
}

// MARK: What the user arranges

public struct ToolbarCustomizationBehavior: Sendable {
    let canMove, canHide: Bool
    public static var `default`: ToolbarCustomizationBehavior { .init(canMove: true, canHide: true) }
    /// It can be moved, but not taken out.
    public static var reorderable: ToolbarCustomizationBehavior { .init(canMove: true, canHide: false) }
    public static var disabled: ToolbarCustomizationBehavior { .init(canMove: false, canHide: false) }
}
public struct ToolbarCustomizationOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// Taken out of the bar, it stands in the menu at its end.
    public static var alwaysAvailable: ToolbarCustomizationOptions { .init(rawValue: 1) }
}
/// What is known of an item with a name.
struct ToolbarCustom {
    let id: String
    var behavior = ToolbarCustomizationBehavior.default
    var isHiddenAtFirst = false, isAlwaysAvailable = false
    /// The toolbar that it is arranged in, and whether the user has it there.
    var toolbar: Arranged?
    struct Arranged {
        let id: String
        let isShown: Bool
        let changes: ToolbarChanges
        let change: (ToolbarChanges) -> Void
    }
    func isShown(_ changes: ToolbarChanges) -> Bool { !behavior.canHide || changes.isShown[id] ?? !isHiddenAtFirst }
}
/// What the user has changed in a toolbar.
struct ToolbarChanges: Codable, Equatable {
    var order: [String] = []
    var isShown: [String: Bool] = [:]
}

@MainActor @preconcurrency public protocol CustomizableToolbarContent: ToolbarContent where Body: CustomizableToolbarContent {}
extension Never: CustomizableToolbarContent {}
extension ToolbarItem: CustomizableToolbarContent where ID == String {}
extension ToolbarItem: Identifiable where ID: Hashable {
    nonisolated public var id: ID { entry.custom?.id as! ID }
}
extension ToolbarSpacer: CustomizableToolbarContent {}
extension ToolbarTitleMenu: CustomizableToolbarContent {}
extension ForEach: CustomizableToolbarContent where Content: CustomizableToolbarContent {}
extension Optional: CustomizableToolbarContent where Wrapped: CustomizableToolbarContent {}
extension _ConditionalContent: CustomizableToolbarContent where TrueContent: CustomizableToolbarContent, FalseContent: CustomizableToolbarContent {}
extension Group: CustomizableToolbarContent where Content: CustomizableToolbarContent {}
public struct _CustomizableToolbarContents: CustomizableToolbarContent {
    nonisolated(unsafe) let make: @MainActor () -> [_ToolbarEntry]
    public typealias Body = Never
    public var _entries: [_ToolbarEntry] { make() }
}
extension CustomizableToolbarContent {
    nonisolated private func with(_ change: @escaping (inout _ToolbarEntry) -> Void) -> _CustomizableToolbarContents {
        let content = UncheckedBox((self, change))
        return _CustomizableToolbarContents { content.value.0._entries.map { var entry = $0; content.value.1(&entry); return entry } }
    }
    nonisolated public func customizationBehavior(_ behavior: ToolbarCustomizationBehavior) -> some CustomizableToolbarContent { with { $0.custom?.behavior = behavior } }
    public func defaultCustomization(_ defaultVisibility: Visibility = .automatic, options: ToolbarCustomizationOptions = []) -> some CustomizableToolbarContent {
        with {
            $0.custom?.isHiddenAtFirst = defaultVisibility == .hidden
            $0.custom?.isAlwaysAvailable = options.contains(.alwaysAvailable)
        }
    }
    @available(*, deprecated, message: "Please provide either a visibility or customization options")
    public func defaultCustomization() -> some CustomizableToolbarContent { defaultCustomization(.automatic, options: []) }
    nonisolated public func sharedBackgroundVisibility(_ visibility: Visibility) -> some CustomizableToolbarContent { with { $0.hasPane = visibility != .hidden } }
    nonisolated public func hidden(_ hidden: Bool = true) -> some CustomizableToolbarContent {
        let content = UncheckedBox(self)
        return _CustomizableToolbarContents { hidden ? [] : content.value._entries }
    }
    @MainActor @preconcurrency public func visibilityPriority(_ priority: ToolbarItemVisibilityPriority) -> some CustomizableToolbarContent { with { $0.priority = priority } }
    nonisolated public func contentMarginsRemoved(_ removed: Bool = true) -> some CustomizableToolbarContent { with { $0.hasMargins = !removed } }
}
extension ToolbarContentBuilder {
    @_disfavoredOverload
    public static func buildBlock<each Content: CustomizableToolbarContent>(_ content: repeat each Content) -> _CustomizableToolbarContents {
        _CustomizableToolbarContents {
            var entries: [_ToolbarEntry] = [], index = 0
            for part in repeat each content {
                entries += PartStorage.within(index) { part._entries }.under(index)
                index += 1
            }
            return entries
        }
    }
    public static func buildLimitedAvailability(_ content: some CustomizableToolbarContent) -> _CustomizableToolbarContents { _CustomizableToolbarContents { content._entries } }
}
extension View {
    /// A toolbar that the user arranges: its secondary actions, where they stand in the bar.
    public func toolbar<Content: CustomizableToolbarContent>(id: String, @ToolbarContentBuilder content: () -> Content) -> some View { modifier(ArrangedToolbar(id: id, contents: content())) }
}
private struct ArrangedToolbar<Contents: CustomizableToolbarContent>: ViewModifier {
    let id: String
    let contents: Contents
    @AppStorage private var changes: ToolbarChanges
    init(id: String, contents: Contents) {
        (self.id, self.contents) = (id, contents)
        _changes = AppStorage(coded: "toolbar " + id, nil, ToolbarChanges())
    }
    func body(content: Content) -> some View {
        let known = changes, change = { [binding = $changes] in binding.wrappedValue = $0 }
        let entries = contents._entries.map { entry in
            var entry = entry
            guard entry.placement.side == .overflow, !entry.isAlwaysInMenu, let custom = entry.custom else { return entry }
            entry.custom!.toolbar = ToolbarCustom.Arranged(id: id, isShown: custom.isShown(known), changes: known, change: change)
            return entry
        }
        // Those that stay come before the others that the user arranges, wherever the code has them.
        let mine = entries.filter { $0.custom?.toolbar != nil }, moves = { (entry: _ToolbarEntry) in entry.custom!.behavior.canMove }
        var placed = (mine.filter { !moves($0) } + arranged(mine.filter(moves), by: known.order) { $0.custom?.id })[...]
        return content.modifier(BarModifier(entries: entries.map { $0.custom?.toolbar == nil ? $0 : placed.removeFirst() }))
    }
}

// MARK: The editor

/// The items of a toolbar that the user can arrange.
struct ToolbarEditor: Identifiable {
    struct Item: Identifiable { let id: String; let custom: ToolbarCustom; let isShown: Bool; let view: AnyView }
    let id: String
    let items: [Item]
    let changes: ToolbarChanges
    let change: (ToolbarChanges) -> Void

    func showing(_ id: String, _ isShown: Bool) -> ToolbarChanges {
        var new = changes
        new.isShown[id] = isShown
        // What comes back comes to the end.
        if isShown { new.order = items.filter { $0.isShown && $0.custom.behavior.canMove && $0.id != id }.map(\.id) + [id] + items.filter { !$0.isShown && $0.id != id }.map(\.id) }
        return new
    }
    func moving(_ from: IndexSet, _ to: Int) -> ToolbarChanges {
        var new = changes, shown = items.filter(\.isShown)
        shown.move(fromOffsets: from, toOffset: to)
        new.order = shown.filter(\.custom.behavior.canMove).map(\.id) + items.filter { !$0.isShown }.map(\.id)
        return new
    }
}
private struct ToolbarEditorPage: View {
    let editor: ToolbarEditor
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    private var isChinese: Bool { locale.identifier.hasPrefix("zh") }
    private func change(_ changes: ToolbarChanges) { withAnimation(.snappy(duration: 0.3)) { editor.change(changes) } }
    var body: some View {
        let shown = editor.items.filter(\.isShown), others = editor.items.filter { !$0.isShown }
        NavigationStack {
            List {
                Section(isChinese ? "工具栏里的" : "In the Toolbar") { ForEach(shown) { row($0).moveDisabled(!$0.custom.behavior.canMove) }.onMove { change(editor.moving($0, $1)) } }
                if !others.isEmpty { Section(isChinese ? "可以加上的" : "More Items") { ForEach(others) { row($0).moveDisabled(true) } } }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(isChinese ? "自定工具栏" : "Customize Toolbar").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(isChinese ? "还原" : "Reset") { change(ToolbarChanges()) }.disabled(editor.changes == ToolbarChanges()) }
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done", systemImage: "checkmark") { dismiss() } }
            }
        }
    }
    private func row(_ item: ToolbarEditor.Item) -> some View {
        Named(item.view) { name in
            let name = name ?? item.id
            HStack(spacing: 12) {
                Button { change(editor.showing(item.id, !item.isShown)) } label: { Image(systemName: item.isShown ? "minus.circle.fill" : "plus.circle.fill").font(.system(size: 20)).frame(width: 28, height: 36).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(!item.custom.behavior.canHide ? Color.tertiary : item.isShown ? .red : .green).disabled(!item.custom.behavior.canHide)
                    .accessibilityLabel(item.isShown ? (isChinese ? "移除“\(name)”" : "Remove \(name)") : (isChinese ? "加上“\(name)”" : "Add \(name)"))
                // As it looks there, but to be looked at only.
                item.view.buttonStyle(.plain).labelStyle(.titleAndIcon).allowsHitTesting(false).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .ignore).accessibilityLabel(name)
            }
        }
    }
}
