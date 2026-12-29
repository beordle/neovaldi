import CoreGraphics

/// The system's font in a size and a weight.
open class UIFont: NSObject, @unchecked Sendable {
    public struct Weight: Hashable, Sendable, RawRepresentable {
        public var rawValue: CGFloat
        public init(rawValue: CGFloat) { self.rawValue = rawValue }
        public static let regular = Weight(rawValue: 0), medium = Weight(rawValue: 0.23), semibold = Weight(rawValue: 0.3)
        public static let bold = Weight(rawValue: 0.4), heavy = Weight(rawValue: 0.56)
        /// As the web counts them.
        var css: Int { [.medium: 500, .semibold: 600, .bold: 700, .heavy: 800][self] ?? 400 }
    }
    public let pointSize: CGFloat
    let weight: Weight
    init(size: CGFloat, weight: Weight) {
        pointSize = size
        self.weight = weight
    }
    public class func systemFont(ofSize fontSize: CGFloat, weight: Weight) -> UIFont { UIFont(size: fontSize, weight: weight) }
    public class func systemFont(ofSize fontSize: CGFloat) -> UIFont { systemFont(ofSize: fontSize, weight: .regular) }
}
extension NSAttributedString.Key {
    public static let font = NSAttributedString.Key("NSFont")
    public static let foregroundColor = NSAttributedString.Key("NSColor")
}
extension NSString {
    /// Draws into the picture that is being made.
    public func draw(at point: CGPoint, withAttributes attrs: [NSAttributedString.Key: Any]? = nil) {
        let font = attrs?[.font] as? UIFont ?? .systemFont(ofSize: 12), color = attrs?[.foregroundColor] as? UIColor ?? .black
        UIGraphicsImageRenderer.current.last?._drawText(String(describing: self), at: point, color.cgColor, size: font.pointSize, weight: font.weight.css)
    }
}

open class UIImage: NSObject, @unchecked Sendable {
    public let cgImage: CGImage?
    public init(cgImage: CGImage) { self.cgImage = cgImage }
    /// The picture in a JPEG or PNG file.
    public convenience init?(data: Data) {
        guard let image = CGImage(_file: data) else { return nil }
        self.init(cgImage: image)
    }
    /// In pixels: there is one to a point.
    public var size: CGSize { CGSize(width: cgImage?.width ?? 0, height: cgImage?.height ?? 0) }
}
public final class UIGraphicsImageRendererContext {
    public let cgContext: CGContext
    init(_ context: CGContext) { cgContext = context }
}
open class UIGraphicsRendererFormat: NSObject {}
open class UIGraphicsImageRendererFormat: UIGraphicsRendererFormat {
    /// Pixels to a point.
    open var scale: CGFloat = 1
    open var opaque = false
}
public final class UIGraphicsImageRenderer: NSObject {
    nonisolated(unsafe) static var current: [CGContext] = []
    private let size: CGSize
    public init(size: CGSize) { self.size = size }
    public init(size: CGSize, format: UIGraphicsImageRendererFormat) {
        precondition(format.scale == 1, "Pictures are made with one pixel to a point")
        self.size = size
    }
    public func image(actions: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let context = CGContext(_pictureOf: size)
        Self.current.append(context)
        defer { Self.current.removeLast() }
        actions(UIGraphicsImageRendererContext(context))
        return UIImage(cgImage: context.makeImage()!)
    }
}
