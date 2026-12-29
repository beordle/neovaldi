import Foundation

/// What a canvas is drawn with. A copy draws into the same picture, and has its own transform, opacity, clips and filters.
public struct GraphicsContext {
    /// A thing that was drawn, and how the context was then.
    struct Step {
        enum Content {
            case path(Path, Shading, isEvenOdd: Bool)
            /// Where a view goes that shows a picture, a text or a symbol, and how many of its kind it is.
            case view(AnyView, CGRect), symbol(AnyHashable, CGRect)
            case layer([Step])
        }
        let content: Content
        let state: State
    }
    /// What is left out of everything that is drawn after it.
    final class Clip {
        let steps: [Step]
        let opacity: Double, isInverse: Bool
        /// Where nothing outside of it is seen; nil for an inverse one.
        let bounds: CGRect?
        init(_ steps: [Step], _ opacity: Double, _ isInverse: Bool, _ bounds: CGRect?) { (self.steps, self.opacity, self.isInverse, self.bounds) = (steps, opacity, isInverse, bounds) }
    }
    struct State {
        var transform = CGAffineTransform.identity
        var opacity = 1.0
        var blendMode = BlendMode.normal
        var clips: [Clip] = []
        var filters: [Filter] = []
        var environment: EnvironmentValues
    }
    /// Shared by the copies of a context.
    final class Drawing { var steps: [Step] = [] }

    let drawing: Drawing
    let host: any CanvasHost
    let size: CGSize
    var state: State
    init(_ host: any CanvasHost, _ size: CGSize, _ state: State, _ drawing: Drawing = Drawing()) { (self.host, self.size, self.state, self.drawing) = (host, size, state, drawing) }

    /// Of what is drawn from here on.
    public var opacity: Double { get { state.opacity } set { state.opacity = newValue } }
    public var blendMode: BlendMode { get { state.blendMode } set { state.blendMode = newValue } }
    /// What colors, texts and pictures are resolved in from here on.
    public var environment: EnvironmentValues { get { state.environment } set { state.environment = newValue } }
    public var transform: CGAffineTransform { get { state.transform } set { state.transform = newValue } }
    public mutating func scaleBy(x: CGFloat, y: CGFloat) { state.transform = state.transform.scaledBy(x: x, y: y) }
    public mutating func rotate(by angle: Angle) { state.transform = state.transform.rotated(by: CGFloat(angle.radians)) }
    public mutating func translateBy(x: CGFloat, y: CGFloat) { state.transform = state.transform.translatedBy(x: x, y: y) }
    public mutating func concatenate(_ matrix: CGAffineTransform) { state.transform = matrix.concatenating(state.transform) }

    private func add(_ content: Step.Content) { drawing.steps.append(Step(content: content, state: state)) }

    // MARK: Paths

    public func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) { add(.path(path, shading, isEvenOdd: style.isEOFilled)) }
    public func stroke(_ path: Path, with shading: Shading, lineWidth: CGFloat = 1) { stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth)) }
    public func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) { add(.path(path.strokedPath(style), shading, isEvenOdd: false)) }

    // MARK: Layers and clips

    /// The same place, from which nothing was drawn yet, and with none of what is done to the layer as a whole.
    private func layer() -> GraphicsContext { GraphicsContext(host, size, State(transform: state.transform, environment: state.environment)) }
    public func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {
        var layer = layer()
        try content(&layer)
        add(.layer(layer.drawing.steps))
    }
    @frozen public struct ClipOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Leaves what is outside.
        public static var inverse: ClipOptions { ClipOptions(rawValue: 1) }
    }
    public mutating func clip(to path: Path, style: FillStyle = FillStyle(), options: ClipOptions = ClipOptions()) {
        let layer = layer(), isInverse = options.contains(.inverse)
        layer.fill(path, with: .color(.white), style: style)
        state.clips.append(Clip(layer.drawing.steps, 1, isInverse, isInverse ? nil : path.applying(state.transform).boundingRect))
    }
    public mutating func clipToLayer(opacity: Double = 1, options: ClipOptions = ClipOptions(), content: (inout GraphicsContext) throws -> Void) rethrows {
        var layer = layer()
        try content(&layer)
        state.clips.append(Clip(layer.drawing.steps, opacity, options.contains(.inverse), nil))
    }
    public var clipBoundingRect: CGRect {
        state.clips.compactMap(\.bounds).reduce(CGRect(origin: .zero, size: size)) { $0.intersection($1) }.applying(state.transform.inverted())
    }

    // MARK: Pictures, texts and symbols

    public struct ResolvedImage {
        let image: Image
        public let size: CGSize
        /// How far below the top the letters beside it stand.
        public let baseline: CGFloat
        /// What a symbol is drawn with; nil for what it is made of.
        public var shading: Shading?
    }
    public struct ResolvedText {
        let text: Text
        let item: LayoutItem
        public var shading: Shading
        private func dimensions(_ size: CGSize) -> UncheckedBox<(size: CGSize, first: CGFloat, last: CGFloat)> {
            MainActor.assumeIsolated {
                let all = item.dimensions(ProposedViewSize(size))
                return UncheckedBox((all.size, all[VerticalAlignment.firstTextBaseline], all[VerticalAlignment.lastTextBaseline]))
            }
        }
        public func measure(in size: CGSize) -> CGSize { dimensions(size).value.size }
        public func firstBaseline(in size: CGSize) -> CGFloat { dimensions(size).value.first }
        public func lastBaseline(in size: CGSize) -> CGFloat { dimensions(size).value.last }
    }
    public struct ResolvedSymbol {
        let id: AnyHashable
        public let size: CGSize
    }
    public func resolve(_ image: Image) -> ResolvedImage {
        let (size, baseline) = MainActor.assumeIsolated {
            let all = host.item(AnyView(image.environment(\.self, state.environment))).dimensions(.unspecified)
            return UncheckedBox((all.size, all[VerticalAlignment.firstTextBaseline]))
        }.value
        return ResolvedImage(image: image, size: size, baseline: baseline)
    }
    public func resolve(_ text: Text) -> ResolvedText {
        ResolvedText(text: text, item: MainActor.assumeIsolated { UncheckedBox(host.item(AnyView(text.environment(\.self, state.environment)))) }.value, shading: .foreground)
    }
    /// The one of the canvas's symbols that has this tag.
    public func resolveSymbol<ID: Hashable>(id: ID) -> ResolvedSymbol? {
        MainActor.assumeIsolated { UncheckedBox(host.symbol(AnyHashable(id))?.measure(.unspecified)) }.value.map { ResolvedSymbol(id: AnyHashable(id), size: $0) }
    }
    private static func place(_ size: CGSize, _ point: CGPoint, _ anchor: UnitPoint) -> CGRect { CGRect(x: point.x - anchor.x * size.width, y: point.y - anchor.y * size.height, width: size.width, height: size.height) }

    public func draw(_ image: ResolvedImage, in rect: CGRect, style: FillStyle = FillStyle()) {
        let view = image.image.resizable().environment(\.self, state.environment)
        add(.view(image.shading.map { AnyView(view.foregroundStyle(AnyShapeStyle(erased: $0.style))) } ?? AnyView(view), rect))
    }
    public func draw(_ image: ResolvedImage, at point: CGPoint, anchor: UnitPoint = .center) { draw(image, in: Self.place(image.size, point, anchor)) }
    public func draw(_ image: Image, in rect: CGRect, style: FillStyle = FillStyle()) { draw(resolve(image), in: rect, style: style) }
    public func draw(_ image: Image, at point: CGPoint, anchor: UnitPoint = .center) { draw(resolve(image), at: point, anchor: anchor) }
    /// As many lines as the rectangle takes.
    public func draw(_ text: ResolvedText, in rect: CGRect) {
        let view = text.text.foregroundStyle(AnyShapeStyle(erased: text.shading.style)).environment(\.self, state.environment)
        add(.view(AnyView(view), CGRect(origin: rect.origin, size: text.measure(in: rect.size))))
    }
    public func draw(_ text: ResolvedText, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(text, in: Self.place(text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity)), point, anchor))
    }
    public func draw(_ text: Text, in rect: CGRect) { draw(resolve(text), in: rect) }
    public func draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) { draw(resolve(text), at: point, anchor: anchor) }
    public func draw(_ symbol: ResolvedSymbol, in rect: CGRect) { add(.symbol(symbol.id, rect)) }
    public func draw(_ symbol: ResolvedSymbol, at point: CGPoint, anchor: UnitPoint = .center) { draw(symbol, in: Self.place(symbol.size, point, anchor)) }
}

/// What gives a context the views that it measures and draws.
@MainActor protocol CanvasHost: AnyObject {
    func item(_ view: AnyView) -> LayoutItem
    func symbol(_ id: AnyHashable) -> LayoutItem?
    /// What a symbol has drawn, for the next place that it is drawn at.
    func stamped(_ elements: [Element]) -> [Element]
}
