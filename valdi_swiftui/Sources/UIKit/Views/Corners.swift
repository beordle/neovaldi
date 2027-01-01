import CoreGraphics

public struct UIRectCorner: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let topLeft = UIRectCorner(rawValue: 1), topRight = UIRectCorner(rawValue: 2), bottomLeft = UIRectCorner(rawValue: 4), bottomRight = UIRectCorner(rawValue: 8)
    public static let allCorners = UIRectCorner(rawValue: .max)
}

/// How round one corner is.
public struct UICornerRadius: Hashable, Sendable, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    enum Kind: Hashable, Sendable { case fixed(Double), concentric(minimum: CGFloat?) }
    let kind: Kind
    init(_ kind: Kind) { self.kind = kind }
    public static func fixed(_ radius: Double) -> UICornerRadius { UICornerRadius(.fixed(radius)) }
    /// About the same middle as that corner of the nearest view around it that is round, but not less than the minimum.
    public static func containerConcentric(minimum: CGFloat? = nil) -> UICornerRadius { UICornerRadius(.concentric(minimum: minimum)) }
    public init(floatLiteral value: Double) { self = .fixed(value) }
    public init(integerLiteral value: Int) { self = .fixed(Double(value)) }
}

/// How round the four corners of a view are, and whether some of them are to be alike.
public struct UICornerConfiguration: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case none, capsule(Double?)
        /// From the top left on, clockwise. Those of one group are as round as the roundest of them.
        case corners([UICornerRadius?], groups: [[Int]])
    }
    let kind: Kind
    init(_ kind: Kind) { self.kind = kind }
    /// Nothing said: the layer decides.
    public static let _none = UICornerConfiguration(.none)

    public static func corners(radius: UICornerRadius) -> UICornerConfiguration { UICornerConfiguration(.corners([radius, radius, radius, radius], groups: [])) }
    public static func corners(topLeftRadius: UICornerRadius?, topRightRadius: UICornerRadius?, bottomLeftRadius: UICornerRadius?, bottomRightRadius: UICornerRadius?) -> UICornerConfiguration {
        UICornerConfiguration(.corners([topLeftRadius, topRightRadius, bottomRightRadius, bottomLeftRadius], groups: []))
    }
    public static func uniformCorners(radius: UICornerRadius) -> UICornerConfiguration { UICornerConfiguration(.corners([radius, radius, radius, radius], groups: [[0, 1, 2, 3]])) }
    public static func uniformEdges(leftRadius: UICornerRadius, rightRadius: UICornerRadius) -> UICornerConfiguration {
        UICornerConfiguration(.corners([leftRadius, rightRadius, rightRadius, leftRadius], groups: [[0, 3], [1, 2]]))
    }
    public static func uniformEdges(topRadius: UICornerRadius, bottomRadius: UICornerRadius) -> UICornerConfiguration {
        UICornerConfiguration(.corners([topRadius, topRadius, bottomRadius, bottomRadius], groups: [[0, 1], [2, 3]]))
    }
    public static func uniformTopRadius(_ topRadius: UICornerRadius, bottomLeftRadius: UICornerRadius? = nil, bottomRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        UICornerConfiguration(.corners([topRadius, topRadius, bottomRightRadius, bottomLeftRadius], groups: [[0, 1]]))
    }
    public static func uniformBottomRadius(_ bottomRadius: UICornerRadius, topLeftRadius: UICornerRadius? = nil, topRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        UICornerConfiguration(.corners([topLeftRadius, topRightRadius, bottomRadius, bottomRadius], groups: [[2, 3]]))
    }
    public static func uniformLeftRadius(_ leftRadius: UICornerRadius, topRightRadius: UICornerRadius? = nil, bottomRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        UICornerConfiguration(.corners([leftRadius, topRightRadius, bottomRightRadius, leftRadius], groups: [[0, 3]]))
    }
    public static func uniformRightRadius(_ rightRadius: UICornerRadius, topLeftRadius: UICornerRadius? = nil, bottomLeftRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        UICornerConfiguration(.corners([topLeftRadius, rightRadius, rightRadius, bottomLeftRadius], groups: [[1, 2]]))
    }
    /// The short sides are half circles, unless those would be larger than the maximum.
    public static func capsule(maximumRadius: Double? = nil) -> UICornerConfiguration { UICornerConfiguration(.capsule(maximumRadius)) }

    /// The radii in a view of that size. `around` is that of the view around for a corner there.
    func radii(in size: CGSize, around: (Int) -> CGFloat) -> [CGFloat] {
        let most = min(size.width, size.height) / 2
        switch kind {
        case .none: return [0, 0, 0, 0]
        case .capsule(let maximum): return Array(repeating: min(most, maximum.map { CGFloat($0) } ?? most), count: 4)
        case .corners(let corners, let groups):
            var radii = corners.enumerated().map { index, corner -> CGFloat in
                switch corner?.kind {
                case nil: 0
                case .fixed(let radius)?: max(CGFloat(radius), 0)
                case .concentric(let minimum)?: max(around(index), minimum ?? 0)
                }
            }
            for group in groups {
                let radius = group.map { radii[$0] }.max() ?? 0
                for index in group { radii[index] = radius }
            }
            // Those of one side share it.
            let (width, height) = (size.width, size.height)
            let share = zip([(0, 1), (1, 2), (2, 3), (3, 0)], [width, height, width, height]).map { pair, length in
                let sum = radii[pair.0] + radii[pair.1]
                return sum > length ? length / sum : 1
            }.min()!
            return radii.map { $0 * share }
        }
    }
}
