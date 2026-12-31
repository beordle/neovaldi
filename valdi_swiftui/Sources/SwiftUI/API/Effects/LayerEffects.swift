import Foundation

/// What is done to a view as a whole, where it is drawn.
enum LayerEffect: Equatable {
    case opacity(Double), scale(CGSize, UnitPoint), rotation(Angle, UnitPoint), offset(CGSize)
    case blur(CGFloat, isOpaque: Bool), colors(ColorMatrix), multiply(Color), blend(BlendMode)
    /// Drawn by itself first, on black where it is opaque.
    case group(isOpaque: Bool)
    case transform(ProjectionTransform)
    case turn(Angle, SIMD3<Double>, UnitPoint, anchorZ: CGFloat, perspective: CGFloat)
}
extension LayoutItem {
    /// Puts `content`, whose corner is the origin of its pass, into `frame` with an effect.
    final func draw(_ effect: LayerEffect, _ frame: CGRect, _ environment: EnvironmentValues, _ pass: inout RenderPass, purpose: String = "view", _ content: (inout RenderPass) -> Void) {
        func add(_ attributes: [String: AttributeValue]) { pass.add(elementID(purpose), "view", frame, attributes, children: content) }
        /// The engine turns and scales an element about its middle: about another point, one that reaches as far on all sides of that. So
        /// it is one movement, also half way.
        func turn(about anchor: UnitPoint, _ attributes: [String: AttributeValue]) {
            let width = max(anchor.x, 1 - anchor.x) * 2 * frame.width, height = max(anchor.y, 1 - anchor.y) * 2 * frame.height
            let around = CGRect(x: frame.minX + anchor.x * frame.width - width / 2, y: frame.minY + anchor.y * frame.height - height / 2, width: width, height: height)
            pass.add(elementID(purpose), "view", around, attributes) { inside in
                guard around != frame else { return content(&inside) }
                inside.add(elementID(purpose + " place"), "view", frame.offsetBy(dx: -around.minX, dy: -around.minY), children: content)
            }
        }
        func pose(_ pose: Pose) {
            let whole = CGRect(origin: .zero, size: frame.size)
            pass.add(elementID(purpose), "view", frame, pose.outer) { $0.add(elementID(purpose + " scaled"), "view", whole, pose.inner, children: content) }
        }
        // One that changes nothing asks for no picture; its element stays, as what is in it would come anew.
        switch effect {
        case .opacity(let value): add(["opacity": .number(value)])
        case .offset(let offset): add(["translationX": .number(Double(offset.width)), "translationY": .number(Double(offset.height))])
        case .scale(let scale, let anchor): turn(about: anchor, ["scaleX": .number(Double(scale.width)), "scaleY": .number(Double(scale.height))])
        case .rotation(let angle, let anchor): turn(about: anchor, ["rotation": .number(angle.radians)])
        case .blur(let radius, false): add(radius > 0 ? ["contentBlur": .number(Double(radius) * 2)] : [:])
        case .blur(let radius, true):
            // What the edge takes from outside has no opacity: the rest gives it its color, and it ends where the view does.
            let whole = CGRect(origin: .zero, size: frame.size)
            pass.add(elementID(purpose), "view", frame, ["isolated": .bool(true)]) { inside in
                inside.add(elementID(purpose + " blurred"), "view", whole, ["contentBlur": .number(Double(max(radius, 0)) * 2), "colorMatrix": .list(ColorMatrix.opaque.rows)], children: content)
                mask(&inside, whole, purpose) { $0.add(elementID(purpose + " whole"), "view", whole, ["background": .string(Color.RGBA.mask.css)]) }
            }
        case .colors(let matrix): add(matrix.attributes)
        case .multiply(let color): add(ColorMatrix.multiply(color.resolved(in: environment)).attributes)
        case .blend(let mode): add(mode == .normal ? [:] : ["blendMode": .string(mode.name)])
        case .group(let isOpaque):
            add(["isolated": .bool(true)].merging(isOpaque ? ["background": .string(Color.black.resolved(in: environment).css)] : [:]) { a, _ in a })
        case .transform(let transform): pose(Pose(transform, frame.size))
        case .turn(let angle, let axis, let anchor, let anchorZ, let perspective):
            pose(Pose(angle, axis: (CGFloat(axis.x), CGFloat(axis.y), CGFloat(axis.z)), anchor: anchor, anchorZ: anchorZ, perspective: perspective, frame.size))
        }
    }
    /// Several, the first of them on the content itself.
    final func draw(_ effects: ArraySlice<LayerEffect>, _ frame: CGRect, _ environment: EnvironmentValues, _ pass: inout RenderPass, purpose: String = "", _ content: (inout RenderPass) -> Void) {
        guard let last = effects.last else { return pass.add(elementID("plain" + purpose), "view", frame, children: content) }
        guard effects.count > 1 else { return draw(last, frame, environment, &pass, purpose: "effect" + purpose, content) }
        draw(last, frame, environment, &pass, purpose: "effect\(effects.count)" + purpose) { draw(effects.dropLast(), CGRect(origin: .zero, size: frame.size), environment, &$0, purpose: purpose, content) }
    }
}

struct LayerEffectModifier: PrimitiveModifier, Equatable {
    var effect: LayerEffect
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { LayerEffectItem(self, inner, node) }
}
@MainActor private final class LayerEffectItem: ModifierItem<LayerEffectModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        draw(modifier.effect, frame, node.environment, &pass) { inner.render(CGRect(origin: .zero, size: frame.size), proposal, &$0) }
    }
}
/// Turns the colors of a view back that the system turns around with the rest of the screen. What is in it is turned back with it.
private struct KeptColors: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityInvertColors) private var isInverted
    @Environment(\.isTurnedBack) private var isTurnedBack
    nonisolated init(isActive: Bool) { self.isActive = isActive }
    func body(content: Content) -> some View {
        let isKept = isActive && isInverted && !isTurnedBack
        content.environment(\.isTurnedBack, isKept || isTurnedBack).modifier(LayerEffectModifier(effect: isKept ? .colors(.invert(1)) : .blend(.normal)))
    }
}
private enum TurnedBackKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { fileprivate var isTurnedBack: Bool { get { self[TurnedBackKey.self] } set { self[TurnedBackKey.self] = newValue } } }
extension View {
    /// Keeps the colors of a picture or a video where the user has the system invert all others.
    nonisolated public func accessibilityIgnoresInvertColors(_ active: Bool = true) -> some View { modifier(KeptColors(isActive: active)) }
}
extension View {
    nonisolated private func effect(_ effect: LayerEffect) -> some View { modifier(LayerEffectModifier(effect: effect)) }
    nonisolated public func blur(radius: CGFloat, opaque: Bool = false) -> some View { effect(.blur(radius, isOpaque: opaque)) }
    nonisolated public func brightness(_ amount: Double) -> some View { effect(.colors(.brightness(amount))) }
    nonisolated public func contrast(_ amount: Double) -> some View { effect(.colors(.contrast(amount))) }
    nonisolated public func saturation(_ amount: Double) -> some View { effect(.colors(.saturation(amount))) }
    nonisolated public func grayscale(_ amount: Double) -> some View { effect(.colors(.saturation(1 - amount))) }
    nonisolated public func hueRotation(_ angle: Angle) -> some View { effect(.colors(.hueRotation(angle))) }
    nonisolated public func colorInvert() -> some View { effect(.colors(.invert(1))) }
    nonisolated public func colorMultiply(_ color: Color) -> some View { effect(.multiply(color)) }
    nonisolated public func luminanceToAlpha() -> some View { effect(.colors(.luminanceToAlpha)) }
    nonisolated public func blendMode(_ blendMode: BlendMode) -> some View { effect(.blend(blendMode)) }
    nonisolated public func compositingGroup() -> some View { effect(.group(isOpaque: false)) }
    /// The engine draws everything as this asks for; that it is one layer is what it says.
    nonisolated public func drawingGroup(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear) -> some View { effect(.group(isOpaque: opaque)) }
    /// The engine sees all that is tilted from one distance. So `perspective` tells whether sides that go away get smaller at all: with
    /// 0, or so little that this is nearer to it, they do not.
    nonisolated public func rotation3DEffect(_ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some View {
        effect(.turn(angle, SIMD3(Double(axis.x), Double(axis.y), Double(axis.z)), anchor, anchorZ: anchorZ, perspective: perspective))
    }
    /// The engine moves, turns and scales; what is askew is drawn upright.
    nonisolated public func transformEffect(_ transform: CGAffineTransform) -> some View { effect(.transform(ProjectionTransform(transform))) }
    nonisolated public func projectionEffect(_ transform: ProjectionTransform) -> some View { effect(.transform(transform)) }
    nonisolated public func border<S: ShapeStyle>(_ content: S, width: CGFloat = 1) -> some View { overlay(Rectangle().strokeBorder(content, lineWidth: width)) }
}

/// An effect on where a view is drawn, that depends on the size of it.
@MainActor @preconcurrency public protocol GeometryEffect: Animatable, ViewModifier where Body == Never {
    nonisolated func effectValue(size: CGSize) -> ProjectionTransform
}
extension GeometryEffect {
    public static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> {
        GeometryEffectNode(view, context)
    }
    /// Only where it is drawn changes, and that is so here for each of them.
    nonisolated public func ignoredByLayout() -> _IgnoredByLayoutEffect<Self> { _IgnoredByLayoutEffect(base: self) }
}
public struct _IgnoredByLayoutEffect<Base: GeometryEffect>: GeometryEffect {
    nonisolated(unsafe) var base: Base
    nonisolated public func effectValue(size: CGSize) -> ProjectionTransform { base.effectValue(size: size) }
    nonisolated public var animatableData: Base.AnimatableData { get { base.animatableData } set { base.animatableData = newValue } }
}
/// Reads the state of an effect as a view's is read, and hands what it comes to on.
@MainActor private final class GeometryEffectNode<V: View, Effect: GeometryEffect>: _TypedNode<ModifiedContent<V, Effect>> {
    private var child: _TypedNode<ModifiedContent<V, SizedEffectModifier>>?
    private var properties = PropertyStorage()
    override init(_ view: ModifiedContent<V, Effect>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { child?.items ?? [] }
    override var children: [_ViewNode] { child.map { [$0] } ?? [] }
    override func evaluate() {
        let effect = reading {
            properties.install(in: &view.modifier, of: self)
            return view.modifier
        }
        let inner = view.content.modifier(SizedEffectModifier { size in [.transform(effect.effectValue(size: size))] })
        if let child { child.update(inner, environment) } else { child = ModifiedContent._makeNode(inner, _NodeContext(graph: graph, parent: self, environment: environment)) }
    }
    override func unmount() {
        super.unmount()
        properties.unmount()
    }
}
/// Effects that are only known where the view is laid out.
struct SizedEffectModifier: PrimitiveModifier {
    let effects: (CGSize) -> [LayerEffect]
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { SizedEffectItem(self, inner, node) }
}
@MainActor private final class SizedEffectItem: ModifierItem<SizedEffectModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        draw(modifier.effects(frame.size)[...], frame, node.environment, &pass) { inner.render(CGRect(origin: .zero, size: frame.size), proposal, &$0) }
    }
}

// MARK: Visual effects

/// What may be done to a view once it is known where it lies: nothing that would lay it out anew.
public protocol VisualEffect: Animatable, Sendable {
    var _effects: [_VisualEffectPart] { get }
}
public struct _VisualEffectPart: Sendable { let effect: LayerEffect }
public struct EmptyVisualEffect: VisualEffect {
    public init() {}
    public var _effects: [_VisualEffectPart] { [] }
}
private struct JoinedVisualEffect: VisualEffect { let _effects: [_VisualEffectPart] }
extension VisualEffect {
    private func with(_ effect: LayerEffect) -> JoinedVisualEffect { JoinedVisualEffect(_effects: _effects + [_VisualEffectPart(effect: effect)]) }
    public func opacity(_ opacity: Double) -> some VisualEffect { with(.opacity(opacity)) }
    public func offset(_ offset: CGSize) -> some VisualEffect { with(.offset(offset)) }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some VisualEffect { with(.offset(CGSize(width: x, height: y))) }
    public func scaleEffect(_ scale: CGSize, anchor: UnitPoint = .center) -> some VisualEffect { with(.scale(scale, anchor)) }
    public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some VisualEffect { with(.scale(CGSize(width: s, height: s), anchor)) }
    public func scaleEffect(x: CGFloat = 1.0, y: CGFloat = 1.0, anchor: UnitPoint = .center) -> some VisualEffect { with(.scale(CGSize(width: x, height: y), anchor)) }
    public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some VisualEffect { with(.rotation(angle, anchor)) }
    public func rotation3DEffect(_ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some VisualEffect {
        with(.turn(angle, SIMD3(Double(axis.x), Double(axis.y), Double(axis.z)), anchor, anchorZ: anchorZ, perspective: perspective))
    }
    public func transformEffect(_ transform: CGAffineTransform) -> some VisualEffect { with(.transform(ProjectionTransform(transform))) }
    public func transformEffect(_ transform: ProjectionTransform) -> some VisualEffect { with(.transform(transform)) }
    public func blur(radius: CGFloat, opaque: Bool = false) -> some VisualEffect { with(.blur(radius, isOpaque: opaque)) }
    public func brightness(_ amount: Double) -> some VisualEffect { with(.colors(.brightness(amount))) }
    public func contrast(_ amount: Double) -> some VisualEffect { with(.colors(.contrast(amount))) }
    public func saturation(_ amount: Double) -> some VisualEffect { with(.colors(.saturation(amount))) }
    public func grayscale(_ amount: Double) -> some VisualEffect { with(.colors(.saturation(1 - amount))) }
    public func hueRotation(_ angle: Angle) -> some VisualEffect { with(.colors(.hueRotation(angle))) }
    public func blendMode(_ blendMode: BlendMode) -> some VisualEffect { with(.blend(blendMode)) }
}
private struct VisualEffectModifier: PrimitiveModifier {
    let effect: @Sendable (EmptyVisualEffect, GeometryProxy) -> any VisualEffect
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { VisualEffectItem(self, inner, node) }
}
@MainActor private final class VisualEffectItem: ModifierItem<VisualEffectModifier> {
    private let geometry = GeometryPlace()
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        geometry.move(to: frame, pass)
        var parts: [LayerEffect] = []
        graph.track(node) { parts = modifier.effect(EmptyVisualEffect(), GeometryProxy(place: geometry))._effects.map(\.effect) }
        draw(parts[...], frame, node.environment, &pass) { inner.render(CGRect(origin: .zero, size: frame.size), proposal, &$0) }
    }
}
extension View {
    nonisolated public func visualEffect(_ effect: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> some VisualEffect) -> some View {
        modifier(VisualEffectModifier(effect: { effect($0, $1) }))
    }
}
