import Foundation

/// How a page comes over the one before it, or something presented over what presents it.
public protocol NavigationTransition { var _kind: _NavigationTransitionKind { get } }
public struct _NavigationTransitionKind {
    enum Kind { case automatic, crossFade, zoom(MatchKey) }
    nonisolated(unsafe) let kind: Kind
}
public struct AutomaticNavigationTransition: NavigationTransition {
    public init() {}
    public var _kind: _NavigationTransitionKind { .init(kind: .automatic) }
}
public struct CrossFadeNavigationTransition: NavigationTransition, Sendable {
    public init() {}
    public var _kind: _NavigationTransitionKind { .init(kind: .crossFade) }
}
/// It grows out of a view, and goes back into that.
public struct ZoomNavigationTransition: NavigationTransition {
    nonisolated(unsafe) let key: MatchKey
    public var _kind: _NavigationTransitionKind { .init(kind: .zoom(key)) }
}
public struct AnyNavigationTransition: NavigationTransition {
    public let _kind: _NavigationTransitionKind
    public init(_ transition: some NavigationTransition) { _kind = transition._kind }
}
extension NavigationTransition where Self == AutomaticNavigationTransition { public static var automatic: AutomaticNavigationTransition { .init() } }
extension NavigationTransition where Self == CrossFadeNavigationTransition { public static var crossFade: CrossFadeNavigationTransition { .init() } }
extension NavigationTransition where Self == ZoomNavigationTransition {
    public static func zoom(sourceID: some Hashable, in namespace: Namespace.ID) -> ZoomNavigationTransition { .init(key: MatchKey(id: AnyHashable(sourceID), namespace: namespace)) }
}
extension _NavigationTransitionKind {
    /// Those who asked for less motion see it fade.
    @MainActor func kind(in environment: EnvironmentValues) -> Kind { if case .zoom = kind, environment.accessibilityReduceMotion { .crossFade } else { kind } }
    var known: AnyHashable {
        switch kind {
        case .automatic: 0
        case .crossFade: 1
        case .zoom(let key): key
        }
    }
}

// MARK: The view that it comes out of

public protocol MatchedTransitionSourceConfiguration: Sendable { var _look: _MatchedTransitionSourceLook { get } }
/// What the view looks like while the page grows out of it.
public struct _MatchedTransitionSourceLook: Sendable {
    var background: Color?
    var corner: CGFloat?
    var shadow: (color: Color, radius: CGFloat, x: CGFloat, y: CGFloat)?
}
public struct EmptyMatchedTransitionSourceConfiguration: MatchedTransitionSourceConfiguration {
    init() {}
    public var _look: _MatchedTransitionSourceLook { .init() }
}
private struct ChangedSourceConfiguration: MatchedTransitionSourceConfiguration { let _look: _MatchedTransitionSourceLook }
extension MatchedTransitionSourceConfiguration {
    private func with(_ change: (inout _MatchedTransitionSourceLook) -> Void) -> ChangedSourceConfiguration {
        var look = _look
        change(&look)
        return ChangedSourceConfiguration(_look: look)
    }
    /// It fills the shape on its way from the view to the page.
    public func background(_ style: Color) -> some MatchedTransitionSourceConfiguration { with { $0.background = style } }
    public func clipShape(_ shape: RoundedRectangle) -> some MatchedTransitionSourceConfiguration { with { $0.corner = max(shape.cornerSize.width, shape.cornerSize.height) } }
    public func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some MatchedTransitionSourceConfiguration { with { $0.shadow = (color, radius, x, y) } }
}
extension View {
    /// How it comes on a stack, or as something presented, and goes again.
    nonisolated public func navigationTransition(_ style: some NavigationTransition) -> some View { modifier(NavigationTransitionModifier(kind: style._kind)) }
    nonisolated public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID) -> some View {
        modifier(ZoomSourceModifier(key: MatchKey(id: AnyHashable(id), namespace: namespace), look: .init()))
    }
    nonisolated public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID,
                                                    configuration: (EmptyMatchedTransitionSourceConfiguration) -> some MatchedTransitionSourceConfiguration) -> some View {
        modifier(ZoomSourceModifier(key: MatchKey(id: AnyHashable(id), namespace: namespace), look: configuration(.init())._look))
    }
}
extension ToolbarContent {
    /// What is shown grows out of the button in the bar.
    nonisolated public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID) -> some ToolbarContent {
        let content = UncheckedBox((self, MatchKey(id: AnyHashable(id), namespace: namespace)))
        return _ToolbarContents { content.value.0._entries.map { var entry = $0; entry.zoomSource = content.value.1; return entry } }
    }
}
extension CustomizableToolbarContent {
    nonisolated public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID) -> some CustomizableToolbarContent {
        let content = UncheckedBox((self, MatchKey(id: AnyHashable(id), namespace: namespace)))
        return _CustomizableToolbarContents { content.value.0._entries.map { var entry = $0; entry.zoomSource = content.value.1; return entry } }
    }
}
private struct NavigationTransitionModifier: PrimitiveModifier {
    let kind: _NavigationTransitionKind
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { NavigationTransitionItem(self, inner, node) }
}
@MainActor private final class NavigationTransitionItem: ModifierItem<NavigationTransitionModifier> {
    override var barTraits: BarTraits { var traits = inner.barTraits; traits.transition = modifier.kind; return traits }
    override var presentationTraits: PresentationTraits { var traits = inner.presentationTraits; traits.transition = modifier.kind; return traits }
}
struct ZoomSourceModifier: PrimitiveModifier {
    nonisolated(unsafe) let key: MatchKey
    var look: _MatchedTransitionSourceLook
    /// As round as it can be.
    var isCapsule = false
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ZoomSourceItem(self, inner, node) }
}
@MainActor private final class ZoomSourceItem: ModifierItem<ZoomSourceModifier> {
    /// By which name it is known. The view in its place may have got another one.
    private var key: MatchKey?
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        var look = modifier.look
        if modifier.isCapsule { look.corner = min(frame.width, frame.height) / 2 }
        if let key, key != modifier.key { graph.zooms.leave(key, self) }
        key = modifier.key
        graph.zooms.put(modifier.key, self, of: node, pass.place(of: frame), look)
        // Out of sight while something has grown out of it: that has taken it along. It goes once that covers it, and is back at once, below what comes back to it.
        let isAway = graph.zooms.isOpen(modifier.key), outer = pass.transaction
        if pass.transaction.animation != nil { pass.transaction.animation = isAway ? ZoomFlight.leave : nil }
        pass.add(elementID("source"), "view", frame, ["opacity": .number(isAway ? 0 : 1)]) { inside in
            inside.transaction = outer
            inner.render(CGRect(origin: .zero, size: frame.size), proposal, &inside)
        }
        pass.transaction = outer
    }
    override func unmount() {
        super.unmount()
        if let key { graph.zooms.leave(key, self) }
    }
}
