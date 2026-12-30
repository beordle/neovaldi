import Foundation

/// What a picker has chosen, and how it chooses. Its views say by their tags what they stand for.
struct PickerChoice {
    /// None while several values that it stands for are not the same.
    let selected: AnyHashable?
    let select: (AnyHashable) -> Void
    @MainActor func has(_ item: LayoutItem) -> Bool { selected != nil && item.tag().map(plainTag) == selected }
}
/// A value and an optional that holds it are one choice: the tags of a `ForEach` are its plain identities.
func plainTag(_ tag: AnyHashable) -> AnyHashable { (tag.base as? any OptionalTag)?.value ?? tag }
private protocol OptionalTag { var value: AnyHashable? { get } }
extension Optional: OptionalTag where Wrapped: Hashable { fileprivate var value: AnyHashable? { map { plainTag(AnyHashable($0)) } } }
/// Without the titles of its sections, which in a form and in a menu are one item each.
@MainActor func choices(_ items: [LayoutItem]) -> [LayoutItem] { items.flatMap { ($0 as? SectionItem).map { choices($0.parts) } ?? ($0.tag() == nil ? [] : [$0]) } }

/// The one of its views that is chosen.
struct ChosenView<Content: View>: ContainerView {
    let choice: PickerChoice
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        OverlapItem(node.graph) { [unowned node] in choices(node.content.items).filter { node.view.choice.has($0) } }
    }
}

struct Segments<Content: View>: ContainerView {
    let choice: PickerChoice
    let name: String
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { SegmentsItem(node) }
}
@MainActor private final class SegmentsItem<Content: View>: LayoutItem {
    /// In place of the title of a bar it is a pane of glass, a little higher than the buttons beside it and as wide as its words need.
    private var isGlass: Bool { node.environment.isInMiddleOfBar }
    private var height: CGFloat { if isGlass { 48 } else { switch node.environment.controlSize { case .mini, .small: 28; case .regular: 32; case .large: 40; case .extraLarge: 50 } } }
    private var inset: CGFloat { isGlass ? 4 : 2 }
    private unowned let node: ContainerNode<Segments<Content>>
    init(_ node: ContainerNode<Segments<Content>>) {
        self.node = node
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let items = choices(node.content.items)
        let widest = items.map { $0.measure(.unspecified).width }.max() ?? 0
        let ideal = (widest + (isGlass ? 18 : 24)) * CGFloat(items.count)
        return CGSize(width: proposal.width.map { max(isGlass ? min($0, ideal) : $0, 0) } ?? ideal, height: height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let items = choices(node.content.items), environment = node.environment
        guard !items.isEmpty else { return }
        let each = frame.width / CGFloat(items.count)
        var ground: [String: AttributeValue] = ["background": .string(Color.faintFill.resolved(in: environment).css)], thumb: [String: AttributeValue] = [
            "background": .string(Color.thumb.resolved(in: environment).css), "boxShadow": .string("0 2 6 rgba(0, 0, 0, 0.12)"),
        ]
        if isGlass, case .glass(let glass) = GlassStyle(glass: .regular)._resolve(in: environment).paint {
            (ground, thumb) = (glass.attributes, ["background": .string(Color.tabThumb.resolved(in: environment).css)])
        }
        pass.add(elementID("track"), isGlass ? "LiquidGlassView" : "view", frame, ground.merging([
            "borderRadius": .number(Double(height / 2)), "squircleN": .number(4),
            "opacity": .number(environment.isEnabled ? 1 : 0.5), "accessibilityCategory": .string("radio-group"), "accessibilityLabel": .string(node.view.name),
        ]) { $1 }) { track in
            if let index = items.firstIndex(where: node.view.choice.has) {
                track.add(elementID("thumb"), "view", CGRect(x: CGFloat(index) * each + inset, y: inset, width: each - 2 * inset, height: height - 2 * inset), thumb.merging([
                    "borderRadius": .number(Double(height / 2 - inset)), "squircleN": .number(4),
                ]) { $1 })
            }
            for (index, item) in items.enumerated() {
                let offered = ProposedViewSize(width: max(each - 12, 0), height: height), size = item.measure(offered)
                let tag = item.tag()
                let handlers: [String: Element.Handler] = ["onTap": { [unowned node] _ in
                    guard let tag, node.environment.isEnabled, !node.view.choice.has(item) else { return }
                    withAnimation(.snappy(duration: 0.25)) { node.view.choice.select(tag) }
                }]
                track.add(item.elementID("segment"), "view", CGRect(x: CGFloat(index) * each, y: 0, width: each, height: height), [
                    "accessibilityCategory": .string("radio"), "accessibilityStateSelected": .bool(node.view.choice.has(item)),
                    "accessibilityStateDisabled": .bool(!environment.isEnabled),
                ], handlers: handlers) { segment in
                    item.render(CGRect(x: (each - size.width) / 2, y: (height - size.height) / 2, width: size.width, height: size.height), offered, &segment)
                }
            }
        }
    }
}

/// The choices of a picker in a menu, the chosen one marked.
struct ChoiceRows<Content: View>: View {
    let choice: PickerChoice
    let content: Content
    @Environment(\.afterButton) private var afterButton
    @Environment(\.menuActionDismissBehavior) private var dismissBehavior
    var body: some View {
        ChoiceStack(choice: PickerChoice(selected: choice.selected) { choice.select($0); if dismissBehavior != .disabled { afterButton() } }, content: content).lineLimit(2)
    }
}
private struct ChoiceStack<Content: View>: ContainerView {
    let choice: PickerChoice
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { ChoiceStackItem(node) }
}
@MainActor private final class ChoiceStackItem<Content: View>: LayoutItem, MenuGroup {
    /// The mark of the chosen one stands where the symbols of a menu do.
    private let inset = MenuRows.inset + MenuRows.icon + MenuRows.iconGap
    private unowned let node: ContainerNode<ChoiceStack<Content>>
    init(_ node: ContainerNode<ChoiceStack<Content>>) {
        self.node = node
        super.init(node.graph)
    }
    private func offer(_ width: CGFloat?) -> ProposedViewSize { ProposedViewSize(width: width.map { max($0 - inset - MenuRows.inset, 0) }, height: nil) }
    private func size(_ part: MenuRows.Part, _ width: CGFloat?) -> CGSize {
        switch part {
        case .line: return CGSize(width: 0, height: MenuRows.line)
        case .title(let item), .row(let item):
            let size = item.measure(offer(width))
            return CGSize(width: size.width + inset + MenuRows.inset, height: max(size.height + 16, MenuRows.row))
        }
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let sizes = MenuRows.parts(node.content.items, areChoices: true).map { size($0, proposal.width) }
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0, height: sizes.reduce(0) { $0 + $1.height })
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let offered = offer(frame.width), environment = node.environment
        var y = frame.minY
        for part in MenuRows.parts(node.content.items, areChoices: true) {
            let row = CGRect(x: frame.minX, y: y, width: frame.width, height: size(part, frame.width).height)
            y += row.height
            switch part {
            case .line(let above): MenuRows.drawLine(below: above, row, environment, &pass)
            case .title(let item):
                let size = item.measure(offered)
                item.render(CGRect(x: row.minX + MenuRows.inset, y: row.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
            case .row(let item):
                let size = item.measure(offered), tag = item.tag(), isOn = node.view.choice.has(item)
                pass.add(item.elementID("choice"), "view", row, ["accessibilityCategory": .string("button"), "accessibilityStateSelected": .bool(isOn), "accessibilityStateDisabled": .bool(!node.environment.isEnabled)],
                         handlers: ["onTap": { [unowned node] _ in if let tag { node.view.choice.select(tag) } }]) { inside in
                    if isOn {
                        let mark = CGRect(x: MenuRows.inset + (MenuRows.icon - 16) / 2, y: (row.height - 16) / 2, width: 16, height: 16)
                        inside.add(item.elementID("mark"), "shape", mark, [
                            "path": .numbers(SymbolDrawing.path(iconOutlines["check"]!, in: CGRect(origin: .zero, size: mark.size)).numbers(mark.size)),
                            "strokeColor": .string(Color.primary.resolved(in: environment).css), "strokeWidth": .number(1.8), "strokeCap": .string("round"), "strokeJoin": .string("round"),
                        ])
                    }
                    item.render(CGRect(x: inset, y: (row.height - size.height) / 2, width: size.width, height: size.height), offered, &inside)
                }
            }
        }
    }
}
