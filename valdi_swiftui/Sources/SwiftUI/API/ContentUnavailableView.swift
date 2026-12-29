import Foundation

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

public struct SearchUnavailableContent {
    public struct Label: View {
        /// Nothing for what the search around it looks for.
        let text: String?
        @Environment(\.locale) private var locale
        @Environment(\.searchQuery) private var query
        public var body: some View {
            let text = text ?? query, isChinese = locale.identifier.hasPrefix("zh")
            SwiftUI.Label(text.isEmpty ? (isChinese ? "无结果" : "No Results") : isChinese ? "“\(text)”无结果" : "No Results for “\(text)”", systemImage: "magnifyingglass")
        }
    }
    public struct Description: View {
        @Environment(\.locale) private var locale
        public var body: some View { Text(verbatim: locale.identifier.hasPrefix("zh") ? "请检查拼写或尝试新的搜索。" : "Check the spelling or try a new search.") }
    }
    public struct Actions: View { public var body: some View { EmptyView() } }
}
extension ContentUnavailableView where Label == SearchUnavailableContent.Label, Description == SearchUnavailableContent.Description, Actions == SearchUnavailableContent.Actions {
    /// For a search without results; in the content of a `searchable` view it says what was looked for.
    @MainActor public static var search: ContentUnavailableView<SearchUnavailableContent.Label, SearchUnavailableContent.Description, SearchUnavailableContent.Actions> { search(nil) }
    @MainActor public static func search(text: String) -> ContentUnavailableView<Label, Description, Actions> { search(text) }
    @MainActor private static func search(_ text: String?) -> ContentUnavailableView<Label, Description, Actions> {
        ContentUnavailableView { SearchUnavailableContent.Label(text: text) } description: { SearchUnavailableContent.Description() } actions: { SearchUnavailableContent.Actions() }
    }
}
