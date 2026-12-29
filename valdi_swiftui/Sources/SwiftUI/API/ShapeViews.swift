import Foundation

/// A view that shows a shape, and that more can be drawn over: another fill, a line along its edge.
public protocol ShapeView<Content>: View {
    associatedtype Content: Shape
    nonisolated var shape: Content { get }
}
extension ShapeView {
    nonisolated public func fill<S: ShapeStyle>(_ content: S = .foreground, style: FillStyle = FillStyle()) -> FillShapeView<Content, S, Self> {
        FillShapeView(shape: shape, style: content, fillStyle: style, background: self)
    }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeShapeView<Content, S, Self> {
        StrokeShapeView(shape: shape, style: content, strokeStyle: style, isAntialiased: antialiased, background: self)
    }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeShapeView<Content, S, Self> {
        stroke(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}
extension ShapeView where Content: InsettableShape {
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, style: StrokeStyle, antialiased: Bool = true) -> StrokeBorderShapeView<Content, S, Self> {
        StrokeBorderShapeView(shape: shape, style: content, strokeStyle: style, isAntialiased: antialiased, background: self)
    }
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeBorderShapeView<Content, S, Self> {
        strokeBorder(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}

extension Shape {
    nonisolated public func fill<S: ShapeStyle>(_ content: S = .foreground, style: FillStyle = FillStyle()) -> _ShapeView<Self, S> { _ShapeView(shape: self, style: content, fillStyle: style) }
    nonisolated public func fill(style: FillStyle = FillStyle()) -> some View { _ShapeView(shape: self, style: ForegroundStyle(), fillStyle: style) }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeShapeView<Self, S, EmptyView> {
        StrokeShapeView(shape: self, style: content, strokeStyle: style, isAntialiased: antialiased, background: EmptyView())
    }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeShapeView<Self, S, EmptyView> {
        stroke(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}
extension InsettableShape {
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, style: StrokeStyle, antialiased: Bool = true) -> StrokeBorderShapeView<Self, S, EmptyView> {
        StrokeBorderShapeView(shape: self, style: content, strokeStyle: style, isAntialiased: antialiased, background: EmptyView())
    }
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeBorderShapeView<Self, S, EmptyView> {
        strokeBorder(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}
/// A shape as a view is one that is filled, whether it says so or not.
extension ShapeStyle where Self: View, Body == _ShapeView<Rectangle, Self> {
    public var body: _ShapeView<Rectangle, Self> { _ShapeView(shape: Rectangle(), style: self) }
}

public struct FillShapeView<Content: Shape, Style: ShapeStyle, Background: View>: ShapeView {
    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle
    public nonisolated(unsafe) var background: Background
    nonisolated public init(shape: Content, style: Style, fillStyle: FillStyle, background: Background) {
        (self.shape, self.style, self.fillStyle, self.background) = (shape, style, fillStyle, background)
    }
    public var body: some View { ShapeLayers(background: background, shape: _ShapeView(shape: shape, style: style, fillStyle: fillStyle)) }
}
public struct StrokeShapeView<Content: Shape, Style: ShapeStyle, Background: View>: ShapeView {
    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle
    public var isAntialiased: Bool
    public nonisolated(unsafe) var background: Background
    nonisolated public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        (self.shape, self.style, self.strokeStyle, self.isAntialiased, self.background) = (shape, style, strokeStyle, isAntialiased, background)
    }
    public var body: some View { ShapeLayers(background: background, shape: _ShapeView(shape: shape.stroke(style: strokeStyle), style: style)) }
}
public struct StrokeBorderShapeView<Content: InsettableShape, Style: ShapeStyle, Background: View>: ShapeView {
    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle
    public var isAntialiased: Bool
    public nonisolated(unsafe) var background: Background
    nonisolated public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        (self.shape, self.style, self.strokeStyle, self.isAntialiased, self.background) = (shape, style, strokeStyle, isAntialiased, background)
    }
    public var body: some View { ShapeLayers(background: background, shape: _ShapeView(shape: shape.inset(by: strokeStyle.lineWidth / 2).stroke(style: strokeStyle), style: style)) }
}
/// What was drawn before, under what is drawn now.
private struct ShapeLayers<Background: View, Front: View>: View {
    let background: Background
    let shape: Front
    @ViewBuilder var body: some View {
        if Background.self == EmptyView.self { shape } else { shape.background { background } }
    }
}

public struct _ShapeView<Content: Shape, Style: ShapeStyle>: ShapeView {
    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle
    nonisolated public init(shape: Content, style: Style, fillStyle: FillStyle = FillStyle()) {
        (self.shape, self.style, self.fillStyle) = (shape, style, fillStyle)
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { ShapeItem($0) } }
}

/// A line that stays as it is: at most how wide it is and where it ends change, which are attributes that the engine moves.
private protocol SteadyLine { nonisolated func isSteady(since old: Any) -> Bool }
extension TrimmedShape: SteadyLine { nonisolated fileprivate func isSteady(since old: Any) -> Bool { (old as? Self)?.shape.animatableData == shape.animatableData } }
private protocol EvenLine { nonisolated func isMovedByAttributes(from old: Any) -> Bool }
extension StrokedShape: EvenLine {
    nonisolated fileprivate func isMovedByAttributes(from old: Any) -> Bool {
        // One that the engine would draw otherwise than it is meant is drawn here, as an area.
        func isLeftToTheEngine(_ style: StrokeStyle) -> Bool { style.dash.isEmpty && (style.lineWidth <= 1.5 || style.lineCap == .round && style.lineJoin == .round) }
        guard let old = old as? Self, isLeftToTheEngine(style), isLeftToTheEngine(old.style) else { return false }
        return (shape as? any SteadyLine)?.isSteady(since: old.shape) ?? (shape.animatableData == old.shape.animatableData)
    }
}
extension _ShapeView: MovedByAttributes {
    /// So is the radius of a box.
    func isMovedByAttributes(from old: _ShapeView) -> Bool {
        if let line = shape as? any EvenLine { return style is Color && line.isMovedByAttributes(from: old.shape) }
        return [shape, old.shape].allSatisfy { ($0 as? RoundedRectangle).map { $0.cornerSize.width == $0.cornerSize.height } ?? false }
    }
}

@MainActor private final class ShapeItem<S: Shape, Style: ShapeStyle>: LayoutItem {
    private unowned let node: LeafNode<_ShapeView<S, Style>>
    init(_ node: LeafNode<_ShapeView<S, Style>>) {
        self.node = node
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { node.view.shape.sizeThatFits(proposal) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let view = node.view
        draw(view.shape.path(of: frame, pass), view.style._resolve(in: node.environment), frame, &pass, isEvenOdd: view.fillStyle.isEOFilled)
    }
}
extension Shape {
    /// Its path for a frame of `pass`, from the corner of that.
    nonisolated func path(of frame: CGRect, _ pass: RenderPass) -> Path {
        var container = pass.container
        container?.frame.origin.x -= frame.minX
        container?.frame.origin.y -= frame.minY
        return ContainerShape.during(container) { path(in: CGRect(origin: .zero, size: frame.size)) }
    }
}
