import CoreGraphics
import Foundation

/// What two areas make together, as Core Graphics has it.
extension Path {
    public func intersection(_ other: Path, eoFill: Bool = false) -> Path { Path(cgPath.intersection(other.cgPath, using: Self.rule(eoFill))) }
    public func union(_ other: Path, eoFill: Bool = false) -> Path { Path(cgPath.union(other.cgPath, using: Self.rule(eoFill))) }
    public func subtracting(_ other: Path, eoFill: Bool = false) -> Path { Path(cgPath.subtracting(other.cgPath, using: Self.rule(eoFill))) }
    public func symmetricDifference(_ other: Path, eoFill: Bool = false) -> Path { Path(cgPath.symmetricDifference(other.cgPath, using: Self.rule(eoFill))) }
    public func normalized(eoFill: Bool = true) -> Path { Path(cgPath.normalized(using: Self.rule(eoFill))) }

    public func lineIntersection(_ other: Path, eoFill: Bool = false) -> Path { Path(cgPath.lineIntersection(other.cgPath, using: Self.rule(eoFill))) }
    public func lineSubtraction(_ other: Path, eoFill: Bool = false) -> Path { Path(cgPath.lineSubtraction(other.cgPath, using: Self.rule(eoFill))) }

    private static func rule(_ eoFill: Bool) -> CGPathFillRule { eoFill ? .evenOdd : .winding }
}
