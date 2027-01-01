import CoreGraphics

/// Lays views out one after the other, by constraints of its own: so they go together with those that the views and the stack have.
@preconcurrency @MainActor open class UIStackView: UIView {
    /// How it shares out the room along its axis.
    public enum Distribution: Int, Sendable { case fill, fillEqually, fillProportionally, equalSpacing, equalCentering }
    /// Where they lie across it.
    public enum Alignment: Int, Sendable {
        case fill, leading, firstBaseline, center, trailing, lastBaseline
        public static var top: Alignment { .leading }
        public static var bottom: Alignment { .trailing }
    }
    public static let spacingUseDefault = CGFloat.greatestFiniteMagnitude, spacingUseSystem = CGFloat.leastNormalMagnitude

    public override init(frame: CGRect) { super.init(frame: frame) }
    public convenience init(arrangedSubviews views: [UIView]) {
        self.init(frame: .zero)
        views.forEach(addArrangedSubview)
    }

    open var axis = NSLayoutConstraint.Axis.horizontal { didSet { if axis != oldValue { arrange() } } }
    open var distribution = Distribution.fill { didSet { if distribution != oldValue { arrange() } } }
    open var alignment = Alignment.fill { didSet { if alignment != oldValue { arrange() } } }
    open var spacing: CGFloat = 0 { didSet { if spacing != oldValue { arrange() } } }
    /// Whether the spacing of a vertical stack is from the last baseline of a view to the first of the next.
    open var isBaselineRelativeArrangement = false { didSet { if isBaselineRelativeArrangement != oldValue { arrange() } } }
    open var isLayoutMarginsRelativeArrangement = false { didSet { if isLayoutMarginsRelativeArrangement != oldValue { arrange() } } }
    private var spacings: [ObjectIdentifier: CGFloat] = [:]
    private func arrange() {
        _layoutRulesChanged()
        setNeedsLayout()
    }

    // MARK: The views

    open private(set) var arrangedSubviews: [UIView] = []
    open func addArrangedSubview(_ view: UIView) { insertArrangedSubview(view, at: arrangedSubviews.count - (arrangedSubviews.contains { $0 === view } ? 1 : 0)) }
    open func insertArrangedSubview(_ view: UIView, at stackIndex: Int) {
        arrangedSubviews.removeAll { $0 === view }
        arrangedSubviews.insert(view, at: min(max(stackIndex, 0), arrangedSubviews.count))
        view.translatesAutoresizingMaskIntoConstraints = false
        // What is in it stays in front of and behind the others as it is.
        if view.superview !== self { addSubview(view) }
        arrange()
    }
    /// It is no longer laid out, and still in the stack.
    open func removeArrangedSubview(_ view: UIView) {
        arrangedSubviews.removeAll { $0 === view }
        spacings[ObjectIdentifier(view)] = nil
        arrange()
    }
    open override func willRemoveSubview(_ subview: UIView) {
        super.willRemoveSubview(subview)
        if arrangedSubviews.contains(where: { $0 === subview }) { removeArrangedSubview(subview) }
    }
    open func setCustomSpacing(_ spacing: CGFloat, after arrangedSubview: UIView) {
        guard arrangedSubviews.contains(where: { $0 === arrangedSubview }) else { return }
        spacings[ObjectIdentifier(arrangedSubview)] = spacing == Self.spacingUseDefault ? nil : spacing
        arrange()
    }
    open func customSpacing(after arrangedSubview: UIView) -> CGFloat { spacings[ObjectIdentifier(arrangedSubview)] ?? Self.spacingUseDefault }

    // MARK: Layout

    override var _hasLayoutRules: Bool { !arrangedSubviews.isEmpty }
    /// That of what is first and last in it, or of the tallest if they stand side by side.
    open override var forFirstBaselineLayout: UIView { baselineView(isFirst: true).map { ($0 as? UIStackView)?.forFirstBaselineLayout ?? $0 } ?? self }
    open override var forLastBaselineLayout: UIView { baselineView(isFirst: false).map { ($0 as? UIStackView)?.forLastBaselineLayout ?? $0 } ?? self }
    private func baselineView(isFirst: Bool) -> UIView? {
        let shown = arrangedSubviews.filter { !$0.isHidden }
        guard axis == .horizontal else { return isFirst ? shown.first : shown.last }
        // Of those that are as high as each other, as before the first layout or where the stack has them all fill it, the one with the most in it.
        func isLower(_ one: UIView, _ other: UIView) -> Bool {
            one.frame.height == other.frame.height ? one._ownHeight < other._ownHeight : one.frame.height < other.frame.height
        }
        return shown.dropFirst().reduce(shown.first) { isLower($0!, $1) ? $1 : $0 }
    }

    override var _ownHeight: CGFloat {
        let shown = arrangedSubviews.filter { !$0.isHidden }.map(\._ownHeight)
        return axis == .horizontal ? shown.max() ?? 0 : shown.reduce(0, +)
    }

    override func _addLayoutRules(to system: LayoutSystem) {
        let isAcross = axis == .horizontal, hasMargins = isLayoutMarginsRelativeArrangement
        typealias Line = NSLayoutConstraint.Attribute
        let lines: (start: Line, end: Line, length: Line) = isAcross ? (.leading, .trailing, .width) : (.top, .bottom, .height)
        let sides: (start: Line, end: Line, middle: Line, length: Line) = isAcross ? (.top, .bottom, .centerY, .height) : (.leading, .trailing, .centerX, .width)
        /// Counted from the start of the stack, which is on the right where the language is read from there.
        let isMirrored = _isRightToLeft
        func at(_ view: UIView, _ line: Line) -> LinearExpression {
            let place = system.line(view, line)!
            guard [.leading, .trailing, .leadingMargin, .trailingMargin, .centerX, .centerXWithinMargins].contains(line), isMirrored else { return place }
            // The start of a view is where this stack starts, whatever the view says of itself.
            let own: Line = switch line { case .leading: .right; case .trailing: .left; case .leadingMargin: .rightMargin; case .trailingMargin: .leftMargin; default: line }
            return system.line(view, own)! * -1
        }
        func start(_ line: Line) -> Line { hasMargins ? (line == .leading ? .leadingMargin : .topMargin) : line }
        func end(_ line: Line) -> Line { hasMargins ? (line == .trailing ? .trailingMargin : .bottomMargin) : line }
        let shown = arrangedSubviews.filter { !$0.isHidden }
        for view in arrangedSubviews where view.isHidden { system.add(at(view, lines.length), .equal, LayoutSystem.nearlyRequired) }
        guard let first = shown.first, let last = shown.last else { return }

        // Along it.
        system.add(at(first, lines.start) - at(self, start(lines.start)), .equal)
        system.add(at(self, end(lines.end)) - at(last, lines.end), .equal)
        /// From the end of one to the start of the next.
        var gaps: [LinearExpression] = [], middles: [LinearExpression] = []
        for (one, next) in zip(shown, shown.dropFirst()) {
            let goesByBaselines = isBaselineRelativeArrangement && !isAcross
            let from = goesByBaselines ? at(one, .lastBaseline) : at(one, lines.end), to = goesByBaselines ? at(next, .firstBaseline) : at(next, lines.start)
            var room = customSpacing(after: one)
            if room == Self.spacingUseDefault { room = spacing }
            if room == Self.spacingUseSystem { room = goesByBaselines ? _systemSpacing(LayoutPlace(one, .lastBaseline), LayoutPlace(next, .firstBaseline)) : 8 }
            let gap = to - from - Double(room)
            gaps.append(to - from)
            let middle: Line = isAcross ? .centerX : .centerY
            middles.append(at(next, middle) - at(one, middle))
            // It is the least that there is between them where the rest of the room goes there.
            system.add(gap, distribution == .equalSpacing || distribution == .equalCentering ? .atLeast : .equal)
        }
        switch distribution {
        case .fill: break
        case .fillEqually: for view in shown.dropFirst() { system.add(at(view, lines.length) - at(first, lines.length), .equal) }
        case .fillProportionally:
            let sized = shown.map { (view: $0, length: Double(isAcross ? $0.intrinsicContentSize.width : $0.intrinsicContentSize.height)) }.filter { $0.length > 0 }
            for (view, length) in sized.dropFirst() { system.add(at(view, lines.length) * sized[0].length - at(sized[0].view, lines.length) * length, .equal, LayoutSystem.nearlyRequired) }
        case .equalSpacing: for gap in gaps.dropFirst() { system.add(gap - gaps[0], .equal) }
        // The views keep their size at the expense of it.
        case .equalCentering: for middle in middles.dropFirst() { system.add(middle - middles[0], .equal, 149) }
        }
        // Where all else leaves it open, it is a later one that is the larger.
        for (index, view) in shown.enumerated() { system.add(at(view, lines.length), .equal, 2, weight: 1 + Double(shown.count - index) / Double(shown.count)) }

        // Across it.
        for view in shown {
            let (low, high) = (at(view, sides.start) - at(self, start(sides.start)), at(self, end(sides.end)) - at(view, sides.end))
            switch alignment {
            case .fill:
                system.add(low, .equal)
                system.add(high, .equal)
            case .leading:
                system.add(low, .equal)
                system.add(high, .atLeast)
            case .trailing:
                system.add(low, .atLeast)
                system.add(high, .equal)
            case .center, .firstBaseline, .lastBaseline:
                system.add(low, .atLeast)
                system.add(high, .atLeast)
                if alignment == .center { system.add(low - high, .equal) }
                // Only what stands side by side has baselines in common.
                else if isAcross, view !== first {
                    let line: Line = alignment == .firstBaseline ? .firstBaseline : .lastBaseline
                    system.add(at(view, line) - at(first, line), .equal)
                }
            }
        }
        // It is no larger than what is in it asks for, unless something else has it so.
        if alignment != .fill { system.add(at(self, sides.length), .equal, 1) }
        if [.firstBaseline, .lastBaseline].contains(alignment) { system.add(at(first, sides.start) - at(self, start(sides.start)), .equal, 1.5) }
        if distribution == .equalSpacing || distribution == .equalCentering { system.add(at(self, lines.length), .equal, 1) }
    }
}
