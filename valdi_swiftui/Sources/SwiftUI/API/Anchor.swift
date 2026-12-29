import Foundation

/// A place that one view tells of and another asks for.
@frozen public struct Anchor<Value> {
    let resolve: (CGRect) -> Value
    @frozen public struct Source {
        /// For where the view lies and where the one that asks does, both in the window.
        let make: (CGRect) -> (CGRect) -> Value
    }
}
extension Anchor: @unchecked Sendable where Value: Sendable {}
extension Anchor.Source: @unchecked Sendable where Value: Sendable {}
extension Anchor.Source where Value == CGRect {
    public static func rect(_ r: CGRect) -> Anchor<CGRect>.Source {
        .init { own in { asker in r.offsetBy(dx: own.minX - asker.minX, dy: own.minY - asker.minY) } }
    }
    public static var bounds: Anchor<CGRect>.Source { .init { own in { asker in own.offsetBy(dx: -asker.minX, dy: -asker.minY) } } }
}
