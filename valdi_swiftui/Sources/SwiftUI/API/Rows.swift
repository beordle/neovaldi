import Foundation

/// What a row of a list says about itself.
@MainActor struct RowTraits {
    var insets: EdgeInsets?
    var background: LayoutItem?
    /// What a swipe to the left shows behind it.
    var actions: LayoutItem?
    /// What a tap on the row does, and the value that it stands for in the selection of its list.
    var tap: (() -> Void)?
    var value: AnyHashable?
}
struct RowModifier: PrimitiveModifier {
    enum Part { case insets(EdgeInsets?), background(any View), actions(any View), tap((() -> Void)?, value: AnyHashable?) }
    let part: Part
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { RowItem(self, inner, node) }
}
@MainActor private final class RowItem: ModifierItem<RowModifier> {
    private let side = SideView()
    override var rowTraits: RowTraits {
        var traits = inner.rowTraits
        switch modifier.part {
        case .insets(let insets): traits.insets = traits.insets ?? insets
        case .background(let view): if traits.background == nil { traits.background = side.item(view, .center, node) }
        case .actions(let view): if traits.actions == nil { traits.actions = side.item(view, .center, node) }
        case .tap(let tap, let value): (traits.tap, traits.value) = (tap, value)
        }
        return traits
    }
    override func unmount() { side.unmount() }
}
public enum HorizontalEdge: Int8, CaseIterable, Sendable { case leading, trailing }

extension View {
    nonisolated public func listRowInsets(_ insets: EdgeInsets?) -> some View { modifier(RowModifier(part: .insets(insets))) }
    nonisolated public func listRowBackground<V: View>(_ view: V?) -> some View { modifier(RowModifier(part: view.map { .background($0) } ?? .insets(nil))) }
    /// Buttons that a swipe to the left uncovers; which of them is meant is always said by a touch.
    nonisolated public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View {
        precondition(edge == .trailing, "Only the trailing edge has actions")
        return modifier(RowModifier(part: .actions(HStack(spacing: 0, content: content).buttonStyle(SwipeButtonStyle()))))
    }
}
private struct SwipeButtonStyle: ButtonStyle {
    nonisolated init() {}
    func makeBody(configuration: Configuration) -> some View { SwipeButton(configuration: configuration) }
}
private struct SwipeButton: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.tint) private var tint
    var body: some View {
        configuration.label.labelStyle(.iconOnly).font(.subheadline).foregroundStyle(Color.white).lineLimit(1).padding(.horizontal, 12).frame(minWidth: 74, maxHeight: .infinity)
            .background(configuration.role == .destructive ? AnyShapeStyle(Color.red) : tint ?? AnyShapeStyle(Color(white: 0.56)), in: Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

public protocol ListStyle { var _isGrouped: Bool { get } }
public struct InsetGroupedListStyle: ListStyle { nonisolated public init() {}; public var _isGrouped: Bool { true } }
public struct PlainListStyle: ListStyle { nonisolated public init() {}; public var _isGrouped: Bool { false } }
extension ListStyle where Self == InsetGroupedListStyle { nonisolated public static var insetGrouped: InsetGroupedListStyle { InsetGroupedListStyle() } }
extension ListStyle where Self == InsetGroupedListStyle { nonisolated public static var automatic: InsetGroupedListStyle { InsetGroupedListStyle() } }
extension ListStyle where Self == PlainListStyle { nonisolated public static var plain: PlainListStyle { PlainListStyle() } }
private enum IsGroupedKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues { var listIsGrouped: Bool { get { self[IsGroupedKey.self] } set { self[IsGroupedKey.self] = newValue } } }
extension View { nonisolated public func listStyle<S: ListStyle>(_ style: S) -> some View { environment(\.listIsGrouped, style._isGrouped) } }
