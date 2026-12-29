import Foundation

@frozen public enum ScrollTransitionPhase: Hashable, Sendable {
    case topLeading, identity, bottomTrailing
    public var isIdentity: Bool { self == .identity }
    public var value: Double {
        switch self {
        case .topLeading: -1
        case .identity: 0
        case .bottomTrailing: 1
        }
    }
}

public struct ScrollTransitionConfiguration: Sendable {
    /// How far a view has come in when it is wholly there: so much of its own length, of the length of what shows, and so many points.
    public struct Threshold: Sendable {
        private var own = 0.0, room = 0.0, more = 0.0
        public static let visible = Threshold(own: 1), hidden = Threshold()
        public static var centered: Threshold { Threshold(own: 0.5, room: 0.5) }
        public static func visible(_ amount: Double) -> Threshold { Threshold(own: min(max(amount, 0), 1)) }
        public func interpolated(towards other: Threshold, amount: Double) -> Threshold {
            func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * amount }
            return Threshold(own: between(own, other.own), room: between(room, other.room), more: between(more, other.more))
        }
        public func inset(by distance: Double) -> Threshold { Threshold(own: own, room: room, more: more + distance) }
        func way(_ length: CGFloat, _ shown: CGFloat) -> CGFloat { CGFloat(own) * length + CGFloat(room) * shown + CGFloat(more) }
    }
    fileprivate enum Kind { case identity, animated, interactive(UnitCurve) }
    fileprivate var kind: Kind
    fileprivate var animation: Animation?
    fileprivate var threshold = Threshold.visible

    public static let animated = ScrollTransitionConfiguration(kind: .animated, animation: .default), interactive = ScrollTransitionConfiguration(kind: .interactive(.easeInOut))
    public static let identity = ScrollTransitionConfiguration(kind: .identity)
    public static func animated(_ animation: Animation = .default) -> ScrollTransitionConfiguration { ScrollTransitionConfiguration(kind: .animated, animation: animation) }
    /// The curve is that of a view that comes in; one that goes runs along it backwards.
    public static func interactive(timingCurve: UnitCurve = .easeInOut) -> ScrollTransitionConfiguration { ScrollTransitionConfiguration(kind: .interactive(timingCurve)) }
    public func animation(_ animation: Animation) -> ScrollTransitionConfiguration {
        var configuration = self
        configuration.animation = animation
        return configuration
    }
    public func threshold(_ threshold: Threshold) -> ScrollTransitionConfiguration {
        var configuration = self
        configuration.threshold = threshold
        return configuration
    }
}

private struct ScrollTransitionModifier: PrimitiveModifier {
    let topLeading, bottomTrailing: ScrollTransitionConfiguration
    let axis: Axis?
    let transition: @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> any VisualEffect
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ScrollTransitionItem(self, inner, node) }
}
@MainActor private final class ScrollTransitionItem: ModifierItem<ScrollTransitionModifier> {
    override var spacer: SpacerItem? { inner.spacer }
    private var last: [LayerEffect]?

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let (effects, animation) = graph.track(node) { effects(frame, pass) }, outer = pass.transaction
        // Only the effect moves with the animation of the transition, and not what the view does itself.
        if let last, last != effects, let animation, !outer.disablesAnimations { pass.transaction.animation = animation }
        last = effects
        draw(effects[...], frame, node.environment, &pass) {
            $0.transaction = outer
            inner.render(CGRect(origin: .zero, size: frame.size), proposal, &$0)
        }
        pass.transaction = outer
    }
    private func effects(_ frame: CGRect, _ pass: RenderPass) -> ([LayerEffect], Animation?) {
        func parts(_ phase: ScrollTransitionPhase) -> [LayerEffect] { modifier.transition(EmptyVisualEffect(), phase)._effects.map(\.effect) }
        guard let scroll = pass.scroll else { return (parts(.identity), nil) }
        // Each step of the scroll may change it.
        scroll.places.isWatched = true
        let axis = modifier.axis ?? (scroll.places.axes.contains(.vertical) ? .vertical : .horizontal), place = scroll.coordinates.outside(frame), seen = scroll.places.seen
        let (low, high, first, end) = axis == .vertical ? (place.minY, place.maxY, seen.minY, seen.maxY) : (place.minX, place.maxX, seen.minX, seen.maxX)
        // How far it is in at either end, of the way that it has to be.
        func part(_ configuration: ScrollTransitionConfiguration, _ way: CGFloat) -> Double {
            if case .identity = configuration.kind { return 1 }
            let whole = configuration.threshold.way(high - low, end - first)
            return whole > 0 ? min(max(Double(way / whole), 0), 1) : way >= whole ? 1 : 0
        }
        let top = part(modifier.topLeading, high - first), bottom = part(modifier.bottomTrailing, end - low), isTop = top < bottom, here = min(top, bottom)
        let configuration = isTop ? modifier.topLeading : modifier.bottomTrailing, rest = parts(.identity)
        guard here < 1 else { return (rest, lastSide?.animation) }
        lastSide = configuration
        let away = parts(isTop ? .topLeading : .bottomTrailing)
        guard case .interactive(let curve) = configuration.kind else { return (away, configuration.animation) }
        return (LayerEffect.between(away, rest, curve.value(at: here)), configuration.animation)
    }
    /// The end that it was at last: it comes to its own look with the animation of that.
    private var lastSide: ScrollTransitionConfiguration?
}

extension LayerEffect {
    /// Partly the one and partly the other. Effects that are not of one kind have nothing between them.
    fileprivate static func between(_ a: [LayerEffect], _ b: [LayerEffect], _ part: Double) -> [LayerEffect] {
        a.count == b.count ? zip(a, b).map { $0.between($1, part) } : part < 0.5 ? a : b
    }
    private func between(_ other: LayerEffect, _ part: Double) -> LayerEffect {
        func mix<Value: Animatable>(_ a: Value, _ b: Value) -> Value {
            var value = a
            value.animatableData.interpolate(towards: b.animatableData, amount: part)
            return value
        }
        func mix(_ a: [Double], _ b: [Double]) -> [Double] { zip(a, b).map { mix($0, $1) } }
        switch (self, other) {
        case (.opacity(let a), .opacity(let b)): return .opacity(mix(a, b))
        case (.offset(let a), .offset(let b)): return .offset(mix(a, b))
        case (.scale(let a, let one), .scale(let b, let two)): return .scale(mix(a, b), mix(one, two))
        case (.rotation(let a, let one), .rotation(let b, let two)): return .rotation(mix(a, b), mix(one, two))
        case (.blur(let a, let one), .blur(let b, let two)) where one == two: return .blur(mix(a, b), isOpaque: one)
        case (.colors(let a), .colors(let b)): return .colors(ColorMatrix(rows: mix(a.rows, b.rows)))
        case (.transform(let a), .transform(let b)):
            var transform = ProjectionTransform()
            for path in [\ProjectionTransform.m11, \.m12, \.m13, \.m21, \.m22, \.m23, \.m31, \.m32, \.m33] { transform[keyPath: path] = mix(a[keyPath: path], b[keyPath: path]) }
            return .transform(transform)
        case (.turn(let a, let axis, let one, let z, let depth), .turn(let b, let other, let two, let otherZ, let otherDepth)):
            return .turn(mix(a, b), axis + (other - axis) * part, mix(one, two), anchorZ: mix(z, otherZ), perspective: mix(depth, otherDepth))
        default: return part < 0.5 ? self : other
        }
    }
}

extension View {
    nonisolated public func scrollTransition(_ configuration: ScrollTransitionConfiguration = .interactive, axis: Axis? = nil,
                                             transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect) -> some View {
        scrollTransition(topLeading: configuration, bottomTrailing: configuration, axis: axis, transition: transition)
    }
    nonisolated public func scrollTransition(topLeading: ScrollTransitionConfiguration, bottomTrailing: ScrollTransitionConfiguration, axis: Axis? = nil,
                                             transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect) -> some View {
        modifier(ScrollTransitionModifier(topLeading: topLeading, bottomTrailing: bottomTrailing, axis: axis, transition: { transition($0, $1) }))
    }
}
