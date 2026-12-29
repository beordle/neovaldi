import UIKit

/// What a material looks like in one respect: a `UIColor`, a `UIImage`, or a number.
public class SCNMaterialProperty: NSObject {
    init(_ contents: Any?) { self.contents = contents }
    public var contents: Any? {
        didSet {
            onRenderer = contents is UIImage ? _RendererThing() : nil
            SceneChanges.note()
        }
    }
    /// The picture, for the renderer.
    private(set) var onRenderer: _RendererThing?
    public var intensity: CGFloat = 1 { didSet { SceneChanges.note() } }

    /// In linear light; white for a picture, which is multiplied with it.
    var color: SIMD4<Float> {
        let strength = SIMD4<Float>(Float(intensity), Float(intensity), Float(intensity), 1)
        switch contents {
        case let color as UIColor: return linear(color) * strength
        case nil: return SIMD4(0, 0, 0, 1)
        case is UIImage: return strength
        default: return SIMD4(number, number, number, 1)
        }
    }
    var number: Float {
        switch contents {
        case let number as NSNumber: return number.floatValue * Float(intensity)
        case let number as Double: return Float(number) * Float(intensity)
        case let number as Float: return number * Float(intensity)
        case let number as CGFloat: return Float(number) * Float(intensity)
        case let number as Int: return Float(number) * Float(intensity)
        case let color as UIColor: return linear(color).x * Float(intensity)
        default: return 0
        }
    }
    var image: CGImage? { (contents as? UIImage)?.cgImage }
}
/// A color in linear light, which is what light and surfaces are reckoned in.
func linear(_ color: UIColor) -> SIMD4<Float> {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    func light(_ c: CGFloat) -> Float { Float(_DisplayP3.light(Double(c))) }
    return SIMD4(light(red), light(green), light(blue), Float(alpha))
}

extension SIMD4<Float> {
    /// As it is drawn: in Display P3, like the shader's own output. The opacity stays.
    var inDisplayP3: SIMD4<Float> {
        let columns = _DisplayP3.fromSRGB, light = columns[0] * Double(x) + columns[1] * Double(y) + columns[2] * Double(z)
        return SIMD4(Float(light.x), Float(light.y), Float(light.z), w)
    }
}

public struct SCNShaderModifierEntryPoint: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let surface = SCNShaderModifierEntryPoint(rawValue: "SCNShaderModifierEntryPointSurface")
    public static let fragment = SCNShaderModifierEntryPoint(rawValue: "SCNShaderModifierEntryPointFragment")
}
public enum SCNTransparencyMode: Int, Sendable {
    /// Transparent where the alpha is 0.
    case aOne
    public static let `default` = SCNTransparencyMode.aOne
}

public class SCNMaterial: NSObject {
    public struct LightingModel: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let blinn = LightingModel(rawValue: "SCNLightingModelBlinn"), lambert = LightingModel(rawValue: "SCNLightingModelLambert")
        public static let constant = LightingModel(rawValue: "SCNLightingModelConstant")
        public static let physicallyBased = LightingModel(rawValue: "SCNLightingModelPhysicallyBased")
    }
    public override init() {}
    public let diffuse = SCNMaterialProperty(UIColor.white), specular = SCNMaterialProperty(UIColor.black), emission = SCNMaterialProperty(UIColor.black)
    public let metalness = SCNMaterialProperty(0.0), roughness = SCNMaterialProperty(0.5)
    public var shininess: CGFloat = 1 { didSet { SceneChanges.note() } }
    /// How much of it is there: 1 is all of it.
    public var transparency: CGFloat = 1 { didSet { SceneChanges.note() } }
    public var transparencyMode = SCNTransparencyMode.default
    public var lightingModel = LightingModel.blinn { didSet { SceneChanges.note() } }
    public var isDoubleSided = false { didSet { SceneChanges.note() } }
    public var writesToDepthBuffer = true { didSet { SceneChanges.note() } }
    public var readsFromDepthBuffer = true { didSet { SceneChanges.note() } }

    /// Snippets in Metal's language: they see `_surface`, `_output`, `scn_frame` and the uniforms that they declare,
    /// which `setValue(_:forKey:)` sets.
    public var shaderModifiers: [SCNShaderModifierEntryPoint: String]? {
        didSet {
            guard shaderModifiers != oldValue else { return }
            shader = nil
            SceneChanges.note()
        }
    }
    private(set) var uniforms: [String: Float] = [:]
    public func setValue(_ value: Any?, forKey key: String) {
        let number = (value as? NSNumber)?.floatValue ?? value as? Float
        guard uniforms[key] != number else { return }
        uniforms[key] = number
        SceneChanges.note()
    }
    private var shader: Shader?
    var currentShader: Shader {
        if let shader { return shader }
        let made = Shader.of(shaderModifiers ?? [:])
        shader = made
        return made
    }
}
