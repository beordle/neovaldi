import Foundation

// MARK: Size and shape

public enum ControlSize: CaseIterable, Hashable, Sendable {
    case mini, small, regular, large, extraLarge
    /// The room around the label of a button.
    var padding: CGSize {
        switch self {
        case .mini, .small: CGSize(width: 10, height: 4)
        case .regular: CGSize(width: 12, height: 7)
        case .large: CGSize(width: 20, height: 14)
        case .extraLarge: CGSize(width: 24, height: 18)
        }
    }
    var isSmall: Bool { self == .mini || self == .small }
}
private enum ControlSizeKey: EnvironmentKey { static let defaultValue = ControlSize.regular }
extension EnvironmentValues { public var controlSize: ControlSize { get { self[ControlSizeKey.self] } set { self[ControlSizeKey.self] = newValue } } }
extension ControlSize: Comparable { public static func < (a: ControlSize, b: ControlSize) -> Bool { allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)! } }
extension View {
    nonisolated public func controlSize(_ controlSize: ControlSize) -> some View { environment(\.controlSize, controlSize) }
    /// The size around the view, or the nearest to it that is allowed.
    nonisolated public func controlSize<T: RangeExpression>(_ range: T) -> some View where T.Bound == ControlSize {
        let allowed = ControlSize.allCases.filter { range.contains($0) }
        return modifier(EnvironmentModifier(value: allowed) { values, allowed in
            guard let least = allowed.first, let most = allowed.last else { return }
            values.controlSize = min(max(values.controlSize, least), most)
        })
    }
}

/// How far a button goes along its line: as its label does, or as there is room.
public struct ButtonSizing: Hashable, Sendable {
    private let number: Int
    public static var automatic: ButtonSizing { ButtonSizing(number: 0) }
    public static var fitted: ButtonSizing { ButtonSizing(number: 1) }
    public static var flexible: ButtonSizing { ButtonSizing(number: 2) }
}
private enum ButtonSizingKey: EnvironmentKey { static let defaultValue = ButtonSizing.automatic }
extension EnvironmentValues { public internal(set) var buttonSizing: ButtonSizing { get { self[ButtonSizingKey.self] } set { self[ButtonSizingKey.self] = newValue } } }
extension View { nonisolated public func buttonSizing(_ sizing: ButtonSizing) -> some View { environment(\.buttonSizing, sizing) } }

public struct ButtonBorderShape: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case automatic, capsule, circle, rounded(CGFloat?) }
    let kind: Kind
    public static let automatic = ButtonBorderShape(kind: .automatic), capsule = ButtonBorderShape(kind: .capsule), circle = ButtonBorderShape(kind: .circle)
    public static let roundedRectangle = ButtonBorderShape(kind: .rounded(nil))
    public static func roundedRectangle(radius: CGFloat) -> ButtonBorderShape { ButtonBorderShape(kind: .rounded(radius)) }
    func shape(_ size: ControlSize) -> AnyButtonShape {
        switch kind {
        case .automatic, .capsule, .circle: AnyButtonShape(radius: nil)
        case .rounded(let radius): AnyButtonShape(radius: radius ?? (size.isSmall ? 6 : size == .regular ? 8 : 12))
        }
    }
}
extension ButtonBorderShape: BoxShape {
    nonisolated public func path(in rect: CGRect) -> Path { shape(.regular).path(in: rect) }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
    nonisolated func cornersInset(by amount: CGFloat) -> ButtonBorderShape {
        if case .rounded(let radius) = kind { ButtonBorderShape(kind: .rounded(max((radius ?? 8) - amount, 0))) } else { self }
    }
}
/// A capsule, or a box with round corners.
struct AnyButtonShape: BoxShape {
    let radius: CGFloat?
    nonisolated func path(in rect: CGRect) -> Path { if let radius { RoundedRectangle(cornerRadius: radius).path(in: rect) } else { Capsule().path(in: rect) } }
    nonisolated func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
    nonisolated func cornersInset(by amount: CGFloat) -> AnyButtonShape { AnyButtonShape(radius: radius.map { max($0 - amount, 0) }) }
}
private enum BorderShapeKey: EnvironmentKey { static let defaultValue = ButtonBorderShape.automatic }
extension EnvironmentValues { var buttonBorderShape: ButtonBorderShape { get { self[BorderShapeKey.self] } set { self[BorderShapeKey.self] = newValue } } }
extension View { nonisolated public func buttonBorderShape(_ shape: ButtonBorderShape) -> some View { environment(\.buttonBorderShape, shape) } }

/// As wide as high, for a round button.
private struct SquareModifier: PrimitiveModifier { func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { SquareItem(self, inner, node) } }
@MainActor private final class SquareItem: ModifierItem<SquareModifier> {
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let size = inner.measure(proposal), side = max(size.width, size.height)
        return CGSize(width: side, height: side)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let size = inner.measure(proposal)
        inner.render(CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height), proposal, &pass)
    }
}

/// The room around the label of a button with a border, and what lies behind it.
struct ButtonFace<Back: ShapeStyle>: ViewModifier {
    let back: Back
    @Environment(\.controlSize) private var size
    @Environment(\.buttonBorderShape) private var shape
    @Environment(\.buttonSizing) private var sizing
    @Environment(\.font) private var font
    func body(content: Content) -> some View {
        let label = content.font(font ?? (size.isSmall ? .subheadline : .body)).fontWeight(size >= .large ? .semibold : nil).transformEnvironment(\.lineLimit) { if size.isSmall { $0 = 1 } }.multilineTextAlignment(.center)
        if shape == .circle { label.labelStyle(.iconOnly).padding(size.padding.height).modifier(SquareModifier()).background(back, in: Circle()) } else {
            label.frame(maxWidth: sizing == .flexible ? .infinity : nil).padding(.horizontal, size.padding.width).padding(.vertical, size.padding.height).background(back, in: shape.shape(size))
        }
    }
}

// MARK: The styles

/// The accent, the color of danger, or grey, for what a button writes or is filled with.
struct RoleStyle: ShapeStyle {
    let role: ButtonRole?
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        if !environment.isEnabled { return Color.tertiary._resolve(in: environment) }
        return role == .destructive ? Color.red._resolve(in: environment) : TintShapeStyle()._resolve(in: environment)
    }
}
/// What a button writes in: the style that the app has set around it, or else the usual one.
private struct WritingStyle: ShapeStyle {
    let usual: any ShapeStyle
    init(_ usual: any ShapeStyle) { self.usual = usual }
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        if !environment.isEnabled { return Color.tertiary._resolve(in: environment) }
        return environment.foreground != nil && environment.foregroundLevels.isAsked ? ForegroundStyle()._resolve(in: environment) : usual._resolve(in: environment)
    }
}
private struct BorderlessLook: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.foregroundStyle(WritingStyle(RoleStyle(role: configuration.role))).opacity(configuration.isPressed ? 0.4 : 1) }
}
private struct PlainLook: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.5 : 1) }
}
private struct BorderedLook: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.tint) private var tint
    func makeBody(configuration: Configuration) -> some View {
        let back = configuration.role == .destructive ? AnyShapeStyle(Color.red.opacity(0.15))
            : tint.map { AnyShapeStyle($0.opacity(0.15)) } ?? AnyShapeStyle(Color.faintFill)
        configuration.label.foregroundStyle(WritingStyle(RoleStyle(role: configuration.role))).modifier(ButtonFace(back: isEnabled ? back : AnyShapeStyle(Color.faintFill))).opacity(configuration.isPressed ? 0.6 : 1)
    }
}
/// White on the color of its role; what cannot be pressed is only a trace of a button.
private struct ProminentLook: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(WritingStyle(Color.white))
            .modifier(ButtonFace(back: isEnabled ? AnyShapeStyle(RoleStyle(role: configuration.role)) : AnyShapeStyle(Color.faintFill))).opacity(configuration.isPressed ? 0.7 : 1)
    }
}
/// On glass of its own, that bulges under the finger.
private struct GlassLook: ButtonStyle {
    let glass: Glass
    let isProminent: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.self) private var environment
    @Environment(\.controlSize) private var size
    func makeBody(configuration: Configuration) -> some View {
        let isFilled = isProminent && isEnabled, shape = environment.buttonBorderShape
        let color = RoleStyle(role: configuration.role)._resolve(in: environment).paint.color
        let glass = isFilled ? glass.tint(Color(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: color.opacity)).dense : glass
        let label = configuration.label.foregroundStyle(WritingStyle(isFilled ? Color.white : configuration.role == .destructive ? .red : .primary)).modifier(ButtonFace(back: Color.clear))
        if shape == .circle { label.glassEffect(glass.interactive(), in: Circle()).scaleEffect(configuration.isPressed ? 1.06 : 1) } else {
            label.glassEffect(glass.interactive(), in: shape.shape(size)).scaleEffect(configuration.isPressed ? 1.04 : 1)
        }
    }
}

public struct DefaultButtonStyle: PrimitiveButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { PressedButton(configuration: configuration, style: BorderlessLook()) }
}
public struct BorderlessButtonStyle: PrimitiveButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { PressedButton(configuration: configuration, style: BorderlessLook()) }
}
public struct PlainButtonStyle: PrimitiveButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { PressedButton(configuration: configuration, style: PlainLook()) }
}
public struct BorderedButtonStyle: PrimitiveButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { PressedButton(configuration: configuration, style: BorderedLook()) }
}
public struct BorderedProminentButtonStyle: PrimitiveButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { PressedButton(configuration: configuration, style: ProminentLook()) }
}
public struct GlassButtonStyle: PrimitiveButtonStyle {
    let glass: Glass
    nonisolated public init() { glass = .regular }
    nonisolated public init(_ glass: Glass) { self.glass = glass }
    public func makeBody(configuration: Configuration) -> some View { PressedButton(configuration: configuration, style: GlassLook(glass: glass, isProminent: false)) }
}
public struct GlassProminentButtonStyle: PrimitiveButtonStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { PressedButton(configuration: configuration, style: GlassLook(glass: .regular, isProminent: true)) }
}
extension PrimitiveButtonStyle where Self == DefaultButtonStyle { nonisolated public static var automatic: DefaultButtonStyle { DefaultButtonStyle() } }
extension PrimitiveButtonStyle where Self == BorderlessButtonStyle { nonisolated public static var borderless: BorderlessButtonStyle { BorderlessButtonStyle() } }
extension PrimitiveButtonStyle where Self == PlainButtonStyle { nonisolated public static var plain: PlainButtonStyle { PlainButtonStyle() } }
extension PrimitiveButtonStyle where Self == BorderedButtonStyle { nonisolated public static var bordered: BorderedButtonStyle { BorderedButtonStyle() } }
extension PrimitiveButtonStyle where Self == BorderedProminentButtonStyle { nonisolated public static var borderedProminent: BorderedProminentButtonStyle { BorderedProminentButtonStyle() } }
extension PrimitiveButtonStyle where Self == GlassButtonStyle {
    nonisolated public static var glass: GlassButtonStyle { GlassButtonStyle() }
    nonisolated public static func glass(_ glass: Glass) -> Self { GlassButtonStyle(glass) }
}
extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle { nonisolated public static var glassProminent: GlassProminentButtonStyle { GlassProminentButtonStyle() } }
