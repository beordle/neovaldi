import Foundation

extension RectangleCornerRadii: Animatable {
    public var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(topLeading, bottomLeading), AnimatablePair(bottomTrailing, topTrailing)) }
        set { (topLeading, bottomLeading, bottomTrailing, topTrailing) = (newValue.first.first, newValue.first.second, newValue.second.first, newValue.second.second) }
    }
}
extension RoundedRectangle {
    nonisolated public var animatableData: CGSize.AnimatableData { get { cornerSize.animatableData } set { cornerSize.animatableData = newValue } }
}
extension UnevenRoundedRectangle {
    nonisolated public var animatableData: RectangleCornerRadii.AnimatableData { get { cornerRadii.animatableData } set { cornerRadii.animatableData = newValue } }
}
extension InsetBox {
    nonisolated var animatableData: AnimatablePair<S.AnimatableData, CGFloat> {
        get { AnimatablePair(shape.animatableData, amount) }
        set { (shape.animatableData, amount) = (newValue.first, newValue.second) }
    }
}

extension TrimmedShape {
    nonisolated var animatableData: AnimatablePair<S.AnimatableData, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(shape.animatableData, AnimatablePair(start, end)) }
        set { (shape.animatableData, start, end) = (newValue.first, newValue.second.first, newValue.second.second) }
    }
}
extension StrokedShape {
    nonisolated var animatableData: AnimatablePair<S.AnimatableData, StrokeStyle.AnimatableData> {
        get { AnimatablePair(shape.animatableData, style.animatableData) }
        set { (shape.animatableData, style.animatableData) = (newValue.first, newValue.second) }
    }
}
extension CombinedShape {
    nonisolated var animatableData: AnimatablePair<One.AnimatableData, Other.AnimatableData> {
        get { AnimatablePair(one.animatableData, other.animatableData) }
        set { (one.animatableData, other.animatableData) = (newValue.first, newValue.second) }
    }
}
extension SizedShape {
    nonisolated var animatableData: AnimatablePair<S.AnimatableData, AnimatablePair<CGSize.AnimatableData, UnitPoint.AnimatableData>> {
        get { AnimatablePair(shape.animatableData, AnimatablePair(size.animatableData, anchor.animatableData)) }
        set { (shape.animatableData, size.animatableData, anchor.animatableData) = (newValue.first, newValue.second.first, newValue.second.second) }
    }
}
extension OffsetShape {
    nonisolated public var animatableData: AnimatablePair<Content.AnimatableData, CGSize.AnimatableData> {
        get { AnimatablePair(shape.animatableData, offset.animatableData) }
        set { (shape.animatableData, offset.animatableData) = (newValue.first, newValue.second) }
    }
}
extension ScaledShape {
    nonisolated public var animatableData: AnimatablePair<Content.AnimatableData, AnimatablePair<CGSize.AnimatableData, UnitPoint.AnimatableData>> {
        get { AnimatablePair(shape.animatableData, AnimatablePair(scale.animatableData, anchor.animatableData)) }
        set { (shape.animatableData, scale.animatableData, anchor.animatableData) = (newValue.first, newValue.second.first, newValue.second.second) }
    }
}
extension RotatedShape {
    nonisolated public var animatableData: AnimatablePair<Content.AnimatableData, AnimatablePair<Angle.AnimatableData, UnitPoint.AnimatableData>> {
        get { AnimatablePair(shape.animatableData, AnimatablePair(angle.animatableData, anchor.animatableData)) }
        set { (shape.animatableData, angle.animatableData, anchor.animatableData) = (newValue.first, newValue.second.first, newValue.second.second) }
    }
}
extension TransformedShape {
    nonisolated public var animatableData: Content.AnimatableData { get { shape.animatableData } set { shape.animatableData = newValue } }
}

/// The data of something whose type is not known, and which may be of another type each time: only data of one type have something in between.
@frozen public struct _AnyAnimatableData: VectorArithmetic {
    /// None for what is nothing, whatever it is added to.
    @usableFromInline var vector: (any VectorArithmetic)?
    init(_ vector: (any VectorArithmetic)?) { self.vector = vector }
    init(of value: any Animatable) {
        func data<A: Animatable>(_ value: A) -> any VectorArithmetic { value.animatableData }
        self.init(data(value))
    }
    func put(into value: inout any Animatable) {
        func put<A: Animatable>(_ old: A) -> A {
            var new = old
            if let data = vector as? A.AnimatableData { new.animatableData = data }
            return new
        }
        value = put(value)
    }
    private static func combine(_ a: Self, _ b: Self, _ add: Bool) -> Self {
        guard let other = b.vector else { return a }
        func with<V: VectorArithmetic>(_ other: V) -> any VectorArithmetic {
            guard let own = a.vector else { return add ? other : V.zero - other }
            guard let own = own as? V else { return own }
            return add ? own + other : own - other
        }
        return Self(with(other))
    }
    public static var zero: Self { Self(nil) }
    public static func + (a: Self, b: Self) -> Self { combine(a, b, true) }
    public static func - (a: Self, b: Self) -> Self { combine(a, b, false) }
    public static func == (a: Self, b: Self) -> Bool {
        func same<V: VectorArithmetic>(_ own: V) -> Bool { b.vector.map { ($0 as? V) == own } ?? (own == .zero) }
        return a.vector.map { same($0) } ?? (b.vector == nil || b == a)
    }
    public mutating func scale(by rhs: Double) { vector?.scale(by: rhs) }
    public var magnitudeSquared: Double { vector?.magnitudeSquared ?? 0 }
}
extension AnyShape {
    nonisolated public var animatableData: _AnyAnimatableData {
        get { _AnyAnimatableData(of: shape) }
        set {
            var changed: any Animatable = shape
            newValue.put(into: &changed)
            shape = changed as! any Shape
        }
    }
}

// MARK: Layouts

extension AnyLayout {
    public var animatableData: _AnyAnimatableData {
        get { _AnyAnimatableData(of: layout) }
        set {
            var changed: any Animatable = layout
            newValue.put(into: &changed)
            layout = changed as! any Layout
        }
    }
}
extension LayoutView: AnimatedPartView {
    static func makeMotion(_ graph: ViewGraph) -> AnyObject? { L.AnimatableData.self == EmptyAnimatableData.self ? nil : PartMotion(graph, \Self.layout) }
}
