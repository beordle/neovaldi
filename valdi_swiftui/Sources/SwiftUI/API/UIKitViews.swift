import UIKit

extension Color {
    public init(uiColor: UIColor) {
        let c = uiColor.cgColor.components!
        self.init(.sRGB, red: Double(c[0]), green: Double(c[1]), blue: Double(c[2]), opacity: Double(c[3]))
    }
    public init(_ color: UIColor) { self.init(uiColor: color) }
}
extension UIColor {
    @MainActor public convenience init(_ color: Color) {
        let c = color.resolve(in: EnvironmentValues())
        self.init(red: CGFloat(c.red), green: CGFloat(c.green), blue: CGFloat(c.blue), alpha: CGFloat(c.opacity))
    }
}
