import CoreGraphics

/// How much a constraint matters: a required one holds, another as nearly as those above it let it.
public struct UILayoutPriority: Hashable, RawRepresentable, Sendable {
    public var rawValue: Float
    public init(_ rawValue: Float) { self.rawValue = rawValue }
    public init(rawValue: Float) { self.rawValue = rawValue }
    public static let required = UILayoutPriority(1000), defaultHigh = UILayoutPriority(750), defaultLow = UILayoutPriority(250), fittingSizeLevel = UILayoutPriority(50)
    public static let dragThatCanResizeScene = UILayoutPriority(510), sceneSizeStayPut = UILayoutPriority(500), dragThatCannotResizeScene = UILayoutPriority(490)
}

/// A rule for where a view or a guide is and how large: `first <relation> multiplier * second + constant`.
@preconcurrency @MainActor open class NSLayoutConstraint: NSObject {
    public enum Relation: Int, Sendable { case lessThanOrEqual = -1, equal, greaterThanOrEqual }
    public enum Attribute: Int, Sendable {
        case left = 1, right, top, bottom, leading, trailing, width, height, centerX, centerY, lastBaseline, firstBaseline
        case leftMargin, rightMargin, topMargin, bottomMargin, leadingMargin, trailingMargin, centerXWithinMargins, centerYWithinMargins
        case notAnAttribute = 0
        enum Kind { case across, down, length }
        var kind: Kind? {
            switch self {
            case .left, .right, .leading, .trailing, .centerX, .leftMargin, .rightMargin, .leadingMargin, .trailingMargin, .centerXWithinMargins: .across
            case .top, .bottom, .centerY, .lastBaseline, .firstBaseline, .topMargin, .bottomMargin, .centerYWithinMargins: .down
            case .width, .height: .length
            case .notAnAttribute: nil
            }
        }
        var isWithinMargins: Bool { rawValue >= Self.leftMargin.rawValue }
        /// Whether it is counted in the direction in which the language is read.
        var followsLanguage: Bool { switch self { case .leading, .trailing, .leadingMargin, .trailingMargin: true; default: false } }
    }
    public enum Axis: Int, Sendable { case horizontal, vertical }
    public struct FormatOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        private init(_ attribute: Attribute) { rawValue = 1 << UInt(attribute.rawValue) }
        public static let alignAllLeft = FormatOptions(.left), alignAllRight = FormatOptions(.right), alignAllTop = FormatOptions(.top), alignAllBottom = FormatOptions(.bottom)
        public static let alignAllLeading = FormatOptions(.leading), alignAllTrailing = FormatOptions(.trailing), alignAllCenterX = FormatOptions(.centerX), alignAllCenterY = FormatOptions(.centerY)
        public static let alignAllLastBaseline = FormatOptions(.lastBaseline), alignAllFirstBaseline = FormatOptions(.firstBaseline), alignmentMask = FormatOptions(rawValue: 0xFFFF)
        public static let directionLeadingToTrailing: FormatOptions = [], directionLeftToRight = FormatOptions(rawValue: 1 << 16), directionRightToLeft = FormatOptions(rawValue: 2 << 16)
        public static let directionMask = FormatOptions(rawValue: 3 << 16)
        public static let spacingEdgeToEdge: FormatOptions = [], spacingBaselineToBaseline = FormatOptions(rawValue: 1 << 19), spacingMask = FormatOptions(rawValue: 1 << 19)
        static let attributes: [(FormatOptions, Attribute)] = [
            (.alignAllLeft, .left), (.alignAllRight, .right), (.alignAllTop, .top), (.alignAllBottom, .bottom), (.alignAllLeading, .leading), (.alignAllTrailing, .trailing),
            (.alignAllCenterX, .centerX), (.alignAllCenterY, .centerY), (.alignAllLastBaseline, .lastBaseline), (.alignAllFirstBaseline, .firstBaseline),
        ]
    }

    let first: LayoutPlace, second: LayoutPlace?
    init(_ first: LayoutPlace, _ relation: Relation, _ second: LayoutPlace?, multiplier: CGFloat = 1, constant: CGFloat = 0) {
        (self.first, self.relation, self.second, self.multiplier, self.constant) = (first, relation, second, multiplier, constant)
    }
    public convenience init(item view1: Any, attribute attr1: Attribute, relatedBy relation: Relation, toItem view2: Any?, attribute attr2: Attribute, multiplier: CGFloat, constant c: CGFloat) {
        func place(_ item: Any, _ attribute: Attribute) -> LayoutPlace {
            guard let item = item as? any LayoutItemOfUIKit else { preconditionFailure("A constraint is for a view or a layout guide, and not for \(item)") }
            return LayoutPlace(item, attribute)
        }
        let second = view2.flatMap { attr2 == .notAnAttribute ? nil : place($0, attr2) }
        precondition(attr1.kind != nil && (attr1.kind == attr2.kind || second == nil && attr1.kind == .length), "A constraint cannot bring \(attr1) and \(attr2) together")
        self.init(place(view1, attr1), relation, second, multiplier: second == nil ? 1 : multiplier, constant: c)
    }

    open var firstItem: AnyObject? { first.item }
    open var secondItem: AnyObject? { second?.item }
    open var firstAttribute: Attribute { first.attribute }
    open var secondAttribute: Attribute { second?.attribute ?? .notAnAttribute }
    open var firstAnchor: NSLayoutAnchor<AnyObject> { NSLayoutAnchor(first) }
    open var secondAnchor: NSLayoutAnchor<AnyObject>? { second.map { NSLayoutAnchor($0) } }
    public let relation: Relation
    public let multiplier: CGFloat
    open var constant: CGFloat { didSet { if constant != oldValue { holder?._layoutRulesChanged() } } }
    open var priority = UILayoutPriority.required { didSet { if priority != oldValue { holder?._layoutRulesChanged() } } }
    open var identifier: String?

    /// The view that has it, which is around all that it is about.
    weak var holder: UIView? {
        didSet {
            guard holder != nil else { return }
            Self.count += 1
            number = Self.count
        }
    }
    /// The later it was made active the higher.
    private(set) var number = 0
    private static var count = 0
    open var isActive: Bool {
        get { holder != nil }
        set {
            guard newValue != isActive else { return }
            guard newValue else { return holder!.removeConstraint(self) }
            let views = places.compactMap { $0.item?._homeOfLayout }
            guard let one = views.first, let common = views.dropFirst().reduce(Optional(one), { common, view in common?._commonAncestor(with: view) }) else {
                preconditionFailure("A constraint can only be active between views that are in one view: \(self)")
            }
            common.addConstraint(self)
        }
    }
    var places: [LayoutPlace] { ([first] + [second].compactMap { $0 }).flatMap { [$0] + $0.others } }
    open class func activate(_ constraints: [NSLayoutConstraint]) { constraints.forEach { $0.isActive = true } }
    open class func deactivate(_ constraints: [NSLayoutConstraint]) { constraints.forEach { $0.isActive = false } }

    nonisolated open override var description: String {
        MainActor.assumeIsolated {
            func name(_ place: LayoutPlace) -> String { "\(place.item.map { "\(type(of: $0))" } ?? "nothing").\(place.attribute)" }
            let sign = switch relation { case .lessThanOrEqual: "<="; case .equal: "=="; case .greaterThanOrEqual: ">=" }
            let other = second.map { (multiplier == 1 ? "" : "\(multiplier) * ") + name($0) + (constant == 0 ? "" : " + \(constant)") } ?? "\(constant)"
            return "\(name(first)) \(sign) \(other)" + (priority == .required ? "" : " @\(priority.rawValue)") + (identifier.map { " '\($0)'" } ?? "")
        }
    }
}

/// What constraints can be about: a view, or a guide in one.
@MainActor protocol LayoutItemOfUIKit: AnyObject {
    /// The view that it is, or that it is in.
    var _homeOfLayout: UIView? { get }
}
/// A line of a view or a guide, or a length: its own, or that from one line to another.
struct LayoutPlace {
    private(set) weak var item: (any LayoutItemOfUIKit)?
    let attribute: NSLayoutConstraint.Attribute
    /// The line that the length goes to, where it goes from this one.
    private let end: [LayoutPlace]
    init(_ item: any LayoutItemOfUIKit, _ attribute: NSLayoutConstraint.Attribute) { (self.item, self.attribute, end) = (item, attribute, []) }
    init(from start: LayoutPlace, to end: LayoutPlace) { (item, attribute, self.end) = (start.item, start.attribute, [end]) }
    var others: [LayoutPlace] { end }
}
