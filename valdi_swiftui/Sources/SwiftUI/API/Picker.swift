import Foundation

/// How a picker shows its choices. Only the styles that are there are declared.
public protocol PickerStyle {}
public struct SegmentedPickerStyle: PickerStyle { public init() {} }
extension PickerStyle where Self == SegmentedPickerStyle { public static var segmented: SegmentedPickerStyle { SegmentedPickerStyle() } }
extension View { nonisolated public func pickerStyle<S: PickerStyle>(_ style: S) -> some View { self } }

/// One of several values, chosen by the tag of its view.
public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View {
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let selection: Binding<SelectionValue>
    nonisolated(unsafe) let content: Content
    nonisolated public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.selection = selection
        self.content = content()
    }
    public var body: some View {
        Segments(selected: AnyHashable(selection.wrappedValue), select: { tag in if let value = tag.base as? SelectionValue { selection.wrappedValue = value } }, content: content)
            .font(.system(size: 13, weight: .medium)).lineLimit(1)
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
        let handlers: [String: Element.Handler] = environment.isEnabled ? ["onTap": { [unowned node] event in
            let items = node.content.items, index = Int(event.location.x / each)
            guard items.indices.contains(index), let tag = items[index].tag(), tag != node.view.selected else { return }
            withAnimation(.snappy(duration: 0.25)) { node.view.select(tag) }
        }] : [:]
        pass.add(elementID("track"), "view", frame, [
            "background": .string(Color.fill.resolved(in: environment).css), "borderRadius": .number(Double(height / 2)),
            "opacity": .number(environment.isEnabled ? 1 : 0.5),
        ], handlers: handlers) { track in
            if let index = items.firstIndex(where: { $0.tag() == node.view.selected }) {
                track.add(elementID("thumb"), "view", CGRect(x: CGFloat(index) * each + inset, y: inset, width: each - 2 * inset, height: height - 2 * inset), [
                    "background": .string(Color.thumb.resolved(in: environment).css), "borderRadius": .number(Double(height / 2 - inset)),
                    "boxShadow": .string("0 2 6 rgba(0, 0, 0, 0.12)"),
                ])
            }
            for (index, item) in items.enumerated() {
                let offered = ProposedViewSize(width: max(each - 12, 0), height: height), size = item.measure(offered)
                item.render(CGRect(x: (CGFloat(index) + 0.5) * each - size.width / 2, y: (height - size.height) / 2, width: size.width, height: size.height), offered, &track)
            }
        }
    }
}
