import Foundation

public enum ColorRenderingMode: Sendable { case nonLinear, linear, extendedLinear }

public struct Canvas<Symbols: View>: View {
    public nonisolated(unsafe) var symbols: Symbols
    public nonisolated(unsafe) var renderer: (inout GraphicsContext, CGSize) -> Void
    /// Drawn on black: nothing is seen through it.
    public var isOpaque: Bool
    public var colorMode: ColorRenderingMode
    public var rendersAsynchronously: Bool
    nonisolated public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false,
                            renderer: @escaping (inout GraphicsContext, CGSize) -> Void, @ViewBuilder symbols: () -> Symbols) {
        (self.symbols, self.renderer, isOpaque, self.colorMode, self.rendersAsynchronously) = (symbols(), renderer, opaque, colorMode, rendersAsynchronously)
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { CanvasNode(view, context) }
}
extension Canvas where Symbols == EmptyView {
    nonisolated public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false,
                            renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {
        self.init(opaque: opaque, colorMode: colorMode, rendersAsynchronously: rendersAsynchronously, renderer: renderer) { EmptyView() }
    }
}

@MainActor private final class CanvasNode<Symbols: View>: _TypedNode<Canvas<Symbols>>, CanvasHost {
    private var item: CanvasItem<Symbols>!
    /// The views that the drawing measures and shows, in the order it asks for them.
    private var views: [SideView] = [], used = 0
    private var symbols: [_TypedNode<Symbols>] = []
    override init(_ view: Canvas<Symbols>, _ context: _NodeContext) {
        super.init(view, context)
        item = CanvasItem(self)
        graph.invalidateLayout()
    }
    override var items: [LayoutItem] { [item] }
    override var children: [_ViewNode] { symbols }
    override func evaluate() {
        for node in symbols { node.update(view.symbols, environment) }
        graph.invalidateLayout()
    }
    func begin() { used = 0 }
    func end() {
        while views.count > used { views.removeLast().unmount() }
    }
    func item(_ view: AnyView) -> LayoutItem {
        if used == views.count { views.append(SideView()) }
        used += 1
        return views[used - 1].item(view, .topLeading, self)
    }
    func symbol(_ id: AnyHashable, _ copy: Int) -> LayoutItem? {
        while symbols.count <= copy { symbols.append(Symbols._makeNode(view.symbols, _NodeContext(graph: graph, parent: self, environment: environment))) }
        return symbols[copy].items.first { $0.tag() == id }
    }
    override func unmount() {
        super.unmount()
        views.forEach { $0.unmount() }
    }
}
@MainActor private final class CanvasItem<Symbols: View>: LayoutItem {
    private unowned let node: CanvasNode<Symbols>
    init(_ node: CanvasNode<Symbols>) {
        self.node = node
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        node.begin()
        var context = GraphicsContext(node, frame.size, .init(environment: node.environment))
        node.view.renderer(&context, frame.size)
        var painter = CanvasPainter(item: self, host: node, size: frame.size)
        let steps = context.drawing.steps
        var attributes: [String: AttributeValue] = ["touchEnabled": .bool(false)]
        if node.view.isOpaque { attributes["background"] = .string(Color.black.resolved(in: node.environment).css) }
        // What is blended goes with what is in the canvas, not with what is behind it.
        if steps.contains(where: { $0.state.blendMode != .normal }) { attributes["isolated"] = .bool(true) }
        pass.add(elementID("view"), "view", frame, attributes) { painter.draw(steps, .zero, "", &$0) }
        node.end()
    }
}

/// Puts what was drawn into elements.
@MainActor private struct CanvasPainter {
    let item: LayoutItem
    let host: any CanvasHost
    let size: CGSize
    private var copies: [AnyHashable: Int] = [:]
    init(item: LayoutItem, host: any CanvasHost, size: CGSize) { (self.item, self.host, self.size) = (item, host, size) }
    private var whole: CGRect { CGRect(origin: .zero, size: size) }

    /// `origin` is that of the canvas in the pass.
    mutating func draw(_ steps: [GraphicsContext.Step], _ origin: CGPoint, _ name: String, _ pass: inout RenderPass) {
        var index = 0
        while index < steps.count {
            let clips = steps[index].state.clips
            var end = index + 1
            // Those that follow in the same clips are cut together: each cut is a layer more.
            func shares(_ step: GraphicsContext.Step) -> Bool {
                step.state.blendMode == .normal && step.state.clips.count == clips.count && zip(step.state.clips, clips).allSatisfy { $0 === $1 }
            }
            if !clips.isEmpty, shares(steps[index]) { while end < steps.count, shares(steps[end]) { end += 1 } }
            let group = steps[index..<end], names = (index..<end).map { "\(name) \($0)" }, blend = steps[index].state.blendMode
            if clips.isEmpty { draw(group.first!, origin, names[0], blend, &pass) } else {
                clip(clips[...], origin, names[0], blend, &pass) { painter, origin, inside in
                    for (step, name) in zip(group, names) { painter.draw(step, origin, name, .normal, &inside) }
                }
            }
            index = end
        }
    }
    private mutating func clip(_ clips: ArraySlice<GraphicsContext.Clip>, _ origin: CGPoint, _ name: String, _ blend: GraphicsContext.BlendMode, _ pass: inout RenderPass,
                               _ content: (inout CanvasPainter, CGPoint, inout RenderPass) -> Void) {
        guard let clip = clips.last else { return content(&self, origin, &pass) }
        let rest = clips.dropLast(), name = "\(name) clip\(clips.count)"
        var attributes: [String: AttributeValue] = blend == .normal ? [:] : ["blendMode": .string(blend.name)]
        // To a box, the engine cuts by itself.
        if clip.steps.count == 1, case .path(let path, _, _) = clip.steps[0].content, let box = clip.bounds, !box.isNull {
            let place = path.applying(clip.steps[0].state.transform).offsetBy(dx: -box.minX, dy: -box.minY)
            if let corners = place.boxCorners(box.size) {
                attributes.merge(corners.attributes.merging(["slowClipping": .bool(true)]) { a, _ in a }) { a, _ in a }
                return pass.add(item.elementID("box" + name), "view", box.offsetBy(dx: origin.x, dy: origin.y), attributes) {
                    self.clip(rest, CGPoint(x: -box.minX, y: -box.minY), name, .normal, &$0, content)
                }
            }
        }
        attributes["isolated"] = .bool(true)
        pass.add(item.elementID("layer" + name), "view", whole.offsetBy(dx: origin.x, dy: origin.y), attributes) { inside in
            self.clip(rest, .zero, name, .normal, &inside, content)
            var mask: [String: AttributeValue] = ["blendMode": .string(clip.isInverse ? "destinationOut" : "destinationIn")]
            if clip.opacity < 1 { mask["opacity"] = .number(clip.opacity) }
            inside.add(item.elementID("mask" + name), "view", whole, mask) { self.draw(clip.steps, .zero, name + "m", &$0) }
        }
    }
    private mutating func draw(_ step: GraphicsContext.Step, _ origin: CGPoint, _ name: String, _ blend: GraphicsContext.BlendMode, _ pass: inout RenderPass) {
        filter(step, step.state.filters[...], origin, name, blend, &pass)
    }
    /// The last filter that was added is the first that is done.
    private mutating func filter(_ step: GraphicsContext.Step, _ filters: ArraySlice<GraphicsContext.Filter>, _ origin: CGPoint, _ name: String, _ blend: GraphicsContext.BlendMode,
                                 _ pass: inout RenderPass) {
        let environment = step.state.environment, whole = whole, item = item
        if filters.isEmpty || blend != .normal {
            guard blend != .normal else { return put(step, origin, name, &pass) }
            return pass.add(item.elementID("blend" + name), "view", whole.offsetBy(dx: origin.x, dy: origin.y), ["blendMode": .string(blend.name)]) {
                filter(step, filters, .zero, name, .normal, &$0)
            }
        }
        let rest = filters.dropFirst(), place = whole.offsetBy(dx: origin.x, dy: origin.y), purpose = "filter\(filters.count)" + name
        func apply(_ effect: LayerEffect) {
            item.draw(effect, place, environment, &pass, purpose: purpose) { filter(step, rest, .zero, name, .normal, &$0) }
        }
        switch filters.first!.kind {
        case .effect(let effect): apply(effect)
        case .tint(let color): apply(.colors(.silhouette(color.resolved(in: environment))))
        case .threshold(let least, let color):
            // So steep that what is between is only the edge, a little smoothed.
            var matrix = ColorMatrix.silhouette(color.resolved(in: environment))
            let steep: Float = 24
            (matrix.a4, matrix.a5) = (matrix.a4 * steep, -matrix.a4 * steep * Float(least) + 0.5)
            apply(.colors(matrix))
        case .shadow(let color, let radius, let shift, let blend, let options):
            func shadow(_ pass: inout RenderPass) {
                var attributes: [String: AttributeValue] = ["colorMatrix": .list(ColorMatrix.silhouette(color.resolved(in: environment), isInverted: options.contains(.invertsAlpha)).rows)]
                if blend != .normal { attributes["blendMode"] = .string(blend.name) }
                if radius > 0 { attributes["contentBlur"] = .number(Double(radius) * _ResolvedStyle.spreadOfShadow) }
                pass.add(item.elementID("shadow" + purpose), "view", place.offsetBy(dx: shift.width, dy: shift.height), attributes) { inside in
                    // What is empty is drawn, too, where it is what casts the shadow.
                    if options.contains(.invertsAlpha) { inside.add(item.elementID("empty" + purpose), "view", whole, ["background": .string("rgba(0, 0, 0, 0)")]) }
                    filter(step, rest, .zero, name + "s\(filters.count)", .normal, &inside)
                }
            }
            if !options.contains(.shadowAbove) { shadow(&pass) }
            if !options.contains(.shadowOnly) { filter(step, rest, origin, name, .normal, &pass) }
            if options.contains(.shadowAbove) { shadow(&pass) }
        }
    }

    private mutating func put(_ step: GraphicsContext.Step, _ origin: CGPoint, _ name: String, _ pass: inout RenderPass) {
        let state = step.state, t = state.transform, isMoved = t.a == 1 && t.b == 0 && t.c == 0 && t.d == 1
        /// Around something whose own frame the transform moves.
        func moved(_ frame: CGRect, _ opacity: Double, _ content: (inout RenderPass) -> Void) {
            let faded: [String: AttributeValue] = opacity < 1 ? ["opacity": .number(opacity)] : [:]
            if isMoved { return pass.add(item.elementID("place" + name), "view", frame.offsetBy(dx: t.tx + origin.x, dy: t.ty + origin.y), faded, children: content) }
            let own = CGAffineTransform(translationX: frame.minX, y: frame.minY).concatenating(t).concatenating(CGAffineTransform(translationX: -frame.minX, y: -frame.minY))
            item.draw(.transform(ProjectionTransform(own)), frame.offsetBy(dx: origin.x, dy: origin.y), state.environment, &pass, purpose: "place" + name) {
                guard opacity < 1 else { return content(&$0) }
                $0.add(item.elementID("faded" + name), "view", CGRect(origin: .zero, size: frame.size), faded, children: content)
            }
        }
        switch step.content {
        case .path(let path, let shading, let isEvenOdd):
            var style = shading.style._resolve(in: state.environment).opacity(state.opacity)
            if case .color = style.paint {
                return item.draw(path.applying(t), style, whole.offsetBy(dx: origin.x, dy: origin.y), &pass, purpose: name, isEvenOdd: isEvenOdd)
            }
            let box = path.boundingRect
            guard !box.isNull else { return }
            // Laid out in what is drawn, unless it says where.
            style.paint = style.paint.within(box)
            if isMoved {
                style.paint = style.paint.offset(CGSize(width: t.tx, height: t.ty))
                return item.draw(path.applying(t), style, whole.offsetBy(dx: origin.x, dy: origin.y), &pass, purpose: name, isEvenOdd: isEvenOdd)
            }
            style.paint = style.paint.offset(CGSize(width: -box.minX, height: -box.minY))
            moved(box, 1) { item.draw(path.offsetBy(dx: -box.minX, dy: -box.minY), style, CGRect(origin: .zero, size: box.size), &$0, purpose: name, isEvenOdd: isEvenOdd) }
        case .view(let view, let frame):
            let shown = host.item(view), proposal = ProposedViewSize(frame.size)
            moved(frame, state.opacity) { shown.render(CGRect(origin: .zero, size: frame.size), proposal, &$0) }
        case .symbol(let id, let frame):
            let copy = copies[id, default: 0]
            copies[id] = copy + 1
            guard let shown = host.symbol(id, copy) else { return }
            let own = shown.measure(.unspecified)
            moved(frame, state.opacity) {
                // It is laid out as large as it is, and then made as large as it is to be.
                let scale = CGSize(width: own.width > 0 ? frame.width / own.width : 1, height: own.height > 0 ? frame.height / own.height : 1)
                let place = CGRect(x: (frame.width - own.width) / 2, y: (frame.height - own.height) / 2, width: own.width, height: own.height)
                guard scale != CGSize(width: 1, height: 1) else { return shown.render(CGRect(origin: .zero, size: own), .unspecified, &$0) }
                item.draw(.scale(scale, .center), place, state.environment, &$0, purpose: "sized" + name) { shown.render(CGRect(origin: .zero, size: own), .unspecified, &$0) }
            }
        case .layer(let steps):
            var attributes: [String: AttributeValue] = ["isolated": .bool(true)]
            if state.opacity < 1 { attributes["opacity"] = .number(state.opacity) }
            pass.add(item.elementID("layer" + name), "view", whole.offsetBy(dx: origin.x, dy: origin.y), attributes) { draw(steps, .zero, name + ".", &$0) }
        }
    }
}
