import Foundation

public enum ColorRenderingMode: Sendable { case nonLinear, linear, extendedLinear }

/// What a canvas is drawn with.
public struct GraphicsContext {
    public struct Shading {
        let style: any ShapeStyle
        public static func color(_ color: Color) -> Shading { Shading(style: color) }
        public static func style<S: ShapeStyle>(_ style: S) -> Shading { Shading(style: style) }
    }
    /// Shared by the copies of a context, which may each have their own opacity.
    final class Drawing {
        struct Step {
            let path: Path
            let shading: Shading
            let opacity: Double
            var stroke: StrokeStyle?
            var isEvenOdd = false
        }
        var steps: [Step] = []
    }
    let drawing = Drawing()
    /// Of what is drawn from here on.
    public var opacity = 1.0

    public func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        drawing.steps.append(.init(path: path, shading: shading, opacity: opacity, isEvenOdd: style.isEOFilled))
    }
    public func stroke(_ path: Path, with shading: Shading, lineWidth: CGFloat = 1) { stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth)) }
    public func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
        drawing.steps.append(.init(path: path, shading: shading, opacity: opacity, stroke: style))
    }
}

public struct Canvas<Symbols: View>: View {
    nonisolated(unsafe) let renderer: (inout GraphicsContext, CGSize) -> Void
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { CanvasItem($0) } }
}
extension Canvas where Symbols == EmptyView {
    nonisolated public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false,
                            renderer: @escaping (inout GraphicsContext, CGSize) -> Void) { self.renderer = renderer }
}
@MainActor private final class CanvasItem<Symbols: View>: LayoutItem {
    private unowned let node: LeafNode<Canvas<Symbols>>
    init(_ node: LeafNode<Canvas<Symbols>>) {
        self.node = node
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        var context = GraphicsContext()
        node.view.renderer(&context, frame.size)
        pass.add(elementID("view"), "view", frame, ["touchEnabled": .bool(false)]) { inside in
            for (index, step) in context.drawing.steps.enumerated() {
                draw(step.path, step.shading.style._resolve(in: node.environment).paint.opacity(step.opacity), CGRect(origin: .zero, size: frame.size), &inside,
                     purpose: " \(index)", stroke: step.stroke, isEvenOdd: step.isEvenOdd)
            }
        }
    }
}
