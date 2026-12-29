import Foundation

public struct ToolbarItemPlacement: Sendable {
    enum Side: Sendable { case leading, middle, trailing, bottom, keyboard }
    let side: Side
    var isStrong = false
    public static let automatic = ToolbarItemPlacement(side: .trailing), principal = ToolbarItemPlacement(side: .middle)
    public static let navigation = ToolbarItemPlacement(side: .leading), topBarLeading = ToolbarItemPlacement(side: .leading)
    public static let primaryAction = ToolbarItemPlacement(side: .trailing), topBarTrailing = ToolbarItemPlacement(side: .trailing)
    public static let secondaryAction = ToolbarItemPlacement(side: .trailing), destructiveAction = ToolbarItemPlacement(side: .trailing)
    public static let confirmationAction = ToolbarItemPlacement(side: .trailing, isStrong: true)
    public static let cancellationAction = ToolbarItemPlacement(side: .leading)
    public static let bottomBar = ToolbarItemPlacement(side: .bottom), status = ToolbarItemPlacement(side: .bottom)
    /// At the bottom while a text is edited: above the keyboard, where there is one.
    public static let keyboard = ToolbarItemPlacement(side: .keyboard)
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
        entry = _ToolbarEntry(placement: placement, view: HStack(spacing: 8, content: content))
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
    var hidesBar: Bool?
    var hidesTabBar = false
    var background: Paint?
    /// The page that is shown over this one, and how to go back from it.
    var next: (page: LayoutItem, back: () -> Void)?
}
extension BarTraits {
    /// What views beside each other say together: the first one that says something counts, and all of their items.
    init(of items: [LayoutItem]) {
        for item in items {
            let other = item.barTraits
            title = title ?? other.title
            mode = mode ?? other.mode
            self.items += other.items
            hidesBar = hidesBar ?? other.hidesBar
            hidesTabBar = hidesTabBar || other.hidesTabBar
            background = background ?? other.background
            next = next ?? other.next
        }
    }
}
extension BarTraits {
    /// Whether a page that says the one has the same bar as with the other.
    func looks(like other: BarTraits) -> Bool {
        title == other.title && mode == other.mode && hidesBar == other.hidesBar && hidesTabBar == other.hidesTabBar && next?.page === other.next?.page
            && items.map { ObjectIdentifier($0.item) } == other.items.map { ObjectIdentifier($0.item) } && (background == nil) == (other.background == nil)
    }
}
private struct BarModifier: PrimitiveModifier {
    var title: String?
    var mode: NavigationBarItem.TitleDisplayMode?
    var entries: [_ToolbarEntry] = []
    var hidesBar: Bool?
    var hidesTabBar = false
    var background: AnyShapeStyle?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { BarModifierItem(self, inner, node) }
}
@MainActor private final class BarModifierItem: ModifierItem<BarModifier> {
    private var sides: [SideView] = []
    override var barTraits: BarTraits {
        var traits = inner.barTraits
        traits.title = traits.title ?? modifier.title
        traits.mode = traits.mode ?? modifier.mode
        traits.hidesBar = traits.hidesBar ?? modifier.hidesBar
        traits.hidesTabBar = traits.hidesTabBar || modifier.hidesTabBar
        traits.background = traits.background ?? modifier.background?._resolve(in: node.environment).paint
        while sides.count > modifier.entries.count { sides.removeLast().unmount() }
        while sides.count < modifier.entries.count { sides.append(SideView()) }
        for (side, entry) in zip(sides, modifier.entries) {
            let view = AnyView(entry.view).buttonStyle(BarButtonStyle(isStrong: entry.placement.isStrong)).environment(\.isInBar, true)
            traits.items.append((entry.placement, side.item(view, .center, node)))
        }
        return traits
    }
    override func unmount() { sides.forEach { $0.unmount() } }
}
private struct BarButtonStyle: ButtonStyle {
    let isStrong: Bool
    func makeBody(configuration: Configuration) -> some View { BarButtonLabel(configuration: configuration, isStrong: isStrong) }
}
/// Written in the color of the text: it stands on glass of its own.
private struct BarButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let isStrong: Bool
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        configuration.label.foregroundStyle(!isEnabled ? Color.tertiary : configuration.role == .destructive ? .red : .primary)
            .opacity(configuration.isPressed ? 0.5 : 1).fontWeight(isStrong ? .semibold : .medium).imageScale(.large).padding(.horizontal, 16).frame(minWidth: 44, minHeight: 44)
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

public struct ToolbarPlacement: Sendable, Equatable {
    let isTabBar: Bool
    public static let navigationBar = ToolbarPlacement(isTabBar: false), tabBar = ToolbarPlacement(isTabBar: true)
}
extension View {
    nonisolated public func toolbar(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        let hides = visibility == .hidden
        return modifier(BarModifier(hidesBar: visibility != .automatic && bars.contains(.navigationBar) ? hides : nil, hidesTabBar: hides && bars.contains(.tabBar)))
    }
    nonisolated public func toolbarBackground<S: ShapeStyle>(_ style: S, for bars: ToolbarPlacement...) -> some View {
        modifier(BarModifier(background: bars.contains(.navigationBar) ? AnyShapeStyle(style) : nil))
    }
    nonisolated public func toolbarBackground(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        modifier(BarModifier(background: bars.contains(.navigationBar) && visibility == .visible ? AnyShapeStyle(Material.bar) : nil))
    }
    /// A page over this one in the navigation stack that it is in.
    nonisolated public func navigationDestination<V: View>(isPresented: Binding<Bool>, @ViewBuilder destination: () -> V) -> some View {
        modifier(DestinationModifier(isPresented: isPresented, page: isPresented.wrappedValue ? destination() : nil))
    }
    nonisolated public func navigationDestination<D: Hashable, C: View>(item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C) -> some View {
        let isPresented = Binding<Bool>(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return modifier(DestinationModifier(isPresented: isPresented, page: item.wrappedValue.map { destination($0).id($0) }))
    }
}
private struct DestinationModifier: PrimitiveModifier {
    let isPresented: Binding<Bool>
    nonisolated(unsafe) let page: (any View)?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { DestinationItem(self, inner, node) }
}
@MainActor private final class DestinationItem: ModifierItem<DestinationModifier> {
    private var side: SideView?
    override var barTraits: BarTraits {
        var traits = inner.barTraits
        guard let page = modifier.page else {
            side?.unmount()
            side = nil
            return traits
        }
        if side == nil {
            side = SideView()
            if graph.animation == nil { graph.animation = .snappy(duration: 0.35) }
        }
        let back = { [isPresented = modifier.isPresented] in withAnimation(.snappy(duration: 0.35)) { isPresented.wrappedValue = false } }
        traits.next = traits.next ?? (side!.item(AnyView(page).environment(\.dismiss, DismissAction(action: back)), .center, node), back)
        return traits
    }
    override func unmount() { side?.unmount() }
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
    /// The row of its buttons, and the room below it.
    private let row: CGFloat = 44, below: CGFloat = 10
    private var overhead: CGFloat { node.environment.isInSheet ? 16 : 0 }
    private var bar: CGFloat { overhead + row + below }
    private let largeTitle: CGFloat = 52, margin: CGFloat = 16
    private unowned let node: ContainerNode<BarredView<Content>>
    private lazy var content = OverlapItem(graph) { [unowned node] in node.content.items }
    init(_ node: ContainerNode<BarredView<Content>>) {
        self.node = node
        super.init(node.graph)
        node.container = container
    }
    private lazy var container = LayoutContainer(graph)
    private func top(_ traits: BarTraits) -> CGFloat {
        if traits.hidesBar == true { return 0 }
        guard traits.title != nil || traits.items.contains(where: { [.leading, .middle, .trailing].contains($0.placement.side) }) else { return 0 }
        return bar + (traits.title?.isEmpty == false && traits.mode != .inline ? largeTitle : 0)
    }
    private var lowSide: ToolbarItemPlacement.Side { graph.isEditingText ? .keyboard : .bottom }
    private func bottom(_ traits: BarTraits) -> CGFloat { traits.items.contains { $0.placement.side == lowSide } ? row : 0 }
    override var barTraits: BarTraits {
        // A tab bar around it asks the page that shows.
        var traits = BarTraits(), page = content.barTraits
        while let next = page.next { page = next.page.barTraits }
        traits.hidesTabBar = page.hidesTabBar
        return traits
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let traits = content.barTraits, bars = top(traits) + bottom(traits)
        let inside = content.measure(ProposedViewSize(width: proposal.width, height: proposal.height.map { max($0 - bars, 0) }))
        return CGSize(width: proposal.width ?? inside.width, height: proposal.height ?? inside.height + bars)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        var page: LayoutItem = content, traits = content.barTraits
        show(page, traits, nil, frame, &pass)
        while let next = traits.next {
            page = next.page
            traits = page.barTraits
            // It covers the page before it, with what lies beside the safe area.
            let whole = pass.safeArea.map { $0.outer.union(frame) } ?? frame, inside = frame.offsetBy(dx: -whole.minX, dy: -whole.minY)
            pass.add(page.elementID("page"), "view", whole, ["background": .string(Color.background.resolved(in: node.environment).css)], handlers: ["onTap": { _ in }],
                     entering: ["translationX": .number(Double(whole.width))]) { show(page, traits, next.back, inside, &$0) }
        }
    }
    private func show(_ content: LayoutItem, _ traits: BarTraits, _ back: (() -> Void)?, _ frame: CGRect, _ pass: inout RenderPass) {
        let top = traits.hidesBar == true ? 0 : max(self.top(traits), back == nil ? 0 : bar), bottom = bottom(traits)
        let room = CGRect(x: frame.minX, y: frame.minY + top, width: frame.width, height: max(frame.height - top - bottom, 0))
        let offered = ProposedViewSize(room.size), size = content.measure(offered), around = pass.safeArea
        container.size = room.size
        pass.safeArea = SafeArea(inner: room, outer: around?.outer ?? frame)
        content.render(CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
        pass.safeArea = around
        // Some views are only made, or chosen, once their place is known.
        if !content.barTraits.looks(like: traits) { graph.layOutAgain() }
        let low = traits.items.filter { $0.placement.side == lowSide }
        for (index, entry) in low.enumerated() {
            _ = put(entry.item, x: { frame.minX + (CGFloat(index) + 0.5) * frame.width / CGFloat(low.count) - $0.width / 2 }, y: frame.maxY - row / 2, onGlass: true, &pass)
        }
        guard top > 0 else { return }
        if let paint = traits.background {
            let above = around.map { min($0.outer.minY, frame.minY) } ?? frame.minY
            content.draw(Path(CGRect(x: 0, y: 0, width: frame.width, height: frame.minY + top - above)), _ResolvedStyle(paint: paint), CGRect(x: frame.minX, y: above, width: frame.width, height: frame.minY + top - above), &pass, purpose: "bar")
        }

        pass.add(content.elementID("navigation bar"), "view", CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: top), ["accessibilityCategory": .string("navigation-bar")]) {
            showBar(content, traits, back, CGSize(width: frame.width, height: top), &$0)
        }
    }
    private func showBar(_ content: LayoutItem, _ traits: BarTraits, _ back: (() -> Void)?, _ size: CGSize, _ pass: inout RenderPass) {
        let frame = CGRect(origin: .zero, size: size), top = size.height, environment = node.environment
        let line = frame.minY + overhead + row / 2
        var left = frame.minX + margin, right = frame.maxX - margin
        if let back {
            let place = CGRect(x: left, y: line - row / 2, width: row, height: row), icon = CGRect(x: 10, y: 10, width: 24, height: 24)
            pane(content.elementID("back pane"), place, &pass)
            pass.add(content.elementID("back"), "view", place, ["accessibilityCategory": .string("button"), "accessibilityLabel": .string(environment.locale.identifier.hasPrefix("zh") ? "返回" : "Back")],
                     handlers: ["onTap": { _ in back() }]) {
                $0.add(content.elementID("back icon"), "shape", icon, [
                    "path": .numbers(SymbolDrawing.path(iconOutlines["chevronLeft"]!, in: CGRect(origin: .zero, size: icon.size)).numbers(icon.size)),
                    "strokeColor": .string(Color.primary.resolved(in: environment).css), "strokeWidth": .number(2.2), "strokeCap": .string("round"), "strokeJoin": .string("round"),
                ])
            }
            left = place.maxX + 8
        }
        for (_, item) in traits.items.filter({ $0.placement.side == .leading }) { left += put(item, x: { _ in left }, y: line, onGlass: true, &pass).width + 8 }
        for (_, item) in traits.items.filter({ $0.placement.side == .trailing }).reversed() { right -= put(item, x: { right - $0.width }, y: line, onGlass: true, &pass).width + 8 }
        let principal = traits.items.filter { $0.placement.side == .middle }
        for (_, item) in principal { _ = put(item, x: { frame.midX - $0.width / 2 }, y: line, &pass) }

        guard let title = traits.title, !title.isEmpty else { return }
        func label(_ font: Font, _ purpose: String, _ place: (TextMeasure) -> CGRect) {
            let measure = graph.backend.measureText(title, font: font.attribute, maxWidth: nil, maxLines: 1, letterSpacing: 0)
            pass.add(content.elementID(purpose), "label", place(measure), ["value": .string(title), "font": .string(font.attribute), "numberOfLines": .number(1),
                                                                    "color": .string(Color.primary.resolved(in: environment).css)])
        }
        if traits.mode == .inline || top < bar + largeTitle {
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
    private func put(_ entry: LayoutItem, x: (CGSize) -> CGFloat, y: CGFloat, onGlass: Bool = false, _ pass: inout RenderPass) -> CGSize {
        let offered = ProposedViewSize(width: nil, height: row), size = entry.measure(offered)
        guard size.width > 0 else { return .zero }
        if onGlass { pane(entry.elementID("pane"), CGRect(x: x(size), y: y - row / 2, width: size.width, height: row), &pass) }
        entry.render(CGRect(x: x(size), y: y - size.height / 2, width: size.width, height: size.height), offered, &pass)
        return size
    }
    private func pane(_ id: UInt32, _ place: CGRect, _ pass: inout RenderPass) {
        let environment = node.environment
        guard case .glass(let glass) = GlassStyle(glass: .regular)._resolve(in: environment).paint else { return }
        pass.add(id, "LiquidGlassView", place, glass.attributes.merging(["borderRadius": .number(Double(row / 2)), "squircleN": .number(4), "touchEnabled": .bool(false)]) { a, _ in a })
    }
}
