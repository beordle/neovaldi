import CoreGraphics

/// A line of a view or a guide, or a length, that constraints are made with.
@preconcurrency @MainActor open class NSLayoutAnchor<AnchorType: AnyObject>: NSObject {
    let place: LayoutPlace
    init(_ place: LayoutPlace) { self.place = place }
    open var item: AnyObject? { place.item }
    open var name: String { "\(place.item.map { "\(type(of: $0))" } ?? "").\(place.attribute)" }
    open var hasAmbiguousLayout: Bool { place.item?._homeOfLayout?._isAmbiguous([place]) ?? false }
    open var constraintsAffectingLayout: [NSLayoutConstraint] { place.item?._homeOfLayout?._constraints(affecting: [place]) ?? [] }

    open func constraint(equalTo anchor: NSLayoutAnchor<AnchorType>) -> NSLayoutConstraint { NSLayoutConstraint(place, .equal, anchor.place) }
    open func constraint(equalTo anchor: NSLayoutAnchor<AnchorType>, constant c: CGFloat) -> NSLayoutConstraint { NSLayoutConstraint(place, .equal, anchor.place, constant: c) }
    open func constraint(greaterThanOrEqualTo anchor: NSLayoutAnchor<AnchorType>) -> NSLayoutConstraint { NSLayoutConstraint(place, .greaterThanOrEqual, anchor.place) }
    open func constraint(greaterThanOrEqualTo anchor: NSLayoutAnchor<AnchorType>, constant c: CGFloat) -> NSLayoutConstraint {
        NSLayoutConstraint(place, .greaterThanOrEqual, anchor.place, constant: c)
    }
    open func constraint(lessThanOrEqualTo anchor: NSLayoutAnchor<AnchorType>) -> NSLayoutConstraint { NSLayoutConstraint(place, .lessThanOrEqual, anchor.place) }
    open func constraint(lessThanOrEqualTo anchor: NSLayoutAnchor<AnchorType>, constant c: CGFloat) -> NSLayoutConstraint {
        NSLayoutConstraint(place, .lessThanOrEqual, anchor.place, constant: c)
    }
    /// What the system leaves between two things, as many times as said.
    fileprivate func spaced(_ relation: NSLayoutConstraint.Relation, _ anchor: NSLayoutAnchor<AnchorType>, _ multiplier: CGFloat) -> NSLayoutConstraint {
        NSLayoutConstraint(place, relation, anchor.place, constant: multiplier * _systemSpacing(anchor.place, place))
    }
}
/// The room between two views. From one line of writing to the next it is that of the font.
@MainActor func _systemSpacing(_ first: LayoutPlace, _ second: LayoutPlace) -> CGFloat {
    let lines: [NSLayoutConstraint.Attribute] = [.firstBaseline, .lastBaseline]
    guard lines.contains(first.attribute), lines.contains(second.attribute) else { return 8 }
    return max(8, max((first.item as? UIView)?._lineHeight ?? 0, (second.item as? UIView)?._lineHeight ?? 0))
}

open class NSLayoutXAxisAnchor: NSLayoutAnchor<NSLayoutXAxisAnchor> {
    open func anchorWithOffset(to otherAnchor: NSLayoutXAxisAnchor) -> NSLayoutDimension { NSLayoutDimension(LayoutPlace(from: place, to: otherAnchor.place)) }
    open func constraint(equalToSystemSpacingAfter anchor: NSLayoutXAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint { spaced(.equal, anchor, multiplier) }
    open func constraint(greaterThanOrEqualToSystemSpacingAfter anchor: NSLayoutXAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint { spaced(.greaterThanOrEqual, anchor, multiplier) }
    open func constraint(lessThanOrEqualToSystemSpacingAfter anchor: NSLayoutXAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint { spaced(.lessThanOrEqual, anchor, multiplier) }
}
open class NSLayoutYAxisAnchor: NSLayoutAnchor<NSLayoutYAxisAnchor> {
    open func anchorWithOffset(to otherAnchor: NSLayoutYAxisAnchor) -> NSLayoutDimension { NSLayoutDimension(LayoutPlace(from: place, to: otherAnchor.place)) }
    open func constraint(equalToSystemSpacingBelow anchor: NSLayoutYAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint { spaced(.equal, anchor, multiplier) }
    open func constraint(greaterThanOrEqualToSystemSpacingBelow anchor: NSLayoutYAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint { spaced(.greaterThanOrEqual, anchor, multiplier) }
    open func constraint(lessThanOrEqualToSystemSpacingBelow anchor: NSLayoutYAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint { spaced(.lessThanOrEqual, anchor, multiplier) }
}
open class NSLayoutDimension: NSLayoutAnchor<NSLayoutDimension> {
    open func constraint(equalToConstant c: CGFloat) -> NSLayoutConstraint { NSLayoutConstraint(place, .equal, nil, constant: c) }
    open func constraint(greaterThanOrEqualToConstant c: CGFloat) -> NSLayoutConstraint { NSLayoutConstraint(place, .greaterThanOrEqual, nil, constant: c) }
    open func constraint(lessThanOrEqualToConstant c: CGFloat) -> NSLayoutConstraint { NSLayoutConstraint(place, .lessThanOrEqual, nil, constant: c) }
    open func constraint(equalTo anchor: NSLayoutDimension, multiplier m: CGFloat) -> NSLayoutConstraint { NSLayoutConstraint(place, .equal, anchor.place, multiplier: m) }
    open func constraint(equalTo anchor: NSLayoutDimension, multiplier m: CGFloat, constant c: CGFloat) -> NSLayoutConstraint {
        NSLayoutConstraint(place, .equal, anchor.place, multiplier: m, constant: c)
    }
    open func constraint(greaterThanOrEqualTo anchor: NSLayoutDimension, multiplier m: CGFloat) -> NSLayoutConstraint { NSLayoutConstraint(place, .greaterThanOrEqual, anchor.place, multiplier: m) }
    open func constraint(greaterThanOrEqualTo anchor: NSLayoutDimension, multiplier m: CGFloat, constant c: CGFloat) -> NSLayoutConstraint {
        NSLayoutConstraint(place, .greaterThanOrEqual, anchor.place, multiplier: m, constant: c)
    }
    open func constraint(lessThanOrEqualTo anchor: NSLayoutDimension, multiplier m: CGFloat) -> NSLayoutConstraint { NSLayoutConstraint(place, .lessThanOrEqual, anchor.place, multiplier: m) }
    open func constraint(lessThanOrEqualTo anchor: NSLayoutDimension, multiplier m: CGFloat, constant c: CGFloat) -> NSLayoutConstraint {
        NSLayoutConstraint(place, .lessThanOrEqual, anchor.place, multiplier: m, constant: c)
    }
}

/// The lines and lengths of a view and of a guide, which are the same.
extension LayoutItemOfUIKit {
    func across(_ attribute: NSLayoutConstraint.Attribute) -> NSLayoutXAxisAnchor { NSLayoutXAxisAnchor(LayoutPlace(self, attribute)) }
    func down(_ attribute: NSLayoutConstraint.Attribute) -> NSLayoutYAxisAnchor { NSLayoutYAxisAnchor(LayoutPlace(self, attribute)) }
    func length(_ attribute: NSLayoutConstraint.Attribute) -> NSLayoutDimension { NSLayoutDimension(LayoutPlace(self, attribute)) }
}

/// A rectangle that takes part in the layout of a view and shows nothing.
@preconcurrency @MainActor open class UILayoutGuide: NSObject, LayoutItemOfUIKit {
    nonisolated public override init() {}
    /// What of its view a guide of the system is.
    enum Role { case own, margins, safeArea, readable }
    var role = Role.own
    var _homeOfLayout: UIView? { owner }
    /// Set by the view that it is added to.
    weak var owner: UIView?
    open var owningView: UIView? {
        get { owner }
        set {
            guard newValue !== owner else { return }
            owner?.removeLayoutGuide(self)
            newValue?.addLayoutGuide(self)
        }
    }
    open var identifier = ""
    /// In its view, once that was laid out.
    open internal(set) var layoutFrame = CGRect.zero
    open var leadingAnchor: NSLayoutXAxisAnchor { across(.leading) }
    open var trailingAnchor: NSLayoutXAxisAnchor { across(.trailing) }
    open var leftAnchor: NSLayoutXAxisAnchor { across(.left) }
    open var rightAnchor: NSLayoutXAxisAnchor { across(.right) }
    open var centerXAnchor: NSLayoutXAxisAnchor { across(.centerX) }
    open var topAnchor: NSLayoutYAxisAnchor { down(.top) }
    open var bottomAnchor: NSLayoutYAxisAnchor { down(.bottom) }
    open var centerYAnchor: NSLayoutYAxisAnchor { down(.centerY) }
    open var widthAnchor: NSLayoutDimension { length(.width) }
    open var heightAnchor: NSLayoutDimension { length(.height) }
    private func sides(_ axis: NSLayoutConstraint.Axis) -> [LayoutPlace] {
        (axis == .horizontal ? [.left, .width] : [.top, .height] as [NSLayoutConstraint.Attribute]).map { LayoutPlace(self, $0) }
    }
    open func constraintsAffectingLayout(for axis: NSLayoutConstraint.Axis) -> [NSLayoutConstraint] { owner?._constraints(affecting: sides(axis)) ?? [] }
    open var hasAmbiguousLayout: Bool { owner?._isAmbiguous(sides(.horizontal) + sides(.vertical)) ?? false }
}
