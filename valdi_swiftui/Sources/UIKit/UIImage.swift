import CoreGraphics

/// A picture and how it is meant: how many of its pixels make a point, and whether it is drawn in its colors or in that of the text around.
open class UIImage: NSObject, @unchecked Sendable {
    public enum RenderingMode: Int, Sendable { case automatic, alwaysOriginal, alwaysTemplate }
    public enum _Content: Sendable {
        case nothing
        case picture(CGImage, scale: CGFloat)
        /// Another file of the catalog may suit where it is shown.
        case asset(String, Bundle, UITraitCollection?)
        /// One that SwiftUI draws.
        case symbol(String, CGSize)
    }
    public let _content: _Content
    open private(set) var renderingMode = RenderingMode.automatic
    public init(_content: _Content) { self._content = _content }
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
        if case .symbol(_, let size) = _content { return size }
        // As large as it is beside the text of a body.
        if let (drawing, factor) = ownSymbol?.drawing() { return CGSize(width: drawing.width * factor * 0.17, height: (drawing.bottom - drawing.top) * factor * 0.17) }
        guard let picture else { return .zero }
        return CGSize(width: CGFloat(picture.image.width) / picture.scale, height: CGFloat(picture.image.height) / picture.scale)
    }
    open var isSymbolImage: Bool { if case .symbol = _content { true } else { ownSymbol != nil } }
    open func withRenderingMode(_ renderingMode: RenderingMode) -> UIImage {
        let image = UIImage(_content: _content)
        image.renderingMode = renderingMode
        return image
    }
}
