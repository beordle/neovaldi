@_exported import CoreGraphics

open class UIColor: NSObject, @unchecked Sendable {
    private let channels: [CGFloat]
    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { channels = [red, green, blue, alpha] }
    public convenience init(white: CGFloat, alpha: CGFloat) { self.init(red: white, green: white, blue: white, alpha: alpha) }
    public init(cgColor: CGColor) { channels = cgColor.components! }
    public var cgColor: CGColor { CGColor(red: channels[0], green: channels[1], blue: channels[2], alpha: channels[3]) }
    @discardableResult public func getRed(_ red: UnsafeMutablePointer<CGFloat>?, green: UnsafeMutablePointer<CGFloat>?,
                                          blue: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool {
        for (place, channel) in zip([red, green, blue, alpha], channels) { place?.pointee = channel }
        return true
    }
    public func withAlphaComponent(_ alpha: CGFloat) -> UIColor { UIColor(red: channels[0], green: channels[1], blue: channels[2], alpha: alpha) }

    public class var black: UIColor { UIColor(white: 0, alpha: 1) }
    public class var white: UIColor { UIColor(white: 1, alpha: 1) }
    public class var clear: UIColor { UIColor(white: 0, alpha: 0) }
    public class var systemRed: UIColor { UIColor(red: 1, green: 0.231, blue: 0.188, alpha: 1) }
    public class var systemGreen: UIColor { UIColor(red: 0.204, green: 0.78, blue: 0.349, alpha: 1) }
    public class var systemBlue: UIColor { UIColor(red: 0, green: 0.478, blue: 1, alpha: 1) }
    public class var systemOrange: UIColor { UIColor(red: 1, green: 0.584, blue: 0, alpha: 1) }
}
