import Foundation

/// Attributes on an element around the content.
struct EffectModifier: PrimitiveModifier, Equatable {
    /// What is done, in numbers and names that hold for every size.
    enum Effect: Equatable {
        case opacity(Double), scale(CGSize, UnitPoint), rotation(Angle, UnitPoint), hidden, zIndex(Double), touches(Bool)
        case shadow(Color, radius: CGFloat, x: CGFloat, y: CGFloat)
    }
    var effect: Effect
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { EffectItem(self, inner, node) }
}
@MainActor private final class EffectItem: ModifierItem<EffectModifier> {
    private lazy var copies = ElementCopies(graph)
    override var zIndex: Double { if case .zIndex(let value) = modifier.effect { value } else { inner.zIndex } }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        switch modifier.effect {
        case .opacity(let value): apply(.opacity(value), frame, proposal, &pass)
        case .hidden: wrap(frame, proposal, &pass, ["opacity": .number(0), "touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored")])
        case .touches(let areEnabled): wrap(frame, proposal, &pass, ["touchEnabled": .bool(areEnabled)])
        case .zIndex: inner.render(frame, proposal, &pass)
        case .scale(let scale, let anchor): apply(.scale(scale, anchor), frame, proposal, &pass)
        case .rotation(let angle, let anchor): apply(.rotation(angle, anchor), frame, proposal, &pass)
        case .shadow(let color, let radius, let x, let y):
            copies.begin()
            pass.add(elementID("view"), "view", frame) { inside in
                inner.render(CGRect(origin: .zero, size: frame.size), proposal, &inside)
                let whole = Element(id: 0, elementClass: "view", attributes: ["width": .number(Double(frame.width)), "height": .number(Double(frame.height))], handlers: [:], children: [])
                ShadowCaster(x: x, y: y, radius: radius, color: color.resolved(in: node.environment), copies: copies).cast(on: &inside.elements, in: whole)
            }
        }
    }
    private func apply(_ effect: LayerEffect, _ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        draw(effect, frame, node.environment, &pass) { inner.render(CGRect(origin: .zero, size: frame.size), proposal, &$0) }
    }
}

/// Changes the environment of the content.
struct EnvironmentModifier<Value>: PrimitiveModifier {
    var hasItem: Bool { false }
    let value: Value
    let write: (inout EnvironmentValues, Value) -> Void
    func environment(_ outer: EnvironmentValues) -> EnvironmentValues {
        var values = outer
        write(&values, value)
        return values
    }
}

/// Told when its content comes into what is shown and when it goes, which a view that stays may do many times.
struct AppearModifier: ViewModifier {
    typealias Body = Never
    nonisolated(unsafe) var appear: (() -> Void)?
    nonisolated(unsafe) var disappear: (() -> Void)?
    /// Only told of the first time.
    var isOnce = false
    static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> { AppearNode(view, context) }
}
private final class AppearNode<V: View>: _TypedNode<ModifiedContent<V, AppearModifier>> {
    private var content: _TypedNode<V>!
    private var isThere = false, isWatching = false

    override init(_ view: ModifiedContent<V, AppearModifier>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { content.items }
    override var pieces: [Piece] { own(content.pieces) }
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override func evaluate() {
        if let content { content.update(view.content, environment) } else { content = V._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment)) }
        if !isWatching, view.modifier.appear != nil || view.modifier.disappear != nil {
            isWatching = true
            graph.watchLayouts { [weak self] in self?.look() ?? false }
        }
    }
    /// Returns whether it still wants to know.
    private func look() -> Bool {
        guard isMounted else { return false }
        turn(isShown)
        return !(isThere && view.modifier.isOnce)
    }
    private func turn(_ isThere: Bool) {
        guard isThere != self.isThere else { return }
        self.isThere = isThere
        if let action = isThere ? view.modifier.appear : view.modifier.disappear { afterUpdate(action) }
    }
    override func unmount() {
        super.unmount()
        turn(false)
    }
}

struct ChangeModifier<Value: Equatable>: PrimitiveModifier {
    var hasItem: Bool { false }
    let value: Value
    let action: (Value, Value) -> Void
    func changed(from old: Self, _ graph: ViewGraph) {
        guard old.value != value else { return }
        graph.afterUpdate { action(old.value, value) }
    }
}

extension View {
    nonisolated public func opacity(_ opacity: Double) -> some View { modifier(EffectModifier(effect: .opacity(opacity))) }
    nonisolated public func hidden() -> some View { modifier(EffectModifier(effect: .hidden)) }
    nonisolated public func zIndex(_ value: Double) -> some View { modifier(EffectModifier(effect: .zIndex(value))) }
    nonisolated public func allowsHitTesting(_ enabled: Bool) -> some View { modifier(EffectModifier(effect: .touches(enabled))) }
    nonisolated public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: s, height: s), anchor: anchor) }
    nonisolated public func scaleEffect(_ scale: CGSize, anchor: UnitPoint = .center) -> some View { modifier(EffectModifier(effect: .scale(scale, anchor))) }
    nonisolated public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: x, height: y), anchor: anchor) }
    nonisolated public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some View { modifier(EffectModifier(effect: .rotation(angle, anchor))) }
    nonisolated public func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View {
        modifier(EffectModifier(effect: .shadow(color, radius: radius, x: x, y: y)))
    }

    nonisolated public func environment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some View {
        modifier(EnvironmentModifier(value: value) { $0[keyPath: keyPath] = $1 })
    }
    nonisolated public func environment<T: AnyObject & Observable>(_ object: T?) -> some View {
        modifier(EnvironmentModifier(value: object) { $0[object: ObjectIdentifier(T.self)] = $1 })
    }
    nonisolated public func font(_ font: Font?) -> some View { environment(\.font, font) }
    nonisolated public func fontWeight(_ weight: Font.Weight?) -> some View { environment(\.fontWeight, weight) }
    nonisolated public func fontDesign(_ design: Font.Design?) -> some View { environment(\.fontDesign, design) }
    nonisolated public func monospaced(_ isActive: Bool = true) -> some View { fontDesign(isActive ? .monospaced : nil) }
    nonisolated public func bold(_ isActive: Bool = true) -> some View { fontWeight(isActive ? .bold : nil) }
    nonisolated public func foregroundColor(_ color: Color?) -> some View { environment(\.foreground, color.map { AnyShapeStyle($0) }) }
    /// With nil, it is that of what is around the view.
    nonisolated public func accentColor(_ accentColor: Color?) -> some View {
        modifier(EnvironmentModifier(value: accentColor) { if let color = $1 { ($0.accent, $0.tint) = (color, nil) } })
    }
    nonisolated public func tint(_ tint: Color?) -> some View { environment(\.tint, tint.map { AnyShapeStyle($0) }) }
    nonisolated public func tint<S: ShapeStyle>(_ tint: S?) -> some View { environment(\.tint, tint.map { AnyShapeStyle($0) }) }
    nonisolated public func lineLimit(_ number: Int?) -> some View { lineLimit(0, number) }
    nonisolated public func lineLimit(_ limit: ClosedRange<Int>) -> some View { lineLimit(limit.lowerBound, limit.upperBound) }
    nonisolated public func lineLimit(_ limit: PartialRangeFrom<Int>) -> some View { lineLimit(limit.lowerBound, nil) }
    nonisolated public func lineLimit(_ limit: PartialRangeThrough<Int>) -> some View { lineLimit(0, limit.upperBound) }
    /// With `reservesSpace` it is always as high as that many lines.
    nonisolated public func lineLimit(_ limit: Int, reservesSpace: Bool) -> some View { lineLimit(reservesSpace ? limit : 0, limit) }
    nonisolated private func lineLimit(_ least: Int, _ most: Int?) -> some View {
        modifier(EnvironmentModifier(value: [least, most ?? -1]) { ($0.leastLines, $0.lineLimit) = ($1[0], $1[1] < 0 ? nil : $1[1]) })
    }
    nonisolated public func multilineTextAlignment(_ alignment: TextAlignment) -> some View { environment(\.multilineTextAlignment, alignment) }
    nonisolated public func preferredColorScheme(_ colorScheme: ColorScheme?) -> some View {
        modifier(EnvironmentModifier(value: colorScheme) { if let scheme = $1 { $0.colorScheme = scheme } })
            .modifier(PresentationTraitsModifier(traits: PresentationTraits(colorScheme: colorScheme)))
    }
    /// A view stays disabled in one that is.
    nonisolated public func disabled(_ disabled: Bool) -> some View {
        modifier(EnvironmentModifier(value: disabled) { if $1 { $0.isEnabled = false } })
    }

    nonisolated public func onAppear(perform action: (() -> Void)? = nil) -> some View { modifier(AppearModifier(appear: action)) }
    nonisolated public func onDisappear(perform action: (() -> Void)? = nil) -> some View { modifier(AppearModifier(disappear: action)) }
    nonisolated public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void) -> some View {
        modifier(ChangeModifier(value: value, action: action)).modifier(AppearModifier(appear: initial ? { action(value, value) } : nil, isOnce: true))
    }
    nonisolated public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some View {
        onChange(of: value, initial: initial) { _, _ in action() }
    }
}
