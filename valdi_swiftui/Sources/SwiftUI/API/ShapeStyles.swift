import Foundation

public protocol ShapeStyle: Sendable {
    /// What a style of an app's own is made of, in an environment.
    associatedtype Resolved: ShapeStyle = Never
    func resolve(in environment: EnvironmentValues) -> Resolved
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle
    /// Its secondary level is 1, its tertiary 2, and so on.
    func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle
}
extension ShapeStyle {
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { resolve(in: environment)._resolve(in: environment) }
    public func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { _resolve(in: environment).opacity([1, 0.5, 0.25, 0.18, 0.1][min(max(level, 0), 4)]) }
}
extension ShapeStyle where Resolved == Never {
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("\(Self.self) is drawn as it is") }
}
extension Never: ShapeStyle {}

/// A style that does something to what another one comes to.
private struct ChangedStyle<Base: ShapeStyle>: ShapeStyle {
    let base: Base
    let change: @Sendable (_ResolvedStyle, EnvironmentValues) -> _ResolvedStyle
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { change(base._resolve(in: environment), environment) }
    func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { change(base._level(level, in: environment), environment) }
}
extension ShapeStyle {
    public func opacity(_ opacity: Double) -> some ShapeStyle { ChangedStyle(base: self) { style, _ in style.opacity(opacity) } }
    public func blendMode(_ mode: BlendMode) -> some ShapeStyle { ChangedStyle(base: self) { style, _ in var style = style; style.blend = mode; return style } }
    public func shadow(_ style: ShadowStyle) -> some ShapeStyle {
        ChangedStyle(base: self) { resolved, environment in var resolved = resolved; resolved.shadows.append(CastShadow(style, style.color.resolved(in: environment), of: resolved.paint)); return resolved }
    }
    /// Laid out in this rectangle, wherever in it something is drawn.
    public func `in`(_ rect: CGRect) -> some ShapeStyle { ChangedStyle(base: self) { style, _ in var style = style; style.lay { $0.within(rect) }; return style } }

    public var secondary: some ShapeStyle { LeveledStyle(base: self, level: 1) }
    public var tertiary: some ShapeStyle { LeveledStyle(base: self, level: 2) }
    public var quaternary: some ShapeStyle { LeveledStyle(base: self, level: 3) }
    public var quinary: some ShapeStyle { LeveledStyle(base: self, level: 4) }
}
private struct LeveledStyle<Base: ShapeStyle>: ShapeStyle {
    let base: Base
    let level: Int
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { base._level(level, in: environment) }
    func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { base._level(self.level + level, in: environment) }
}
// Of the foreground, which is what is current wherever a style is drawn with.
extension ShapeStyle where Self == AnyShapeStyle {
    public static func opacity(_ opacity: Double) -> some ShapeStyle { ForegroundStyle().opacity(opacity) }
    public static func shadow(_ style: ShadowStyle) -> some ShapeStyle { ForegroundStyle().shadow(style) }
    public static func blendMode(_ mode: BlendMode) -> some ShapeStyle { ForegroundStyle().blendMode(mode) }
}

public struct AnyShapeStyle: ShapeStyle {
    let style: any ShapeStyle
    public init<S: ShapeStyle>(_ style: S) { self.style = (style as? AnyShapeStyle)?.style ?? style }
    init(erased style: any ShapeStyle) { self.style = (style as? AnyShapeStyle)?.style ?? style }
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { style._resolve(in: environment) }
    public func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { style._level(level, in: environment) }
}

// MARK: The foreground

/// What is drawn with where nothing else is said, and what its levels are.
struct ForegroundLevels {
    /// Those that were set; what is below is derived from the last. None for the color of text.
    var styles: [AnyShapeStyle] = []
    /// Which of them is the foreground now.
    var level = 0
    /// Whether the app has set them, and not only the place that the view stands in, such as a header.
    var isAsked = true
    func resolve(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle {
        guard let last = styles.last else { return Color.primary._level(level, in: environment) }
        return level < styles.count ? styles[level]._resolve(in: environment) : last._level(level - styles.count + 1, in: environment)
    }
    mutating func set(_ given: [any ShapeStyle]) {
        let given = given.map { ($0 as? AnyShapeStyle)?.style ?? $0 }
        // A level is one of the styles that there are.
        if given.count == 1, let hierarchical = given[0] as? HierarchicalShapeStyle { level = hierarchical.level; return }
        let outer = self
        self = ForegroundLevels(styles: given.map { $0 is Color || $0 is LinearGradient ? AnyShapeStyle($0) : AnyShapeStyle(BoundStyle(style: $0, outer: outer)) })
    }
}
/// A style that speaks of the foreground means the one where it was set, not itself.
private struct BoundStyle: ShapeStyle {
    let style: any ShapeStyle
    let outer: ForegroundLevels
    private func around(_ environment: EnvironmentValues) -> EnvironmentValues { var environment = environment; environment.foregroundLevels = outer; return environment }
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { style._resolve(in: around(environment)) }
    func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { style._level(level, in: around(environment)) }
}
private enum ForegroundKey: EnvironmentKey { static let defaultValue = ForegroundLevels() }
private enum BackgroundKey: EnvironmentKey { static let defaultValue: AnyShapeStyle? = nil }
extension EnvironmentValues {
    var foregroundLevels: ForegroundLevels { get { self[ForegroundKey.self] } set { self[ForegroundKey.self] = newValue } }
    /// Nil for the color of text.
    var foreground: AnyShapeStyle? {
        get { foregroundLevels.styles.first }
        set { if let newValue { foregroundLevels.set([newValue]) } else { foregroundLevels = ForegroundLevels() } }
    }
    public var backgroundStyle: AnyShapeStyle? { get { self[BackgroundKey.self] } set { self[BackgroundKey.self] = newValue } }
}

public struct ForegroundStyle: ShapeStyle, Sendable {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { environment.foregroundLevels.resolve(environment.foregroundLevels.level, in: environment) }
    public func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { environment.foregroundLevels.resolve(environment.foregroundLevels.level + level, in: environment) }
}
extension ShapeStyle where Self == ForegroundStyle { public static var foreground: ForegroundStyle { ForegroundStyle() } }
/// The levels of the foreground: `.primary`, `.secondary`, …
public struct HierarchicalShapeStyle: ShapeStyle, Sendable {
    let level: Int
    public static let primary = HierarchicalShapeStyle(level: 0), secondary = HierarchicalShapeStyle(level: 1), tertiary = HierarchicalShapeStyle(level: 2)
    public static let quaternary = HierarchicalShapeStyle(level: 3), quinary = HierarchicalShapeStyle(level: 4)
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { environment.foregroundLevels.resolve(level, in: environment) }
    public func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { environment.foregroundLevels.resolve(self.level + level, in: environment) }
}
extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .primary }
    public static var secondary: HierarchicalShapeStyle { .secondary }
    public static var tertiary: HierarchicalShapeStyle { .tertiary }
    public static var quaternary: HierarchicalShapeStyle { .quaternary }
    public static var quinary: HierarchicalShapeStyle { .quinary }
}
extension View {
    nonisolated public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View { foregrounds([style]) }
    nonisolated public func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle>(_ primary: S1, _ secondary: S2) -> some View { foregrounds([primary, secondary]) }
    nonisolated public func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle, S3: ShapeStyle>(_ primary: S1, _ secondary: S2, _ tertiary: S3) -> some View {
        foregrounds([primary, secondary, tertiary])
    }
    nonisolated private func foregrounds(_ styles: [any ShapeStyle]) -> some View {
        modifier(EnvironmentModifier(value: styles) {
            $0.foregroundLevels.set($1)
            // Several levels are what a symbol of several colors is drawn with.
            if $1.count > 1, $0.symbolRenderingMode == nil { $0.symbolRenderingMode = .palette }
        })
    }
    nonisolated public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View { environment(\.backgroundStyle, AnyShapeStyle(style)) }
}

// MARK: Of the system

/// What lies behind everything, and with its levels what is in groups on that.
public struct BackgroundStyle: ShapeStyle {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { _level(0, in: environment) }
    public func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle {
        if let style = environment.backgroundStyle {
            // One that is made of the background means that of the system.
            var environment = environment
            environment.backgroundStyle = nil
            return level == 0 ? style._resolve(in: environment) : style._level(level, in: environment)
        }
        return [Color.background, .secondaryBackground, .tertiaryBackground][min(level, 2)]._resolve(in: environment)
    }
}
extension ShapeStyle where Self == BackgroundStyle { public static var background: BackgroundStyle { BackgroundStyle() } }
public struct WindowBackgroundShapeStyle: ShapeStyle {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { Color.background._resolve(in: environment) }
}
extension ShapeStyle where Self == WindowBackgroundShapeStyle { public static var windowBackground: WindowBackgroundShapeStyle { WindowBackgroundShapeStyle() } }

public struct TintShapeStyle: ShapeStyle, Sendable {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        var style = environment.tint?._resolve(in: environment) ?? Color.accentColor._resolve(in: environment)
        if environment.isTintDimmed, case .color(let color) = style.paint { style.paint = .color(color.withoutHue) }
        return style
    }
}
extension ShapeStyle where Self == TintShapeStyle { public static var tint: TintShapeStyle { TintShapeStyle() } }
/// What is chosen has the tint here.
public struct SelectionShapeStyle: ShapeStyle {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { TintShapeStyle()._resolve(in: environment) }
}
extension ShapeStyle where Self == SelectionShapeStyle { public static var selection: SelectionShapeStyle { SelectionShapeStyle() } }
public struct SeparatorShapeStyle: ShapeStyle {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { Color.separator._resolve(in: environment) }
}
extension ShapeStyle where Self == SeparatorShapeStyle { public static var separator: SeparatorShapeStyle { SeparatorShapeStyle() } }
public struct PlaceholderTextShapeStyle: ShapeStyle {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { Color.tertiary._resolve(in: environment) }
}
extension ShapeStyle where Self == PlaceholderTextShapeStyle { public static var placeholder: PlaceholderTextShapeStyle { PlaceholderTextShapeStyle() } }
public struct LinkShapeStyle: ShapeStyle {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { Color.blue._resolve(in: environment) }
}
extension ShapeStyle where Self == LinkShapeStyle { public static var link: LinkShapeStyle { LinkShapeStyle() } }
/// Over a background, for what is small; its levels are for what is larger.
public struct FillShapeStyle: ShapeStyle {
    public init() {}
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { Color.fill._resolve(in: environment) }
    public func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { [Color.fill, .secondaryFill, .faintFill, .quaternaryFill][min(level, 3)]._resolve(in: environment) }
}
extension ShapeStyle where Self == FillShapeStyle { public static var fill: FillShapeStyle { FillShapeStyle() } }

// MARK: Pictures

/// A picture again and again, from the corner of what it fills on.
public struct ImagePaint: ShapeStyle {
    public var image: Image
    public var sourceRect: CGRect
    public var scale: CGFloat
    public init(image: Image, sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat = 1) {
        self.image = image
        self.sourceRect = sourceRect
        self.scale = scale
    }
    public func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        // A symbol is no picture; it is drawn as an image is.
        guard case .picture(let picture) = image.resolved(in: environment) else { return _ResolvedStyle(paint: .color(.clear)) }
        let size = picture.sizeUpright
        let part = sourceRect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return _ResolvedStyle(paint: .picture(PicturePaint(picture: picture.image, size: CGSize(width: size.width * part.width * scale, height: size.height * part.height * scale),
                                                              orientation: picture.orientation, part: part, color: .clear, smoothing: picture.smoothing)))
    }
}
extension ShapeStyle where Self == ImagePaint {
    public static func image(_ image: Image, sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat = 1) -> ImagePaint {
        ImagePaint(image: image, sourceRect: sourceRect, scale: scale)
    }
}
