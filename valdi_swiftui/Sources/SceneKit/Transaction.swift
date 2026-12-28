import UIKit

public struct CAMediaTimingFunctionName: Hashable, Sendable {
    let points: SIMD4<Float>
    public static let linear = CAMediaTimingFunctionName(points: SIMD4(0, 0, 1, 1)), easeIn = CAMediaTimingFunctionName(points: SIMD4(0.42, 0, 1, 1))
    public static let easeOut = CAMediaTimingFunctionName(points: SIMD4(0, 0, 0.58, 1)), easeInEaseOut = CAMediaTimingFunctionName(points: SIMD4(0.42, 0, 0.58, 1))
}
/// A Bézier curve from (0, 0) to (1, 1).
public final class CAMediaTimingFunction: NSObject, @unchecked Sendable {
    private let points: SIMD4<Float>
    public init(name: CAMediaTimingFunctionName) { points = name.points }
    public init(controlPoints c1x: Float, _ c1y: Float, _ c2x: Float, _ c2y: Float) { points = SIMD4(c1x, c1y, c2x, c2y) }
    func value(at time: Float) -> Float {
        func curve(_ a: Float, _ b: Float, _ s: Float) -> Float { ((1 + 3 * a - 3 * b) * s + (3 * b - 6 * a)) * s * s + 3 * a * s }
        // The horizontal one only grows.
        var low: Float = 0, high: Float = 1
        for _ in 0..<20 {
            let middle = (low + high) / 2
            if curve(points.x, points.z, middle) < time { low = middle } else { high = middle }
        }
        return curve(points.y, points.w, (low + high) / 2)
    }
}

/// Changes of nodes between `begin` and `commit` take the time that is set there.
public class SCNTransaction: NSObject {
    struct Level {
        var duration: TimeInterval = 0, disablesActions = false, curve: CAMediaTimingFunction?
        /// Tells the changes of one transaction from those of the next.
        let number: Int
    }
    private nonisolated(unsafe) static var levels: [Level] = []
    private nonisolated(unsafe) static var count = 0
    private static let lock = NSLock()
    private static func edit<T>(_ body: (inout Level) -> T) -> T {
        lock.withLock {
            // What is set outside of any transaction is for that one change, which is over.
            guard !levels.isEmpty else { var none = Level(number: 0); return body(&none) }
            return body(&levels[levels.count - 1])
        }
    }
    static var current: Level { edit { $0 } }

    public class func begin() { lock.withLock { count += 1; levels.append(Level(number: count)) } }
    public class func commit() { lock.withLock { _ = levels.popLast() } }
    public class var animationDuration: TimeInterval { get { current.duration } set { edit { $0.duration = newValue } } }
    public class var disableActions: Bool { get { current.disablesActions } set { edit { $0.disablesActions = newValue } } }
    public class var animationTimingFunction: CAMediaTimingFunction? { get { current.curve } set { edit { $0.curve = newValue } } }
}

/// Something in a scene is not as it was drawn. Scenes may be built on any thread, and are drawn on the main one.
enum SceneChanges {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var number = 0, isTold = false
    static var latest: Int { lock.withLock { number } }
    static func note() {
        let isFirst = lock.withLock {
            defer { isTold = true }
            number += 1
            return !isTold
        }
        if isFirst { Task { @MainActor in
            lock.withLock { isTold = false }
            UIDisplay._request()
        } }
    }
    /// A number that nothing else in the program has.
    static func newID() -> UInt32 {
        lock.withLock {
            lastID += 1
            return lastID
        }
    }
    private nonisolated(unsafe) static var lastID: UInt32 = 0
    /// Seconds that only go forward.
    static var now: Double { ProcessInfo.processInfo.systemUptime }
}
