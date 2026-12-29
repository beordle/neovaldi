import Foundation

extension GraphicsContext {
    public struct Shading: Sendable {
        let style: any ShapeStyle
        /// Points that a gradient names are those of the canvas, not parts of a side.
        static let points = CGRect(x: 0, y: 0, width: 1, height: 1)
        private static func laid(_ gradient: AnyGradient, _ kind: GradientPaint.Kind, _ options: GradientOptions) -> Shading {
            Shading(style: PointGradient(gradient: gradient, kind: kind, isLinear: options.contains(.linearColor)))
        }
        private static func unit(_ point: CGPoint) -> UnitPoint { UnitPoint(x: point.x, y: point.y) }

        public static func color(_ color: Color) -> Shading { Shading(style: color) }
        public static func color(_ colorSpace: Color.RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) -> Shading {
            color(Color(colorSpace, red: red, green: green, blue: blue, opacity: opacity))
        }
        public static func color(_ colorSpace: Color.RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) -> Shading { color(Color(colorSpace, white: white, opacity: opacity)) }
        public static func style<S: ShapeStyle>(_ style: S) -> Shading { Shading(style: style) }
        public static var foreground: Shading { Shading(style: ForegroundStyle()) }
        /// The first of them is what paths are drawn with; texts and symbols take the others for their levels.
        public static func palette(_ array: [Shading]) -> Shading { Shading(style: PaletteStyle(styles: array.map { AnyShapeStyle(erased: $0.style) })) }

        public static func linearGradient(_ gradient: Gradient, startPoint: CGPoint, endPoint: CGPoint, options: GradientOptions = GradientOptions()) -> Shading {
            linearGradient(AnyGradient(gradient), startPoint: startPoint, endPoint: endPoint, options: options)
        }
        public static func linearGradient(_ gradient: AnyGradient, startPoint: CGPoint, endPoint: CGPoint, options: GradientOptions = GradientOptions()) -> Shading {
            laid(gradient, .linear(unit(startPoint), unit(endPoint)), options)
        }
        public static func radialGradient(_ gradient: Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat, options: GradientOptions = GradientOptions()) -> Shading {
            radialGradient(AnyGradient(gradient), center: center, startRadius: startRadius, endRadius: endRadius, options: options)
        }
        public static func radialGradient(_ gradient: AnyGradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat, options: GradientOptions = GradientOptions()) -> Shading {
            laid(gradient, .radial(unit(center), startRadius, endRadius), options)
        }
        public static func conicGradient(_ gradient: Gradient, center: CGPoint, angle: Angle = Angle(), options: GradientOptions = GradientOptions()) -> Shading {
            conicGradient(AnyGradient(gradient), center: center, angle: angle, options: options)
        }
        public static func conicGradient(_ gradient: AnyGradient, center: CGPoint, angle: Angle = Angle(), options: GradientOptions = GradientOptions()) -> Shading {
            laid(gradient, .angular(unit(center), angle, Angle(radians: angle.radians + 2 * .pi)), options)
        }
        public static func meshGradient(_ mesh: MeshGradient) -> Shading { Shading(style: mesh) }
        public static func tiledImage(_ image: Image, origin: CGPoint = .zero, sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat = 1) -> Shading {
            Shading(style: TiledImage(paint: ImagePaint(image: image, sourceRect: sourceRect, scale: scale), origin: origin))
        }
    }
    @frozen public struct GradientOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Mixes light, not the numbers that a display is sent.
        public static var linearColor: GradientOptions { GradientOptions(rawValue: 4) }
    }
    public func resolve(_ shading: Shading) -> Shading {
        let style = shading.style, environment = state.environment
        // What it is in the canvas's environment, wherever it is drawn with.
        return Shading(style: FixedStyle(levels: (0..<5).map { style._level($0, in: environment) }))
    }
}
private struct FixedStyle: ShapeStyle {
    let levels: [_ResolvedStyle]
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { levels[0] }
    func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle { levels[min(level, levels.count - 1)] }
}
private struct PaletteStyle: ShapeStyle {
    let styles: [AnyShapeStyle]
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle { _level(0, in: environment) }
    func _level(_ level: Int, in environment: EnvironmentValues) -> _ResolvedStyle {
        guard let last = styles.last else { return _ResolvedStyle(paint: .color(.clear)) }
        return level < styles.count ? styles[level]._resolve(in: environment) : last._level(level - styles.count + 1, in: environment)
    }
}
private struct PointGradient: ShapeStyle {
    let gradient: AnyGradient
    let kind: GradientPaint.Kind
    let isLinear: Bool
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        var stops = gradient.resolved(in: environment)
        if isLinear { stops = GradientPaint.along(stops) { a, b, part in a.lit(with: b, by: part) } }
        return _ResolvedStyle(paint: .gradient(GradientPaint(stops: stops, kind: kind, bounds: GraphicsContext.Shading.points)))
    }
}
private struct TiledImage: ShapeStyle {
    let paint: ImagePaint
    let origin: CGPoint
    func _resolve(in environment: EnvironmentValues) -> _ResolvedStyle {
        var style = paint._resolve(in: environment)
        style.paint = style.paint.within(CGRect(origin: origin, size: CGSize(width: 1, height: 1)))
        return style
    }
}

extension GraphicsContext {
    /// How something is put on what was drawn before it.
    @frozen public struct BlendMode: RawRepresentable, Equatable, Sendable {
        public let rawValue: Int32
        public init(rawValue: Int32) { self.rawValue = rawValue }
        private static let names = ["normal", "multiply", "screen", "overlay", "darken", "lighten", "colorDodge", "colorBurn", "softLight", "hardLight", "difference", "exclusion", "hue", "saturation",
                                    "color", "luminosity", "sourceAtop", "destinationOver", "destinationOut", "destinationIn", "plusDarker", "plusLighter"]
        private init(_ name: String) { rawValue = Int32(Self.names.firstIndex(of: name)!) }
        /// As the engine calls it.
        var name: String { Self.names.indices.contains(Int(rawValue)) ? Self.names[Int(rawValue)] : "normal" }

        public static let normal = BlendMode("normal"), multiply = BlendMode("multiply"), screen = BlendMode("screen"), overlay = BlendMode("overlay"), darken = BlendMode("darken")
        public static let lighten = BlendMode("lighten"), colorDodge = BlendMode("colorDodge"), colorBurn = BlendMode("colorBurn"), softLight = BlendMode("softLight")
        public static let hardLight = BlendMode("hardLight"), difference = BlendMode("difference"), exclusion = BlendMode("exclusion"), hue = BlendMode("hue")
        public static let saturation = BlendMode("saturation"), color = BlendMode("color"), luminosity = BlendMode("luminosity"), sourceAtop = BlendMode("sourceAtop")
        public static let destinationOver = BlendMode("destinationOver"), destinationOut = BlendMode("destinationOut"), destinationIn = BlendMode("destinationIn")
        public static let plusDarker = BlendMode("plusDarker"), plusLighter = BlendMode("plusLighter")
    }

    public struct Filter: Sendable {
        enum Kind: Sendable {
            case effect(LayerEffect)
            case shadow(Color, radius: CGFloat, CGSize, BlendMode, ShadowOptions)
            case threshold(ClosedRange<Double>, Color), tint(Color)
        }
        let kind: Kind
        private static func colors(_ matrix: SwiftUI.ColorMatrix) -> Filter { Filter(kind: .effect(.colors(matrix))) }
        public static func brightness(_ amount: Double) -> Filter { colors(.brightness(amount)) }
        public static func contrast(_ amount: Double) -> Filter { colors(.contrast(amount)) }
        public static func saturation(_ amount: Double) -> Filter { colors(.saturation(amount)) }
        public static func grayscale(_ amount: Double) -> Filter { colors(.saturation(1 - amount)) }
        public static func hueRotation(_ angle: Angle) -> Filter { colors(.hueRotation(angle)) }
        public static func colorInvert(_ amount: Double = 1) -> Filter { colors(.invert(amount)) }
        public static func colorMultiply(_ color: Color) -> Filter { Filter(kind: .effect(.multiply(color))) }
        public static func colorMatrix(_ matrix: ColorMatrix) -> Filter { colors(matrix) }
        public static var luminanceToAlpha: Filter { colors(.luminanceToAlpha) }
        /// The color, as opaque as the drawing is.
        public static func alphaMultiply(_ color: Color) -> Filter { Filter(kind: .tint(color)) }
        /// The color, where the drawing is at least as opaque as `min` and at most as `max`.
        public static func alphaThreshold(min: Double, max: Double = 1, color: Color = Color.black) -> Filter { Filter(kind: .threshold(min...Swift.max(min, max), color)) }
        public static func projectionTransform(_ matrix: ProjectionTransform) -> Filter { Filter(kind: .effect(.transform(matrix))) }
        public static func blur(radius: CGFloat, options: BlurOptions = BlurOptions()) -> Filter { Filter(kind: .effect(.blur(radius, isOpaque: options.contains(.opaque)))) }
        public static func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0, blendMode: BlendMode = .normal,
                                  options: ShadowOptions = ShadowOptions()) -> Filter {
            Filter(kind: .shadow(color, radius: radius, CGSize(width: x, height: y), blendMode, options))
        }
    }
    @frozen public struct FilterOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
    }
    @frozen public struct BlurOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static var opaque: BlurOptions { BlurOptions(rawValue: 1) }
    }
    @frozen public struct ShadowOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        /// Over what casts it.
        public static var shadowAbove: ShadowOptions { ShadowOptions(rawValue: 1) }
        /// Without what casts it.
        public static var shadowOnly: ShadowOptions { ShadowOptions(rawValue: 2) }
        /// Cast by what is around.
        public static var invertsAlpha: ShadowOptions { ShadowOptions(rawValue: 4) }
    }
    /// Does something to all that is drawn after it, before what was added earlier does.
    public mutating func addFilter(_ filter: Filter, options: FilterOptions = FilterOptions()) { state.filters.append(filter) }
}
