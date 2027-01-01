import Foundation
import UIKit

extension UIImage {
    /// A symbol, as large as it is beside the text of a body. Nil if there is none of that name.
    public convenience init?(systemName name: String) { self.init(systemName: name, withConfiguration: nil) }
    public convenience init?(systemName name: String, withConfiguration configuration: UIImage.Configuration?) { self.init(symbol: name, nil, configuration) }
    /// Symbols that show waves show as many of them as the value says, from 0 to 1.
    public convenience init?(systemName name: String, variableValue value: Double, configuration: UIImage.Configuration? = nil) { self.init(symbol: name, value, configuration) }
    private convenience init?(symbol name: String, _ value: Double?, _ configuration: UIImage.Configuration?) {
        guard let symbol = SymbolDrawing(systemName: name), SymbolDrawing.outline(of: symbol.icon) != nil else { return nil }
        self.init(_content: .symbol(name, value: value) { said in
            let scale: CGFloat = switch said.scale { case .small: 0.8; case .large: 1.28; default: 1 }
            return symbol.metrics(line: symbol.line(Font.Weight(said.fontWeight))).size(em: said.size * scale)
        })
        _configure(configuration)
    }

    /// What it says of how it is drawn, over what is said around it.
    func surround(_ environment: inout EnvironmentValues) {
        if let color = _tint, isSymbolImage || renderingMode != .alwaysTemplate { environment.foreground = AnyShapeStyle(Color(uiColor: color)) }
        guard isSymbolImage, _symbol != _Symbol() else { return }
        if let size = _symbol.pointSize { environment.font = .system(size: size, weight: Font.Weight(_symbol.fontWeight)) }
        else if let style = _symbol.textStyle { environment.font = .system(size: UIFont.preferredFont(forTextStyle: style).pointSize, weight: Font.Weight(_symbol.fontWeight)) }
        if _symbol.weight != .unspecified { environment.fontWeight = Font.Weight(_symbol.fontWeight) }
        switch _symbol.scale { case .small: environment.imageScale = .small; case .large: environment.imageScale = .large; case .medium, .default: environment.imageScale = .medium; case .unspecified: break }
        // Drawn in the color of what is around, it is so whatever colors it was given.
        if renderingMode != .alwaysOriginal || _tint == nil {
            switch _symbol.colors {
            case .monochrome?: environment.symbolRenderingMode = .monochrome
            case .hierarchical(let color)?: (environment.foreground, environment.symbolRenderingMode) = (AnyShapeStyle(Color(uiColor: color)), .hierarchical)
            case .palette(let colors)?:
                environment.foregroundLevels.set(colors.map { Color(uiColor: $0) })
                environment.symbolRenderingMode = .palette
            case nil: break
            }
            if _symbol.isMulticolor { environment.symbolRenderingMode = .multicolor }
        }
        switch _symbol.valueMode { case .automatic: break; case .color: environment.symbolVariableValueMode = .color; case .draw: environment.symbolVariableValueMode = .draw }
        switch _symbol.colorMode { case .automatic: break; case .flat: environment.symbolColorRenderingMode = .flat; case .gradient: environment.symbolColorRenderingMode = .gradient }
    }
}
extension Font.Weight {
    init(_ weight: UIFont.Weight) { self.init(rawValue: weight._step) }
}
