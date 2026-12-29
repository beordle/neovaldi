import Foundation

/// Cuts a view to a shape.
private struct ClipModifier<S: Shape>: PrimitiveModifier {
    let shape: S
    let isEvenOdd: Bool
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ClipItem(self, inner, node) }
}
@MainActor private final class ClipItem<S: Shape>: ModifierItem<ClipModifier<S>> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let path = modifier.shape.path(of: frame, pass), whole = CGRect(origin: .zero, size: frame.size)
        // The engine cuts to boxes by itself, and shows glass in them.
        if let (box, corners) = path.box {
            return pass.add(elementID("view"), "view", box.offsetBy(dx: frame.minX, dy: frame.minY), corners.attributes.merging(["slowClipping": .bool(true)]) { a, _ in a }) {
                inner.render(whole.offsetBy(dx: -box.minX, dy: -box.minY), proposal, &$0)
            }
        }
        pass.add(elementID("cut out"), "view", frame, ["isolated": .bool(true)]) { inside in
            inner.render(whole, proposal, &inside)
            mask(&inside, whole, "clip") { draw(path, _ResolvedStyle(paint: .color(.mask)), whole, &$0, purpose: "clip", isEvenOdd: modifier.isEvenOdd) }
        }
    }
}
/// Leaves of a view what another one covers, and as much of it as that is opaque.
private struct MaskModifier: PrimitiveModifier {
    let mask: any View
    let alignment: Alignment
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { MaskItem(self, inner, node) }
}
@MainActor private final class MaskItem: ModifierItem<MaskModifier> {
    private let side = SideView()
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let whole = CGRect(origin: .zero, size: frame.size)
        pass.add(elementID("masked"), "view", frame, ["isolated": .bool(true)]) { inside in
            inner.render(whole, proposal, &inside)
            mask(&inside, whole, "mask") { side.render(modifier.mask, modifier.alignment, node, whole, &$0) }
            // It is not there for a screen reader.
            inside.elements[inside.elements.count - 1].attributes["accessibilityNavigation"] = .string("ignored")
        }
    }
    override func unmount() { side.unmount() }
}
extension SideView {
    /// Offers a view a frame, and puts it there where the guides of an alignment meet.
    func render(_ view: any View, _ alignment: Alignment, _ owner: _ViewNode, _ frame: CGRect, _ pass: inout RenderPass) {
        let item = item(view, alignment, owner), inside = ProposedViewSize(frame.size), content = item.dimensions(inside)
        let box = ViewDimensions(item: LayoutItem(owner.graph), size: frame.size, proposal: inside)
        let origin = CGPoint(x: frame.minX + box[alignment.horizontal] - content[alignment.horizontal], y: frame.minY + box[alignment.vertical] - content[alignment.vertical])
        item.render(CGRect(origin: origin, size: content.size), inside, &pass)
    }
}
extension View {
    nonisolated public func clipped(antialiased: Bool = false) -> some View { clipShape(Rectangle()) }
    nonisolated public func clipShape<S: Shape>(_ shape: S, style: FillStyle = FillStyle()) -> some View { modifier(ClipModifier(shape: shape, isEvenOdd: style.isEOFilled)) }
    nonisolated public func cornerRadius(_ radius: CGFloat, antialiased: Bool = true) -> some View { clipShape(RoundedRectangle(cornerRadius: radius)) }
    nonisolated public func mask<Mask: View>(alignment: Alignment = .center, @ViewBuilder _ mask: () -> Mask) -> some View { modifier(MaskModifier(mask: mask(), alignment: alignment)) }
    @available(*, deprecated) nonisolated public func mask<Mask: View>(_ mask: Mask) -> some View { modifier(MaskModifier(mask: mask, alignment: .center)) }
}
