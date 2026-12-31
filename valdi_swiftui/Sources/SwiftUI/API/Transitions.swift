import Foundation

/// How a view comes and goes: what is done to it before it is there and after it was, which is animated from or to.
@MainActor @preconcurrency public protocol Transition {
    associatedtype Body: View
    typealias Content = PlaceholderContentView<Self>
    @ViewBuilder @MainActor @preconcurrency func body(content: Content, phase: TransitionPhase) -> Body
    @MainActor @preconcurrency static var properties: TransitionProperties { get }
    /// The animation that comes with it, whatever goes along with the change.
    nonisolated func _animation(isInsertion: Bool) -> Animation?
    /// Whether it moves what comes or goes. Made of others, it does if one of them does.
    func _hasMotion(isInsertion: Bool) -> Bool
}
/// What is known about a transition.
public struct TransitionProperties: Sendable {
    /// Then a view fades instead, where the user wants less motion.
    public var hasMotion: Bool
    public init(hasMotion: Bool = true) { self.hasMotion = hasMotion }
}
extension Transition {
    @MainActor @preconcurrency public static var properties: TransitionProperties { TransitionProperties() }
    public func _hasMotion(isInsertion: Bool) -> Bool { Self.properties.hasMotion }
    nonisolated public func _animation(isInsertion: Bool) -> Animation? { nil }
    nonisolated public func apply<V: View>(content: V, phase: TransitionPhase) -> some View { TransitionBody(transition: self, content: content, phase: phase) }
    public func animation(_ animation: Animation?) -> some Transition { AnimatedTransition(base: self, animation: animation) }
    public func combined<T: Transition>(with other: T) -> some Transition { CombinedTransition(first: self, second: other) }

    /// What a change that brings or takes the view goes along with; none if that is not animated.
    func animated(_ outer: Transaction, isInsertion: Bool) -> Transaction? {
        var transaction = outer
        if !outer.disablesAnimations, let own = _animation(isInsertion: isInsertion) { transaction.animation = own }
        return transaction.animation == nil ? nil : transaction
    }
}
private struct TransitionBody<T: Transition, V: View>: View {
    nonisolated(unsafe) let transition: T
    nonisolated(unsafe) let content: V
    let phase: TransitionPhase
    var body: some View { transition.body(content: PlaceholderContentView(view: content), phase: phase) }
}

@frozen public enum TransitionPhase: Hashable, Sendable {
    case willAppear, identity, didDisappear
    public var isIdentity: Bool { self == .identity }
    public var value: Double {
        switch self {
        case .willAppear: -1
        case .identity: 0
        case .didDisappear: 1
        }
    }
}

private struct AnimatedTransition<Base: Transition>: Transition {
    nonisolated(unsafe) let base: Base
    let animation: Animation?
    nonisolated func _animation(isInsertion: Bool) -> Animation? { animation }
    func _hasMotion(isInsertion: Bool) -> Bool { base._hasMotion(isInsertion: isInsertion) }
    func body(content: Content, phase: TransitionPhase) -> some View {
        // Only for the way in and out: what else changes in the view goes along with its own change.
        base.apply(content: content, phase: phase).modifier(TransactionModifier(value: phase) { if !$0.disablesAnimations { $0.animation = animation } })
    }
}
private struct CombinedTransition<First: Transition, Second: Transition>: Transition {
    nonisolated(unsafe) let first: First
    nonisolated(unsafe) let second: Second
    nonisolated func _animation(isInsertion: Bool) -> Animation? { first._animation(isInsertion: isInsertion) ?? second._animation(isInsertion: isInsertion) }
    func _hasMotion(isInsertion: Bool) -> Bool { first._hasMotion(isInsertion: isInsertion) || second._hasMotion(isInsertion: isInsertion) }
    func body(content: Content, phase: TransitionPhase) -> some View { second.apply(content: first.apply(content: content, phase: phase), phase: phase) }
}

nonisolated public struct IdentityTransition: Transition {
    @MainActor public static let properties = TransitionProperties(hasMotion: false)
    public init() {}
    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View { content }
}
nonisolated public struct OpacityTransition: Transition {
    @MainActor public static let properties = TransitionProperties(hasMotion: false)
    public init() {}
    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View { content.opacity(phase.isIdentity ? 1 : 0) }
}
nonisolated public struct ScaleTransition: Transition {
    public var scale: Double
    public var anchor: UnitPoint
    public init(_ scale: Double, anchor: UnitPoint = .center) {
        self.scale = scale
        self.anchor = anchor
    }
    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View { content.scaleEffect(phase.isIdentity ? 1 : max(scale, 0.001), anchor: anchor) }
}
nonisolated public struct OffsetTransition: Transition {
    public var offset: CGSize
    public init(_ offset: CGSize) { self.offset = offset }
    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View { content.modifier(ShiftModifier(points: phase.isIdentity ? .zero : offset)) }
}
nonisolated public struct MoveTransition: Transition {
    public var edge: Edge
    public init(edge: Edge) { self.edge = edge }
    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View { content.modifier(ShiftModifier(own: phase.isIdentity ? .zero : edge.direction)) }
}
nonisolated public struct SlideTransition: Transition {
    public init() {}
    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View { content.modifier(ShiftModifier(own: UnitPoint(x: phase.value, y: 0))) }
}
nonisolated public struct PushTransition: Transition {
    public var edge: Edge
    public init(edge: Edge) { self.edge = edge }
    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(ShiftModifier(own: UnitPoint(x: edge.direction.x * -phase.value, y: edge.direction.y * -phase.value))).opacity(phase.isIdentity ? 1 : 0)
    }
}
/// Out of the blur and into it, and larger or smaller with it.
@MainActor @preconcurrency public struct BlurReplaceTransition: Transition {
    public struct Configuration: Equatable, Sendable {
        /// How large it is before it comes, and when it is gone.
        fileprivate let comes, goes: Double
        public static let downUp = Configuration(comes: 0.6, goes: 0.6), upUp = Configuration(comes: 0.6, goes: 1.4)
    }
    public var configuration: BlurReplaceTransition.Configuration
    public init(configuration: BlurReplaceTransition.Configuration) { self.configuration = configuration }
    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.scaleEffect(phase.isIdentity ? 1 : phase == .willAppear ? configuration.comes : configuration.goes).blur(radius: phase.isIdentity ? 0 : 10).opacity(phase.isIdentity ? 1 : 0)
    }
}
nonisolated public struct AsymmetricTransition<Insertion: Transition, Removal: Transition>: Transition {
    public var insertion: Insertion
    public var removal: Removal
    public init(insertion: Insertion, removal: Removal) {
        self.insertion = insertion
        self.removal = removal
    }
    nonisolated public func _animation(isInsertion: Bool) -> Animation? { isInsertion ? insertion._animation(isInsertion: true) : removal._animation(isInsertion: false) }
    @MainActor public func _hasMotion(isInsertion: Bool) -> Bool { isInsertion ? insertion._hasMotion(isInsertion: true) : removal._hasMotion(isInsertion: false) }
    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View {
        // Both are always there, each at rest while the other works: the content keeps its place.
        removal.apply(content: insertion.apply(content: content, phase: phase == .willAppear ? .willAppear : .identity), phase: phase == .didDisappear ? .didDisappear : .identity)
    }
}
extension AsymmetricTransition: Sendable where Insertion: Sendable, Removal: Sendable {}

extension Edge {
    /// The way there, in sizes of what goes it.
    fileprivate var direction: UnitPoint {
        switch self {
        case .top: UnitPoint(x: 0, y: -1)
        case .bottom: UnitPoint(x: 0, y: 1)
        case .leading: UnitPoint(x: -1, y: 0)
        case .trailing: UnitPoint(x: 1, y: 0)
        }
    }
}

/// Draws the content elsewhere: by points, or by parts of its own size.
struct ShiftModifier: PrimitiveModifier, Equatable {
    var points = CGSize.zero
    var own = UnitPoint.zero
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ShiftItem(self, inner, node) }
}
@MainActor private final class ShiftItem: ModifierItem<ShiftModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        wrap(frame, proposal, &pass, ["translationX": .number(Double(modifier.points.width + modifier.own.x * frame.width)), "translationY": .number(Double(modifier.points.height + modifier.own.y * frame.height))])
    }
}

extension Transition where Self == IdentityTransition { nonisolated public static var identity: IdentityTransition { IdentityTransition() } }
extension Transition where Self == OpacityTransition { public static var opacity: OpacityTransition { OpacityTransition() } }
extension Transition where Self == SlideTransition { public static var slide: SlideTransition { SlideTransition() } }
extension Transition where Self == MoveTransition { public static func move(edge: Edge) -> Self { MoveTransition(edge: edge) } }
extension Transition where Self == PushTransition { public static func push(from edge: Edge) -> Self { PushTransition(edge: edge) } }
extension Transition where Self == OffsetTransition {
    public static func offset(_ offset: CGSize) -> Self { OffsetTransition(offset) }
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> Self { offset(CGSize(width: x, height: y)) }
}
extension Transition where Self == ScaleTransition {
    public static var scale: ScaleTransition { ScaleTransition(0) }
    public static func scale(_ scale: Double, anchor: UnitPoint = .center) -> Self { ScaleTransition(scale, anchor: anchor) }
}

extension Transition where Self == BlurReplaceTransition {
    @MainActor @preconcurrency public static var blurReplace: BlurReplaceTransition { BlurReplaceTransition(configuration: .downUp) }
    @MainActor @preconcurrency public static func blurReplace(_ config: BlurReplaceTransition.Configuration = .downUp) -> Self { BlurReplaceTransition(configuration: config) }
}

/// A transition of any type.
@frozen public struct AnyTransition: @unchecked Sendable {
    let transition: any Transition
    public init<T: Transition>(_ transition: T) { self.transition = transition }

    public static var identity: AnyTransition { AnyTransition(IdentityTransition()) }
    public static let opacity = AnyTransition(OpacityTransition())
    public static var scale: AnyTransition { AnyTransition(ScaleTransition(0)) }
    public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> AnyTransition { AnyTransition(ScaleTransition(Double(scale), anchor: anchor)) }
    public static func move(edge: Edge) -> AnyTransition { AnyTransition(MoveTransition(edge: edge)) }
    public static func push(from edge: Edge) -> AnyTransition { AnyTransition(PushTransition(edge: edge)) }
    public static var slide: AnyTransition { AnyTransition(SlideTransition()) }
    public static func offset(_ offset: CGSize) -> AnyTransition { AnyTransition(OffsetTransition(offset)) }
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyTransition { offset(CGSize(width: x, height: y)) }
    public static func modifier<E: ViewModifier>(active: E, identity: E) -> AnyTransition { AnyTransition(ModifierTransition(active: active, identity: identity)) }

    public static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> AnyTransition {
        AnyTransition(AsymmetricTransition(insertion: ErasedTransition(insertion), removal: ErasedTransition(removal)))
    }
    public func combined(with other: AnyTransition) -> AnyTransition { AnyTransition(CombinedTransition(first: ErasedTransition(self), second: ErasedTransition(other))) }
    public func animation(_ animation: Animation?) -> AnyTransition { AnyTransition(AnimatedTransition(base: ErasedTransition(self), animation: animation)) }
}
private struct ErasedTransition: Transition {
    nonisolated(unsafe) let base: any Transition
    nonisolated init(_ erased: AnyTransition) { base = erased.transition }
    nonisolated func _animation(isInsertion: Bool) -> Animation? { base._animation(isInsertion: isInsertion) }
    func _hasMotion(isInsertion: Bool) -> Bool { base._hasMotion(isInsertion: isInsertion) }
    func body(content: Content, phase: TransitionPhase) -> AnyView {
        func open(_ transition: some Transition) -> AnyView { AnyView(transition.apply(content: content, phase: phase)) }
        return open(base)
    }
}
private struct ModifierTransition<E: ViewModifier>: Transition {
    nonisolated(unsafe) let active: E
    nonisolated(unsafe) let identity: E
    func body(content: Content, phase: TransitionPhase) -> some View { content.modifier(phase.isIdentity ? identity : active) }
}

extension View {
    nonisolated public func transition(_ t: AnyTransition) -> some View { modifier(TransitionModifier(transition: t.transition)) }
    nonisolated public func transition<T: Transition>(_ transition: T) -> some View { modifier(TransitionModifier(transition: transition)) }

    /// Animates what changes together with a value.
    nonisolated public func animation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        modifier(TransactionModifier(value: value) { if !$0.disablesAnimations { $0.animation = animation } })
    }
    nonisolated public func animation(_ animation: Animation?) -> some View { modifier(TransactionModifier(value: nil) { if !$0.disablesAnimations { $0.animation = animation } }) }
    /// Animates what the body does to the view, and nothing in the view.
    nonisolated public func animation<V: View>(_ animation: Animation?, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View {
        transaction({ if !$0.disablesAnimations { $0.animation = animation } }, body: body)
    }
    nonisolated public func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some View { modifier(TransactionModifier(value: nil, transform: transform)) }
    nonisolated public func transaction(value: some Equatable, _ transform: @escaping (inout Transaction) -> Void) -> some View {
        modifier(TransactionModifier(value: value, transform: transform))
    }
    nonisolated public func transaction<V: View>(_ transform: @escaping (inout Transaction) -> Void, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View {
        body(PlaceholderContentView(view: self, restores: true)).modifier(TransactionModifier(value: nil, isBody: true, transform: transform))
    }
}
extension ViewModifier {
    /// Animates what the modifier does, and nothing in the view that it is put on.
    public func animation(_ animation: Animation?) -> some ViewModifier { ScopedModifier(modifier: self) { if !$0.disablesAnimations { $0.animation = animation } } }
    nonisolated public func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some ViewModifier { ScopedModifier(modifier: self, transform: transform) }
}
private struct ScopedModifier<M: ViewModifier>: ViewModifier {
    nonisolated(unsafe) let modifier: M
    nonisolated(unsafe) let transform: (inout Transaction) -> Void
    func body(content: Content) -> some View { content.transaction(transform) { $0.modifier(modifier) } }
}
