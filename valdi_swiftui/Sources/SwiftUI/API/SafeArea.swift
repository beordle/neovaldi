import Foundation

public struct SafeAreaRegions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let container = SafeAreaRegions(rawValue: 1), keyboard = SafeAreaRegions(rawValue: 2), all = SafeAreaRegions(rawValue: .max)
}

/// Takes as much room as it did, and is drawn over what is beside the safe area where it touches that.
private struct IgnoresSafeAreaModifier: PrimitiveModifier, Equatable {
    let edges: Edge.Set
    /// Content that does not fill the larger room stays at the edge that is ignored, where the one across from it is not.
    var alignment: Alignment {
        func one<A>(_ first: Edge.Set, _ last: Edge.Set, _ start: A, _ middle: A, _ end: A) -> A { edges.contains(first) == edges.contains(last) ? middle : edges.contains(first) ? start : end }
        return Alignment(horizontal: one(.leading, .trailing, .leading, .center, .trailing), vertical: one(.top, .bottom, .top, .center, .bottom))
    }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { IgnoresSafeAreaItem(self, inner, node) }
}
@MainActor private final class IgnoresSafeAreaItem: ModifierItem<IgnoresSafeAreaModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard let safe = pass.safeArea else { return inner.render(frame, proposal, &pass) }
        let edges = modifier.edges
        var left = frame.minX, right = frame.maxX, top = frame.minY, bottom = frame.maxY, inside = safe.inner
        func reach(_ edge: Edge.Set, _ side: inout CGFloat, _ touches: Bool, _ outer: CGFloat) { if edges.contains(edge), touches { side = outer } }
        reach(.leading, &left, left <= safe.inner.minX + 0.5, min(left, safe.outer.minX))
        reach(.trailing, &right, right >= safe.inner.maxX - 0.5, max(right, safe.outer.maxX))
        reach(.top, &top, top <= safe.inner.minY + 0.5, min(top, safe.outer.minY))
        reach(.bottom, &bottom, bottom >= safe.inner.maxY - 0.5, max(bottom, safe.outer.maxY))
        let whole = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        guard whole != frame else { return inner.render(frame, proposal, &pass) }
        let offered = ProposedViewSize(whole.size), content = inner.dimensions(offered), alignment = modifier.alignment
        let box = ViewDimensions(item: LayoutItem(graph), size: whole.size, proposal: offered)
        inside = inside.union(whole).intersection(safe.outer)
        pass.safeArea = SafeArea(inner: inside, outer: safe.outer, scrollsAbove: safe.scrollsAbove)
        inner.render(CGRect(origin: CGPoint(x: whole.minX + box[alignment.horizontal] - content[alignment.horizontal], y: whole.minY + box[alignment.vertical] - content[alignment.vertical]),
                            size: content.size), offered, &pass)
        pass.safeArea = safe
    }
}

extension SafeArea {
    /// The one inside of a view that fills `frame` and keeps its content in `room`. What scrolls goes on to the edge of the view
    /// on the sides where the two differ, and past it where the view itself touches what is not safe.
    fileprivate static func inset(_ around: SafeArea?, _ frame: CGRect, _ room: CGRect) -> SafeArea {
        let around = around ?? SafeArea(inner: frame, outer: frame)
        func low(_ frame: CGFloat, _ room: CGFloat, _ inner: CGFloat, _ outer: CGFloat) -> (CGFloat, CGFloat) { room > frame ? (room, frame <= inner + 0.5 ? min(outer, frame) : frame) : (inner, outer) }
        func high(_ frame: CGFloat, _ room: CGFloat, _ inner: CGFloat, _ outer: CGFloat) -> (CGFloat, CGFloat) { room < frame ? (room, frame >= inner - 0.5 ? max(outer, frame) : frame) : (inner, outer) }
        let left = low(frame.minX, room.minX, around.inner.minX, around.outer.minX), right = high(frame.maxX, room.maxX, around.inner.maxX, around.outer.maxX)
        let top = low(frame.minY, room.minY, around.inner.minY, around.outer.minY), bottom = high(frame.maxY, room.maxY, around.inner.maxY, around.outer.maxY)
        return SafeArea(inner: CGRect(x: left.0, y: top.0, width: right.0 - left.0, height: bottom.0 - top.0), outer: CGRect(x: left.1, y: top.1, width: right.1 - left.1, height: bottom.1 - top.1),
                        scrollsAbove: around.scrollsAbove || room.minY > frame.minY)
    }
}

private struct SafeAreaPaddingModifier: PrimitiveModifier, Equatable {
    let insets: EdgeInsets
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { SafeAreaPaddingItem(self, inner, node) }
}
@MainActor private final class SafeAreaPaddingItem: ModifierItem<SafeAreaPaddingModifier> {
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize { proposal.less(modifier.insets) }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let size = inner.measure(inside(proposal)), insets = modifier.insets
        return CGSize(width: size.width + insets.leading + insets.trailing, height: size.height + insets.top + insets.bottom)
    }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        combinedGuide(key, [(inner, CGRect(origin: .zero, size: dimensions.size).inside(modifier.insets), inside(dimensions.proposal))])
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let room = frame.inside(modifier.insets), around = pass.safeArea
        pass.safeArea = .inset(around, frame, room)
        inner.render(room, inside(proposal), &pass)
        pass.safeArea = around
    }
}
extension ProposedViewSize {
    func less(_ insets: EdgeInsets) -> ProposedViewSize {
        ProposedViewSize(width: width.map { max(0, $0 - insets.leading - insets.trailing) }, height: height.map { max(0, $0 - insets.top - insets.bottom) })
    }
}
extension CGRect {
    func inside(_ insets: EdgeInsets) -> CGRect {
        CGRect(x: minX + insets.leading, y: minY + insets.top, width: max(width - insets.leading - insets.trailing, 0), height: max(height - insets.top - insets.bottom, 0))
    }
}

/// A view at an edge that what is there makes room for, and scrolls on behind.
private struct SafeAreaInsetModifier: PrimitiveModifier {
    let edge: Edge
    let alignment: Alignment
    let spacing: CGFloat?
    /// Whether what scrolls behind it fades there.
    let isBar: Bool
    nonisolated(unsafe) let view: any View
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { SafeAreaInsetItem(self, inner, node) }
}
@MainActor private final class SafeAreaInsetItem: ModifierItem<SafeAreaInsetModifier> {
    private let side = SideView()
    private var bar: LayoutItem { side.item(modifier.view, modifier.alignment, node, version: node.evaluations) }
    private var isUpright: Bool { modifier.edge == .leading || modifier.edge == .trailing }
    private func offer(_ proposal: ProposedViewSize) -> ProposedViewSize {
        isUpright ? ProposedViewSize(width: nil, height: proposal.height) : ProposedViewSize(width: proposal.width, height: nil)
    }
    private func insets(_ proposal: ProposedViewSize) -> EdgeInsets {
        let size = bar.measure(offer(proposal)), length = isUpright ? size.width : size.height
        return EdgeInsets(Edge.Set(modifier.edge), length > 0 ? length + (modifier.spacing ?? 8) : 0)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let insets = insets(proposal), size = inner.measure(proposal.less(insets)), bar = bar.measure(offer(proposal))
        return CGSize(width: max(size.width + insets.leading + insets.trailing, isUpright ? 0 : bar.width), height: max(size.height + insets.top + insets.bottom, isUpright ? bar.height : 0))
    }
    private func room(_ frame: CGRect, _ proposal: ProposedViewSize) -> (CGRect, ProposedViewSize) {
        let insets = insets(proposal), room = frame.inside(insets), offered = proposal.less(insets), size = inner.measure(offered)
        return (CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), offered)
    }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        let (room, offered) = room(CGRect(origin: .zero, size: dimensions.size), dimensions.proposal)
        return combinedGuide(key, [(inner, room, offered)])
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let around = pass.safeArea, (content, offered) = room(frame, proposal)
        let area = SafeArea.inset(around, frame, frame.inside(insets(proposal)))
        pass.safeArea = area
        inner.render(content, offered, &pass)
        pass.safeArea = around
        let bar = bar, size = bar.dimensions(offer(proposal)), alignment = modifier.alignment
        let box = ViewDimensions(item: LayoutItem(graph), size: frame.size, proposal: proposal)
        guard size.width > 0, size.height > 0 else { return }
        var place = CGRect(origin: frame.origin, size: size.size)
        switch modifier.edge {
        case .top: break
        case .bottom: place.origin.y = frame.maxY - size.height
        case .leading: break
        case .trailing: place.origin.x = frame.maxX - size.width
        }
        if isUpright { place.origin.y = frame.minY + box[alignment.vertical] - size[alignment.vertical] } else { place.origin.x = frame.minX + box[alignment.horizontal] - size[alignment.horizontal] }
        if modifier.isBar { fade(place, area.outer, frame, &pass) }
        bar.render(place, offer(proposal), &pass)
    }
    /// The engine's blur that grows towards the edge, with a veil of the color of the page.
    private func fade(_ bar: CGRect, _ outer: CGRect, _ frame: CGRect, _ pass: inout RenderPass) {
        let isDark = node.environment.colorScheme == .dark, isFirst = modifier.edge == .top || modifier.edge == .leading
        let place = switch modifier.edge {
        case .top: CGRect(x: frame.minX, y: outer.minY, width: frame.width, height: bar.maxY - outer.minY + 8)
        case .bottom: CGRect(x: frame.minX, y: bar.minY - 8, width: frame.width, height: outer.maxY - bar.minY + 8)
        case .leading: CGRect(x: outer.minX, y: frame.minY, width: bar.maxX - outer.minX + 8, height: frame.height)
        case .trailing: CGRect(x: bar.minX - 8, y: frame.minY, width: outer.maxX - bar.minX + 8, height: frame.height)
        }
        let tint = Color.background.resolved(in: node.environment).opacity(isDark ? 0.36 : 0.32), (strong, clear) = isFirst ? (0.04, 1.0) : (0.92, 0.0)
        pass.add(elementID("fade"), "ValdiVariableBlurView", place, [
            "varBlurGradX0": .number(isUpright ? strong : 0), "varBlurGradX1": .number(isUpright ? clear : 0), "varBlurGradY0": .number(isUpright ? 0 : strong), "varBlurGradY1": .number(isUpright ? 0 : clear),
            "varBlurMaxLod": .number(2.6), "glassTint": .string(tint.css), "touchEnabled": .bool(false),
        ])
    }
    override func unmount() { side.unmount() }
}

// MARK: Sized by what is around

private struct ContainerFrameModifier: PrimitiveModifier {
    let axes: Axis.Set
    let alignment: Alignment
    nonisolated(unsafe) let length: (CGFloat, Axis) -> CGFloat
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ContainerFrameItem(self, inner, node) }
}
@MainActor private final class ContainerFrameItem: PlacedItem<ContainerFrameModifier> {
    override var alignment: Alignment { modifier.alignment }
    override func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let container = node.nearestContainer.read()
        return ProposedViewSize(width: modifier.axes.contains(.horizontal) ? max(modifier.length(container.width, .horizontal), 0) : proposal.width,
                                height: modifier.axes.contains(.vertical) ? max(modifier.length(container.height, .vertical), 0) : proposal.height)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let inside = inside(proposal), size = inner.measure(inside)
        return CGSize(width: modifier.axes.contains(.horizontal) ? inside.width! : size.width, height: modifier.axes.contains(.vertical) ? inside.height! : size.height)
    }
}

public struct ContentMarginPlacement: Hashable, Sendable {
    private let number: Int
    public static let automatic = ContentMarginPlacement(number: 0), scrollContent = ContentMarginPlacement(number: 1), scrollIndicators = ContentMarginPlacement(number: 2)
}
/// The margins that a scroll view puts around what is in it, by where they count.
struct ContentMargins {
    private var given: [ContentMarginPlacement: [Edge: CGFloat]] = [:]
    mutating func set(_ edges: Edge.Set, _ insets: EdgeInsets, _ placement: ContentMarginPlacement) {
        let lengths: [Edge: CGFloat] = [.top: insets.top, .leading: insets.leading, .bottom: insets.bottom, .trailing: insets.trailing]
        for (edge, length) in lengths where edges.contains(Edge.Set(edge)) { given[placement, default: [:]][edge] = length }
    }
    func insets(_ placement: ContentMarginPlacement) -> EdgeInsets {
        func length(_ edge: Edge) -> CGFloat { given[placement]?[edge] ?? given[.automatic]?[edge] ?? 0 }
        return EdgeInsets(top: length(.top), leading: length(.leading), bottom: length(.bottom), trailing: length(.trailing))
    }
}
private enum ContentMarginsKey: EnvironmentKey { static let defaultValue = ContentMargins() }
extension EnvironmentValues { var contentMargins: ContentMargins { get { self[ContentMarginsKey.self] } set { self[ContentMarginsKey.self] = newValue } } }

public struct ScenePadding: Equatable, Sendable {
    private init() {}
    public static let minimum = ScenePadding()
}

extension View {
    nonisolated public func ignoresSafeArea(_ regions: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View {
        modifier(IgnoresSafeAreaModifier(edges: regions.contains(.container) ? edges : []))
    }
    nonisolated public func edgesIgnoringSafeArea(_ edges: Edge.Set) -> some View { ignoresSafeArea(edges: edges) }

    nonisolated public func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        modifier(SafeAreaInsetModifier(edge: edge == .top ? .top : .bottom, alignment: Alignment(horizontal: alignment, vertical: .center), spacing: spacing, isBar: false, view: content()))
    }
    nonisolated public func safeAreaInset<V: View>(edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        modifier(SafeAreaInsetModifier(edge: edge == .leading ? .leading : .trailing, alignment: Alignment(horizontal: .center, vertical: alignment), spacing: spacing, isBar: false, view: content()))
    }
    nonisolated public func safeAreaBar(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> some View) -> some View {
        modifier(SafeAreaInsetModifier(edge: edge == .top ? .top : .bottom, alignment: Alignment(horizontal: alignment, vertical: .center), spacing: spacing, isBar: true, view: content()))
    }
    nonisolated public func safeAreaBar(edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> some View) -> some View {
        modifier(SafeAreaInsetModifier(edge: edge == .leading ? .leading : .trailing, alignment: Alignment(horizontal: .center, vertical: alignment), spacing: spacing, isBar: true, view: content()))
    }
    nonisolated public func safeAreaPadding(_ insets: EdgeInsets) -> some View { modifier(SafeAreaPaddingModifier(insets: insets)) }
    nonisolated public func safeAreaPadding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View { safeAreaPadding(EdgeInsets(edges, length ?? 16)) }
    nonisolated public func safeAreaPadding(_ length: CGFloat) -> some View { safeAreaPadding(.all, length) }

    /// A scene is as far from the edges of an iPhone's window as other things are from each other.
    nonisolated public func scenePadding(_ edges: Edge.Set = .all) -> some View { padding(edges) }
    nonisolated public func scenePadding(_ padding: ScenePadding, edges: Edge.Set = .all) -> some View { self.padding(edges) }

    nonisolated public func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center) -> some View {
        containerRelativeFrame(axes, alignment: alignment) { length, _ in length }
    }
    nonisolated public func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center, _ length: @escaping (CGFloat, Axis) -> CGFloat) -> some View {
        modifier(ContainerFrameModifier(axes: axes, alignment: alignment, length: length))
    }
    nonisolated public func containerRelativeFrame(_ axes: Axis.Set, count: Int, span: Int = 1, spacing: CGFloat, alignment: Alignment = .center) -> some View {
        containerRelativeFrame(axes, alignment: alignment) { length, _ in
            (length - spacing * CGFloat(count - 1)) / CGFloat(count) * CGFloat(span) + CGFloat(span - 1) * spacing
        }
    }

    nonisolated public func contentMargins(_ edges: Edge.Set = .all, _ insets: EdgeInsets, for placement: ContentMarginPlacement = .automatic) -> some View {
        transformEnvironment(\.contentMargins) { $0.set(edges, insets, placement) }
    }
    nonisolated public func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic) -> some View {
        contentMargins(edges, EdgeInsets(edges, length ?? 16), for: placement)
    }
    nonisolated public func contentMargins(_ length: CGFloat, for placement: ContentMarginPlacement = .automatic) -> some View { contentMargins(.all, length, for: placement) }
}
