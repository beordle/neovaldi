import CoreGraphics

/// A picture and how it is meant: how many of its pixels make a point, and whether it is drawn in its colors or in that of the text around.
open class UIImage: NSObject, @unchecked Sendable {
    public enum RenderingMode: Int, Sendable { case automatic, alwaysOriginal, alwaysTemplate }
    public enum _Content: Sendable {
        case nothing
        case picture(CGImage, scale: CGFloat)
        /// Another file of the catalog may suit where it is shown.
        case asset(String, Bundle, UITraitCollection?)
        /// One that SwiftUI draws, for a value if one is said, and how large it is as it is configured.
        case symbol(String, value: Double?, size: @Sendable (_Symbol) -> CGSize)
    }
    public let _content: _Content
    open private(set) var renderingMode = RenderingMode.automatic
    /// What was said of the picture as a symbol, and the color that it was given.
    public private(set) var _symbol = _Symbol(), _tint: UIColor?
    private var traits: UITraitCollection?
    /// What of it stays as it is at its edges when it is stretched, and what becomes of the rest.
    open private(set) var capInsets = UIEdgeInsets.zero, resizingMode = ResizingMode.tile
    public private(set) var _isResizable = false
    public enum ResizingMode: Int, Sendable { case tile, stretch }
    /// Of one that moves: its pictures, and the time that all of them take.
    open private(set) var images: [UIImage]?, duration: TimeInterval = 0

    public init(_content: _Content) { self._content = _content }
    private func with(_ change: (UIImage) -> Void) -> UIImage {
        let image = UIImage(_content: _content)
        (image.renderingMode, image._symbol, image._tint, image.traits, image.capInsets, image.resizingMode) = (renderingMode, _symbol, _tint, traits, capInsets, resizingMode)
        (image._isResizable, image.images, image.duration) = (_isResizable, images, duration)
        change(image)
        return image
    }
    public convenience override init() { self.init(_content: .nothing) }
    public convenience init(cgImage: CGImage) { self.init(_content: .picture(cgImage, scale: 1)) }
    /// The picture in a PNG, JPEG, GIF or WebP file.
    public required convenience init?(data: Data) { self.init(data: data, scale: 1) }
    public convenience init?(data: Data, scale: CGFloat) {
        guard let image = CGImage(_file: data) else { return nil }
        self.init(_content: .picture(image, scale: scale > 0 ? scale : 1))
    }
    /// `@2x` at the end of the name says that two pixels make a point.
    public convenience init?(contentsOfFile path: String) {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        let stem = path.split(separator: "/").last.map { $0.split(separator: ".").first ?? "" } ?? ""
        self.init(data: data, scale: stem.hasSuffix("@3x") ? 3 : stem.hasSuffix("@2x") ? 2 : 1)
    }
    /// Nil if neither a catalog nor a file of the app is called so.
    public convenience init?(named name: String) { self.init(named: name, in: nil, compatibleWith: nil) }
    public convenience init?(named name: String, in bundle: Bundle?, compatibleWith traitCollection: UITraitCollection?) {
        let catalog = _AssetCatalog.of(bundle)
        guard catalog.symbol(name) != nil || catalog.picture(name, .init(traitCollection ?? .current)) != nil else { return nil }
        self.init(_content: .asset(name, bundle ?? .main, traitCollection))
    }
    /// Empty if it is not there after all, which the log says.
    public convenience init(resource: ImageResource) {
        let catalog = _AssetCatalog.of(resource.bundle), isThere = catalog.symbol(resource.name) != nil || catalog.expectedPicture(resource.name, .init(.current)) != nil
        self.init(_content: isThere ? .asset(resource.name, resource.bundle, nil) : .nothing)
    }

    private var picture: _AssetCatalog.Picture? {
        switch _content {
        case .nothing, .symbol: nil
        case .picture(let image, let scale): _AssetCatalog.Picture(image: image, scale: scale, isTemplate: nil)
        case .asset(let name, let bundle, let traits): _AssetCatalog.of(bundle).picture(name, .init(traits ?? .current))
        }
    }
    private var ownSymbol: _AssetCatalog.Symbol? { if case .asset(let name, let bundle, _) = _content { _AssetCatalog.of(bundle).symbol(name) } else { nil } }
    /// Nil for a symbol, which is drawn anew in each size.
    open var cgImage: CGImage? { picture?.image }
    /// How many pixels make a point.
    open var scale: CGFloat { picture?.scale ?? 1 }
    /// In points.
    open var size: CGSize {
        if case .symbol(_, _, let size) = _content { return size(_symbol) }
        // As large as it is beside the text of a body, if nothing else was said.
        if let symbol = ownSymbol, let (drawing, factor) = symbol.drawing(weight: _symbol.fontWeight._step, scale: _symbol.scale == .small ? "S" : _symbol.scale == .large ? "L" : "M") {
            let unit = factor * _symbol.size / 100
            return CGSize(width: drawing.width * unit, height: (drawing.bottom - drawing.top) * unit)
        }
        guard let picture else { return .zero }
        return CGSize(width: CGFloat(picture.image.width) / picture.scale, height: CGFloat(picture.image.height) / picture.scale)
    }
    open var isSymbolImage: Bool { if case .symbol = _content { true } else { ownSymbol != nil } }
    open func withRenderingMode(_ renderingMode: RenderingMode) -> UIImage { with { $0.renderingMode = renderingMode } }
    /// All of what is drawn of it is drawn in that color.
    open func withTintColor(_ color: UIColor) -> UIImage { with { $0._tint = color } }
    /// The color counts where the picture is drawn in its own colors, and not in that of what is around.
    open func withTintColor(_ color: UIColor, renderingMode: UIImage.RenderingMode) -> UIImage { with { ($0._tint, $0.renderingMode) = (color, renderingMode) } }
    open func resizableImage(withCapInsets capInsets: UIEdgeInsets) -> UIImage { resizableImage(withCapInsets: capInsets, resizingMode: .tile) }
    open func resizableImage(withCapInsets capInsets: UIEdgeInsets, resizingMode: UIImage.ResizingMode) -> UIImage { with { ($0.capInsets, $0.resizingMode, $0._isResizable) = (capInsets, resizingMode, true) } }

    /// One that an image view shows as a film: each picture as long as the others.
    open class func animatedImage(with images: [UIImage], duration: TimeInterval) -> UIImage? {
        images.first.map { first in first.with { ($0.images, $0.duration) = (images, duration > 0 ? duration : Double(images.count) / 30) } }
    }

    // MARK: Configuration

    open var configuration: UIImage.Configuration? { symbolConfiguration ?? traits.map { Configuration(_Symbol(), $0) } }
    open var symbolConfiguration: UIImage.SymbolConfiguration? { isSymbolImage ? SymbolConfiguration(_symbol, traits) : nil }
    /// Another picture of a catalog may be the one for its traits, and a symbol is drawn as it says.
    open func withConfiguration(_ configuration: UIImage.Configuration) -> UIImage { configured(configuration.symbol, configuration.traitCollection) }
    open func applyingSymbolConfiguration(_ configuration: UIImage.SymbolConfiguration) -> UIImage? {
        isSymbolImage ? configured(_symbol.with(configuration.symbol), configuration.traitCollection ?? traits) : nil
    }
    private func configured(_ symbol: _Symbol, _ traits: UITraitCollection?) -> UIImage {
        var content = _content
        if case .asset(let name, let bundle, let before) = _content { content = .asset(name, bundle, traits ?? before) }
        let image = UIImage(_content: content)
        (image.renderingMode, image._tint, image.capInsets, image.resizingMode, image._isResizable) = (renderingMode, _tint, capInsets, resizingMode, _isResizable)
        (image._symbol, image.traits) = (symbol, traits)
        return image
    }
    public convenience init?(named name: String, in bundle: Bundle?, with configuration: UIImage.Configuration?) {
        self.init(named: name, in: bundle, compatibleWith: configuration?.traitCollection)
        if let configuration { (_symbol, traits) = (configuration.symbol, configuration.traitCollection) }
    }
    /// How a symbol is configured before anything is said of it by what shows it.
    public func _configure(_ configuration: UIImage.Configuration?) { if let configuration { (_symbol, traits) = (configuration.symbol, configuration.traitCollection) } }
}
