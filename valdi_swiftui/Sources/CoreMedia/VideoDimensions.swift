/// The size of a video in pixels.
public struct CMVideoDimensions: Sendable {
    public var width, height: Int32
    public init() { (width, height) = (0, 0) }
    public init(width: Int32, height: Int32) { (self.width, self.height) = (width, height) }
}
