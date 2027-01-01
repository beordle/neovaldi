import Foundation

extension View {
    /// A column at the end of a wide window, a sheet in a narrow one.
    nonisolated public func inspector<V: View>(isPresented: Binding<Bool>, @ViewBuilder content: () -> V) -> some View { modifier(InspectorModifier(isPresented: isPresented, view: content())) }
    nonisolated public func inspectorColumnWidth(_ width: CGFloat) -> some View { navigationSplitViewColumnWidth(width) }
    nonisolated public func inspectorColumnWidth(min: CGFloat? = nil, ideal: CGFloat, max: CGFloat? = nil) -> some View { navigationSplitViewColumnWidth(min: min, ideal: ideal, max: max) }
}
private struct InspectorModifier<Inspector: View>: ViewModifier {
    let isPresented: Binding<Bool>
    nonisolated(unsafe) let view: Inspector
    @Environment(\.horizontalSizeClass) private var width
    nonisolated init(isPresented: Binding<Bool>, view: Inspector) { (self.isPresented, self.view) = (isPresented, view) }
    func body(content: Content) -> some View {
        let isWide = width == .regular, isPresented = isPresented
        content.modifier(InspectorColumnModifier(isWide: isWide, view: isWide && isPresented.wrappedValue ? view.modifier(PageScope()) : nil))
            .sheet(isPresented: Binding(get: { !isWide && isPresented.wrappedValue }, set: { isPresented.wrappedValue = $0 })) { view }
    }
}
private struct InspectorColumnModifier: PrimitiveModifier {
    /// The page takes all of a wide window, whether the column shows or not.
    let isWide: Bool
    nonisolated(unsafe) let view: (any View)?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { InspectorItem(self, inner, node) }
}

/// Where a column may come beside a page, whether one is there or not.
struct InspectorPlace { let column: InspectorColumn? }
/// The column of an inspector as the page beside it knows it. Both go on under one bar, whose buttons stand over the column.
@MainActor struct InspectorColumn {
    let content: LayoutItem
    fileprivate let owner: InspectorItem
    /// The page keeps this much, as long as the column has what it needs at the least. Measured in one window only, 1032 wide with a sidebar of
    /// 270, where the column got 298 of the 330 that it asked for. Another one, 1376 wide, says that the page is not kept at 45% of the window: beside
    /// a column that got all of its 300 it had 492. Whether it is 464 in every window, or a share of what the two have, neither says.
    private static let page: CGFloat = 464
    private static let usual: CGFloat = 280, line: CGFloat = 1
    /// What the column says of the bar over both goes before what the page says.
    var barTraits: BarTraits { var traits = content.barTraits; traits.columnWidth = nil; return traits }

    /// How wide it is beside a page, where both have `room`.
    func width(in room: CGFloat) -> CGFloat {
        let asked = content.barTraits.columnWidth ?? ColumnWidth(ideal: Self.usual)
        let ideal = min(max(asked.ideal, asked.min ?? 0), asked.max ?? .infinity)
        return max(min(ideal, room - Self.page), asked.min ?? min(ideal, Self.usual)).rounded()
    }
    /// Takes its room from that of the page.
    func part(_ frame: inout CGRect, _ pass: inout RenderPass) -> CGFloat {
        let width = min(width(in: frame.width), frame.width)
        frame.size.width -= width
        pass.safeArea = pass.safeArea.map { around in
            func cut(_ area: CGRect) -> CGRect { CGRect(x: area.minX, y: area.minY, width: max(min(area.maxX, frame.maxX) - area.minX, 0), height: area.height) }
            return SafeArea(inner: cut(around.inner), outer: cut(around.outer), above: around.above, below: around.below, blurs: around.blurs)
        }
        return width
    }
    /// Beside the page, which ends where it begins, to the edges of the window. Its content has the room that `frame` gives it.
    func render(_ frame: CGRect, around: SafeArea?, isUnderBar: Bool, _ pass: inout RenderPass) {
        let outer = around?.outer ?? frame, environment = owner.node.environment
        let right = frame.maxX >= (around?.inner.maxX ?? frame.maxX) - 0.5 ? max(outer.maxX, frame.maxX) : frame.maxX
        let column = CGRect(x: frame.minX, y: min(outer.minY, frame.minY), width: right - frame.minX, height: max(outer.maxY, frame.maxY) - min(outer.minY, frame.minY))
        let aside: [String: AttributeValue] = ["translationX": .number(Double(column.width) * (pass.window.isMirrored ? -1 : 1))]
        pass.add(owner.elementID("inspector"), "view", column, ["slowClipping": .bool(true), "accessibilityPriority": .number(-1), "background": .string(Color.background.resolved(in: environment).css)], entering: aside,
                 leaving: Element.Leaving(attributes: aside, animation: .snappy(duration: 0.35), owner: owner.node)) { inside in
            let room = frame.offsetBy(dx: -column.minX, dy: -column.minY), offered = ProposedViewSize(room.size)
            inside.safeArea = SafeArea(inner: room, outer: CGRect(origin: .zero, size: column.size), blurs: around?.blurs.filter { $0.key == .top || $0.key == .bottom } ?? [.top: 0])
            inside.underBar = isUnderBar ? UnderBar(title: 0, drawTitle: { _, _ in }, scrolled: nil) : nil
            let size = content.measure(offered)
            content.render(CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), offered, &inside)
        }
    }
    /// On the last of the page, which is there before it, and gone with the column.
    func drawLine(at x: CGFloat, _ frame: CGRect, around: SafeArea?, _ pass: inout RenderPass) {
        let top = min(around?.outer.minY ?? frame.minY, frame.minY), bottom = max(around?.outer.maxY ?? frame.maxY, frame.maxY)
        let aside: [String: AttributeValue] = ["opacity": .number(0)]
        pass.add(owner.elementID("inspector line"), "view", CGRect(x: x - Self.line, y: top, width: Self.line, height: bottom - top), ["background": .string(Color.columnLine.resolved(in: owner.node.environment).css), "touchEnabled": .bool(false)],
                 entering: aside, leaving: Element.Leaving(attributes: aside, animation: .snappy(duration: 0.35), owner: owner.node))
    }
}
@MainActor private final class InspectorItem: ModifierItem<InspectorColumnModifier> {
    private let side = SideView()
    private var wasShown: Bool?
    private var column: InspectorColumn? {
        guard let view = modifier.view else {
            side.unmount()
            return nil
        }
        return InspectorColumn(content: side.item(view, .center, node), owner: self)
    }
    override func unmount() {
        super.unmount()
        side.unmount()
    }
    override var barTraits: BarTraits {
        let page = inner.barTraits
        // A stack puts them into its own bar.
        guard !page.isStack, var traits = column?.barTraits else { return page }
        let items = page.items + traits.items
        traits.fill(from: page)
        traits.items = items
        return traits
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        guard modifier.isWide else { return inner.measure(proposal) }
        let size = proposal.width == nil || proposal.height == nil ? inner.measure(proposal) : .zero
        return CGSize(width: proposal.width ?? size.width + (column?.width(in: .infinity) ?? 0), height: proposal.height ?? size.height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard modifier.isWide else { return inner.render(frame, proposal, &pass) }
        let column = column, isStack = inner.barTraits.isStack
        if let wasShown, wasShown != (column != nil), graph.animateUnlessSet(.snappy(duration: 0.35)) { graph.layOutAgain() }
        wasShown = column != nil
        let around = pass.safeArea, under = pass.underBar
        var page = frame
        if isStack { pass.inspector = InspectorPlace(column: column) } else if let column { _ = column.part(&page, &pass) }
        let offered = ProposedViewSize(page.size), size = inner.measure(offered)
        inner.render(CGRect(x: page.midX - size.width / 2, y: page.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
        pass.inspector = nil
        pass.safeArea = around
        guard let column, !isStack else { return }
        // The large title is only that of the page.
        let top = frame.minY - (under?.title ?? 0)
        column.render(CGRect(x: page.maxX, y: top, width: frame.maxX - page.maxX, height: frame.maxY - top), around: around, isUnderBar: under != nil, &pass)
        column.drawLine(at: page.maxX, frame, around: around, &pass)
    }
}
