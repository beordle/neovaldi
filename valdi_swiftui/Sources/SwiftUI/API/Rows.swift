import Foundation

/// What a row of a list says about itself.
@MainActor struct RowTraits {
    var insets: EdgeInsets?
    var background: LayoutItem?
    /// What a swipe to the left shows behind it.
    var actions: LayoutItem?
}
private struct RowModifier: PrimitiveModifier {
    enum Part { case insets(EdgeInsets?), background(any View), actions(any View) }
    let part: Part
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { RowItem(self, inner, node) }
}
@MainActor private final class RowItem: ModifierItem<RowModifier> {
    private lazy var side = SideView(graph)
    override func bring() {
        switch modifier.part {
        case .insets: break
        case .background(let view), .actions(let view): side.show(view, .center, node)
        }
    }
    override var rowTraits: RowTraits {
        var traits = inner.rowTraits
        switch modifier.part {
        case .insets(let insets): traits.insets = traits.insets ?? insets
        case .background: traits.background = traits.background ?? side.item
        case .actions: traits.actions = traits.actions ?? side.item
        }
        return traits
    }
    override func unmount() { side.unmount() }
}
public enum HorizontalEdge: Int8, CaseIterable, Sendable { case leading, trailing }

extension View {
    nonisolated public func listRowInsets(_ insets: EdgeInsets?) -> some View { modifier(RowModifier(part: .insets(insets))) }
    nonisolated public func listRowBackground<V: View>(_ view: V?) -> some View { modifier(RowModifier(part: view.map { .background($0) } ?? .insets(nil))) }
    /// Buttons that a swipe to the left uncovers; which of them is meant is always said by a touch.
    nonisolated public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View {
        precondition(edge == .trailing, "Only the trailing edge has actions")
        return modifier(RowModifier(part: .actions(HStack(spacing: 0, content: content).buttonStyle(SwipeButtonStyle()))))
    }
}
private struct SwipeButtonStyle: ButtonStyle {
    nonisolated init() {}
    func makeBody(configuration: Configuration) -> some View { SwipeButton(configuration: configuration) }
}
private struct SwipeButton: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.tint) private var tint
    var body: some View {
        configuration.label.labelStyle(.iconOnly).font(.subheadline).foregroundStyle(Color.white).lineLimit(1).padding(.horizontal, 12).frame(minWidth: 74, maxHeight: .infinity)
            .background(configuration.role == .destructive ? AnyShapeStyle(Color.red) : tint ?? AnyShapeStyle(Color(white: 0.56)), in: Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

public protocol ListStyle { var _isGrouped: Bool { get } }
public struct InsetGroupedListStyle: ListStyle { nonisolated public init() {}; public var _isGrouped: Bool { true } }
public struct PlainListStyle: ListStyle { nonisolated public init() {}; public var _isGrouped: Bool { false } }
extension ListStyle where Self == InsetGroupedListStyle { nonisolated public static var insetGrouped: InsetGroupedListStyle { InsetGroupedListStyle() } }
extension ListStyle where Self == InsetGroupedListStyle { nonisolated public static var automatic: InsetGroupedListStyle { InsetGroupedListStyle() } }
extension ListStyle where Self == PlainListStyle { nonisolated public static var plain: PlainListStyle { PlainListStyle() } }
private enum IsGroupedKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues { var listIsGrouped: Bool { get { self[IsGroupedKey.self] } set { self[IsGroupedKey.self] = newValue } } }
extension View { nonisolated public func listStyle<S: ListStyle>(_ style: S) -> some View { environment(\.listIsGrouped, style._isGrouped) } }

// MARK: Search

public struct SearchFieldPlacement: Sendable { public static let automatic = SearchFieldPlacement() }
/// A field above what it searches, below the bar.
private struct SearchModifier: PrimitiveModifier {
    nonisolated(unsafe) let field: any View
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { SearchItem(self, inner, node) }
}
@MainActor private final class SearchItem: ModifierItem<SearchModifier> {
    private lazy var side = SideView(graph)
    override func bring() { side.show(modifier.field, .center, node) }
    private let height: CGFloat = 54
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: proposal.width, height: proposal.height.map { max($0 - height, 0) }) }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let size = inner.measure(inside(proposal))
        return CGSize(width: size.width, height: size.height + height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        inner.render(CGRect(x: frame.minX, y: frame.minY + height, width: frame.width, height: frame.height - height), inside(proposal), &pass)
        let place = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: height)
        side.item.render(place, ProposedViewSize(place.size), &pass)
    }
    override func unmount() { side.unmount() }
}
private enum SearchFieldKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// What it asks for is easier to read there than in other fields.
    var isSearchField: Bool { get { self[SearchFieldKey.self] } set { self[SearchFieldKey.self] = newValue } }
}
private struct SearchField: View {
    let text: Binding<String>
    let prompt: String
    @Environment(\.locale) private var locale
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.primary)
            TextField(prompt.isEmpty ? (locale.identifier.hasPrefix("zh") ? "搜索" : "Search") : prompt, text: text).submitLabel(.search).environment(\.isSearchField, true)
            if !text.wrappedValue.isEmpty {
                Button { text.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill").imageScale(.small).foregroundStyle(Color.secondary) }.accessibilityLabel(locale.identifier.hasPrefix("zh") ? "清除" : "Clear")
            }
        }
        .padding(.horizontal, 12).frame(height: 44).background(Color.faintFill, in: Capsule()).padding(.horizontal, 16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.groupedBackground)
    }
}
extension View {
    nonisolated public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View {
        modifier(SearchModifier(field: SearchField(text: text, prompt: prompt.text)))
    }
    @_disfavoredOverload
    nonisolated public func searchable<S: StringProtocol>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S) -> some View {
        modifier(SearchModifier(field: SearchField(text: text, prompt: String(prompt))))
    }
    nonisolated public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View {
        modifier(SearchModifier(field: SearchField(text: text, prompt: prompt?.text ?? "")))
    }
}

/// Says why there is nothing to see.
public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let description: Description
    nonisolated(unsafe) let actions: Actions
    nonisolated public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description = { EmptyView() }, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }
    public var body: some View {
        VStack(spacing: 12) {
            label.labelStyle(UnavailableLabelStyle())
            description.font(.subheadline).foregroundStyle(Color.secondary)
            actions
        }.multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    nonisolated public init(_ title: LocalizedStringKey, systemImage name: String, description: Text? = nil) {
        self.init { SwiftUI.Label(title, systemImage: name) } description: { description } actions: { EmptyView() }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage name: String, description: Text? = nil) {
        self.init { SwiftUI.Label(title, systemImage: name) } description: { description } actions: { EmptyView() }
    }
}
private struct UnavailableLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 12) { configuration.icon.font(.system(size: 44)).foregroundStyle(Color.secondary); configuration.title.font(.title2.weight(.bold)) }
    }
}
