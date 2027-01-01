import Foundation

/// Shows what stays small under a finger large in the middle of the window, as long as the finger stays.
@MainActor final class LargeContent {
    private var shown: (view: any View, source: _ViewNode)?
    private let side = SideView()
    private unowned let graph: ViewGraph
    init(_ graph: ViewGraph) { self.graph = graph }

    func show(_ view: any View, from source: _ViewNode) { change((view, source)) }
    func hide(_ source: _ViewNode) { if shown?.source === source { change(nil) } }
    private func change(_ next: (view: any View, source: _ViewNode)?) {
        side.unmount()
        shown = next
        graph.invalidateLayout()
        graph.backend.requestUpdate()
    }
    /// Over everything else. It is a picture of what is under the finger, which a screen reader has already.
    func render(_ pass: inout RenderPass, _ area: CGRect) {
        guard let shown, shown.source.isMounted else { return }
        let room = ProposedViewSize(width: min(area.width - 48, 320), height: area.height - 48), item = side.item(LargeContentPanel(content: shown.view), .center, shown.source), size = item.measure(room)
        pass.add(item.elementID("large content"), "view", CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height),
                 ["touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored")]) { item.render(CGRect(origin: .zero, size: size), room, &$0) }
    }
}
private struct LargeContentPanel: View {
    let content: any View
    var body: some View {
        VStack(spacing: 18) { AnyView(content) }.labelStyle(LargeContentLabelStyle()).multilineTextAlignment(.center).font(.system(size: 34, weight: .semibold)).foregroundStyle(Color.primary)
            .padding(28).frame(minWidth: 200, minHeight: 200).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 32))
    }
}
private struct LargeContentLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { VStack(spacing: 18) { configuration.icon.font(.system(size: 92)); configuration.title } }
}
/// The name of a control and its symbol, where the app has nothing else to show of it.
private struct LargeContentName: View {
    let name: String, symbol: Image?
    var body: some View { if let symbol { Label { Text(verbatim: name) } icon: { symbol } } else { Text(verbatim: name) } }
}

private struct LargeContentModifier: PrimitiveModifier {
    let content: (any View)?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { LargeContentItem(self, inner, node) }
}
@MainActor private final class LargeContentItem: ModifierItem<LargeContentModifier> {
    /// The control that a finger lifted over it presses, and what is shown of it.
    private var control: (() -> Void)?, name = "", symbol: Image?
    private let hold = Hold()
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let isOffered = node.environment.accessibilityLargeContentViewerEnabled
        wrap(frame, proposal, &pass, [:], handlers: isOffered ? hold.handlers { [weak self] in self?.press($0, frame.size) } : [:])
        guard isOffered else { return }
        let element = pass.elements[pass.elements.count - 1], controls = element.controls
        (control, name, symbol) = (controls.count == 1 ? controls[0].press : nil, element.controlName ?? "", element.firstSymbol?.image)
    }
    private func press(_ event: ElementEvent, _ size: CGSize) {
        switch event.state {
        case 0: graph.largeContent.show(modifier.content ?? LargeContentName(name: name, symbol: symbol), from: node)
        case 2:
            graph.largeContent.hide(node)
            if CGRect(origin: .zero, size: size).contains(event.location) { control?() }
        default: break
        }
    }
    override func unmount() {
        super.unmount()
        graph.largeContent.hide(node)
    }
}
extension View {
    /// A long touch shows the view's name and symbol large, for who has text shown at one of the sizes for accessibility.
    nonisolated public func accessibilityShowsLargeContentViewer() -> some View { modifier(LargeContentModifier(content: nil)) }
    nonisolated public func accessibilityShowsLargeContentViewer<V: View>(@ViewBuilder _ largeContentView: () -> V) -> some View { modifier(LargeContentModifier(content: largeContentView())) }
}
