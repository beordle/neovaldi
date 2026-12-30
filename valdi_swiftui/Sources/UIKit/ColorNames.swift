import Foundation

extension UIColor {
    /// What it is called to somebody who does not see it: "dark blue". As it is now, in the light or in the dark.
    open var accessibilityName: String { _ColorNames.name(of: _shades[isDark: UITraitCollection.current.userInterfaceStyle == .dark, isContrasted: UITraitCollection.current.accessibilityContrast == .high], in: .current) }
}

/// Names colors by how they look, which their parts of red, green and blue say little of: by hue, strength and lightness in Oklab.
public enum _ColorNames {
    private static let hues: [(to: Double, english: String, chinese: String)] = [
        (8, "pink", "粉色"), (43, "red", "红色"), (78, "orange", "橙色"), (118, "yellow", "黄色"), (165, "green", "绿色"), (228, "cyan", "青色"), (284, "blue", "蓝色"), (322, "purple", "紫色"), (360, "pink", "粉色")]

    public static func name(of color: SIMD4<Double>, in locale: Locale) -> String {
        let isChinese = locale.identifier.hasPrefix("zh")
        func said(_ english: String, _ chinese: String) -> String { isChinese ? chinese : english }
        guard color.w > 0 else { return said("clear", "透明") }
        func linear(_ channel: Double) -> Double { abs(channel) <= 0.04045 ? channel / 12.92 : pow((abs(channel) + 0.055) / 1.055, 2.4) * (channel < 0 ? -1 : 1) }
        let (r, g, b) = (linear(color.x), linear(color.y), linear(color.z))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let light = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let across = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, along = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let strength = hypot(across, along)
        if light < 0.15 { return said("black", "黑色") }
        if strength < 0.03 {
            return light > 0.97 ? said("white", "白色") : light > 0.75 ? said("light gray", "浅灰色") : light < 0.5 ? said("dark gray", "深灰色") : said("gray", "灰色")
        }
        let turn = atan2(along, across) * 180 / .pi, hue = turn < 0 ? turn + 360 : turn, name = hues.first { hue <= $0.to } ?? hues[0]
        // What is orange or red in the light is brown and pink otherwise.
        if name.english == "orange", light < 0.62 { return said("brown", "棕色") }
        if name.english == "red", light > 0.75 { return said("pink", "粉色") }
        // Yellow is light, and blue is dark, where they are strongest.
        let middle = switch name.english { case "yellow": 0.86; case "green", "cyan": 0.75; case "blue", "purple": 0.56; default: 0.66 }
        if light > middle + 0.13 && light > 0.8 || strength < 0.07 && light > 0.8 { return said("light \(name.english)", "浅\(name.chinese)") }
        if light < middle - 0.2 { return said("dark \(name.english)", "深\(name.chinese)") }
        return said(name.english, name.chinese)
    }
}
