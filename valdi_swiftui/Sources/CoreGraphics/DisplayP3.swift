/// Between sRGB, in which colors are stated, and Display P3, in which the engine draws an app.
public enum _DisplayP3 {
    /// Both encode light alike, and a value below zero as its opposite, as extended sRGB does.
    public static func light(_ value: Double) -> Double {
        let size = abs(value)
        let light = size <= 0.04045 ? size / 12.92 : pow((size + 0.055) / 1.055, 2.4)
        return value < 0 ? -light : light
    }
    public static func encoded(_ light: Double) -> Double {
        let size = abs(light)
        let value = size <= 0.0031308 ? size * 12.92 : 1.055 * pow(size, 1 / 2.4) - 0.055
        return light < 0 ? -value : value
    }
    /// From sRGB's light to that of Display P3, one column for each of red, green and blue.
    public static let fromSRGB = [SIMD3(0.8224619688, 0.0331941989, 0.0170826307), SIMD3(0.1775380312, 0.9668058011, 0.0723974407), SIMD3(0, 0, 0.9105199286)]
    static let toSRGB = [SIMD3(1.2249401763, -0.0420569547, -0.0196375546), SIMD3(-0.2249401763, 1.0420569547, -0.0786360456), SIMD3(0, 0, 1.0982736001)]

    /// An sRGB color in Display P3, and back. What the other has no room for is below 0 or above 1.
    public static func fromSRGB(_ color: SIMD3<Double>) -> SIMD3<Double> { convert(color, fromSRGB) }
    public static func toSRGB(_ color: SIMD3<Double>) -> SIMD3<Double> { convert(color, toSRGB) }
    private static func convert(_ color: SIMD3<Double>, _ columns: [SIMD3<Double>]) -> SIMD3<Double> {
        // A gray is the same in both, to the last digit.
        if color.x == color.y, color.y == color.z { return color }
        let light = columns[0] * light(color.x) + columns[1] * light(color.y) + columns[2] * light(color.z)
        return SIMD3(encoded(light.x), encoded(light.y), encoded(light.z))
    }
}
