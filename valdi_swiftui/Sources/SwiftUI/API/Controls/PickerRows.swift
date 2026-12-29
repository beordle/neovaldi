import Foundation

/// The choices of a picker as rows of the list that it is in, the chosen one marked at its end.
struct InlineChoices<Content: View>: View {
    let choice: PickerChoice
    let content: Content
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { InlineChoicesNode(view, context) }
}
@MainActor private final class InlineChoicesNode<Content: View>: _TypedNode<InlineChoices<Content>> {
    private var content: _TypedNode<Content>!
    /// By the item that they are of, so that the elements of a row stay.
    private var rows: [ObjectIdentifier: LayoutItem] = [:]
    override init(_ view: InlineChoices<Content>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override func evaluate() {
        if let content { content.update(view.content, environment) } else {
            content = Content._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
    override var items: [LayoutItem] {
        var used: [ObjectIdentifier: LayoutItem] = [:]
        func row(_ item: LayoutItem) -> LayoutItem {
            guard item.bare is SectionItem || item.tag() != nil else { return item }
            let id = ObjectIdentifier(item)
            if let row = used[id] ?? rows[id] {
                used[id] = row
                return row
            }
            let row: LayoutItem = if let section = item.bare as? SectionItem {
                SectionItem(graph, { [unowned self] in environment }) { [unowned self] in
                    let (header, inside, footer) = section.read()
                    return (header, inside.map { self.kept($0) }, footer)
                }
            } else { ChoiceRowItem(item, self) { [unowned self] in view.choice } }
            used[id] = row
            return row
        }
        let result = content.items.map(row)
        for (id, row) in inner where used[id] == nil { used[id] = row }
        rows = used
        return result
    }
    /// The rows inside of sections.
    private var inner: [ObjectIdentifier: LayoutItem] = [:]
    private func kept(_ item: LayoutItem) -> LayoutItem {
        guard item.tag() != nil else { return item }
        let id = ObjectIdentifier(item)
        if let row = inner[id] { return row }
        let row = ChoiceRowItem(item, self) { [unowned self] in view.choice }
        inner[id] = row
        return row
    }
}
@MainActor private final class ChoiceRowItem: WrapperItem {
    private unowned let node: _ViewNode
    private let choice: () -> PickerChoice
    private let mark: CGFloat = 17, gap: CGFloat = 12
    init(_ inner: LayoutItem, _ node: _ViewNode, _ choice: @escaping () -> PickerChoice) {
        self.node = node
        self.choice = choice
        super.init(inner)
    }
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: proposal.width.map { max($0 - mark - gap, 0) }, height: proposal.height) }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let size = inner.measure(inside(proposal))
        return CGSize(width: proposal.width ?? size.width + mark + gap, height: size.height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let isOn = choice().has(inner), environment = node.environment, tag = inner.tag()
        // The whole row is touched, not only what stands in it.
        let margin = CGSize(width: 16, height: 11), row = frame.insetBy(dx: -margin.width, dy: -margin.height), size = inner.measure(inside(proposal))
        pass.add(elementID("choice"), "view", row, [
            "accessibilityCategory": .string("button"), "accessibilityStateSelected": .bool(isOn), "accessibilityStateDisabled": .bool(!environment.isEnabled), "opacity": .number(environment.isEnabled ? 1 : 0.4),
        ], handlers: environment.isEnabled ? ["onTap": { [choice] _ in if let tag { choice().select(tag) } }] : [:]) { row in
            inner.render(CGRect(x: margin.width, y: margin.height + (frame.height - size.height) / 2, width: size.width, height: size.height), inside(proposal), &row)
            guard isOn else { return }
            let place = CGRect(x: margin.width + frame.width - mark, y: margin.height + (frame.height - mark) / 2, width: mark, height: mark)
            row.add(elementID("mark"), "shape", place, [
                "path": .numbers(SymbolDrawing.path(iconOutlines["check"]!, in: CGRect(origin: .zero, size: place.size)).numbers(place.size)),
                "strokeColor": .string(TintShapeStyle()._resolve(in: environment).paint.color.css), "strokeWidth": .number(2.2), "strokeCap": .string("round"), "strokeJoin": .string("round"),
            ])
        }
        if let name = pass.elements.last?.controlName { pass.elements[pass.elements.count - 1].attributes["accessibilityLabel"] = .string(name) }
    }
}

/// The choices of a picker on a wheel.
struct ChoiceWheel<Content: View>: ContainerView {
    let choice: PickerChoice
    let name: String
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        WheelItem(node.graph, { [unowned node] in node.environment }) { [unowned node] in
            let items = choices(node.content.items), choice = node.view.choice, selected = items.firstIndex(where: choice.has)
            let ideal = ProposedViewSize(width: nil, height: nil)
            let spoken = selected.flatMap { index -> String? in
                var pass = RenderPass()
                items[index].render(CGRect(origin: .zero, size: items[index].measure(ideal)), ideal, &pass)
                return pass.elements.first?.spokenText ?? pass.elements.first?.controlName
            }
            return WheelRows(count: items.count, selected: selected, select: { index in if let tag = items[index].tag() { choice.select(tag) } }, name: node.view.name,
                             value: spoken ?? "", idealWidth: (items.map { $0.measure(ideal).width }.max() ?? 0) + 40) { _, index, _, place, look, touched, pass in
                let item = items[index], offered = ProposedViewSize(width: max(place.width - 16, 0), height: place.height), size = item.measure(offered)
                pass.add(item.elementID("turned"), "view", place, look, handlers: ["onTap": touched]) {
                    item.render(CGRect(x: (place.width - size.width) / 2, y: (place.height - size.height) / 2, width: size.width, height: size.height), offered, &$0)
                }
            }
        }
    }
}

/// The choices of a picker side by side in one row of a menu.
struct ChoicePalette<Content: View>: View {
    let choice: PickerChoice
    let name: String
    let content: Content
    @Environment(\.paletteSelectionEffect) private var effect
    @Environment(\.afterButton) private var afterButton
    @Environment(\.menuActionDismissBehavior) private var dismissBehavior
    var body: some View {
        PaletteRow(choice: PickerChoice(selected: choice.selected) { choice.select($0); if dismissBehavior != .disabled { afterButton() } }, name: name, showsChoice: effect == .automatic,
                   content: TwoLooks(plain: AnyView(content), chosen: AnyView(content.foregroundStyle(effect == .automatic ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.primary)))))
            .labelStyle(.iconOnly).imageScale(.large).padding(.horizontal, MenuRows.margin)
    }
}
/// The same views in the look of those that are not chosen and of the one that is.
private struct TwoLooks: View {
    let plain, chosen: AnyView
    var body: some View { plain; chosen }
}
private struct PaletteRow<Content: View>: ContainerView {
    let choice: PickerChoice
    let name: String
    let showsChoice: Bool
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { PaletteItem(node) }
}
@MainActor private final class PaletteItem<Content: View>: LayoutItem, MenuGroup {
    private static var least: CGFloat { 44 }
    private unowned let node: ContainerNode<PaletteRow<Content>>
    init(_ node: ContainerNode<PaletteRow<Content>>) {
        self.node = node
        super.init(node.graph)
    }
    private var items: ArraySlice<LayoutItem> { let items = choices(node.content.items); return items.prefix(items.count / 2) }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { CGSize(width: proposal.width ?? CGFloat(items.count) * Self.least, height: Self.least) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let all = choices(node.content.items), count = all.count / 2, environment = node.environment, choice = node.view.choice
        guard count > 0 else { return }
        // More than fit are scrolled to.
        let each = max(frame.width / CGFloat(count), Self.least)
        var document = RenderPass()
        document.add(elementID("document"), "view", CGRect(x: 0, y: 0, width: each * CGFloat(count), height: frame.height)) { row in
            for index in 0..<count {
                let isOn = choice.has(all[index]), item = isOn ? all[count + index] : all[index], place = CGRect(x: CGFloat(index) * each, y: 0, width: each, height: frame.height)
                let offered = ProposedViewSize(place.size), size = item.measure(offered), tag = item.tag()
                row.add(all[index].elementID("palette"), "view", place, ["accessibilityCategory": .string("radio"), "accessibilityStateSelected": .bool(isOn), "accessibilityStateDisabled": .bool(!environment.isEnabled)],
                        handlers: environment.isEnabled ? ["onTap": { _ in if let tag { choice.select(tag) } }] : [:]) { cell in
                    if isOn, node.view.showsChoice {
                        let side = min(place.width, place.height) - 4
                        cell.add(all[index].elementID("palette mark"), "view", CGRect(x: (place.width - side) / 2, y: (place.height - side) / 2, width: side, height: side),
                                 ["background": .string(Color.fill.resolved(in: environment).css), "borderRadius": .number(Double(side / 2))])
                    }
                    item.render(CGRect(x: (place.width - size.width) / 2, y: (place.height - size.height) / 2, width: size.width, height: size.height), offered, &cell)
                }
                if let name = row.elements.last?.controlName { row.elements[row.elements.count - 1].attributes["accessibilityLabel"] = .string(name) }
            }
        }
        document.elements[0].attributes["position"] = .string("relative")
        pass.add(elementID("palette"), "scroll", frame, ["horizontal": .bool(true), "showsHorizontalScrollIndicator": .bool(false), "accessibilityCategory": .string("radio-group"),
                                                         "accessibilityLabel": .string(node.view.name)]) { $0.elements = document.elements }
    }
}

/// How the chosen one of a palette shows: in the tint on a disk, or in no way but the app's own.
public struct PaletteSelectionEffect: Hashable, Sendable {
    private let number: Int
    public static let automatic = PaletteSelectionEffect(number: 0), custom = PaletteSelectionEffect(number: 1)
}
private enum PaletteEffectKey: EnvironmentKey { static let defaultValue = PaletteSelectionEffect.automatic }
extension EnvironmentValues { var paletteSelectionEffect: PaletteSelectionEffect { get { self[PaletteEffectKey.self] } set { self[PaletteEffectKey.self] = newValue } } }
extension View { nonisolated public func paletteSelectionEffect(_ effect: PaletteSelectionEffect) -> some View { environment(\.paletteSelectionEffect, effect) } }
