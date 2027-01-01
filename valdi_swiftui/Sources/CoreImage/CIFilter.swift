import CoreGraphics
import Foundation

public let kCIInputImageKey = "inputImage", kCIInputBackgroundImageKey = "inputBackgroundImage", kCIInputMaskImageKey = "inputMaskImage", kCIInputTargetImageKey = "inputTargetImage"
public let kCIInputRadiusKey = "inputRadius", kCIInputScaleKey = "inputScale", kCIInputIntensityKey = "inputIntensity", kCIInputCenterKey = "inputCenter", kCIInputAngleKey = "inputAngle"
public let kCIInputAspectRatioKey = "inputAspectRatio", kCIInputWidthKey = "inputWidth", kCIInputSharpnessKey = "inputSharpness", kCIInputTimeKey = "inputTime", kCIInputExtentKey = "inputExtent"
public let kCIInputTransformKey = "inputTransform", kCIInputColorKey = "inputColor", kCIInputBrightnessKey = "inputBrightness", kCIInputContrastKey = "inputContrast", kCIInputSaturationKey = "inputSaturation"
public let kCIInputEVKey = "inputEV", kCIInputBiasKey = "inputBias", kCIInputAmountKey = "inputAmount"
public let kCIOutputImageKey = "outputImage"

public let kCIAttributeFilterName = "CIAttributeFilterName", kCIAttributeFilterDisplayName = "CIAttributeFilterDisplayName", kCIAttributeFilterCategories = "CIAttributeFilterCategories"
public let kCIAttributeClass = "CIAttributeClass", kCIAttributeName = "CIAttributeName", kCIAttributeDisplayName = "CIAttributeDisplayName", kCIAttributeDefault = "CIAttributeDefault"
public let kCIAttributeIdentity = "CIAttributeIdentity", kCIAttributeMin = "CIAttributeMin", kCIAttributeMax = "CIAttributeMax", kCIAttributeSliderMin = "CIAttributeSliderMin", kCIAttributeSliderMax = "CIAttributeSliderMax"

public let kCICategoryBlur = "CICategoryBlur", kCICategoryColorAdjustment = "CICategoryColorAdjustment", kCICategoryColorEffect = "CICategoryColorEffect", kCICategoryCompositeOperation = "CICategoryCompositeOperation"
public let kCICategoryGeometryAdjustment = "CICategoryGeometryAdjustment", kCICategoryGenerator = "CICategoryGenerator", kCICategoryGradient = "CICategoryGradient", kCICategorySharpen = "CICategorySharpen"
public let kCICategoryStylize = "CICategoryStylize", kCICategoryTransition = "CICategoryTransition", kCICategoryReduction = "CICategoryReduction", kCICategoryStillImage = "CICategoryStillImage", kCICategoryBuiltIn = "CICategoryBuiltIn"

public protocol CIFilterProtocol: NSObjectProtocol {
    var outputImage: CIImage? { get }
}

/// What makes one picture of others, by its name and the values for its keys.
open class CIFilter: NSObject {
    /// What there is to know of the filters of a name.
    struct Kind {
        var name = ""
        let title: String, categories: [String], inputs: [Input]
        let output: (CIFilter) -> CIImage?
        init(_ title: String, _ categories: [String], _ inputs: [Input], _ output: @escaping (CIFilter) -> CIImage?) { (self.title, self.categories, self.inputs, self.output) = (title, categories, inputs, output) }
    }
    struct Input {
        let key: String, type: String, normal: Any?, slider: ClosedRange<Double>?
        init(_ key: String, _ type: String = "NSNumber", _ normal: Any? = nil, _ slider: ClosedRange<Double>? = nil) { (self.key, self.type, self.normal, self.slider) = (key, type, normal, slider) }
    }
    private var kind = Kind("", [], []) { _ in nil }
    private var values: [String: Any] = [:]

    /// For a filter of the app's own, which says in its `outputImage` what it makes.
    public required override init() {}
    /// Nil if there is none here of that name. The values that are not set are the usual ones.
    public convenience init?(name: String) {
        guard let kind = Self.kind(name) else { return nil }
        self.init()
        become(kind)
    }
    public convenience init?(name: String, parameters params: [String: Any]?) {
        self.init(name: name)
        for (key, value) in params ?? [:] { setValue(value, forKey: key) }
    }

    open var name: String { kind.name.isEmpty ? "\(type(of: self))" : kind.name }
    open var inputKeys: [String] { kind.inputs.map(\.key) }
    open var outputKeys: [String] { [kCIOutputImageKey] }
    open func setDefaults() { for input in kind.inputs { if let normal = input.normal { values[input.key] = normal } } }
    open func setValue(_ value: Any?, forKey key: String) {
        guard inputKeys.contains(key) else { return print("The filter \(name) has no value \(key)") }
        values[key] = value.flatMap { $0 is NSNull ? nil : $0 }
    }
    open func value(forKey key: String) -> Any? { key == kCIOutputImageKey ? outputImage : values[key] }
    /// Nil while the filter has no picture to work on.
    open var outputImage: CIImage? { kind.output(self) }
    open var attributes: [String: Any] {
        var all: [String: Any] = [kCIAttributeFilterName: name, kCIAttributeFilterDisplayName: kind.title, kCIAttributeFilterCategories: kind.categories]
        for input in kind.inputs {
            var said: [String: Any] = [kCIAttributeName: input.key, kCIAttributeClass: input.type]
            said[kCIAttributeDefault] = input.normal
            said[kCIAttributeSliderMin] = input.slider?.lowerBound
            said[kCIAttributeSliderMax] = input.slider?.upperBound
            all[input.key] = said
        }
        return all
    }
    open override func copy() -> Any {
        let other = type(of: self).init()
        (other.kind, other.values) = (kind, values)
        return other
    }

    private static func kind(_ name: String) -> Kind? {
        var kind = Kinds.all[name]
        kind?.name = name
        return kind
    }
    /// The names of those that are in all of the categories.
    open class func filterNames(inCategories categories: [String]?) -> [String] { Kinds.all.filter { kind in (categories ?? []).allSatisfy(kind.value.categories.contains) }.map(\.key).sorted() }
    open class func filterNames(inCategory category: String?) -> [String] { filterNames(inCategories: category.map { [$0] }) }
    open class func localizedName(forFilterName filterName: String) -> String? { kind(filterName)?.title }

    // MARK: Values

    static func number(_ value: Any?) -> Double? {
        switch value {
        case let value as Double: value
        case let value as Float: Double(value)
        case let value as CGFloat: Double(value)
        case let value as any BinaryInteger: Double(value)
        case let value as NSNumber: value.doubleValue
        default: nil
        }
    }
    subscript(number key: String) -> Double { Self.number(values[key]) ?? 0 }
    subscript(float key: String) -> Float {
        get { Float(self[number: key]) }
        set { values[key] = newValue }
    }
    subscript<T>(key: String) -> T? {
        get { values[key] as? T }
        set { values[key] = newValue }
    }
    subscript(point key: String) -> CGPoint {
        get { (values[key] as? CIVector)?.cgPointValue ?? values[key] as? CGPoint ?? .zero }
        set { values[key] = CIVector(cgPoint: newValue) }
    }
    subscript(rect key: String) -> CGRect {
        get { (values[key] as? CIVector)?.cgRectValue ?? values[key] as? CGRect ?? .zero }
        set { values[key] = CIVector(cgRect: newValue) }
    }
    subscript(vector key: String) -> CIVector {
        get { values[key] as? CIVector ?? CIVector(x: 0, y: 0, z: 0, w: 0) }
        set { values[key] = newValue }
    }
    subscript(color key: String) -> CIColor {
        get { values[key] as? CIColor ?? .black }
        set { values[key] = newValue }
    }

    private func become(_ kind: Kind) {
        self.kind = kind
        setDefaults()
    }
    /// One whose type has its values as properties.
    static func make<Filter: CIFilter>(_ type: Filter.Type, _ name: String) -> Filter {
        let filter = Filter()
        filter.become(kind(name)!)
        return filter
    }
}
