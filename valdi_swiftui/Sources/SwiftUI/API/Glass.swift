import Foundation

/// Glass of the engine, in the color of a theme.
struct GlassPaint: Equatable {
    var tint: Color.RGBA
    var opacity = 1.0
    /// How far what is behind is blurred; 1.5 is the engine's own.
    var blur: Double
    /// As many points on any screen. The engine's levels are in pixels: the third blurs 9 of them, the
    /// fourth 36, and between the two it goes from one to the other.
    static func blur(ofPoints points: Double, _ environment: EnvironmentValues) -> Double { 3 + min(max((points * Double(environment.displayScale) - 9) / 27, 0), 1) }
    /// How the edge bends the light. None of it is a flat pane.
    var bevel = 0.0, refraction = 0.0, rim = 0.0
    var hasShadow = false
    /// In light colors the light along the edge is lost on a white ground, so there glass is told from what is behind it by a thin
    /// shadow all around, and its colors are richer.
    var isBright = false

    /// The rim also darkens the sides, which in light colors are not darker than the rest of the outline by much.
    static let brightRim = 0.4

    var attributes: [String: AttributeValue] {
        var attributes: [String: AttributeValue] = [
            "glassMode": .string("frosted"), "glassTint": .string(tint.css), "glassBlurRadius": .number(blur), "bevelWidth": .number(bevel),
            "refractStrength": .number(refraction), "rimIntensity": .number(rim), "hasShadow": .bool(hasShadow),
        ]
        attributes["innerShadowStrength"] = .number(0)
        if isBright {
            attributes["saturation"] = .number(1.45)
            // Over other things a pane also throws a wide shadow, and has a fine line along its edge.
            if hasShadow {
                attributes.merge(["hasShadow": .bool(false), "boxShadow": .string("0 9 17 rgba(0, 0, 0, 0.125)"), "borderWidth": .number(0.333), "borderColor": .string("rgba(0, 0, 0, 0.18)")]) { $1 }
            } else {
                attributes.merge(["hasShadow": .bool(true), "shadowBlur": .number(1), "shadowOffsetY": .number(0), "shadowColor": .string("rgba(0, 0, 0, 0.27)"),
                                  "borderWidth": .number(0.667), "borderColor": .string("rgba(255, 255, 255, 0.33)")]) { $1 }
            }
        }
        if bevel == 0 { attributes["edrSpecularGain"] = .number(0) }
        if opacity < 1 { attributes["opacity"] = .number(opacity) }
        return attributes
    }
}

/// A pane that blurs what is behind it.
public struct Material: ShapeStyle {
    let light, dark: Double
    public static let ultraThin = Material(light: 0.40, dark: 0.36), thin = Material(light: 0.55, dark: 0.50)
    public static let regular = Material(light: 0.68, dark: 0.64), thick = Material(light: 0.82, dark: 0.78), ultraThick = Material(light: 0.92, dark: 0.89)
    public static let bar = Material(light: 0.75, dark: 0.70)
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        let tint = environment.colorScheme == .dark ? Color(white: 0.12, opacity: dark) : Color(white: 0.98, opacity: light)
        return _ResolvedStyle(paint: .glass(GlassPaint(tint: tint.resolved(in: environment), blur: 2)))
    }
}
extension ShapeStyle where Self == Material {
    public static var ultraThinMaterial: Material { .ultraThin }
    public static var thinMaterial: Material { .thin }
    public static var regularMaterial: Material { .regular }
    public static var thickMaterial: Material { .thick }
    public static var ultraThickMaterial: Material { .ultraThick }
    public static var bar: Material { .bar }
}

public struct Glass: Equatable, Sendable {
    var isClear = false
    /// None at all: the view is as it is.
    var isIdentity = false
    var color: Color?
    var isInteractive = false
    /// Its color is as dense as white writing on it needs, over whatever is behind.
    var isDense = false
    var dense: Glass { var glass = self; glass.isDense = true; return glass }
    public static var regular: Glass { Glass() }
    public static var clear: Glass { Glass(isClear: true) }
    public static var identity: Glass { Glass(isIdentity: true) }
    public func tint(_ color: Color?) -> Glass { var glass = self; glass.color = color; return glass }
    /// It bulges while the button that it is in is pressed.
    public func interactive(_ isEnabled: Bool = true) -> Glass { var glass = self; glass.isInteractive = isEnabled; return glass }
}
struct GlassStyle: ShapeStyle {
    let glass: Glass
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        let isDark = environment.colorScheme == .dark
        // Under something that dims the window it is a flat pane: no light along its edge, and a little less of its own.
        let isFlat = environment.isTintDimmed
        let base = isFlat && isDark && !glass.isClear ? Color(white: 1, opacity: 0.09) : isDark ? Color(white: 1, opacity: glass.isClear ? 0.04 : 0.125) : Color(white: glass.isClear ? 1 : 0.985, opacity: glass.isClear ? 0.12 : 0.58)
        let tint = glass.color.map { $0.opacity(glass.isClear ? 0.35 : glass.isDense ? isDark ? 0.88 : 0.97 : 0.7) } ?? base
        let isPressed = glass.isInteractive && environment.isPressed
        return _ResolvedStyle(paint: .glass(GlassPaint(tint: tint.resolved(in: environment), blur: glass.isClear ? 0.4 : GlassPaint.blur(ofPoints: 5, environment), bevel: isFlat ? 0 : 20,
                                                       refraction: isFlat ? 0 : isPressed ? 30 : 22, rim: isFlat ? 0 : (isPressed ? 1.3 : 1) * (isDark ? 1 : GlassPaint.brightRim), isBright: !isDark && !isFlat)))
    }
}
private enum IsPressedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Whether the button that a view is in is pressed.
    var isPressed: Bool { get { self[IsPressedKey.self] } set { self[IsPressedKey.self] = newValue } }
}
