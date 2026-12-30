import UIKit

extension Color {
    public init(uiColor: UIColor) { self.init(uiColor._shades) }
    /// What is one of the app's catalogs is taken for that: `Color(.name)`.
    @_disfavoredOverload
    @available(*, deprecated, message: "Use Color(uiColor:) when converting a UIColor, or create a standard Color directly") public init(_ color: UIColor) { self.init(uiColor: color) }
}
extension UIColor {
    public convenience init(_ color: Color) { self.init(_shades: color.shades) }
}
extension Font {
    /// The font of the system in the size and the weight of the other, whatever the user's text size is.
    public init(_ font: CTFont) {
        let weights: [Font.Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]
        let own = Font.system(size: font.pointSize, weight: weights[font._weight._step], design: font._kind == .monospaced ? .monospaced : .default)
        self = switch font._kind { case .plain, .monospaced: own; case .italic: own.italic(); case .monospacedDigit: own.monospacedDigit() }
    }
}
