import Foundation

/// What a page of a `TabView` says about its tab.
@MainActor struct TabTraits {
    /// How it is drawn while the tab is chosen, and while it is not.
    var label: ((_ isChosen: Bool) -> LayoutItem)?
    var badge: String?
}

@MainActor @preconcurrency public protocol TabContent<TabValue> {
    associatedtype TabValue: Hashable
    var _tabs: [_TabEntry] { get }
}
public struct _TabEntry {
    let value: AnyHashable
    let label: any View
    let content: any View
    var badge: String?
}
public struct Tab<Value: Hashable, Content: View, Label: View>: TabContent {
    public typealias TabValue = Value
    nonisolated(unsafe) let entry: _TabEntry
    public var _tabs: [_TabEntry] { [entry] }
}
extension Tab where Label == DefaultTabLabel {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        entry = _TabEntry(value: value, label: TabLabel(title: titleKey.text, image: systemImage), content: content())
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        entry = _TabEntry(value: value, label: TabLabel(title: String(title), image: systemImage), content: content())
    }
}
/// A title below a symbol.
public struct DefaultTabLabel: View { public var body: Never { fatalError() } }
private struct TabLabel: View {
    let title, image: String
    nonisolated init(title: String, image: String) {
        self.title = title
        self.image = image
    }
    var body: some View { SwiftUI.Label(title, systemImage: image) }
}

public struct _TabContents<Value: Hashable>: TabContent {
    public typealias TabValue = Value
    public let _tabs: [_TabEntry]
}
extension TabContent {
    public func badge(_ count: Int) -> some TabContent<TabValue> { badged(count == 0 ? nil : "\(count)") }
    public func badge(_ label: Text?) -> some TabContent<TabValue> { badged(label?.text) }
    private func badged(_ text: String?) -> _TabContents<TabValue> {
        _TabContents(_tabs: _tabs.map { var tab = $0; tab.badge = text; return tab })
    }
}
@resultBuilder @MainActor public struct TabContentBuilder<Value: Hashable> {
    public static func buildExpression<Content: TabContent>(_ content: Content) -> Content where Content.TabValue == Value { content }
    public static func buildBlock<each Content: TabContent>(_ content: repeat each Content) -> _TabContents<Value> {
        var tabs: [_TabEntry] = []
        repeat tabs += (each content)._tabs
        return _TabContents(_tabs: tabs)
    }
    public static func buildIf<Content: TabContent>(_ content: Content?) -> _TabContents<Value> { _TabContents(_tabs: content?._tabs ?? []) }
    public static func buildEither<Content: TabContent>(first: Content) -> _TabContents<Value> { _TabContents(_tabs: first._tabs) }
    public static func buildEither<Content: TabContent>(second: Content) -> _TabContents<Value> { _TabContents(_tabs: second._tabs) }
}

/// Pages one behind the other, chosen by a bar: below them, or above them where the window is wide.
public struct TabView<SelectionValue: Hashable, Content>: View {
    nonisolated(unsafe) let selection: Binding<SelectionValue>
    nonisolated(unsafe) let pages: any View
    public var body: some View {
        let selection = selection
        TabStack(selected: AnyHashable(selection.wrappedValue), select: { if let value = $0.base as? SelectionValue { selection.wrappedValue = value } }, content: AnyView(pages))
            .environment(\.chosenTab, AnyHashable(selection.wrappedValue))
    }
}
extension TabView where Content: View {
    /// Each view is a page, with a `tabItem` and a `tag`.
    nonisolated public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.selection = selection
        pages = content()
    }
}
extension TabView {
    public init<C: TabContent>(selection: Binding<SelectionValue>, @TabContentBuilder<SelectionValue> content: () -> C) where Content == TabContentBuilder<SelectionValue>, C.TabValue == SelectionValue {
        self.selection = selection
        let tabs = content()._tabs
        pages = ForEach(tabs.map { Page(entry: $0) }) { page in
            LazyPage(value: page.id, content: AnyView(page.entry.content))
                .modifier(TabItemModifier(label: page.entry.label, badge: page.entry.badge)).tag(page.id)
        }
    }
}
private struct Page: Identifiable {
    let entry: _TabEntry
    var id: AnyHashable { entry.value }
}
private enum ChosenTabKey: EnvironmentKey { static var defaultValue: AnyHashable? { nil } }
extension EnvironmentValues { fileprivate var chosenTab: AnyHashable? { get { self[ChosenTabKey.self] } set { self[ChosenTabKey.self] = newValue } } }

/// Made when it is chosen for the first time, and kept from then on.
private struct LazyPage: View {
    let value: AnyHashable
    let content: AnyView
    @Environment(\.chosenTab) private var chosen
    @State private var wasShown = Shown()
    private final class Shown { var value = false }
    var body: some View {
        let isShown = chosen == value
        if isShown { wasShown.value = true }
        return ZStack { if wasShown.value { content } }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(EnvironmentModifier(value: isShown) { ($0.chosenTab, $0.isOnScreen) = (nil, $0.isOnScreen && $1) })
    }
}

private struct TabItemModifier: PrimitiveModifier {
    nonisolated(unsafe) var label: any View
    var badge: String?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { TabItemItem(self, inner, node) }
}
@MainActor private final class TabItemItem: ModifierItem<TabItemModifier> {
    private lazy var side = SideView(graph)
    /// Only the bar knows, when it is laid out.
    private var isChosen = false
    override func bring() {
        let label = AnyView(modifier.label), color = isChosen ? AnyShapeStyle(ChosenTabStyle()) : AnyShapeStyle(Color.primary)
        side.show(label.labelStyle(TabLabelStyle()).foregroundStyle(color).environment(\.isOnScreen, true), .center, node)
    }
    override var tabTraits: TabTraits {
        TabTraits(label: { [unowned self] isChosen in
            if isChosen != self.isChosen {
                self.isChosen = isChosen
                bring()
            }
            return side.item
        }, badge: modifier.badge)
    }
    override func unmount() { side.unmount() }
}
/// The tint, a little lighter on the dark glass of the bar.
private struct ChosenTabStyle: ShapeStyle {
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        let tint = TintShapeStyle()._resolve(in: environment)
        guard environment.colorScheme == .dark, case .color(let color) = tint.paint else { return tint }
        return _ResolvedStyle(paint: .color(color.mixed(with: Color.RGBA(red: 1, green: 1, blue: 1, opacity: color.opacity), by: 0.12)))
    }
}
private struct TabLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        // The titles are on one line, however high their icons are.
        VStack(spacing: 1.8) { configuration.icon.font(.system(size: 22.8, weight: .medium)).symbolVariant(.fill).frame(height: 27); configuration.title.font(.system(size: 10, weight: .medium)).lineLimit(1) }
    }
}
extension View {
    nonisolated public func tabItem<V: View>(@ViewBuilder _ label: () -> V) -> some View { modifier(TabItemModifier(label: label())) }
    nonisolated public func tabViewStyle<S: TabViewStyle>(_ style: S) -> some View { self }
}
/// The bar is where the window has room for it, which is what both of these say.
public protocol TabViewStyle {}
public struct DefaultTabViewStyle: TabViewStyle { nonisolated public init() {} }
public struct SidebarAdaptableTabViewStyle: TabViewStyle { nonisolated public init() {} }
extension TabViewStyle where Self == DefaultTabViewStyle { nonisolated public static var automatic: DefaultTabViewStyle { DefaultTabViewStyle() } }
extension TabViewStyle where Self == SidebarAdaptableTabViewStyle { nonisolated public static var sidebarAdaptable: SidebarAdaptableTabViewStyle { SidebarAdaptableTabViewStyle() } }

private struct TabStack: ContainerView {
    let selected: AnyHashable
    let select: (AnyHashable) -> Void
    let content: AnyView
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { TabStackItem(node) }
}
@MainActor private final class TabStackItem: LayoutItem {
    private let height: CGFloat = 62, margin: CGFloat = 21, each: CGFloat = 92, inset: CGFloat = 4
    /// How far the pane behind the chosen tab reaches over its neighbors.
    private let reach: CGFloat = 6.67
    private unowned let node: ContainerNode<TabStack>
    init(_ node: ContainerNode<TabStack>) {
        self.node = node
        super.init(node.graph)
    }
    private var chosen: LayoutItem? { node.content.items.first { $0.tag() == node.view.selected } ?? node.content.items.first }
    override var barTraits: BarTraits { BarTraits() }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions(by: chosen?.measure(proposal) ?? .zero) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard let chosen else { return }
        let environment = node.environment, isAbove = environment.horizontalSizeClass == .regular
        // From the edge of the window: the bar lies partly beside the safe area.
        let window = pass.safeArea?.outer ?? frame, end = isAbove ? max(window.minY, frame.minY - margin / 2) : max(window.maxY - margin, frame.maxY - margin)
        let taken = chosen.barTraits.hidesTabBar ? 0 : isAbove ? height + margin / 2 : max(frame.maxY - end + height, 0)
        let room = CGRect(x: frame.minX, y: frame.minY + (isAbove ? taken : 0), width: frame.width, height: max(frame.height - taken, 0))
        let offered = ProposedViewSize(room.size), size = chosen.measure(offered), around = pass.safeArea
        // The bar floats: a page's background goes on behind it.
        pass.safeArea = SafeArea(inner: room, outer: around?.outer ?? frame)
        chosen.render(CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
        pass.safeArea = around
        guard taken > 0 else { return }

        let items = node.content.items, width = min(each * CGFloat(items.count), frame.width - 2 * margin), one = (width - 2 * (inset + reach)) / CGFloat(items.count)
        let bar = CGRect(x: frame.midX - width / 2, y: isAbove ? frame.minY + margin / 4 : end - height, width: width, height: height)
        guard case .glass(let glass) = GlassStyle(glass: .regular)._resolve(in: environment).paint else { return }
        pass.add(elementID("tabs"), "LiquidGlassView", bar, glass.attributes.merging(["borderRadius": .number(Double(height / 2)), "squircleN": .number(4), "accessibilityCategory": .string("tab-list")]) { a, _ in a },
                 // What lies between the tabs is the bar's, not the page's behind it.
                 handlers: ["onTap": { _ in }]) { inside in
            if let index = items.firstIndex(where: { $0 === chosen }) {
                inside.add(elementID("thumb"), "view", CGRect(x: inset + CGFloat(index) * one, y: inset, width: one + 2 * reach, height: height - 2 * inset), [
                    "background": .string(Color.tabThumb.resolved(in: environment).css), "borderRadius": .number(Double(height / 2 - inset)), "squircleN": .number(4), "touchEnabled": .bool(false),
                ])
            }
            for (index, item) in items.enumerated() {
                let traits = item.tabTraits, tag = item.tag(), place = CGRect(x: inset + reach + CGFloat(index) * one, y: 0, width: one, height: height)
                let handlers: [String: Element.Handler] = ["onTap": { [unowned node] _ in
                    if let tag, tag != node.view.selected { withAnimation(.snappy(duration: 0.3)) { node.view.select(tag) } }
                }]
                inside.add(item.elementID("tab"), "view", place, [
                    "accessibilityCategory": .string("button"), "accessibilityStateSelected": .bool(item === chosen),
                ], handlers: handlers) { tab in
                    let offered = ProposedViewSize(width: one - 4, height: height), label = traits.label?(item === chosen), size = label?.measure(offered) ?? .zero
                    label?.render(CGRect(x: (one - size.width) / 2, y: (height - size.height) / 2, width: size.width, height: size.height), offered, &tab)
                    guard let badge = traits.badge else { return }
                    let font = Font.system(size: 11, weight: .semibold).attribute, text = graph.backend.measureText(badge, font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size
                    let pill = CGRect(x: one / 2 + 6, y: 5, width: max(text.width + 8, 17), height: 17)
                    tab.add(item.elementID("badge"), "view", pill, ["background": .string(Color.red.resolved(in: environment).css), "borderRadius": .number(8.5), "squircleN": .number(2)]) {
                        $0.add(item.elementID("badge text"), "label", CGRect(x: (pill.width - text.width) / 2, y: (17 - text.height) / 2, width: text.width, height: text.height),
                               ["value": .string(badge), "font": .string(font), "color": .string("white"), "numberOfLines": .number(1)])
                    }
                }
                if inside.elements.last?.attributes["accessibilityLabel"] == nil, let name = inside.elements.last?.controlName {
                    inside.elements[inside.elements.count - 1].attributes["accessibilityLabel"] = .string(name)
                }
            }
        }
    }
}
