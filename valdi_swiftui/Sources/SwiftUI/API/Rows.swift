import Foundation

/// What the collection that a row was made from lets the user do with it.
struct RowEdit {
    /// The place of the row in the collection.
    let index: Int
    let delete: (() -> Void)?
    let move: ((IndexSet, Int) -> Void)?
}
/// What a row of a list says about itself.
@MainActor struct RowTraits {
    struct Lines { var top, bottom: Visibility?; var topTint, bottomTint: Color? }
    struct Actions {
        /// From the edge inwards.
        let parts: [LayoutItem]
        let allowsFullSwipe: Bool
        /// These, and further from the edge the others.
        func and(_ others: Actions?) -> Actions { Actions(parts: parts + (others?.parts ?? []), allowsFullSwipe: allowsFullSwipe) }
    }
    var insets = Insets()
    var background: LayoutItem?
    /// What stands at the end of the row: how many there are, and behind that the arrow of a link.
    var badge, arrow: LayoutItem?
    /// What a swipe to either side shows behind it.
    var leading, trailing: Actions?
    /// What a tap on the row does, and the value that it stands for in the selection of its list.
    var tap: (() -> Void)?
    var value: AnyHashable?
    var isLink = false
    /// It is a link whose page shows beside it.
    var isOpen = false
    var edit: RowEdit?
    /// The way to delete that every row of such a collection has, unless it has actions of its own or may not go.
    var deletion: (() -> Actions?)?
    var isDeleteDisabled = false, isMoveDisabled = false, isSelectionDisabled = false
    var lines = Lines(), sectionLines = Lines()
    var indent: CGFloat = 0

    struct Insets { var top, leading, bottom, trailing: CGFloat? }
    /// Those of a row that has several views in it: a link among them is one of the whole row, and so is what stands at its end.
    init(of parts: [LayoutItem] = []) {
        for part in parts {
            let traits = part.rowTraits
            if traits.isLink, !isLink { (tap, value, isLink, isOpen, arrow) = (traits.tap, traits.value, true, traits.isOpen, traits.arrow) }
            badge = badge ?? traits.badge
        }
    }
}
struct RowModifier: PrimitiveModifier {
    enum Part {
        case insets(RowTraits.Insets), background(any View), badge(any View), arrow(any View), actions(any View, HorizontalEdge, allowsFullSwipe: Bool), tap((() -> Void)?, value: AnyHashable?, isOpen: Bool), edit(RowEdit), indent(CGFloat)
        case deleteDisabled(Bool), moveDisabled(Bool), selectionDisabled(Bool)
        case line(Visibility, VerticalEdge.Set, ofSection: Bool), lineTint(Color?, VerticalEdge.Set, ofSection: Bool)
    }
    let part: Part
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { RowItem(self, inner, node) }
}
@MainActor private final class RowItem: ModifierItem<RowModifier> {
    private let side = SideView()
    private func actions(_ view: any View, _ allowsFullSwipe: Bool) -> RowTraits.Actions? {
        _ = side.item(view, .center, node)
        return side.parts.isEmpty ? nil : .init(parts: side.parts, allowsFullSwipe: allowsFullSwipe)
    }
    override var rowTraits: RowTraits {
        var traits = inner.rowTraits
        switch modifier.part {
        case .insets(let insets):
            traits.insets = .init(top: traits.insets.top ?? insets.top, leading: traits.insets.leading ?? insets.leading, bottom: traits.insets.bottom ?? insets.bottom, trailing: traits.insets.trailing ?? insets.trailing)
        case .background(let view): if traits.background == nil { traits.background = side.item(view, .center, node) }
        case .badge(let view): traits.badge = traits.badge ?? side.item(view, .center, node)
        case .arrow(let view): traits.arrow = side.item(view, .center, node)
        case .actions(let view, .leading, let isFull): let own = actions(view, isFull); traits.leading = traits.leading?.and(own) ?? own
        case .actions(let view, .trailing, let isFull): let own = actions(view, isFull); traits.trailing = traits.trailing?.and(own) ?? own
        case .tap(let tap, let value, let isOpen): (traits.tap, traits.value, traits.isLink, traits.isOpen) = (tap, value, true, isOpen)
        case .indent(let indent): traits.indent += indent
        case .edit(let edit):
            traits.edit = edit
            if let delete = edit.delete { traits.deletion = { [unowned self] in actions(DeleteButton(action: delete), true) } }
        case .deleteDisabled(let isDisabled): traits.isDeleteDisabled = traits.isDeleteDisabled || isDisabled
        case .moveDisabled(let isDisabled): traits.isMoveDisabled = traits.isMoveDisabled || isDisabled
        case .selectionDisabled(let isDisabled): traits.isSelectionDisabled = traits.isSelectionDisabled || isDisabled
        case .line(let visibility, let edges, let ofSection):
            change(&traits, ofSection) { if edges.contains(.top) { $0.top = $0.top ?? visibility }; if edges.contains(.bottom) { $0.bottom = $0.bottom ?? visibility } }
        case .lineTint(let color, let edges, let ofSection):
            change(&traits, ofSection) { if edges.contains(.top) { $0.topTint = $0.topTint ?? color }; if edges.contains(.bottom) { $0.bottomTint = $0.bottomTint ?? color } }
        }
        return traits
    }
    private func change(_ traits: inout RowTraits, _ ofSection: Bool, _ change: (inout RowTraits.Lines) -> Void) { if ofSection { change(&traits.sectionLines) } else { change(&traits.lines) } }
    override func unmount() { side.unmount() }
}
private struct DeleteButton: View {
    let action: () -> Void
    @Environment(\.locale) private var locale
    var body: some View {
        Button(role: .destructive) { withAnimation { action() } } label: { Label(locale.identifier.hasPrefix("zh") ? "删除" : "Delete", systemImage: "trash") }.buttonStyle(SwipeButtonStyle())
    }
}

extension View {
    nonisolated public func listRowInsets(_ insets: EdgeInsets?) -> some View {
        modifier(RowModifier(part: .insets(.init(top: insets?.top, leading: insets?.leading, bottom: insets?.bottom, trailing: insets?.trailing))))
    }
    nonisolated public func listRowInsets(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View {
        modifier(RowModifier(part: .insets(.init(top: edges.contains(.top) ? length : nil, leading: edges.contains(.leading) ? length : nil, bottom: edges.contains(.bottom) ? length : nil,
                                                 trailing: edges.contains(.trailing) ? length : nil))))
    }
    nonisolated public func listRowBackground<V: View>(_ view: V?) -> some View { modifier(RowModifier(part: view.map { .background($0) } ?? .insets(.init()))) }
    /// Buttons that a swipe from this edge uncovers, the first one next to the edge. One that goes on does what the first one does.
    nonisolated public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View {
        modifier(RowModifier(part: .actions(content().buttonStyle(SwipeButtonStyle()), edge, allowsFullSwipe: allowsFullSwipe)))
    }
    nonisolated public func deleteDisabled(_ isDisabled: Bool) -> some View { modifier(RowModifier(part: .deleteDisabled(isDisabled))) }
    nonisolated public func moveDisabled(_ isDisabled: Bool) -> some View { modifier(RowModifier(part: .moveDisabled(isDisabled))) }
    nonisolated public func selectionDisabled(_ isDisabled: Bool = true) -> some View { modifier(RowModifier(part: .selectionDisabled(isDisabled))) }
    nonisolated public func listRowSeparator(_ visibility: Visibility, edges: VerticalEdge.Set = .all) -> some View { modifier(RowModifier(part: .line(visibility, edges, ofSection: false))) }
    nonisolated public func listRowSeparatorTint(_ color: Color?, edges: VerticalEdge.Set = .all) -> some View { modifier(RowModifier(part: .lineTint(color, edges, ofSection: false))) }
    /// The lines around the rows of a section, where the style of the list draws them.
    nonisolated public func listSectionSeparator(_ visibility: Visibility, edges: VerticalEdge.Set = .all) -> some View { modifier(EnvironmentModifier(value: visibility) { $0.sectionLines.set($1, nil, edges) }) }
    nonisolated public func listSectionSeparatorTint(_ color: Color?, edges: VerticalEdge.Set = .all) -> some View { modifier(EnvironmentModifier(value: color) { $0.sectionLines.set(nil, $1, edges) }) }
}
struct SwipeButtonStyle: ButtonStyle {
    nonisolated init() {}
    func makeBody(configuration: Configuration) -> some View { SwipeButton(configuration: configuration) }
}
/// A capsule beside the row.
private struct SwipeButton: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.tint) private var tint
    var body: some View {
        configuration.label.labelStyle(.iconOnly).font(.subheadline).foregroundStyle(Color.white).lineLimit(1).padding(.horizontal, 12).frame(minWidth: 66, maxHeight: .infinity)
            .background(configuration.role == .destructive ? AnyShapeStyle(Color.red) : tint ?? AnyShapeStyle(Color(white: 0.56)), in: Capsule())
            .padding(4).opacity(configuration.isPressed ? 0.7 : 1)
    }
}
