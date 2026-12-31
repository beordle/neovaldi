import CoreGraphics

extension UIImage {
    public enum SymbolScale: Int, Sendable { case `default` = -1, unspecified, small, medium, large }
    public enum SymbolWeight: Int, Sendable {
        case unspecified, ultraLight, thin, light, regular, medium, semibold, bold, heavy, black
        public func fontWeight() -> UIFont.Weight { self == .unspecified ? .regular : UIFont.Weight.all[rawValue - 1] }
    }
    /// How a symbol whose layers show a value shows it: each layer is on or off, or drawn as far as the value has come.
    public enum SymbolVariableValueMode: Int, Sendable { case automatic, color, draw }
    public enum SymbolColorRenderingMode: Int, Sendable { case automatic, flat, gradient }

    /// All that can be said of how a symbol is drawn; nil, or unspecified, where nothing was.
    public struct _Symbol: Hashable, Sendable {
        public enum Colors: Hashable, Sendable { case monochrome, hierarchical(UIColor), palette([UIColor]) }
        public var pointSize: CGFloat?, textStyle: UIFont.TextStyle?, weight = SymbolWeight.unspecified, scale = SymbolScale.unspecified
        public var colors: Colors?, isMulticolor = false, valueMode = SymbolVariableValueMode.automatic, colorMode = SymbolColorRenderingMode.automatic
        public init() {}
        func with(_ other: _Symbol) -> _Symbol {
            var all = self
            // A size is a number or what the text is for.
            if other.pointSize != nil || other.textStyle != nil { (all.pointSize, all.textStyle) = (other.pointSize, other.textStyle) }
            if other.weight != .unspecified { all.weight = other.weight }
            if other.scale != .unspecified { all.scale = other.scale }
            if other.colors == .monochrome { (all.colors, all.isMulticolor) = (.monochrome, false) } else if let colors = other.colors { all.colors = colors }
            if other.isMulticolor { all.isMulticolor = true }
            if other.valueMode != .automatic { all.valueMode = other.valueMode }
            if other.colorMode != .automatic { all.colorMode = other.colorMode }
            return all
        }
        /// The size and the weight of the letters that it is as large as.
        public var size: CGFloat { pointSize ?? textStyle.map { UIFont.preferredFont(forTextStyle: $0).pointSize } ?? 17 }
        public var fontWeight: UIFont.Weight { weight != .unspecified ? weight.fontWeight() : textStyle.map { UIFont.preferredFont(forTextStyle: $0)._weight } ?? .regular }
    }

    /// What a picture is chosen by, or drawn with.
    open class Configuration: NSObject, NSCopying, @unchecked Sendable {
        public let _symbol: _Symbol
        var symbol: _Symbol { _symbol }
        open private(set) var traitCollection: UITraitCollection?
        public required init(_ symbol: _Symbol, _ traits: UITraitCollection?) { (_symbol, traitCollection) = (symbol, traits) }
        public convenience init(traitCollection: UITraitCollection?) { self.init(_Symbol(), traitCollection) }
        /// The other one counts where it says something.
        open func applying(_ otherConfiguration: UIImage.Configuration?) -> Self {
            guard let otherConfiguration else { return self }
            return Self(symbol.with(otherConfiguration.symbol), merged(otherConfiguration.traitCollection))
        }
        open func withTraitCollection(_ traitCollection: UITraitCollection?) -> Self { Self(symbol, merged(traitCollection)) }
        private func merged(_ other: UITraitCollection?) -> UITraitCollection? {
            guard let other, let own = traitCollection else { return other ?? traitCollection }
            var traits = own.traits
            if other.traits.style != .unspecified { traits.style = other.traits.style }
            if other.traits.contrast != .unspecified { traits.contrast = other.traits.contrast }
            if other.traits.idiom != .unspecified { traits.idiom = other.traits.idiom }
            if other.traits.scale != 0 { traits.scale = other.traits.scale }
            return UITraitCollection(traits)
        }
        open func copy(with zone: NSZone? = nil) -> Any { self }
        open override func isEqual(_ object: Any?) -> Bool { (object as? Configuration).map { $0.symbol == symbol && $0.traitCollection == traitCollection } ?? false }
        open override var hash: Int { symbol.hashValue }
    }
    open class SymbolConfiguration: Configuration, @unchecked Sendable {
        private convenience init(_ change: (inout _Symbol) -> Void) {
            var symbol = _Symbol()
            change(&symbol)
            self.init(symbol, nil)
        }
        open class var unspecified: UIImage.SymbolConfiguration { SymbolConfiguration(_Symbol(), nil) }
        public convenience init(pointSize: CGFloat) { self.init { $0.pointSize = pointSize } }
        public convenience init(pointSize: CGFloat, weight: UIImage.SymbolWeight) { self.init { ($0.pointSize, $0.weight) = (pointSize, weight) } }
        public convenience init(pointSize: CGFloat, weight: UIImage.SymbolWeight, scale: UIImage.SymbolScale) { self.init { ($0.pointSize, $0.weight, $0.scale) = (pointSize, weight, scale) } }
        public convenience init(scale: UIImage.SymbolScale) { self.init { $0.scale = scale } }
        public convenience init(textStyle: UIFont.TextStyle) { self.init { $0.textStyle = textStyle } }
        public convenience init(textStyle: UIFont.TextStyle, scale: UIImage.SymbolScale) { self.init { ($0.textStyle, $0.scale) = (textStyle, scale) } }
        public convenience init(weight: UIImage.SymbolWeight) { self.init { $0.weight = weight } }
        public convenience init(font: UIFont) { self.init(font: font, scale: .unspecified) }
        public convenience init(font: UIFont, scale: UIImage.SymbolScale) { self.init { ($0.pointSize, $0.weight, $0.scale) = (font.pointSize, font._weight.symbolWeight(), scale) } }
        /// The layers behind the first are drawn in the same color, and less of it.
        public convenience init(hierarchicalColor: UIColor) { self.init { $0.colors = .hierarchical(hierarchicalColor) } }
        /// A color for each layer.
        public convenience init(paletteColors: [UIColor]) { self.init { $0.colors = .palette(paletteColors) } }
        public convenience init(variableValueMode: UIImage.SymbolVariableValueMode) { self.init { $0.valueMode = variableValueMode } }
        public convenience init(colorRenderingMode: UIImage.SymbolColorRenderingMode) { self.init { $0.colorMode = colorRenderingMode } }
        open class func preferringMulticolor() -> Self { saying { $0.isMulticolor = true } }
        open class func preferringMonochrome() -> Self { saying { $0.colors = .monochrome } }
        private class func saying(_ change: (inout _Symbol) -> Void) -> Self {
            var symbol = _Symbol()
            change(&symbol)
            return self.init(symbol, nil)
        }
        private func without(_ change: (inout _Symbol) -> Void) -> Self {
            var symbol = symbol
            change(&symbol)
            return Self(symbol, traitCollection)
        }
        open func configurationWithoutTextStyle() -> Self { without { $0.textStyle = nil } }
        open func configurationWithoutScale() -> Self { without { $0.scale = .unspecified } }
        open func configurationWithoutWeight() -> Self { without { $0.weight = .unspecified } }
        open func configurationWithoutPointSizeAndWeight() -> Self { without { ($0.pointSize, $0.weight) = (nil, .unspecified) } }
        open func isEqual(to otherConfiguration: UIImage.SymbolConfiguration?) -> Bool { isEqual(otherConfiguration) }
    }
}
extension UIFont.Weight {
    public func symbolWeight() -> UIImage.SymbolWeight { UIImage.SymbolWeight(rawValue: _step + 1)! }
}
