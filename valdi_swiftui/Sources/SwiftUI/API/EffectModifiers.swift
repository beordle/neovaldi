import Foundation

/// Attributes on an element around the content.
struct EffectModifier: PrimitiveModifier, Equatable {
    /// What is done, in numbers and names that hold for every size.
    enum Effect: Equatable {
        case opacity(Double), scale(CGSize, UnitPoint), rotation(Angle, UnitPoint), hidden, zIndex(Double), noTouches
        case clip(corner: CGFloat?), shadow(Color, radius: CGFloat, x: CGFloat, y: CGFloat)
        case accessibility([String: AttributeValue]), accessibilityGroup(AccessibilityChildBehavior)
    }
    var effect: Effect
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { EffectItem(self, inner, node) }
}
@MainActor private final class EffectItem: ModifierItem<EffectModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        // The engine turns and scales about the middle; about another point, that is a shift more.
        func shift(_ anchor: UnitPoint, _ x: CGFloat, _ y: CGFloat) -> [String: AttributeValue] {
            guard anchor != .center else { return [:] }
            return ["translationX": .number(Double(x)), "translationY": .number(Double(y))]
        }
        switch modifier.effect {
        case .opacity(let value): wrap(frame, proposal, &pass, ["opacity": .number(value)])
        case .hidden: wrap(frame, proposal, &pass, ["opacity": .number(0), "touchEnabled": .bool(false)])
        case .noTouches: wrap(frame, proposal, &pass, ["touchEnabled": .bool(false)])
        case .zIndex(let value): wrap(frame, proposal, &pass, ["zIndex": .number(value)])
        case .scale(let scale, let anchor):
            var attributes = shift(anchor, (anchor.x - 0.5) * frame.width * (1 - scale.width), (anchor.y - 0.5) * frame.height * (1 - scale.height))
            attributes["scaleX"] = .number(Double(scale.width))
            attributes["scaleY"] = .number(Double(scale.height))
            wrap(frame, proposal, &pass, attributes)
        case .rotation(let angle, let anchor):
            let x = (anchor.x - 0.5) * frame.width, y = (anchor.y - 0.5) * frame.height
            let sine = CGFloat(sin(angle.radians)), cosine = CGFloat(cos(angle.radians))
            var attributes = shift(anchor, x - (x * cosine - y * sine), y - (x * sine + y * cosine))
            attributes["rotation"] = .number(angle.radians)
            wrap(frame, proposal, &pass, attributes)
        case .clip(let corner):
            let radius = min(corner ?? .infinity, min(frame.width, frame.height) / 2)
            wrap(frame, proposal, &pass, cornerAttributes(radius).merging(["slowClipping": .bool(true)]) { a, _ in a })
        case .shadow(let color, let radius, let x, let y):
            let css = color.resolved(in: node.environment).css
            wrap(frame, proposal, &pass, [:])
            pass.elements[pass.elements.count - 1].castShadow(Shadow(x: x, y: y, radius: radius, color: css))
        case .accessibilityGroup(let children):
            wrap(frame, proposal, &pass, ["accessibilityNavigation": .string(children == .contain ? "group" : "leaf")])
            if children == .combine, let text = pass.elements.last?.spokenText { pass.elements[pass.elements.count - 1].attributes["accessibilityLabel"] = .string(text) }
        case .accessibility(let attributes):
            if attributes["accessibilityCategory"] == nil {
                // Said of a control, it is the control that says it.
                wrap(frame, proposal, &pass, [:])
                pass.elements[pass.elements.count - 1].describe(attributes)
                return
            }
            wrap(frame, proposal, &pass, attributes)
            if !node.environment.isEnabled { pass.elements[pass.elements.count - 1].attributes["accessibilityStateDisabled"] = .bool(true) }
            // A control without a name of its own is called what is in it.
            if attributes["accessibilityCategory"] != nil, attributes["accessibilityLabel"] == nil, let name = pass.elements.last?.controlName {
                pass.elements[pass.elements.count - 1].attributes["accessibilityLabel"] = .string(name)
            }
            // What is in a control is read as the control, so what the app calls that is what it calls this.
            if let identifier = pass.elements[pass.elements.count - 1].takeInnerIdentifier() { pass.elements[pass.elements.count - 1].attributes["accessibilityId"] = identifier }
        }
    }
}

public struct AccessibilityChildBehavior: Hashable, Sendable {
    private let number: Int
    public static let ignore = AccessibilityChildBehavior(number: 0), contain = AccessibilityChildBehavior(number: 1), combine = AccessibilityChildBehavior(number: 2)
}
public struct AccessibilityTraits: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let isButton = AccessibilityTraits(rawValue: 1), isHeader = AccessibilityTraits(rawValue: 2), isSelected = AccessibilityTraits(rawValue: 4)
    public static let isLink = AccessibilityTraits(rawValue: 8), isImage = AccessibilityTraits(rawValue: 16)
    var attributes: [String: AttributeValue] {
        var attributes: [String: AttributeValue] = [:]
        for (trait, name) in [(Self.isImage, "image"), (.isHeader, "header"), (.isLink, "link"), (.isButton, "button")] where contains(trait) { attributes["accessibilityCategory"] = .string(name) }
        if contains(.isSelected) { attributes["accessibilityStateSelected"] = .bool(true) }
        return attributes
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
    override var children: [_ViewNode] { [content] }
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
        turn(environment.isOnScreen && isShown)
        return !(isThere && view.modifier.isOnce)
    }
    private func turn(_ isThere: Bool) {
        guard isThere != self.isThere else { return }
        self.isThere = isThere
        if let action = isThere ? view.modifier.appear : view.modifier.disappear { graph.afterUpdate(action) }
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

/// Animates what changes together with a value.
struct AnimationModifier<Value: Equatable>: PrimitiveModifier {
    var hasItem: Bool { false }
    let animation: Animation?
    let value: Value
    func changed(from old: Self, _ graph: ViewGraph) {
        if old.value != value, let animation { graph.animation = animation }
    }
}

extension View {
    nonisolated public func opacity(_ opacity: Double) -> some View { modifier(EffectModifier(effect: .opacity(opacity))) }
    nonisolated public func hidden() -> some View { modifier(EffectModifier(effect: .hidden)) }
    nonisolated public func zIndex(_ value: Double) -> some View { modifier(EffectModifier(effect: .zIndex(value))) }
    @ViewBuilder nonisolated public func allowsHitTesting(_ enabled: Bool) -> some View {
        if enabled { self } else { modifier(EffectModifier(effect: .noTouches)) }
    }
    nonisolated public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: s, height: s), anchor: anchor) }
    nonisolated public func scaleEffect(_ scale: CGSize, anchor: UnitPoint = .center) -> some View { modifier(EffectModifier(effect: .scale(scale, anchor))) }
    nonisolated public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: x, height: y), anchor: anchor) }
    nonisolated public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some View { modifier(EffectModifier(effect: .rotation(angle, anchor))) }
    nonisolated public func clipped(antialiased: Bool = false) -> some View { modifier(EffectModifier(effect: .clip(corner: 0))) }
    nonisolated public func cornerRadius(_ radius: CGFloat) -> some View { modifier(EffectModifier(effect: .clip(corner: radius))) }
    /// Clips to boxes with round corners, capsules and circles, which is what the engine clips to.
    nonisolated public func clipShape<S: Shape>(_ shape: S, style: FillStyle = FillStyle()) -> some View {
        let probe = CGSize(width: 1000, height: 1000)
        let radius = shape.path(in: CGRect(origin: .zero, size: probe)).boxRadius(probe)
        return modifier(EffectModifier(effect: .clip(corner: radius == 500 ? nil : radius ?? 0)))
    }
    nonisolated public func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View {
        modifier(EffectModifier(effect: .shadow(color, radius: radius, x: x, y: y)))
    }
    nonisolated public func accessibilityLabel(_ label: String) -> some View { accessibility(["accessibilityLabel": .string(label)]) }
    nonisolated public func accessibilityIdentifier(_ identifier: String) -> some View { accessibility(["accessibilityId": .string(identifier)]) }
    nonisolated public func accessibilityLabel(_ label: Text) -> some View { accessibility(["accessibilityLabel": .string(label.text)]) }
    nonisolated public func accessibilityValue(_ value: Text) -> some View { accessibility(["accessibilityValue": .string(value.text)]) }
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S) -> some View { accessibility(["accessibilityValue": .string(String(value))]) }
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S) -> some View { accessibility(["accessibilityHint": .string(String(hint))]) }
    nonisolated public func accessibilityHidden(_ hidden: Bool) -> some View { accessibility(hidden ? ["accessibilityNavigation": .string("ignored")] : [:]) }
    nonisolated public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> some View { accessibility(traits.attributes) }
    /// Whether what is in the view is read as one, one by one, or not at all.
    nonisolated public func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { modifier(EffectModifier(effect: .accessibilityGroup(children))) }
    /// A gesture here always takes the whole frame of its view.
    nonisolated public func contentShape<S: Shape>(_ shape: S, eoFill: Bool = false) -> some View { self }
    nonisolated func accessibility(_ attributes: [String: AttributeValue]) -> some View { modifier(EffectModifier(effect: .accessibility(attributes))) }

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
    nonisolated public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View { environment(\.foreground, AnyShapeStyle(style)) }
    nonisolated public func foregroundColor(_ color: Color?) -> some View { environment(\.foreground, color.map { AnyShapeStyle($0) }) }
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
    nonisolated public func animation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        modifier(AnimationModifier(animation: animation, value: value))
    }
}
