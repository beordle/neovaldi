import Foundation

/// How a picker shows its choices. Only the styles that are there are declared.
public protocol PickerStyle { var _isSegmented: Bool { get } }
extension PickerStyle { public var _isSegmented: Bool { false } }
public struct SegmentedPickerStyle: PickerStyle { public init() {}; public var _isSegmented: Bool { true } }
public struct MenuPickerStyle: PickerStyle { public init() {} }
public struct DefaultPickerStyle: PickerStyle { public init() {} }
extension PickerStyle where Self == MenuPickerStyle { public static var menu: MenuPickerStyle { MenuPickerStyle() } }
extension PickerStyle where Self == DefaultPickerStyle { public static var automatic: DefaultPickerStyle { DefaultPickerStyle() } }
private enum IsSegmentedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { fileprivate var isSegmented: Bool { get { self[IsSegmentedKey.self] } set { self[IsSegmentedKey.self] = newValue } } }
extension PickerStyle where Self == SegmentedPickerStyle { public static var segmented: SegmentedPickerStyle { SegmentedPickerStyle() } }
extension View { nonisolated public func pickerStyle<S: PickerStyle>(_ style: S) -> some View { environment(\.isSegmented, style._isSegmented) } }

/// One of several values, chosen by the tag of its view.
public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View {
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let selection: Binding<SelectionValue>
    nonisolated(unsafe) let content: Content
    @Environment(\.isSegmented) private var isSegmented
    @Environment(\.isInForm) private var isInForm
    @Environment(\.isInMenu) private var isInMenu
    @Environment(\.labelsAreHidden) private var labelsAreHidden
    @Environment(\.font) private var font
    nonisolated public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.selection = selection
        self.content = content()
    }
    public var body: some View {
        let selected = AnyHashable(selection.wrappedValue)
        let select = { (tag: AnyHashable) in if let value = tag.base as? SelectionValue { selection.wrappedValue = value } }
        if isSegmented {
            Segments(selected: selected, select: select, content: content).font(.system(size: 13, weight: .medium)).lineLimit(1)
        } else if isInMenu {
            ChoiceRows(selected: selected, select: select, content: content)
        } else {
            // On its own it is a button of the system: it keeps the size of its text, and only its arrows are tinted.
            let menu = MenuAnchor(label: HStack(spacing: 4) {
                ChosenView(selected: selected, content: content).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(isInForm ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(TintShapeStyle()))
            }.font(isInForm ? font : .body).foregroundStyle(isInForm ? Color.secondary : .primary).padding(.horizontal, isInForm ? 0 : 12).padding(.vertical, isInForm ? 0 : 7)) { ChoiceRows(selected: selected, select: select, content: content) }
            // Outside a form a menu shows no label.
            if isInForm && !labelsAreHidden { HStack { label; Spacer(); menu } } else { menu }
        }
    }
}
extension Picker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { Text(title) }
    }
}

private struct Segments<Content: View>: ContainerView {
    let selected: AnyHashable
    let select: (AnyHashable) -> Void
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { SegmentsItem(node) }
}
@MainActor private final class SegmentsItem<Content: View>: LayoutItem {
    private let height: CGFloat = 32, inset: CGFloat = 2
    private unowned let node: ContainerNode<Segments<Content>>
    init(_ node: ContainerNode<Segments<Content>>) {
        self.node = node
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let items = node.content.items
        let widest = items.map { $0.measure(.unspecified).width }.max() ?? 0
        return CGSize(width: proposal.width.map { max($0, 0) } ?? (widest + 24) * CGFloat(items.count), height: height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let items = node.content.items, environment = node.environment
        guard !items.isEmpty else { return }
        let each = frame.width / CGFloat(items.count)
        pass.add(elementID("track"), "view", frame, [
            "background": .string(Color.faintFill.resolved(in: environment).css), "borderRadius": .number(Double(height / 2)), "squircleN": .number(4),
            "opacity": .number(environment.isEnabled ? 1 : 0.5), "accessibilityCategory": .string("radio-group"),
        ]) { track in
            if let index = items.firstIndex(where: { $0.tag() == node.view.selected }) {
                track.add(elementID("thumb"), "view", CGRect(x: CGFloat(index) * each + inset, y: inset, width: each - 2 * inset, height: height - 2 * inset), [
                    "background": .string(Color.thumb.resolved(in: environment).css), "borderRadius": .number(Double(height / 2 - inset)), "squircleN": .number(4),
                    "boxShadow": .string("0 2 6 rgba(0, 0, 0, 0.12)"),
                ])
            }
            for (index, item) in items.enumerated() {
                let offered = ProposedViewSize(width: max(each - 12, 0), height: height), size = item.measure(offered)
                let tag = item.tag()
                let handlers: [String: Element.Handler] = ["onTap": { [unowned node] _ in
                    guard let tag, node.environment.isEnabled, tag != node.view.selected else { return }
                    withAnimation(.snappy(duration: 0.25)) { node.view.select(tag) }
                }]
                track.add(item.elementID("segment"), "view", CGRect(x: CGFloat(index) * each, y: 0, width: each, height: height), [
                    "accessibilityCategory": .string("radio"), "accessibilityStateSelected": .bool(tag == node.view.selected),
                    "accessibilityStateDisabled": .bool(!environment.isEnabled),
                ], handlers: handlers) { segment in
                    item.render(CGRect(x: (each - size.width) / 2, y: (height - size.height) / 2, width: size.width, height: size.height), offered, &segment)
                }
            }
        }
    }
}

/// The one of its views that is chosen.
private struct ChosenView<Content: View>: ContainerView {
    let selected: AnyHashable
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem {
        OverlapItem(node.graph) { [unowned node] in node.content.items.filter { $0.tag() == node.view.selected } }
    }
}

/// The choices of a picker in a menu, the chosen one marked.
private struct ChoiceRows<Content: View>: View {
    let selected: AnyHashable
    let select: (AnyHashable) -> Void
    let content: Content
    @Environment(\.afterButton) private var afterButton
    var body: some View { ChoiceStack(selected: selected, select: { select($0); afterButton() }, content: content).lineLimit(2) }
}
private struct ChoiceStack<Content: View>: ContainerView {
    let selected: AnyHashable
    let select: (AnyHashable) -> Void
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
        let sizes = MenuRows.parts(node.content.items).map { size($0, proposal.width) }
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0, height: sizes.reduce(0) { $0 + $1.height })
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let offered = offer(frame.width), environment = node.environment
        var y = frame.minY
        for part in MenuRows.parts(node.content.items) {
            let row = CGRect(x: frame.minX, y: y, width: frame.width, height: size(part, frame.width).height)
            y += row.height
            switch part {
            case .line(let above): MenuRows.drawLine(below: above, row, environment, &pass)
            case .title(let item):
                let size = item.measure(offered)
                item.render(CGRect(x: row.minX + MenuRows.inset, y: row.midY - size.height / 2, width: size.width, height: size.height), offered, &pass)
            case .row(let item):
                let size = item.measure(offered), tag = item.tag()
                pass.add(item.elementID("choice"), "view", row, ["accessibilityCategory": .string("button"), "accessibilityStateSelected": .bool(tag == node.view.selected), "accessibilityStateDisabled": .bool(!node.environment.isEnabled)],
                         handlers: ["onTap": { [unowned node] _ in if let tag { node.view.select(tag) } }]) { inside in
                    if tag == node.view.selected {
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
