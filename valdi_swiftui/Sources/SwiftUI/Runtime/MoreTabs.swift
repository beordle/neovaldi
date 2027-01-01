import Foundation

/// The way from the page of a tab without a place in the bar back to the list of those: the first page of a stack that is all of such a page has it in its own bar.
@MainActor final class MoreLink {
    var back: (() -> Void)?
}
private enum MoreLinkKey: EnvironmentKey { static var defaultValue: MoreLink? { nil } }
extension EnvironmentValues { var moreLink: MoreLink? { get { self[MoreLinkKey.self] } set { self[MoreLinkKey.self] = newValue } } }

/// The tabs of a bar at the bottom that have no place in it, in a list, and over that the page of the one that is open.
struct MoreTabs: View {
    private struct Key: Hashable { let id: AnyHashable }
    let tabs: [TabArrangement.Tab]
    let open: AnyHashable?
    let select: (AnyHashable) -> Void, back: () -> Void
    /// The page itself belongs to the tab view, and keeps what it is at wherever its tab stands.
    let page: () -> LayoutItem?
    let sized: (CGSize) -> Void
    @Environment(\.locale) private var locale
    var body: some View {
        NavigationStack(path: Binding(get: { open.map { [Key(id: $0)] } ?? [] }, set: { if let key = $0.last { select(key.id) } else { back() } })) {
            List { ForEach(tabs) { row($0) } }
                .navigationTitle(Text(verbatim: locale.identifier.hasPrefix("zh") ? "更多" : "More")).toolbarTitleDisplayMode(.inline)
                .navigationDestination(for: Key.self) { key in Color.clear.modifier(TabHost(name: tabs.first { $0.id == key.id }?.name, page: page, sized: sized)) }
        }
    }
    private func row(_ tab: TabArrangement.Tab) -> some View {
        let entry = tab.entry, view = entry.dressings.reduce(AnyView(AnyView(anyView: entry.label).labelStyle(.titleAndIcon).lineLimit(1))) { $1($0, false) }
        return NavigationLink(value: Key(id: tab.id)) { view }.badge(entry.badge.map { Text(verbatim: $0) }).modifier(TabWords(entry: entry)).accessibilityAddTraits(entry.isDisabled ? .isButton : []).disabled(entry.isDisabled)
    }
}
/// Shows the page of a tab, which the tab view has made.
private struct TabHost: PrimitiveModifier {
    let name: String?
    let page: () -> LayoutItem?
    let sized: (CGSize) -> Void
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { TabHostItem(self, inner, node) }
}
@MainActor private final class TabHostItem: ModifierItem<TabHost> {
    override var parts: [LayoutItem] { modifier.page().map { [$0] } ?? [] }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions(by: modifier.page()?.measure(proposal) ?? .zero) }
    override var barTraits: BarTraits {
        var traits = modifier.page()?.barTraits ?? BarTraits()
        // It is called what its tab is, unless it says more.
        traits.title = traits.title ?? modifier.name
        traits.mode = traits.mode ?? .inline
        return traits
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard let page = modifier.page() else { return }
        modifier.sized(frame.size)
        let offered = ProposedViewSize(frame.size), size = page.measure(offered)
        page.render(CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
    }
}
