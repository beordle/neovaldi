import Foundation

struct FrameModifier: PrimitiveModifier, Equatable {
    var minWidth, idealWidth, maxWidth, minHeight, idealHeight, maxHeight: CGFloat?
    var alignment: Alignment
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { FrameItem(self, inner, node) }
}

/// Content of one size at a place in a box of another.
@MainActor class PlacedItem<M: ViewModifier>: ModifierItem<M> {
    var alignment: Alignment { .center }
    func inside(_ proposal: ProposedViewSize) -> ProposedViewSize { proposal }
    final func place(_ size: CGSize, _ proposal: ProposedViewSize) -> CGRect {
        let content = inner.dimensions(inside(proposal))
        let box = ViewDimensions(item: LayoutItem(graph), size: size, proposal: proposal)
        return CGRect(origin: CGPoint(x: box[alignment.horizontal] - content[alignment.horizontal], y: box[alignment.vertical] - content[alignment.vertical]),
                      size: content.size)
    }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        combinedGuide(key, [(inner, place(dimensions.size, dimensions.proposal), inside(dimensions.proposal))])
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        inner.render(place(frame.size, proposal).offsetBy(dx: frame.minX, dy: frame.minY), inside(proposal), &pass)
    }
    override func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? {
        let place = place(size, proposal)
        return inner.hitShape(place.size, inside(proposal))?.moved(by: place.origin)
    }
}

@MainActor private final class FrameItem: PlacedItem<FrameModifier> {
    override var alignment: Alignment { modifier.alignment }

    private static func offer(_ proposed: CGFloat?, _ least: CGFloat?, _ ideal: CGFloat?, _ most: CGFloat?) -> CGFloat? {
        guard let length = proposed ?? ideal ?? (least == most ? least : nil) else { return nil }
        return min(max(length, least ?? -.infinity), max(most ?? .infinity, least ?? -.infinity))
    }
    override func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let offered = ProposedViewSize(width: Self.offer(proposal.width, modifier.minWidth, modifier.idealWidth, modifier.maxWidth),
                                       height: Self.offer(proposal.height, modifier.minHeight, modifier.idealHeight, modifier.maxHeight))
        let isOpenAcross = offered.width == nil && (modifier.minWidth ?? modifier.maxWidth) != nil, isOpenAlong = offered.height == nil && (modifier.minHeight ?? modifier.maxHeight) != nil
        guard isOpenAcross || isOpenAlong else { return offered }
        // Asked for the size that it likes, the content has as much as it takes, within the bounds. Where one of them holds, it has that length:
        // what takes any height is as high as the least one, and spacers in it share what is left over.
        let own = inner.measure(offered)
        func bound(_ length: CGFloat, _ least: CGFloat?, _ most: CGFloat?) -> CGFloat? {
            let held = Self.length(nil, length, least, nil, most)
            return held == length || !held.isFinite ? nil : held
        }
        return ProposedViewSize(width: isOpenAcross ? bound(own.width, modifier.minWidth, modifier.maxWidth) : offered.width,
                                height: isOpenAlong ? bound(own.height, modifier.minHeight, modifier.maxHeight) : offered.height)
    }
    private static func length(_ proposed: CGFloat?, _ content: CGFloat, _ least: CGFloat?, _ ideal: CGFloat?, _ most: CGFloat?) -> CGFloat {
        if least == nil, most == nil { return ideal.map { proposed == nil ? $0 : content } ?? content }
        let low = least ?? min(content, most ?? content), high = max(most ?? max(content, low), low)
        return min(max(proposed ?? ideal ?? content, low), high)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let content = inner.measure(inside(proposal))
        return CGSize(width: Self.length(proposal.width, content.width, modifier.minWidth, modifier.idealWidth, modifier.maxWidth),
                      height: Self.length(proposal.height, content.height, modifier.minHeight, modifier.idealHeight, modifier.maxHeight))
    }
}

struct PaddingModifier: PrimitiveModifier, Equatable {
    var insets: EdgeInsets
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { PaddingItem(self, inner, node) }
}
@MainActor private final class PaddingItem: ModifierItem<PaddingModifier> {
    private var insets: EdgeInsets { modifier.insets }
    override func computeSpacing() -> ViewSpacing { inner.spacing.away(from: (insets.top == 0 ? Edge.Set() : .top).union(insets.bottom == 0 ? Edge.Set() : .bottom)) }
    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width.map { max(0, $0 - insets.leading - insets.trailing) },
                         height: proposal.height.map { max(0, $0 - insets.top - insets.bottom) })
    }
    private func content(_ frame: CGRect) -> CGRect {
        CGRect(x: frame.minX + insets.leading, y: frame.minY + insets.top, width: frame.width - insets.leading - insets.trailing,
               height: frame.height - insets.top - insets.bottom)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let size = inner.measure(inside(proposal))
        return CGSize(width: max(0, size.width + insets.leading + insets.trailing), height: max(0, size.height + insets.top + insets.bottom))
    }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        combinedGuide(key, [(inner, content(CGRect(origin: .zero, size: dimensions.size)), inside(dimensions.proposal))])
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) { inner.render(content(frame), inside(proposal), &pass) }
    override func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? {
        let place = content(CGRect(origin: .zero, size: size))
        return inner.hitShape(place.size, inside(proposal))?.moved(by: place.origin)
    }
}

struct OffsetModifier: PrimitiveModifier, Equatable {
    var offset: CGSize
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { OffsetItem(self, inner, node) }
}
@MainActor private final class OffsetItem: ModifierItem<OffsetModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        inner.render(frame.offsetBy(dx: modifier.offset.width, dy: modifier.offset.height), proposal, &pass)
    }
    override func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? {
        inner.hitShape(size, proposal)?.moved(by: CGPoint(x: modifier.offset.width, y: modifier.offset.height))
    }
}

struct PositionModifier: PrimitiveModifier, Equatable {
    var position: CGPoint
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { PositionItem(self, inner, node) }
}
@MainActor private final class PositionItem: ModifierItem<PositionModifier> {
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions(by: inner.measure(proposal)) }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? { nil }
    private func place(_ proposal: ProposedViewSize) -> CGRect {
        let size = inner.measure(proposal), at = modifier.position
        return CGRect(origin: CGPoint(x: at.x - size.width / 2, y: at.y - size.height / 2), size: size)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        inner.render(place(proposal).offsetBy(dx: frame.minX, dy: frame.minY), proposal, &pass)
    }
    override func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? {
        let place = place(proposal)
        return inner.hitShape(place.size, proposal)?.moved(by: place.origin)
    }
}

struct FixedSizeModifier: PrimitiveModifier, Equatable {
    var horizontal, vertical: Bool
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { FixedSizeItem(self, inner, node) }
}
@MainActor private final class FixedSizeItem: PlacedItem<FixedSizeModifier> {
    override func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: modifier.horizontal ? nil : proposal.width, height: modifier.vertical ? nil : proposal.height)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { inner.measure(inside(proposal)) }
    /// Its content is drawn as large as it turned out to be: a bar beside a text goes as far as the text does.
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let place = place(frame.size, proposal)
        inner.render(place.offsetBy(dx: frame.minX, dy: frame.minY), ProposedViewSize(width: modifier.horizontal ? place.width : proposal.width, height: modifier.vertical ? place.height : proposal.height), &pass)
    }
}

public enum ContentMode: Hashable, CaseIterable, Sendable { case fit, fill }
struct AspectRatioModifier: PrimitiveModifier, Equatable {
    var ratio: CGFloat?
    var mode: ContentMode
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { AspectRatioItem(self, inner, node) }
}
@MainActor private final class AspectRatioItem: PlacedItem<AspectRatioModifier> {
    override func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let ideal = inner.measure(.unspecified)
        let ratio = modifier.ratio ?? (ideal.height > 0 ? ideal.width / ideal.height : 1)
        guard ratio > 0 else { return proposal }
        switch (proposal.width, proposal.height) {
        case (nil, nil): return modifier.ratio == nil ? proposal : ProposedViewSize(width: ideal.width, height: ideal.width / ratio)
        case (let width?, nil): return ProposedViewSize(width: width, height: width / ratio)
        case (nil, let height?): return ProposedViewSize(width: height * ratio, height: height)
        case (let width?, let height?):
            guard width.isFinite || height.isFinite else { return proposal }
            let byWidth = (width / ratio <= height) == (modifier.mode == .fit)
            return byWidth ? ProposedViewSize(width: width, height: width / ratio) : ProposedViewSize(width: height * ratio, height: height)
        }
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { inner.measure(inside(proposal)) }
}

struct LayoutPriorityModifier: PrimitiveModifier, Equatable {
    var value: Double
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { PriorityItem(self, inner, node) }
}
@MainActor private final class PriorityItem: ModifierItem<LayoutPriorityModifier> { override var priority: Double { modifier.value } }

struct AlignmentGuideModifier: PrimitiveModifier {
    var key: AlignmentKey
    var compute: (ViewDimensions) -> CGFloat
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { AlignmentGuideItem(self, inner, node) }
}
@MainActor private final class AlignmentGuideItem: ModifierItem<AlignmentGuideModifier> {
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        key == modifier.key ? modifier.compute(ViewDimensions(item: inner, size: dimensions.size, proposal: dimensions.proposal)) : super.computeGuide(key, dimensions)
    }
}

struct TagModifier: PrimitiveModifier, Equatable {
    nonisolated(unsafe) var tag: AnyHashable
    /// The identity a `ForEach` gave: a tag set by hand goes before it.
    var isImplicit = false
    var identity: AnyHashable? { isImplicit ? tag : nil }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { TagItem(self, inner, node) }
}
@MainActor private final class TagItem: ModifierItem<TagModifier> {
    override func tag() -> AnyHashable? { modifier.isImplicit ? inner.tag() ?? modifier.tag : modifier.tag }
    override func has(identity: AnyHashable) -> Bool { modifier.identity == identity || inner.has(identity: identity) }
    override var spacer: SpacerItem? { inner.spacer }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard modifier.isImplicit else { return inner.render(frame, proposal, &pass) }
        draw(.identity(modifier.tag), frame, &pass) { pass in
            guard let scroll = pass.scroll else { return inner.render(frame, proposal, &pass) }
            scroll.places.note(modifier.tag, scroll.coordinates.outside(frame)) { inner.render(frame, proposal, &pass) }
        }
    }
}

/// A view behind or before the content, offered the content's size.
struct SideViewModifier: PrimitiveModifier {
    var view: any View
    var alignment: Alignment
    var isBehind: Bool
    /// What fills all behind it, up to the edges of the window.
    var ground: AnyShapeStyle?
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { SideViewItem(self, inner, node) }
}
@MainActor private final class SideViewItem: ModifierItem<SideViewModifier> {
    private lazy var side = SideView()
    override func bring() { _ = side.item(modifier.view, modifier.alignment, node) }
    override var barTraits: BarTraits {
        var traits = inner.barTraits
        if traits.isOnDark == nil, let ground = modifier.ground, case .color(let color) = ground._resolve(in: node.environment).paint { traits.isOnDark = color.isDarkGround }
        return traits
    }
    /// What it brings along is hit as well.
    override func hitShape(_ size: CGSize, _ proposal: ProposedViewSize) -> HitShape? { nil }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        if !modifier.isBehind { inner.render(frame, proposal, &pass) }
        side.render(modifier.view, modifier.alignment, node, in: frame, &pass)
        if modifier.isBehind { inner.render(frame, proposal, &pass) }
    }
    override func unmount() { side.unmount() }
}

/// Tells a scroll view that is asked for it where the view with an identity is.
private struct IdentityModifier: PrimitiveModifier {
    nonisolated(unsafe) let id: AnyHashable
    var identity: AnyHashable? { id }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { IdentityItem(self, inner, node) }
}
@MainActor private final class IdentityItem: ModifierItem<IdentityModifier> {
    override func has(identity: AnyHashable) -> Bool { modifier.id == identity || inner.has(identity: identity) }
    override var spacer: SpacerItem? { inner.spacer }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        draw(.identity(modifier.id), frame, &pass) { pass in
            guard let scroll = pass.scroll else { return inner.render(frame, proposal, &pass) }
            scroll.places.note(modifier.id, scroll.coordinates.outside(frame)) { inner.render(frame, proposal, &pass) }
        }
    }
}

extension View {
    nonisolated public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(FrameModifier(minWidth: width, idealWidth: width, maxWidth: width, minHeight: height, idealHeight: height, maxHeight: height, alignment: alignment))
    }
    nonisolated public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil,
                                  idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(FrameModifier(minWidth: minWidth, idealWidth: idealWidth, maxWidth: maxWidth, minHeight: minHeight, idealHeight: idealHeight, maxHeight: maxHeight, alignment: alignment))
    }
    nonisolated public func padding(_ insets: EdgeInsets) -> some View { modifier(PaddingModifier(insets: insets)) }
    nonisolated public func padding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View { padding(EdgeInsets(edges, length ?? 16)) }
    nonisolated public func padding(_ length: CGFloat) -> some View { padding(.all, length) }
    nonisolated public func offset(_ offset: CGSize) -> some View { modifier(OffsetModifier(offset: offset)) }
    nonisolated public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { offset(CGSize(width: x, height: y)) }
    nonisolated public func position(_ position: CGPoint) -> some View { modifier(PositionModifier(position: position)) }
    nonisolated public func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { position(CGPoint(x: x, y: y)) }
    nonisolated public func fixedSize(horizontal: Bool, vertical: Bool) -> some View { modifier(FixedSizeModifier(horizontal: horizontal, vertical: vertical)) }
    nonisolated public func fixedSize() -> some View { fixedSize(horizontal: true, vertical: true) }
    nonisolated public func aspectRatio(_ aspectRatio: CGFloat? = nil, contentMode: ContentMode) -> some View {
        modifier(AspectRatioModifier(ratio: aspectRatio, mode: contentMode))
    }
    nonisolated public func aspectRatio(_ aspectRatio: CGSize, contentMode: ContentMode) -> some View {
        self.aspectRatio(aspectRatio.width / aspectRatio.height, contentMode: contentMode)
    }
    nonisolated public func scaledToFit() -> some View { aspectRatio(contentMode: .fit) }
    nonisolated public func scaledToFill() -> some View { aspectRatio(contentMode: .fill) }
    nonisolated public func layoutPriority(_ value: Double) -> some View { modifier(LayoutPriorityModifier(value: value)) }
    @preconcurrency nonisolated public func alignmentGuide(_ g: HorizontalAlignment, computeValue: @escaping @Sendable (ViewDimensions) -> CGFloat) -> some View {
        modifier(AlignmentGuideModifier(key: g.key, compute: computeValue))
    }
    @preconcurrency nonisolated public func alignmentGuide(_ g: VerticalAlignment, computeValue: @escaping @Sendable (ViewDimensions) -> CGFloat) -> some View {
        modifier(AlignmentGuideModifier(key: g.key, compute: computeValue))
    }
    nonisolated public func tag<V: Hashable>(_ tag: V) -> some View { modifier(TagModifier(tag: AnyHashable(tag))) }
    nonisolated public func id<ID: Hashable>(_ id: ID) -> some View { _IdentifiedView(id: id, content: modifier(IdentityModifier(id: AnyHashable(id)))) }

    nonisolated public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
        modifier(SideViewModifier(view: content(), alignment: alignment, isBehind: true))
    }
    @_disfavoredOverload
    nonisolated public func background<V: View>(_ background: V, alignment: Alignment = .center) -> some View { self.background(alignment: alignment) { background } }
    nonisolated public func background(ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View { background(BackgroundStyle(), ignoresSafeAreaEdges: edges) }
    /// It goes on into what lies beside the safe area.
    nonisolated public func background<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        modifier(SideViewModifier(view: Rectangle().fill(style).ignoresSafeArea(edges: edges), alignment: .center, isBehind: true, ground: edges.contains(.top) ? AnyShapeStyle(style) : nil))
    }
    nonisolated public func background<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View {
        background { shape.fill(style, style: fillStyle) }
    }
    nonisolated public func background<S: Shape>(in shape: S, fillStyle: FillStyle = FillStyle()) -> some View { background(BackgroundStyle(), in: shape, fillStyle: fillStyle) }
    nonisolated public func overlay<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View {
        overlay { shape.fill(style, style: fillStyle) }
    }
    nonisolated public func overlay<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        overlay { Rectangle().fill(style).ignoresSafeArea(edges: edges) }
    }
    nonisolated public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
        modifier(SideViewModifier(view: content(), alignment: alignment, isBehind: false))
    }
    @_disfavoredOverload
    nonisolated public func overlay<V: View>(_ overlay: V, alignment: Alignment = .center) -> some View { self.overlay(alignment: alignment) { overlay } }
}

/// Another `id` is another view: its state begins anew.
struct _IdentifiedView<ID: Hashable, Content: View>: View {
    let id: ID
    let content: Content
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        SlotsNode(view, context) { [(key: AnyHashable($0.id), view: $0.content)] }
    }
}
