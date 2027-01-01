import Foundation

public struct SearchFieldPlacement: Sendable {
    public struct NavigationBarDrawerDisplayMode: Sendable, Equatable {
        let isAlways: Bool
        public static let automatic = Self(isAlways: false), always = Self(isAlways: true)
    }
    enum Place: Sendable, Equatable { case automatic, toolbar, principal, drawer(isAlways: Bool) }
    let place: Place
    public static let automatic = SearchFieldPlacement(place: .automatic), toolbar = SearchFieldPlacement(place: .toolbar), navigationBarDrawer = SearchFieldPlacement(place: .drawer(isAlways: false))
    public static var sidebar: SearchFieldPlacement { SearchFieldPlacement(place: .drawer(isAlways: false)) }
    public static var toolbarPrincipal: SearchFieldPlacement { SearchFieldPlacement(place: .principal) }
    public static func navigationBarDrawer(displayMode: NavigationBarDrawerDisplayMode) -> SearchFieldPlacement { SearchFieldPlacement(place: .drawer(isAlways: displayMode == .always)) }
}
public struct SearchToolbarBehavior: Sendable, Equatable {
    let isMinimized: Bool
    public static var automatic: Self { Self(isMinimized: false) }
    /// A button that opens the field.
    public static var minimize: Self { Self(isMinimized: true) }
}
public struct SearchPresentationToolbarBehavior: Sendable, Equatable {
    let keepsBar: Bool
    public static var automatic: Self { Self(keepsBar: false) }
    /// The title and the buttons stay while the user searches.
    public static var avoidHidingContent: Self { Self(keepsBar: true) }
}
public struct SearchScopeActivation: Sendable, Equatable {
    enum When { case presented, typed }
    let when: When
    public static var automatic: Self { Self(when: .presented) }
    public static var onSearchPresentation: Self { Self(when: .presented) }
    public static var onTextEntry: Self { Self(when: .typed) }
}
@MainActor @preconcurrency public struct DismissSearchAction {
    let action: () -> Void
    public func callAsFunction() { action() }
}

/// What a page says about its search field, for the bar of its stack.
@MainActor struct SearchTraits {
    static let height: CGFloat = 54
    let place: SearchFieldPlacement.Place
    let isSearching, keepsBar, isMinimized: Bool
    /// The field, for the bar and for a pane of glass of its own, and the button that it is while it is small.
    let field: (_ onGlass: Bool) -> LayoutItem
    let button: LayoutItem
    /// How high it is, with the scopes below it.
    let height: CGFloat
    /// What it proposes, over the page, for a field that was put around the whole stack.
    var suggestions: LayoutItem?
}
/// Where a `searchable` around a stack leaves its field for the first page of the stack.
@MainActor final class SearchSlot { var read: (() -> SearchTraits?)?; nonisolated init() {} }
private enum SearchSlotKey: EnvironmentKey { static var defaultValue: SearchSlot? { nil } }
extension EnvironmentValues { var searchSlot: SearchSlot? { get { self[SearchSlotKey.self] } set { self[SearchSlotKey.self] = newValue } } }

/// What stands around a `searchable` view about it.
struct SearchSettings {
    var suggestions: AnyView?
    var hidesSuggestions = false
    var scopes: (picker: AnyView, activation: SearchScopeActivation)?
    var focus: FocusLink?
    var isMinimized = false, keepsBar = false
    var selection: Binding<TextSelection?>?
}
private enum SearchSettingsKey: EnvironmentKey { static var defaultValue: SearchSettings { SearchSettings() } }
private enum IsSearchingKey: EnvironmentKey { static let defaultValue = false }
private enum DismissSearchKey: EnvironmentKey { static var defaultValue: DismissSearchAction { MainActor.assumeIsolated { UncheckedBox(DismissSearchAction {}) }.value } }
private enum CompleteSearchKey: EnvironmentKey { static var defaultValue: ((String) -> Void)? { nil } }
private enum SearchFieldKey: EnvironmentKey { static let defaultValue = false }
private enum SearchTextKey: EnvironmentKey { static let defaultValue: String? = nil }
private enum SearchScopeKey: EnvironmentKey { static var defaultValue: Binding<String> { .constant("") } }
private enum IsInTabsKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// What is searched for in the content of a `searchable`; and by one on the page, for what lies over it.
    fileprivate var searchText: String? { get { self[SearchTextKey.self] } set { self[SearchTextKey.self] = newValue } }
    var searchScope: Binding<String> { get { self[SearchScopeKey.self] } set { self[SearchScopeKey.self] = newValue } }
    var searchQuery: String { searchText ?? searchScope.wrappedValue }
    fileprivate var searchSettings: SearchSettings { get { self[SearchSettingsKey.self] } set { self[SearchSettingsKey.self] = newValue } }
    /// What it asks for is easier to read there than in other fields.
    var isSearchField: Bool { get { self[SearchFieldKey.self] } set { self[SearchFieldKey.self] = newValue } }
    public internal(set) var isSearching: Bool { get { self[IsSearchingKey.self] } set { self[IsSearchingKey.self] = newValue } }
    public internal(set) var dismissSearch: DismissSearchAction { get { self[DismissSearchKey.self] } set { self[DismissSearchKey.self] = newValue } }
    fileprivate var completeSearch: ((String) -> Void)? { get { self[CompleteSearchKey.self] } set { self[CompleteSearchKey.self] = newValue } }
    /// The bottom of the window is a tab bar's.
    var isInTabs: Bool { get { self[IsInTabsKey.self] } set { self[IsInTabsKey.self] = newValue } }
}

/// The rows that a search proposes, for whoever asks whether there are any.
@MainActor private final class Proposals {
    fileprivate weak var node: _ViewNode?
    nonisolated init() {}
    var isEmpty: Bool {
        !(node?.items ?? []).contains { item in
            guard let section = (item.bare as? SectionItem)?.read() else { return true }
            return !(section.header.isEmpty && section.rows.isEmpty && section.footer.isEmpty)
        }
    }
}
private struct ProposedRows<Content: View>: View {
    let content: Content
    let proposals: Proposals
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { ProposedRowsNode(view, context) }
}
private final class ProposedRowsNode<Content: View>: _TypedNode<ProposedRows<Content>> {
    private var content: _TypedNode<Content>!
    override init(_ view: ProposedRows<Content>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { content.items }
    override var pieces: [Piece] { own(content.pieces) }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override func evaluate() {
        view.proposals.node = self
        if let content { content.update(view.content, environment) } else { content = Content._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment)) }
    }
}

/// The tokens of a field, and those that it suggests.
private struct Tokens {
    struct Token: Identifiable { let id: AnyHashable; let view: AnyView; let act: () -> Void }
    var shown: [Token] = [], suggested: [Token] = []
}
private struct Searchable: ViewModifier {
    let text: Binding<String>
    let given: Binding<Bool>?
    let placement: SearchFieldPlacement
    let prompt: String
    nonisolated(unsafe) var tokens: @MainActor () -> Tokens = { Tokens() }
    @State private var own = false
    @State private var isDone = false
    @State private var slot = SearchSlot()
    @State private var proposals = Proposals()
    @FocusState private var isFocused: Bool
    @Environment(\.searchSettings) private var settings
    @Environment(\.isOnPage) private var isOnPage
    @Environment(\.searchTab) private var searchTab
    @Environment(\.searchScope) private var scope
    nonisolated init(_ text: Binding<String>, _ given: Binding<Bool>?, _ placement: SearchFieldPlacement, _ prompt: String) {
        (self.text, self.given, self.placement, self.prompt) = (text, given, placement, prompt)
    }
    func body(content: Content) -> some View {
        let isPresented = given ?? $own, tokens = tokens(), isSearching = isPresented.wrappedValue
        let close = { withAnimation(.snappy(duration: 0.3)) { (text.wrappedValue, isPresented.wrappedValue, isFocused) = ("", false, false) } }
        let field = SearchField(text: text, prompt: prompt, tokens: tokens.shown, isSearching: isSearching, isFocused: $isFocused, selection: settings.selection, close: close).onSubmit(of: .search) { isDone = true }
        let showsScopes = isSearching && settings.scopes.map { $0.activation.when == .presented || !text.wrappedValue.isEmpty } == true
        let suggests = isSearching && !isDone && !settings.hidesSuggestions && (settings.suggestions != nil || !tokens.suggested.isEmpty)
        content.modifier(EnvironmentModifier(value: (isSearching, text.wrappedValue)) { values, state in
            (values.isSearching, values.searchText) = state
            values.dismissSearch = DismissSearchAction(action: close)
            values.searchSettings = SearchSettings()
            values.searchSlot = values.isOnPage ? nil : slot
        })
        .modifier(SearchModifier(place: placement.place, isSearching: isSearching, keepsBar: settings.keepsBar, isMinimized: settings.isMinimized && !isSearching, hasScopes: showsScopes, isInStack: isOnPage, slot: slot, proposals: proposals,
                                 suggestions: suggests ? AnyView(suggestions(tokens.suggested)) : nil) { onGlass in
            AnyView(VStack(spacing: 0) {
                field.environment(\.searchIsOnGlass, onGlass)
                if showsScopes, let scopes = settings.scopes { scopes.picker.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 16).frame(height: 44) }
            })
        } open: { withAnimation(.snappy(duration: 0.3)) { isPresented.wrappedValue = true } })
        .onChange(of: isFocused) { _, focused in
            if focused, !isPresented.wrappedValue { withAnimation(.snappy(duration: 0.3)) { isPresented.wrappedValue = true } }
            settings.focus?.report(focused)
        }
        .onChange(of: isSearching) { _, searching in
            if searching != isFocused { isFocused = searching }
            isDone = false
            if !searching, let searchTab, searchTab.isChosen { searchTab.leave() }
        }
        .onChange(of: searchTab?.isChosen == true, initial: true) { _, isChosen in if isChosen { withAnimation(.snappy(duration: 0.3)) { isPresented.wrappedValue = true } } }
        .onChange(of: settings.focus?.isFocused ?? false) { _, focused in if focused != isFocused { isFocused = focused } }
        .onAppear { scope.wrappedValue = text.wrappedValue }
        .onChange(of: text.wrappedValue) { _, text in if scope.wrappedValue != text { scope.wrappedValue = text } }
        .onDisappear { if !scope.wrappedValue.isEmpty { scope.wrappedValue = "" } }
        .onChange(of: text.wrappedValue) { _, _ in if isDone, isFocused { isDone = false } }
        .onAppear { if isSearching { isFocused = true } }
    }
    /// Over what is searched, as long as there are any and the user has neither chosen one nor searched for what is typed.
    private func suggestions(_ tokens: [Tokens.Token]) -> some View {
        List {
            ProposedRows(content: Group {
                ForEach(tokens) { token in Button { token.act(); text.wrappedValue = "" } label: { token.view.frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain) }
                if let suggestions = settings.suggestions { suggestions }
            }, proposals: proposals)
        }
        .listStyle(.plain).environment(\.searchSuggestionsPlacement, .content).environment(\.completeSearch) { text.wrappedValue = $0; isDone = true; isFocused = false }
    }
}
private enum SearchIsOnGlassKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { fileprivate var searchIsOnGlass: Bool { get { self[SearchIsOnGlassKey.self] } set { self[SearchIsOnGlassKey.self] = newValue } } }

/// Gives the field to the bar of the stack; without one it stands above what it searches.
private struct SearchModifier: PrimitiveModifier {
    let place: SearchFieldPlacement.Place
    let isSearching, keepsBar, isMinimized, hasScopes, isInStack: Bool
    let slot: SearchSlot
    let proposals: Proposals
    let suggestions: AnyView?
    nonisolated(unsafe) let field: @MainActor (Bool) -> AnyView
    let open: () -> Void
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { SearchItem(self, inner, node) }
}
@MainActor private final class SearchItem: ModifierItem<SearchModifier> {
    private let side = SideView(), button = SideView(), hints = SideView()
    /// On a page the bar over it shows the field, and around a stack the bar of its first page.
    private var isInBar: Bool { modifier.isInStack || inner.barTraits.isStack }
    private func leave() {
        guard !modifier.isInStack else { return }
        modifier.slot.read = { [weak self] in
            var search = self?.search
            search?.suggestions = self?.suggestions
            return search
        }
    }
    private var height: CGFloat { isInBar ? 0 : SearchTraits.height + (modifier.hasScopes ? 44 : 0) }
    private var suggestions: LayoutItem? {
        guard let view = modifier.suggestions else { return nil }
        // How many there are is known once they are made.
        let item = hints.item(view, .center, node)
        return modifier.proposals.isEmpty ? nil : item
    }
    /// Whether the suggestions are shown here, and not by the bar of a stack.
    private var covers: Bool { (modifier.isInStack || !inner.barTraits.isStack) && suggestions != nil }
    override var barTraits: BarTraits {
        var traits = inner.barTraits
        if modifier.isInStack { traits.search = search }
        return traits
    }
    private var search: SearchTraits {
        SearchTraits(place: modifier.place, isSearching: modifier.isSearching, keepsBar: modifier.keepsBar, isMinimized: modifier.isMinimized,
                                     field: { [unowned self] onGlass in side.item(modifier.field(onGlass), .top, node, token: onGlass) },
                                     button: button.item(Button(action: modifier.open) { SearchLabel() }.buttonStyle(BarButtonStyle()), .center, node), height: SearchTraits.height + (modifier.hasScopes ? 44 : 0))
    }
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: proposal.width, height: proposal.height.map { max($0 - height, 0) }) }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        leave()
        let size = inner.measure(inside(proposal))
        // The suggestions take all the room that there is, however little what they lie over does.
        let room = covers ? proposal.replacingUnspecifiedDimensions(by: .zero) : .zero
        return CGSize(width: max(size.width, room.width), height: max(size.height + height, room.height))
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        leave()
        let below = CGRect(x: frame.minX, y: frame.minY + height, width: frame.width, height: frame.height - height), size = covers ? inner.measure(inside(proposal)) : below.size
        inner.render(CGRect(x: below.midX - size.width / 2, y: below.midY - size.height / 2, width: size.width, height: size.height), inside(proposal), &pass)
        if covers, let suggestions { suggestions.render(below, ProposedViewSize(below.size), &pass) }
        guard !isInBar else { return }
        let place = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: height)
        side.item(modifier.field(false), .top, node, token: false).render(place, ProposedViewSize(place.size), &pass)
    }
    override func unmount() { side.unmount(); button.unmount(); hints.unmount() }
}
private struct SearchLabel: View {
    @Environment(\.locale) private var locale
    var body: some View { Image(systemName: "magnifyingglass").accessibilityLabel(locale.identifier.hasPrefix("zh") ? "搜索" : "Search") }
}

private struct SearchField: View {
    let text: Binding<String>
    let prompt: String
    let tokens: [Tokens.Token]
    let isSearching: Bool
    let isFocused: FocusState<Bool>.Binding
    let selection: Binding<TextSelection?>?
    let close: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.searchIsOnGlass) private var isOnGlass
    @ViewBuilder private func field(_ prompt: String) -> some View { if let selection { TextField(prompt, text: text, selection: selection) } else { TextField(prompt, text: text) } }
    var body: some View {
        let isChinese = locale.identifier.hasPrefix("zh")
        HStack(spacing: 8) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.primary)
                ForEach(tokens) { token in
                    Button(action: token.act) { token.view.font(.subheadline).lineLimit(1).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(.tint, in: Capsule()) }
                        .buttonStyle(.plain).accessibilityHint(isChinese ? "移除" : "Removes it")
                }
                field(prompt.isEmpty ? (isChinese ? "搜索" : "Search") : prompt).submitLabel(.search).environment(\.isSearchField, true).focused(isFocused)
                    // Before the caret there is no letter to delete, but a token.
                    .onKeyPress(.delete) {
                        guard text.wrappedValue.isEmpty, let last = tokens.last else { return .ignored }
                        last.act()
                        return .handled
                    }
                if !text.wrappedValue.isEmpty {
                    Button { text.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill").imageScale(.small).foregroundStyle(Color.secondary) }.accessibilityLabel(isChinese ? "清除" : "Clear")
                }
            }
            .padding(.horizontal, 12).frame(minHeight: 44, maxHeight: isOnGlass ? .infinity : 44).modifier(FieldPane(isGlass: isOnGlass))
            if isSearching {
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.primary).frame(width: 44, height: 44).modifier(FieldPane(isGlass: isOnGlass)) }
                    .buttonStyle(.plain).accessibilityLabel(isChinese ? "取消" : "Cancel")
            }
        }
        .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: isOnGlass ? 44 : SearchTraits.height, maxHeight: isOnGlass ? .infinity : nil, alignment: .top)
    }
}
private struct FieldPane: ViewModifier {
    let isGlass: Bool
    func body(content: Content) -> some View { if isGlass { content.glassEffect(.regular, in: Capsule()) } else { content.background(Color.faintFill, in: Capsule()) } }
}

extension View {
    nonisolated public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View { modifier(Searchable(text, nil, placement, prompt?.text ?? "")) }
    nonisolated public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View { modifier(Searchable(text, nil, placement, Text(prompt).text)) }
    @_disfavoredOverload
    nonisolated public func searchable<S: StringProtocol>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S) -> some View { modifier(Searchable(text, nil, placement, String(prompt))) }
    nonisolated public func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View {
        modifier(Searchable(text, isPresented, placement, prompt?.text ?? ""))
    }
    nonisolated public func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View {
        modifier(Searchable(text, isPresented, placement, Text(prompt).text))
    }
    @_disfavoredOverload
    nonisolated public func searchable<S: StringProtocol>(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: S) -> some View {
        modifier(Searchable(text, isPresented, placement, String(prompt)))
    }
    @_disfavoredOverload
    nonisolated public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource) -> some View { modifier(Searchable(text, nil, placement, Text(prompt).text)) }
    @_disfavoredOverload
    nonisolated public func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource) -> some View {
        modifier(Searchable(text, isPresented, placement, Text(prompt).text))
    }
    /// In older code the suggestions are given with the field.
    nonisolated public func searchable<S: View>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil, @ViewBuilder suggestions: () -> S) -> some View {
        searchable(text: text, placement: placement, prompt: prompt).searchSuggestions(suggestions)
    }
    nonisolated public func searchable<S: View>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey, @ViewBuilder suggestions: () -> S) -> some View {
        searchable(text: text, placement: placement, prompt: prompt).searchSuggestions(suggestions)
    }
    @_disfavoredOverload
    nonisolated public func searchable<V: View, S: StringProtocol>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S, @ViewBuilder suggestions: () -> V) -> some View {
        searchable(text: text, placement: placement, prompt: prompt).searchSuggestions(suggestions)
    }

    // MARK: Tokens
    nonisolated private func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(_ text: Binding<String>, _ tokens: Binding<C>, _ suggested: Binding<C>?, _ given: Binding<Bool>?, _ placement: SearchFieldPlacement,
                                                                                               _ prompt: Text?, _ view: @escaping (C.Element) -> AnyView) -> some View where C.Element: Identifiable {
        var search = Searchable(text, given, placement, prompt?.text ?? "")
        search.tokens = {
            let taken = Set(tokens.wrappedValue.map { AnyHashable($0.id) })
            return Tokens(shown: tokens.wrappedValue.map { token in
                .init(id: AnyHashable(token.id), view: view(token)) { tokens.wrappedValue.removeAll { $0.id == token.id } }
            }, suggested: (suggested?.wrappedValue ?? C()).filter { !taken.contains(AnyHashable($0.id)) }.map { token in
                .init(id: AnyHashable(token.id), view: view(token)) { tokens.wrappedValue.append(token) }
            })
        }
        return modifier(search)
    }
    /// A token that its own view changes is found by its identity: others may have come and gone before it.
    nonisolated private func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(_ text: Binding<String>, editable tokens: Binding<C>, _ given: Binding<Bool>?, _ placement: SearchFieldPlacement,
                                                                                               _ prompt: Text?, _ view: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable {
        searchable(text, tokens, nil, given, placement, prompt) { token in
            AnyView(view(Binding(get: { tokens.wrappedValue.first { $0.id == token.id } ?? token }, set: { new in
                guard let index = tokens.wrappedValue.firstIndex(where: { $0.id == token.id }) else { return }
                tokens.wrappedValue.replaceSubrange(index..<tokens.wrappedValue.index(after: index), with: CollectionOfOne(new))
            })))
        }
    }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, nil, nil, placement, prompt) { AnyView(token($0)) } }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, nil, nil, placement, Text(prompt)) { AnyView(token($0)) } }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, nil, nil, placement, Text(prompt)) { AnyView(token($0)) } }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View, S: StringProtocol>(text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: S,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, nil, nil, placement, Text(verbatim: String(prompt))) { AnyView(token($0)) } }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, nil, isPresented, placement, prompt) { AnyView(token($0)) } }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, nil, isPresented, placement, Text(prompt)) { AnyView(token($0)) } }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, nil, isPresented, placement, Text(prompt)) { AnyView(token($0)) } }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View, S: StringProtocol>(text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: S,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, nil, isPresented, placement, Text(verbatim: String(prompt))) { AnyView(token($0)) } }
    nonisolated public func searchable<C: MutableCollection & RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, suggestedTokens, nil, placement, prompt) { AnyView(token($0)) } }
    nonisolated public func searchable<C: MutableCollection & RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, suggestedTokens, nil, placement, Text(prompt)) { AnyView(token($0)) } }
    @_disfavoredOverload
    nonisolated public func searchable<C: MutableCollection & RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, suggestedTokens, nil, placement, Text(prompt)) { AnyView(token($0)) } }
    @_disfavoredOverload
    nonisolated public func searchable<C: MutableCollection & RandomAccessCollection & RangeReplaceableCollection, T: View, S: StringProtocol>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: S,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, suggestedTokens, nil, placement, Text(verbatim: String(prompt))) { AnyView(token($0)) } }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, suggestedTokens, isPresented, placement, prompt) { AnyView(token($0)) } }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, suggestedTokens, isPresented, placement, Text(prompt)) { AnyView(token($0)) } }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, suggestedTokens, isPresented, placement, Text(prompt)) { AnyView(token($0)) } }
    @_disfavoredOverload
    nonisolated public func searchable<C: MutableCollection & RandomAccessCollection & RangeReplaceableCollection, T: View, S: StringProtocol>(text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: S,
        @ViewBuilder token: @escaping (C.Element) -> T) -> some View where C.Element: Identifiable { searchable(text, tokens, suggestedTokens, isPresented, placement, Text(verbatim: String(prompt))) { AnyView(token($0)) } }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable { searchable(text, editable: editableTokens, nil, placement, prompt, token) }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
        @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable { searchable(text, editable: editableTokens, nil, placement, Text(prompt), token) }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
        @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable { searchable(text, editable: editableTokens, nil, placement, Text(prompt), token) }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: some StringProtocol,
        @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable { searchable(text, editable: editableTokens, nil, placement, Text(verbatim: String(prompt)), token) }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable { searchable(text, editable: editableTokens, isPresented, placement, prompt, token) }
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey,
        @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable { searchable(text, editable: editableTokens, isPresented, placement, Text(prompt), token) }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringResource,
        @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable { searchable(text, editable: editableTokens, isPresented, placement, Text(prompt), token) }
    @_disfavoredOverload
    nonisolated public func searchable<C: RandomAccessCollection & RangeReplaceableCollection>(text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: some StringProtocol,
        @ViewBuilder token: @escaping (Binding<C.Element>) -> some View) -> some View where C.Element: Identifiable { searchable(text, editable: editableTokens, isPresented, placement, Text(verbatim: String(prompt)), token) }

    // MARK: What stands around it
    nonisolated private func search(_ change: @escaping (inout SearchSettings) -> Void) -> some View { modifier(EnvironmentModifier(value: change) { $1(&$0.searchSettings) }) }
    /// Below the field while the user searches, instead of what is searched.
    nonisolated public func searchSuggestions<S: View>(@ViewBuilder _ suggestions: () -> S) -> some View {
        let view = AnyView(suggestions())
        return search { $0.suggestions = view }
    }
    nonisolated public func searchSuggestions(_ visibility: Visibility, for placements: SearchSuggestionsPlacement.Set) -> some View {
        search { if placements.contains(.content) { $0.hidesSuggestions = visibility == .hidden } }
    }
    /// A tap on the suggestion writes this into the field.
    nonisolated public func searchCompletion(_ completion: String) -> some View { modifier(SearchCompletion(completion: completion)) }
    nonisolated public func searchScopes<V: Hashable, S: View>(_ scope: Binding<V>, @ViewBuilder scopes: () -> S) -> some View { searchScopes(scope, activation: .automatic, scopes) }
    nonisolated public func searchScopes<V: Hashable, S: View>(_ scope: Binding<V>, activation: SearchScopeActivation, @ViewBuilder _ scopes: () -> S) -> some View {
        let picker = scopes()
        let view = AnyView(Picker(selection: scope) { picker } label: { EmptyView() })
        return search { $0.scopes = (view, activation) }
    }
    nonisolated public func searchFocused(_ binding: FocusState<Bool>.Binding) -> some View { searchFocused(binding, equals: true) }
    nonisolated public func searchFocused<V: Hashable>(_ binding: FocusState<V>.Binding, equals value: V) -> some View {
        search {
            $0.focus = FocusLink(isFocused: binding.wrappedValue == value) { focused in
                if focused { binding.wrappedValue = value } else if binding.wrappedValue == value { binding.wrappedValue = binding.none }
            }
        }
    }
    /// What of the text in the field is selected.
    nonisolated public func searchSelection(_ selection: Binding<TextSelection?>) -> some View { search { $0.selection = selection } }
    nonisolated public func searchToolbarBehavior(_ behavior: SearchToolbarBehavior) -> some View { search { $0.isMinimized = behavior.isMinimized } }
    nonisolated public func searchPresentationToolbarBehavior(_ behavior: SearchPresentationToolbarBehavior) -> some View { search { $0.keepsBar = behavior.keepsBar } }
}
private enum SuggestionsPlacementKey: EnvironmentKey { static var defaultValue: SearchSuggestionsPlacement { .automatic } }
extension EnvironmentValues {
    /// In what a search proposes, where that stands.
    public internal(set) var searchSuggestionsPlacement: SearchSuggestionsPlacement { get { self[SuggestionsPlacementKey.self] } set { self[SuggestionsPlacementKey.self] = newValue } }
}
public struct SearchSuggestionsPlacement: Equatable, Sendable {
    let value: Int
    public static var automatic: Self { Self(value: 0) }
    public static var menu: Self { Self(value: 1) }
    public static var content: Self { Self(value: 2) }
    public struct Set: OptionSet, Sendable {
        public var rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static var menu: Set { Set(rawValue: 1) }
        public static var content: Set { Set(rawValue: 2) }
    }
}
private struct SearchCompletion: ViewModifier {
    let completion: String
    @Environment(\.completeSearch) private var complete
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .leading).modifier(RowModifier(part: .tap(complete.map { complete in { complete(completion) } }, value: nil, isOpen: false)))
    }
}
