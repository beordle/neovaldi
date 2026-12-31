import Foundation

/// What a wheel does to a view that is not scrolled by it, such as a map.
struct PointerWheelModifier: PrimitiveModifier {
    nonisolated(unsafe) let action: (CGPoint, CGSize) -> Void
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { PointerWheelItem(self, inner, node) }
}
/// The engine says when the pointer comes over it, as it does for a view that wants to know that: whatever lies over the view keeps the wheel from it.
@MainActor private final class PointerWheelItem: ModifierItem<PointerWheelModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let isEnabled = node.environment.isEnabled, place = pass.place(of: frame)
        wrap(frame, proposal, &pass, [:], handlers: isEnabled ? ["onHoverChange": { _ in }] : [:])
        guard isEnabled else { return }
        pass.elements[pass.elements.count - 1].hearsWheel = { [weak self] point, turn in self?.modifier.action(place.now.coordinates.inside(point), turn) }
    }
}
extension View {
    /// Told where in the view a wheel was turned, and by how many points a page would be scrolled. It scrolls nothing then.
    package nonisolated func onWheel(perform action: @escaping (_ point: CGPoint, _ turn: CGSize) -> Void) -> some View { modifier(PointerWheelModifier(action: action)) }
}
extension HostingSession {
    /// A wheel was turned at this point of the window. Whether it was for a view that knows what to do with it.
    public func wheel(at point: CGPoint, by turn: CGSize) -> Bool {
        guard let hears = wheelHearer else { return false }
        hears(point, turn)
        StoredEntry.refreshAll()
        return true
    }
}
