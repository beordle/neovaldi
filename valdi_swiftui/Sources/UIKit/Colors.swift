@_exported import CoreGraphics

/// A color as it is in the light and in the dark, and in both where the user asked for more contrast. Each is red, green, blue and
/// opacity in extended sRGB.
public struct _ColorShades: Hashable, Sendable {
    public var light, dark, contrastedLight, contrastedDark: SIMD4<Double>
    public init(_ light: SIMD4<Double>, _ dark: SIMD4<Double>, contrastedLight: SIMD4<Double>? = nil, contrastedDark: SIMD4<Double>? = nil) {
        (self.light, self.dark, self.contrastedLight, self.contrastedDark) = (light, dark, contrastedLight ?? light, contrastedDark ?? dark)
    }
    public init(_ color: SIMD4<Double>) { self.init(color, color) }
    /// As it is made for each kind of surroundings, on the device that this is.
    init(_ make: (UITraitCollection) -> SIMD4<Double>) {
        func shade(_ style: UIUserInterfaceStyle, _ contrast: UIAccessibilityContrast) -> SIMD4<Double> {
            var traits = UITraitCollection.current.traits
            (traits.style, traits.contrast) = (style, contrast)
            return make(UITraitCollection(traits))
        }
        self.init(shade(.light, .normal), shade(.dark, .normal), contrastedLight: shade(.light, .high), contrastedDark: shade(.dark, .high))
    }
    public subscript(isDark isDark: Bool, isContrasted isContrasted: Bool) -> SIMD4<Double> {
        isDark ? (isContrasted ? contrastedDark : dark) : (isContrasted ? contrastedLight : light)
    }
}

/// The colors of iOS 26, light and dark: those of `UIColor`, and by the same names those that a catalog refers to.
public enum _SystemColors {
    public static func shades(_ light: UInt32, _ dark: UInt32, _ lightOpacity: Double = 1, _ darkOpacity: Double? = nil) -> _ColorShades {
        func color(_ hex: UInt32, _ opacity: Double) -> SIMD4<Double> { SIMD4(Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255, opacity) }
        return _ColorShades(color(light, lightOpacity), color(dark, darkOpacity ?? lightOpacity))
    }
    /// By the names that `UIColor` has for them.
    public static let all: [String: _ColorShades] = [
        "systemRed": shades(0xFF383C, 0xFF4245), "systemOrange": shades(0xFF8D28, 0xFF9230), "systemYellow": shades(0xFFCC00, 0xFFD600),
        "systemGreen": shades(0x34C759, 0x30D158), "systemMint": shades(0x00C8B3, 0x00DAC3), "systemTeal": shades(0x00C3D0, 0x00D2E0),
        "systemCyan": shades(0x00C0E8, 0x3CD3FE), "systemBlue": shades(0x0088FF, 0x0091FF), "systemIndigo": shades(0x6155F5, 0x6D7CFF),
        "systemPurple": shades(0xCB30E0, 0xDB34F2), "systemPink": shades(0xFF2D55, 0xFF375F), "systemBrown": shades(0xAC7F5E, 0xB78A66),
        "systemGray": shades(0x8E8E93, 0x8E8E93), "systemGray2": shades(0xAEAEB2, 0x636366), "systemGray3": shades(0xC7C7CC, 0x48484A),
        "systemGray4": shades(0xD1D1D6, 0x3A3A3C), "systemGray5": shades(0xE5E5EA, 0x2C2C2E), "systemGray6": shades(0xF2F2F7, 0x1C1C1E),
        "label": shades(0x000000, 0xFFFFFF), "secondaryLabel": shades(0x3C3C43, 0xEBEBF5, 0.6), "tertiaryLabel": shades(0x3C3C43, 0xEBEBF5, 0.3),
        "quaternaryLabel": shades(0x3C3C43, 0xEBEBF5, 0.18, 0.16), "placeholderText": shades(0x3C3C43, 0xEBEBF5, 0.3), "link": shades(0x0088FF, 0x0091FF),
        "separator": shades(0x3C3C43, 0x545458, 0.29, 0.6), "opaqueSeparator": shades(0xC6C6C8, 0x38383A),
        "systemBackground": shades(0xFFFFFF, 0x000000), "secondarySystemBackground": shades(0xF2F2F7, 0x1C1C1E), "tertiarySystemBackground": shades(0xFFFFFF, 0x2C2C2E),
        "systemGroupedBackground": shades(0xF2F2F7, 0x000000), "secondarySystemGroupedBackground": shades(0xFFFFFF, 0x1C1C1E), "tertiarySystemGroupedBackground": shades(0xF2F2F7, 0x2C2C2E),
        "systemFill": shades(0x787880, 0x787880, 0.2, 0.36), "secondarySystemFill": shades(0x787880, 0x787880, 0.16, 0.32),
        "tertiarySystemFill": shades(0x787880, 0x787880, 0.12, 0.24), "quaternarySystemFill": shades(0x747480, 0x747480, 0.08, 0.18),
        "darkText": shades(0x000000, 0x000000), "lightText": shades(0xFFFFFF, 0xFFFFFF, 0.6),
    ]
}

/// A color, which may be another in the light than in the dark.
open class UIColor: NSObject, @unchecked Sendable {
    private let mark = AttributeMark()
    private enum Content { case shades(_ColorShades), made((UITraitCollection) -> UIColor) }
    private let content: Content
    public init(_shades shades: _ColorShades) { content = .shades(shades) }
    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { content = .shades(_ColorShades(SIMD4(Double(red), Double(green), Double(blue), Double(alpha)))) }
    public convenience init(white: CGFloat, alpha: CGFloat) { self.init(red: white, green: white, blue: white, alpha: alpha) }
    public convenience init(displayP3Red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        let color = _DisplayP3.toSRGB(SIMD3(Double(displayP3Red), Double(green), Double(blue)))
        self.init(red: CGFloat(color.x), green: CGFloat(color.y), blue: CGFloat(color.z), alpha: alpha)
    }
    public convenience init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat, alpha: CGFloat) {
        func part(_ offset: CGFloat) -> CGFloat {
            let sector = (offset + hue * 6).truncatingRemainder(dividingBy: 6)
            return brightness * (1 - saturation * max(0, min(sector, 4 - sector, 1)))
        }
        self.init(red: part(5), green: part(3), blue: part(1), alpha: alpha)
    }
    public init(cgColor: CGColor) {
        let c = cgColor.components!
        content = .shades(_ColorShades(SIMD4(Double(c[0]), Double(c[1]), Double(c[2]), Double(c[3]))))
    }
    /// Asked again whenever the color is needed.
    public init(dynamicProvider: @escaping (UITraitCollection) -> UIColor) { content = .made(dynamicProvider) }

    public var _shades: _ColorShades {
        switch content {
        case .shades(let shades): shades
        case .made(let make): _ColorShades { make($0).shade(in: $0) }
        }
    }
    private func shade(in traits: UITraitCollection) -> SIMD4<Double> {
        switch content {
        case .shades(let shades): shades[isDark: traits.userInterfaceStyle == .dark, isContrasted: traits.accessibilityContrast == .high]
        case .made(let make): make(traits).shade(in: traits)
        }
    }
    /// The one that it is in these surroundings.
    open func resolvedColor(with traitCollection: UITraitCollection) -> UIColor { UIColor(_shades: _ColorShades(shade(in: traitCollection))) }
    /// As it is now.
    private var channels: [CGFloat] {
        let shade = shade(in: .current)
        return [CGFloat(shade.x), CGFloat(shade.y), CGFloat(shade.z), CGFloat(shade.w)]
    }
    open var cgColor: CGColor { let c = channels; return CGColor(red: c[0], green: c[1], blue: c[2], alpha: c[3]) }
    @discardableResult open func getRed(_ red: UnsafeMutablePointer<CGFloat>?, green: UnsafeMutablePointer<CGFloat>?,
                                        blue: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool {
        for (place, channel) in zip([red, green, blue, alpha], channels) { place?.pointee = channel }
        return true
    }
    @discardableResult open func getHue(_ hue: UnsafeMutablePointer<CGFloat>?, saturation: UnsafeMutablePointer<CGFloat>?,
                                        brightness: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool {
        let (red, green, blue) = (channels[0], channels[1], channels[2]), most = max(red, green, blue), range = most - min(red, green, blue)
        let sixths: CGFloat = range == 0 ? 0 : most == red ? (green - blue) / range : most == green ? 2 + (blue - red) / range : 4 + (red - green) / range
        hue?.pointee = (sixths < 0 ? sixths + 6 : sixths) / 6
        saturation?.pointee = most == 0 ? 0 : range / most
        brightness?.pointee = most
        alpha?.pointee = channels[3]
        return true
    }
    open func withAlphaComponent(_ alpha: CGFloat) -> UIColor {
        var shades = _shades
        for shade in [\_ColorShades.light, \.dark, \.contrastedLight, \.contrastedDark] { shades[keyPath: shade].w = Double(alpha) }
        return UIColor(_shades: shades)
    }
    open override func isEqual(_ object: Any?) -> Bool { (object as? UIColor).map { $0 === self || $0._shades == _shades } ?? false }
    open override var hash: Int { _shades.hashValue }

    open class var black: UIColor { UIColor(white: 0, alpha: 1) }
    open class var darkGray: UIColor { UIColor(white: 1 / 3, alpha: 1) }
    open class var lightGray: UIColor { UIColor(white: 2 / 3, alpha: 1) }
    open class var white: UIColor { UIColor(white: 1, alpha: 1) }
    open class var gray: UIColor { UIColor(white: 0.5, alpha: 1) }
    open class var red: UIColor { UIColor(red: 1, green: 0, blue: 0, alpha: 1) }
    open class var green: UIColor { UIColor(red: 0, green: 1, blue: 0, alpha: 1) }
    open class var blue: UIColor { UIColor(red: 0, green: 0, blue: 1, alpha: 1) }
    open class var cyan: UIColor { UIColor(red: 0, green: 1, blue: 1, alpha: 1) }
    open class var yellow: UIColor { UIColor(red: 1, green: 1, blue: 0, alpha: 1) }
    open class var magenta: UIColor { UIColor(red: 1, green: 0, blue: 1, alpha: 1) }
    open class var orange: UIColor { UIColor(red: 1, green: 0.5, blue: 0, alpha: 1) }
    open class var purple: UIColor { UIColor(red: 0.5, green: 0, blue: 0.5, alpha: 1) }
    open class var brown: UIColor { UIColor(red: 0.6, green: 0.4, blue: 0.2, alpha: 1) }
    open class var clear: UIColor { UIColor(white: 0, alpha: 0) }

    private static func system(_ name: String = #function) -> UIColor { UIColor(_shades: _SystemColors.all[name]!) }
    open class var systemRed: UIColor { system() }
    open class var systemGreen: UIColor { system() }
    open class var systemBlue: UIColor { system() }
    open class var systemOrange: UIColor { system() }
    open class var systemYellow: UIColor { system() }
    open class var systemPink: UIColor { system() }
    open class var systemPurple: UIColor { system() }
    open class var systemTeal: UIColor { system() }
    open class var systemIndigo: UIColor { system() }
    open class var systemBrown: UIColor { system() }
    open class var systemMint: UIColor { system() }
    open class var systemCyan: UIColor { system() }
    open class var systemGray: UIColor { system() }
    open class var systemGray2: UIColor { system() }
    open class var systemGray3: UIColor { system() }
    open class var systemGray4: UIColor { system() }
    open class var systemGray5: UIColor { system() }
    open class var systemGray6: UIColor { system() }
    open class var label: UIColor { system() }
    open class var secondaryLabel: UIColor { system() }
    open class var tertiaryLabel: UIColor { system() }
    open class var quaternaryLabel: UIColor { system() }
    open class var link: UIColor { system() }
    open class var placeholderText: UIColor { system() }
    open class var separator: UIColor { system() }
    open class var opaqueSeparator: UIColor { system() }
    open class var systemBackground: UIColor { system() }
    open class var secondarySystemBackground: UIColor { system() }
    open class var tertiarySystemBackground: UIColor { system() }
    open class var systemGroupedBackground: UIColor { system() }
    open class var secondarySystemGroupedBackground: UIColor { system() }
    open class var tertiarySystemGroupedBackground: UIColor { system() }
    open class var systemFill: UIColor { system() }
    open class var secondarySystemFill: UIColor { system() }
    open class var tertiarySystemFill: UIColor { system() }
    open class var quaternarySystemFill: UIColor { system() }
    open class var lightText: UIColor { system() }
    open class var darkText: UIColor { system() }
    /// The accent color of the app's catalog, or the system's.
    open class var tintColor: UIColor { UIColor(_shades: _AssetCatalog.main.accent ?? _SystemColors.all["systemBlue"]!) }
}

// MARK: From a catalog

extension UIColor {
    /// Nil if no catalog of the app has one of that name.
    public convenience init?(named name: String) { self.init(named: name, in: nil, compatibleWith: nil) }
    public convenience init?(named name: String, in bundle: Bundle?, compatibleWith traitCollection: UITraitCollection?) {
        guard let shades = _AssetCatalog.of(bundle).color(name) else { return nil }
        guard let traitCollection else { self.init(_shades: shades); return }
        self.init(_shades: _ColorShades(shades[isDark: traitCollection.userInterfaceStyle == .dark, isContrasted: traitCollection.accessibilityContrast == .high]))
    }
    public convenience init(resource: ColorResource) { self.init(_shades: _AssetCatalog.of(resource.bundle).expectedColor(resource.name)) }
}
