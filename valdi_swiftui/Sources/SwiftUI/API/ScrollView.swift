import Foundation

public struct ScrollView<Content: View>: ContainerView {
    let axes: Axis.Set
    let showsIndicators: Bool
    let content: VStack<Content>
    /// The rows of a list or a form.
    var isList = false
    nonisolated public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = VStack(spacing: nil, content: content)
    }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { ScrollItem(node) }
}
@MainActor private final class ScrollItem<Content: View>: LayoutItem, Scrollable {
    private unowned let node: ContainerNode<ScrollView<Content>>
    init(_ node: ContainerNode<ScrollView<Content>>) {
        self.node = node
        super.init(node.graph)
    }
    private let places = ScrollPlaces()
    private var wanted: CGPoint?, isNudged = false
    private var lastSize = CGSize.zero, lastContent = CGSize.zero
    private var content: LayoutItem { node.content.items[0] }
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: node.view.axes.contains(.horizontal) ? nil : proposal.width, height: node.view.axes.contains(.vertical) ? nil : proposal.height)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let size = content.measure(inside(proposal))
        // Along its axis it takes what it is offered; across it, what its content does.
        return CGSize(width: node.view.axes.contains(.horizontal) ? proposal.width ?? size.width : size.width,
                      height: node.view.axes.contains(.vertical) ? proposal.height ?? size.height : size.height)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let offered = inside(ProposedViewSize(frame.size)), size = content.measure(offered)
        places.places = [:]
        // In the flow, not absolute: the engine takes the size of what scrolls from it.
        var document = RenderPass()
        document.scroll = (places, .zero)
        document.add(elementID("document"), "view", CGRect(origin: .zero, size: CGSize(width: max(size.width, node.view.axes.contains(.horizontal) ? 0 : frame.width), height: size.height))) {
            content.render(CGRect(origin: .zero, size: size), offered, &$0)
        }
        document.elements[0].attributes["position"] = .string("relative")
        (lastSize, lastContent) = (frame.size, size)
        var attributes: [String: AttributeValue] = [
            "horizontal": .bool(!node.view.axes.contains(.vertical)), "accessibilityCategory": .string(node.view.isList ? "list" : "scroll"),
            "showsVerticalScrollIndicator": .bool(node.view.showsIndicators), "showsHorizontalScrollIndicator": .bool(node.view.showsIndicators),
        ]
        if let reader = node.environment.scrollReader {
            if !reader.scrolls.contains(where: { $0.scroll === self }) { reader.scrolls.append(.init(scroll: self)) }
            // Not to where it was sent before by a user's finger since: an attribute that stays the same does nothing.
            if let wanted {
                attributes["contentOffsetX"] = .number(Double(wanted.x))
                attributes["contentOffsetY"] = .number(Double(wanted.y))
                attributes["contentOffsetAnimated"] = .bool(isAnimated)
            }
        }
        pass.add(elementID("scroll"), "scroll", frame, attributes) { $0.elements = document.elements }
    }

    private var isAnimated = false
    /// Brings a view here to a place in what shows; as little as is needed, without one.
    func scroll(to id: AnyHashable, _ anchor: UnitPoint?) -> Bool {
        guard let place = places.places[id] else { return false }
        func along(_ low: CGFloat, _ length: CGFloat, _ room: CGFloat, _ whole: CGFloat, _ anchor: CGFloat?) -> CGFloat {
            min(max(low + (anchor ?? 0) * (length - room), 0), max(whole - room, 0))
        }
        // The engine takes a value that it was given before for no change: a hundredth of a point makes it another.
        isNudged.toggle()
        let nudge: CGFloat = isNudged ? 0.01 : 0
        wanted = CGPoint(x: node.view.axes.contains(.horizontal) ? along(place.minX, place.width, lastSize.width, lastContent.width, anchor?.x) + nudge : 0,
                         y: node.view.axes.contains(.vertical) ? along(place.minY, place.height, lastSize.height, lastContent.height, anchor?.y) + nudge : 0)
        isAnimated = Transaction.current.animation != nil
        graph.invalidateLayout()
        graph.backend.requestUpdate()
        return true
    }
}

@MainActor protocol Scrollable: AnyObject { func scroll(to id: AnyHashable, _ anchor: UnitPoint?) -> Bool }
@MainActor final class ScrollReader {
    struct Entry { weak var scroll: (any Scrollable)? }
    var scrolls: [Entry] = []
}
private enum ScrollReaderKey: EnvironmentKey { static var defaultValue: ScrollReader? { nil } }
extension EnvironmentValues { fileprivate var scrollReader: ScrollReader? { get { self[ScrollReaderKey.self] } set { self[ScrollReaderKey.self] = newValue } } }

@MainActor @preconcurrency public struct ScrollViewProxy {
    let reader: ScrollReader
    /// Scrolls to the view with this identity, once the views show what they were told.
    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        reader.scrolls.removeAll { $0.scroll == nil }
        for entry in reader.scrolls where entry.scroll?.scroll(to: AnyHashable(id), anchor) == true { return }
    }
}
public struct ScrollViewReader<Content: View>: View {
    nonisolated(unsafe) let content: (ScrollViewProxy) -> Content
    @State private var reader = Holder()
    @MainActor private final class Holder { lazy var reader = ScrollReader(); nonisolated init() {} }
    nonisolated public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) { self.content = content }
    public var body: some View { content(ScrollViewProxy(reader: reader.reader)).environment(\.scrollReader, reader.reader) }
}
