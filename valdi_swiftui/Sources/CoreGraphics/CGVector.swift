import Foundation

/// How far something goes, or how fast.
public struct CGVector: Equatable, Hashable, Codable, Sendable {
    public var dx, dy: CGFloat
    public static let zero = CGVector()
    public init() { (dx, dy) = (0, 0) }
    public init(dx: CGFloat, dy: CGFloat) { (self.dx, self.dy) = (dx, dy) }
    public init(dx: Double, dy: Double) { (self.dx, self.dy) = (CGFloat(dx), CGFloat(dy)) }
    public init(dx: Int, dy: Int) { (self.dx, self.dy) = (CGFloat(dx), CGFloat(dy)) }
}
