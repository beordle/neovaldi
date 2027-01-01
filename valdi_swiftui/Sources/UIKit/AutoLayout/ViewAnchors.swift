import CoreGraphics

extension UIView: LayoutItemOfUIKit {
    var _homeOfLayout: UIView? { self }
    public var leadingAnchor: NSLayoutXAxisAnchor { across(.leading) }
    public var trailingAnchor: NSLayoutXAxisAnchor { across(.trailing) }
    public var leftAnchor: NSLayoutXAxisAnchor { across(.left) }
    public var rightAnchor: NSLayoutXAxisAnchor { across(.right) }
    public var centerXAnchor: NSLayoutXAxisAnchor { across(.centerX) }
    public var topAnchor: NSLayoutYAxisAnchor { down(.top) }
    public var bottomAnchor: NSLayoutYAxisAnchor { down(.bottom) }
    public var centerYAnchor: NSLayoutYAxisAnchor { down(.centerY) }
    public var firstBaselineAnchor: NSLayoutYAxisAnchor { down(.firstBaseline) }
    public var lastBaselineAnchor: NSLayoutYAxisAnchor { down(.lastBaseline) }
    public var widthAnchor: NSLayoutDimension { length(.width) }
    public var heightAnchor: NSLayoutDimension { length(.height) }

    /// Constraints that this view has: they are about views in it, or itself.
    public var constraints: [NSLayoutConstraint] { _rules.constraints }
    public func addConstraint(_ constraint: NSLayoutConstraint) {
        guard constraint.holder !== self else { return }
        precondition(constraint.places.allSatisfy { $0.item?._homeOfLayout?.isDescendant(of: self) ?? true }, "A constraint can only be active between views that are in one view: \(constraint)")
        constraint.holder?.removeConstraint(constraint)
        constraint.holder = self
        _rules.constraints.append(constraint)
        _layoutRulesChanged()
    }
    public func addConstraints(_ constraints: [NSLayoutConstraint]) { constraints.forEach(addConstraint) }
    public func removeConstraint(_ constraint: NSLayoutConstraint) {
        guard constraint.holder === self else { return }
        constraint.holder = nil
        _rules.constraints.removeAll { $0 === constraint }
        _layoutRulesChanged()
    }
    public func removeConstraints(_ constraints: [NSLayoutConstraint]) { constraints.forEach(removeConstraint) }
    /// Those of the views around that are about this one or what is in it.
    func _leaveConstraints() {
        var above = superview
        while let view = above {
            view.removeConstraints(view.constraints.filter { $0.places.contains { $0.item?._homeOfLayout?.isDescendant(of: self) ?? true } })
            above = view.superview
        }
    }
    func _commonAncestor(with other: UIView) -> UIView? {
        var view = Optional(self)
        while let here = view, !other.isDescendant(of: here) { view = here.superview }
        return view
    }

    // MARK: Guides

    public var layoutGuides: [UILayoutGuide] { _rules.guides }
    public func addLayoutGuide(_ layoutGuide: UILayoutGuide) {
        guard layoutGuide.owner !== self else { return }
        layoutGuide.owner?.removeLayoutGuide(layoutGuide)
        layoutGuide.owner = self
        _rules.guides.append(layoutGuide)
        _layoutRulesChanged()
    }
    public func removeLayoutGuide(_ layoutGuide: UILayoutGuide) {
        guard _rules.guides.contains(where: { $0 === layoutGuide }) else { return }
        var view = Optional(self)
        while let here = view {
            here.removeConstraints(here.constraints.filter { $0.places.contains { $0.item === layoutGuide } })
            view = here.superview
        }
        layoutGuide.owner = nil
        _rules.guides.removeAll { $0 === layoutGuide }
        _layoutRulesChanged()
    }
    var _allLayoutGuides: [UILayoutGuide] { _rules.guides + _rules.systemGuides }
    private func guide(_ role: UILayoutGuide.Role, _ name: String) -> UILayoutGuide {
        if let guide = _rules.systemGuides.first(where: { $0.role == role }) { return guide }
        let guide = UILayoutGuide()
        (guide.role, guide.owner, guide.identifier) = (role, self, name)
        _rules.systemGuides.append(guide)
        _layoutRulesChanged()
        return guide
    }
    public var layoutMarginsGuide: UILayoutGuide { guide(.margins, "UIViewLayoutMarginsGuide") }
    public var safeAreaLayoutGuide: UILayoutGuide { guide(.safeArea, "UIViewSafeAreaLayoutGuide") }
    public var readableContentGuide: UILayoutGuide { guide(.readable, "UIViewReadableContentGuide") }
    /// As wide as a line of a body's text may be to be read well.
    static let _readableWidth: CGFloat = 672

    // MARK: Fitting

    /// The size that the constraints in the view give it. Nothing where they say nothing.
    public func systemLayoutSizeFitting(_ targetSize: CGSize) -> CGSize {
        systemLayoutSizeFitting(targetSize, withHorizontalFittingPriority: .fittingSizeLevel, verticalFittingPriority: .fittingSizeLevel)
    }
    /// What the system does before it asks the rules: a text that has several lines is as high as its width makes it.
    func _solve(_ make: () -> LayoutSystem) -> LayoutSystem {
        let writing = _allIn.filter(\._wrapsWriting)
        writing.forEach { $0._widthOfLines = nil }
        var system = make()
        system.solve()
        for _ in 0..<3 {
            let changed = writing.filter { view in
                let before = view.intrinsicContentSize
                let width = view.frame(forAlignmentRect: CGRect(origin: .zero, size: CGSize(width: system.width(of: view), height: 0))).width
                view._widthOfLines = width
                return view.intrinsicContentSize != before
            }
            guard !changed.isEmpty else { break }
            system = make()
            system.solve()
        }
        return system
    }
    private var _allIn: [UIView] { [self] + subviews.flatMap(\._allIn) }

    // MARK: Asking

    var _top: UIView {
        var top = self
        while let above = top.superview { top = above }
        return top
    }
    func _isAmbiguous(_ places: [LayoutPlace]) -> Bool {
        let top = _top
        return top._solve { LayoutSystem(top) }.isAmbiguous(places)
    }
    func _constraints(affecting places: [LayoutPlace]) -> [NSLayoutConstraint] { LayoutSystem(_top).constraints(affecting: places) }
    private func sides(_ axis: NSLayoutConstraint.Axis) -> [LayoutPlace] {
        (axis == .horizontal ? [.left, .width] : [.top, .height] as [NSLayoutConstraint.Attribute]).map { LayoutPlace(self, $0) }
    }
    public func constraintsAffectingLayout(for axis: NSLayoutConstraint.Axis) -> [NSLayoutConstraint] { _constraints(affecting: sides(axis)) }
    public var hasAmbiguousLayout: Bool { superview != nil && _isAmbiguous(sides(.horizontal) + sides(.vertical)) }

    // MARK: Places

    public func isDescendant(of view: UIView) -> Bool {
        var here = Optional(self)
        while let there = here {
            if there === view { return true }
            here = there.superview
        }
        return false
    }
}
/// What rules a view has. Few have any.
struct LayoutRules {
    var constraints: [NSLayoutConstraint] = [], guides: [UILayoutGuide] = [], systemGuides: [UILayoutGuide] = []
}
