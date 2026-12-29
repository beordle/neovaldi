import Foundation

extension Color {
    /// What a screen reader calls it: its hue, and how light or strong it is.
    func name(in environment: EnvironmentValues) -> String {
        let color = components(in: environment), isChinese = environment.locale.identifier.hasPrefix("zh")
        func name(_ english: String, _ chinese: String) -> String { isChinese ? chinese : english }
        guard color.opacity > 0.05 else { return name("clear", "透明") }
        guard color.saturation > 0.12, color.brightness > 0.12 else {
            return color.brightness > 0.93 ? name("white", "白色") : color.brightness < 0.12 ? name("black", "黑色") : name("gray", "灰色")
        }
        let hue = color.hue * 360
        // An orange that is dark is brown, and a red that is pale is pink.
        if (15..<45).contains(hue), color.brightness < 0.7 { return name("brown", "棕色") }
        if hue < 12 || hue >= 335, color.saturation < 0.75, color.brightness > 0.85 { return name("pink", "粉色") }
        let hues: [(until: Double, english: String, chinese: String)] = [
            (12, "red", "红色"), (45, "orange", "橙色"), (68, "yellow", "黄色"), (160, "green", "绿色"), (188, "cyan", "青色"), (255, "blue", "蓝色"),
            (320, "purple", "紫色"), (345, "pink", "粉色"), (361, "red", "红色"),
        ]
        let found = hues.first { hue < $0.until } ?? hues[0]
        let plain = name(found.english, found.chinese)
        return color.brightness < 0.45 ? name("dark \(plain)", "深\(plain)") : color.saturation < 0.45 ? name("light \(plain)", "浅\(plain)") : plain
    }
}
