import Foundation

public struct ToolbarItemPlacement: Sendable {
    enum Side: Sendable { case leading, middle, trailing, bottom }
    let side: Side
    var isStrong = false
    public static let automatic = ToolbarItemPlacement(side: .trailing), principal = ToolbarItemPlacement(side: .middle)
    public static let navigation = ToolbarItemPlacement(side: .leading), topBarLeading = ToolbarItemPlacement(side: .leading)
    public static let primaryAction = ToolbarItemPlacement(side: .trailing), topBarTrailing = ToolbarItemPlacement(side: .trailing)
    public static let secondaryAction = ToolbarItemPlacement(side: .trailing), destructiveAction = ToolbarItemPlacement(side: .trailing)
    public static let confirmationAction = ToolbarItemPlacement(side: .trailing, isStrong: true)
    public static let cancellationAction = ToolbarItemPlacement(side: .leading)
    public static let bottomBar = ToolbarItemPlacement(side: .bottom), status = ToolbarItemPlacement(side: .bottom)
}

public struct _ToolbarEntry {
    let placement: ToolbarItemPlacement
    let view: any View
}
@MainActor @preconcurrency public protocol ToolbarContent {
    var _entries: [_ToolbarEntry] { get }
}
public struct ToolbarItem<ID, Content: View>: ToolbarContent {
    nonisolated(unsafe) let entry: _ToolbarEntry
    public var _entries: [_ToolbarEntry] { [entry] }
}
extension ToolbarItem where ID == () {
    nonisolated public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) { entry = _ToolbarEntry(placement: placement, view: content()) }
}
public struct ToolbarItemGroup<Content: View>: ToolbarContent {
    nonisolated(unsafe) let entry: _ToolbarEntry
    nonisolated public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) {
        entry = _ToolbarEntry(placement: placement, view: HStack(spacing: 16, content: content))
    }
    public var _entries: [_ToolbarEntry] { [entry] }
}
public struct _ToolbarContents: ToolbarContent { nonisolated(unsafe) public let _entries: [_ToolbarEntry] }
extension Optional: ToolbarContent where Wrapped: ToolbarContent { public var _entries: [_ToolbarEntry] { self?._entries ?? [] } }
extension _ConditionalContent: ToolbarContent where TrueContent: ToolbarContent, FalseContent: ToolbarContent {
    public var _entries: [_ToolbarEntry] {
        switch storage {
        case .yes(let content): content._entries
        case .no(let content): content._entries
        }
    }
}
@resultBuilder @MainActor public struct ToolbarContentBuilder {
    public static func buildExpression<Content: ToolbarContent>(_ content: Content) -> Content { content }
    public static func buildBlock<each Content: ToolbarContent>(_ content: repeat each Content) -> _ToolbarContents {
        var entries: [_ToolbarEntry] = []
        repeat entries += (each content)._entries
        return _ToolbarContents(_entries: entries)
    }
    public static func buildIf<Content: ToolbarContent>(_ content: Content?) -> Content? { content }
    public static func buildEither<T: ToolbarContent, F: ToolbarContent>(first: T) -> _ConditionalContent<T, F> { _ConditionalContent(.yes(first)) }
    public static func buildEither<T: ToolbarContent, F: ToolbarContent>(second: F) -> _ConditionalContent<T, F> { _ConditionalContent(.no(second)) }
}

public struct NavigationBarItem { public enum TitleDisplayMode: Sendable { case automatic, inline, large } }

/// What a view says about the bar of the navigation stack that it is in.
@MainActor struct BarTraits {
    var title: String?
    var mode: NavigationBarItem.TitleDisplayMode?
    var items: [(placement: ToolbarItemPlacement, item: LayoutItem)] = []
}
private struct BarModifier: PrimitiveModifier {
    var title: String?
    var mode: NavigationBarItem.TitleDisplayMode?
    var entries: [_ToolbarEntry] = []
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { BarModifierItem(self, inner, node) }
}
@MainActor private final class BarModifierItem: ModifierItem<BarModifier> {
    private var sides: [SideView] = []
    override var barTraits: BarTraits {
        var traits = inner.barTraits
        traits.title = traits.title ?? modifier.title
        traits.mode = traits.mode ?? modifier.mode
        while sides.count > modifier.entries.count { sides.removeLast().unmount() }
        while sides.count < modifier.entries.count { sides.append(SideView()) }
        for (side, entry) in zip(sides, modifier.entries) {
            let view = AnyView(entry.view).buttonStyle(BarButtonStyle(isStrong: entry.placement.isStrong))
            traits.items.append((entry.placement, side.item(view, .center, node)))
        }
        return traits
    }
    override func unmount() { sides.forEach { $0.unmount() } }
}
private struct BarButtonStyle: ButtonStyle {
    let isStrong: Bool
    func makeBody(configuration: Configuration) -> some View {
        DefaultButtonStyle().makeBody(configuration: configuration).fontWeight(isStrong ? .semibold : nil).frame(minWidth: 44, minHeight: 44)
    }
}

extension View {
    nonisolated public func navigationTitle(_ title: Text) -> some View { modifier(BarModifier(title: title.text)) }
    nonisolated public func navigationTitle(_ titleKey: LocalizedStringKey) -> some View { modifier(BarModifier(title: titleKey.text)) }
    @_disfavoredOverload
    nonisolated public func navigationTitle<S: StringProtocol>(_ title: S) -> some View { modifier(BarModifier(title: String(title))) }
    nonisolated public func navigationBarTitleDisplayMode(_ displayMode: NavigationBarItem.TitleDisplayMode) -> some View { modifier(BarModifier(mode: displayMode)) }
    nonisolated public func toolbar<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        modifier(BarModifier(entries: [_ToolbarEntry(placement: .automatic, view: content())]))
    }
    public func toolbar<Content: ToolbarContent>(@ToolbarContentBuilder content: () -> Content) -> some View { modifier(BarModifier(entries: content()._entries)) }
}

/// A view under a bar with its title and buttons.
public struct NavigationStack<Data, Root: View>: View {
    nonisolated(unsafe) let root: Root
    public var body: some View { BarredView(content: root) }
}
extension NavigationStack where Data == Never {
    nonisolated public init(@ViewBuilder root: () -> Root) { self.root = root() }
}

private struct BarredView<Content: View>: ContainerView {
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { BarredItem(node) }
}
@MainActor private final class BarredItem<Content: View>: LayoutItem {
    private let bar: CGFloat = 44, largeTitle: CGFloat = 52, margin: CGFloat = 16
    private unowned let node: ContainerNode<BarredView<Content>>
    private lazy var content = OverlapItem(graph) { [unowned node] in node.content.items }
    init(_ node: ContainerNode<BarredView<Content>>) {
        self.node = node
        super.init(node.graph)
    }
    private func top(_ traits: BarTraits) -> CGFloat {
        guard traits.title != nil || traits.items.contains(where: { $0.placement.side != .bottom }) else { return 0 }
        return bar + (traits.title != nil && traits.mode != .inline ? largeTitle : 0)
    }
    private func bottom(_ traits: BarTraits) -> CGFloat { traits.items.contains { $0.placement.side == .bottom } ? bar : 0 }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let traits = content.barTraits, bars = top(traits) + bottom(traits)
        let inside = content.measure(ProposedViewSize(width: proposal.width, height: proposal.height.map { max($0 - bars, 0) }))
        return CGSize(width: proposal.width ?? inside.width, height: proposal.height ?? inside.height + bars)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let traits = content.barTraits, top = top(traits), bottom = bottom(traits), environment = node.environment
        let room = CGRect(x: frame.minX, y: frame.minY + top, width: frame.width, height: max(frame.height - top - bottom, 0))
        let offered = ProposedViewSize(room.size), size = content.measure(offered)
        content.render(CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)

        let line = frame.minY + bar / 2
        var left = frame.minX + margin, right = frame.maxX - margin
        func put(_ item: LayoutItem, x: (CGSize) -> CGFloat, y: CGFloat) -> CGSize {
            let offered = ProposedViewSize(width: nil, height: bar), size = item.measure(offered)
            item.render(CGRect(x: x(size), y: y - size.height / 2, width: size.width, height: size.height), offered, &pass)
            return size
        }
        for (_, item) in traits.items.filter({ $0.placement.side == .leading }) { left += put(item, x: { _ in left }, y: line).width + 8 }
        for (_, item) in traits.items.filter({ $0.placement.side == .trailing }).reversed() { right -= put(item, x: { right - $0.width }, y: line).width + 8 }
        let principal = traits.items.filter { $0.placement.side == .middle }
        for (_, item) in principal { _ = put(item, x: { frame.midX - $0.width / 2 }, y: line) }
        let low = traits.items.filter { $0.placement.side == .bottom }
        for (index, entry) in low.enumerated() {
            _ = put(entry.item, x: { frame.minX + (CGFloat(index) + 0.5) * frame.width / CGFloat(low.count) - $0.width / 2 }, y: frame.maxY - bar / 2)
        }

        guard let title = traits.title, !title.isEmpty else { return }
        func label(_ font: Font, _ purpose: String, _ place: (TextMeasure) -> CGRect) {
            let measure = graph.backend.measureText(title, font: font.attribute, maxWidth: nil, maxLines: 1, letterSpacing: 0)
            pass.add(elementID(purpose), "label", place(measure), ["value": .string(title), "font": .string(font.attribute), "numberOfLines": .number(1),
                                                                    "color": .string(Color.primary.resolved(in: environment).css)])
        }
        if traits.mode == .inline {
            guard principal.isEmpty else { return }
            label(.headline, "title") { measure in
                // In the middle where that is free, else between the buttons.
                let width = min(measure.size.width, max(right - left, 0))
                let x = min(max(frame.midX - width / 2, left), max(right - width, left))
                return CGRect(x: x, y: line - measure.size.height / 2, width: width, height: measure.size.height)
            }
        } else {
            label(.largeTitle.bold(), "large title") { measure in
                CGRect(x: frame.minX + margin, y: frame.minY + bar + (largeTitle - measure.size.height) / 2, width: min(measure.size.width, max(frame.width - 2 * margin, 0)), height: measure.size.height)
            }
        }
    }
}
