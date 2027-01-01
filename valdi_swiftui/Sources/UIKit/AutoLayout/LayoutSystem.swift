import CoreGraphics

/// What was asked of views that goes by where they are: how far the safe area and the margins of the view around reach into them, and which of several is the
/// tallest. Once they are put somewhere else it may be another answer, and the rules that were made with it are old.
@MainActor struct LayoutReadings {
    private enum Reading: Equatable { case safeArea(UIEdgeInsets), margins(UIEdgeInsets), firstBaseline(ObjectIdentifier), lastBaseline(ObjectIdentifier) }
    private struct Asked { weak var view: UIView?; let reading: Reading }
    private var all: [Asked] = []
    mutating func safeArea(of view: UIView) -> UIEdgeInsets {
        let insets = view.safeAreaInsets
        all.append(Asked(view: view, reading: .safeArea(insets)))
        return insets
    }
    mutating func margins(of view: UIView) -> UIEdgeInsets {
        let insets = view.layoutMargins
        all.append(Asked(view: view, reading: .margins(insets)))
        return insets
    }
    mutating func baselineView(of view: UIView, isFirst: Bool) -> UIView {
        let next = isFirst ? view.forFirstBaselineLayout : view.forLastBaselineLayout
        if next !== view { all.append(Asked(view: view, reading: isFirst ? .firstBaseline(ObjectIdentifier(next)) : .lastBaseline(ObjectIdentifier(next)))) }
        return next
    }
    /// Whether the views would answer the same now.
    var hold: Bool {
        all.allSatisfy { asked in
            guard let view = asked.view else { return true }
            return switch asked.reading {
            case .safeArea(let insets): view.safeAreaInsets == insets
            case .margins(let insets): view.layoutMargins == insets
            case .firstBaseline(let next): ObjectIdentifier(view.forFirstBaselineLayout) == next
            case .lastBaseline(let next): ObjectIdentifier(view.forLastBaselineLayout) == next
            }
        }
    }
}

/// All that is to hold for the places and the sizes of a view and of those in it, and what comes of it. The numbers count from the upper left corner of the
/// outermost view, for the rectangles that views are aligned by.
@MainActor final class LayoutSystem {
    struct Rule {
        var expression: LinearExpression
        var relation: LinearSolver.Relation
        var priority: Float
        /// How much it counts among those that matter as much.
        var weight = 1.0
        var constraint: NSLayoutConstraint?
    }
    /// Above all wishes, and below what must be: no view is smaller than nothing.
    static let nearlyRequired: Float = 999.99
    private let root: UIView
    private var views: [UIView] = [], guides: [(guide: UILayoutGuide, owner: UIView)] = []
    /// The first of the four numbers of each, which are its left and top edge, its width and its height.
    private var numbers: [ObjectIdentifier: Int] = [:]
    private var rules: [Rule] = []
    /// What the rules go by that itself goes by where the views are now.
    private(set) var readings = LayoutReadings()
    /// How much there was to do.
    var work: Int { solvers.reduce(0) { $0 + $1.work } }
    private var solvers: [LinearSolver] = []
    /// Which of the solvers each number is for, and as which variable of it. None for one that no rule is about.
    private var solverOf: [(solver: Int, variable: Int)?] = []

    /// Whether there is anything in a view that is laid out by rules.
    static func isNeeded(for view: UIView) -> Bool {
        !view.constraints.isEmpty || view._hasLayoutRules || view.subviews.contains { !$0.translatesAutoresizingMaskIntoConstraints || isNeeded(for: $0) }
    }
    /// The root has its size, or is to have one as near to `target` as the priorities say.
    init(_ root: UIView, fitting target: (size: CGSize, across: UILayoutPriority, down: UILayoutPriority)? = nil) {
        self.root = root
        collect(root)
        let place = own(root)
        add(place.left, .equal)
        add(place.top, .equal)
        if let target {
            add(place.width - Double(target.size.width), .equal, target.across.rawValue)
            add(place.height - Double(target.size.height), .equal, target.down.rawValue)
        } else {
            let size = root.alignmentRect(forFrame: CGRect(origin: .zero, size: root.bounds.size)).size
            add(place.width - Double(size.width), .equal)
            add(place.height - Double(size.height), .equal)
        }
        for view in views { describe(view, isFitted: target != nil) }
        for (guide, owner) in guides { describe(guide, in: owner) }
        // Where not all of them can hold, those hold that came first.
        for (constraint, view) in views.flatMap({ view in view.constraints.map { ($0, view) } }).sorted(by: { $0.0.number < $1.0.number }) { describe(constraint, in: view) }
    }
    private func collect(_ view: UIView) {
        numbers[ObjectIdentifier(view)] = numbers.count * 4
        views.append(view)
        for guide in view._allLayoutGuides {
            numbers[ObjectIdentifier(guide)] = numbers.count * 4
            guides.append((guide, view))
        }
        view.subviews.forEach(collect)
    }

    // MARK: Rules

    /// No length on a screen is longer. A longer one, as those are that stand for no limit at all, would take the last digits of all that it is added to.
    static let farthest = 1e7
    func add(_ expression: LinearExpression, _ relation: LinearSolver.Relation, _ priority: Float = UILayoutPriority.required.rawValue, weight: Double = 1, of constraint: NSLayoutConstraint? = nil) {
        var expression = expression
        expression.constant = min(max(expression.constant, -Self.farthest), Self.farthest)
        rules.append(Rule(expression: expression, relation: relation, priority: priority, weight: weight, constraint: constraint))
    }
    struct Box { let left, top, width, height: LinearExpression }
    private func own(_ item: AnyObject) -> Box {
        let first = numbers[ObjectIdentifier(item)]!
        return Box(left: LinearExpression(variable: first), top: LinearExpression(variable: first + 1), width: LinearExpression(variable: first + 2), height: LinearExpression(variable: first + 3))
    }
    /// The edge that is so far from the others in the box.
    private func across(_ item: AnyObject, _ share: Double, _ inset: CGFloat = 0) -> LinearExpression { let box = own(item); return box.left + box.width * share + Double(inset) }
    private func down(_ item: AnyObject, _ share: Double, _ inset: CGFloat = 0) -> LinearExpression { let box = own(item); return box.top + box.height * share + Double(inset) }

    /// Nil for what is not in here.
    func line(_ item: any LayoutItemOfUIKit, _ attribute: NSLayoutConstraint.Attribute) -> LinearExpression? {
        guard numbers[ObjectIdentifier(item)] != nil, let home = item._homeOfLayout else { return nil }
        let isMirrored = home._isRightToLeft, margins = item === home && attribute.isWithinMargins ? readings.margins(of: home) : UIEdgeInsets()
        return switch attribute {
        case .left: across(item, 0)
        case .right: across(item, 1)
        case .leading: across(item, isMirrored ? 1 : 0)
        case .trailing: across(item, isMirrored ? 0 : 1)
        case .centerX: across(item, 0.5)
        case .top: down(item, 0)
        case .bottom: down(item, 1)
        case .centerY: down(item, 0.5)
        case .width: own(item).width
        case .height: own(item).height
        case .leftMargin: across(item, 0, margins.left)
        case .rightMargin: across(item, 1, -margins.right)
        case .leadingMargin: isMirrored ? across(item, 1, -margins.right) : across(item, 0, margins.left)
        case .trailingMargin: isMirrored ? across(item, 0, margins.left) : across(item, 1, -margins.right)
        case .centerXWithinMargins: across(item, 0.5, (margins.left - margins.right) / 2)
        case .topMargin: down(item, 0, margins.top)
        case .bottomMargin: down(item, 1, -margins.bottom)
        case .centerYWithinMargins: down(item, 0.5, (margins.top - margins.bottom) / 2)
        case .firstBaseline: baseline(of: item, isFirst: true)
        case .lastBaseline: baseline(of: item, isFirst: false)
        case .notAnAttribute: nil
        }
    }
    /// Of what has no writing it is the edge.
    private func baseline(of item: any LayoutItemOfUIKit, isFirst: Bool) -> LinearExpression {
        guard let view = item as? UIView else { return down(item, isFirst ? 0 : 1) }
        // It may be that of a view in it, and so on.
        var writing = view
        while true {
            let next = readings.baselineView(of: writing, isFirst: isFirst)
            guard next !== writing, numbers[ObjectIdentifier(next)] != nil else { break }
            writing = next
        }
        let lines = writing._baselines
        return isFirst ? down(writing, 0, lines?.fromTop ?? 0) : down(writing, 1, -(lines?.fromBottom ?? 0))
    }

    private func describe(_ view: UIView, isFitted: Bool) {
        let box = own(view)
        add(box.width, .atLeast, Self.nearlyRequired)
        add(box.height, .atLeast, Self.nearlyRequired)
        if view !== root, view.translatesAutoresizingMaskIntoConstraints, let above = view.superview {
            // Where it is, and how that goes along with the size of the view that it is in.
            let around = own(above), growth = view._autoresizingShares, size = above.bounds.size, place = view.alignmentRect(forFrame: view.frame)
            // The insets of the view around are between its frame and what it is aligned by.
            let origin = above.alignmentRect(forFrame: CGRect(origin: .zero, size: size)), grown = (around.width - Double(origin.width), around.height - Double(origin.height))
            add(box.left - around.left - Double(place.minX - origin.minX) - grown.0 * growth.left, .equal)
            add(box.top - around.top - Double(place.minY - origin.minY) - grown.1 * growth.top, .equal)
            add(box.width - Double(place.width) - grown.0 * growth.width, .equal)
            add(box.height - Double(place.height) - grown.1 * growth.height, .equal)
        } else if view !== root || isFitted {
            let size = view.intrinsicContentSize
            for (length, own, axis) in [(box.width, size.width, NSLayoutConstraint.Axis.horizontal), (box.height, size.height, .vertical)] where own != UIView.noIntrinsicMetric {
                add(length - Double(own), .atMost, view.contentHuggingPriority(for: axis).rawValue)
                add(length - Double(own), .atLeast, view.contentCompressionResistancePriority(for: axis).rawValue)
            }
        }
        view._addLayoutRules(to: self)
    }
    private func describe(_ guide: UILayoutGuide, in view: UIView) {
        let box = own(guide), around = own(view)
        guard guide.role != .own else {
            add(box.width, .atLeast, Self.nearlyRequired)
            return add(box.height, .atLeast, Self.nearlyRequired)
        }
        let insets = guide.role == .safeArea ? readings.safeArea(of: view) : readings.margins(of: view)
        add(box.top - around.top - Double(insets.top), .equal)
        add(box.height - around.height + Double(insets.top + insets.bottom), .equal)
        let width = around.width - Double(insets.left + insets.right)
        if guide.role == .readable {
            add(box.left * 2 + box.width - around.left * 2 - around.width - Double(insets.left - insets.right), .equal)
            add(box.width - width, .atMost)
            add(box.width - Double(UIView._readableWidth), .atMost)
            add(box.width - width, .equal, Self.nearlyRequired)
        } else {
            add(box.left - around.left - Double(insets.left), .equal)
            add(box.width - width, .equal)
        }
    }

    /// In a view that is around all that it is about: a line that is a share of another is one of those within that view.
    private func describe(_ constraint: NSLayoutConstraint, in holder: UIView) {
        guard let first = constraint.first.item, constraint.second.map({ $0.item != nil }) ?? true else { return }
        let around = own(holder), isMirrored = first._homeOfLayout?._isRightToLeft == true && [constraint.first, constraint.second].contains { $0?.attribute.followsLanguage == true }
        func value(_ place: LayoutPlace) -> LinearExpression? {
            guard let item = place.item, let line = line(item, place.attribute) else { return nil }
            if let end = place.others.first {
                guard let last = end.item.flatMap({ self.line($0, end.attribute) }) else { return nil }
                return place.attribute.kind == .across && place.attribute.followsLanguage && item._homeOfLayout?._isRightToLeft == true ? line - last : last - line
            }
            return switch place.attribute.kind {
            case .across: isMirrored ? around.left + around.width - line : line - around.left
            case .down: line - around.top
            default: line
            }
        }
        guard var rule = value(constraint.first) else { return }
        if let second = constraint.second {
            guard let other = value(second) else { return }
            rule.add(other, times: -Double(constraint.multiplier))
        }
        let relation: LinearSolver.Relation = switch constraint.relation { case .equal: .equal; case .lessThanOrEqual: .atMost; case .greaterThanOrEqual: .atLeast }
        add(rule - Double(constraint.constant), relation, constraint.priority.rawValue, of: constraint)
    }

    // MARK: What comes of them

    /// Those that have nothing to do with each other are worked out by themselves.
    private func parts() -> [(rules: [Rule], variables: Int)] {
        var above = Array(0..<numbers.count * 4)
        func top(_ number: Int) -> Int {
            var number = number
            while above[number] != number {
                above[number] = above[above[number]]
                number = above[number]
            }
            return number
        }
        for rule in rules { if let first = rule.expression.terms.first { for term in rule.expression.terms.dropFirst() { above[top(term.variable)] = top(first.variable) } } }
        var parts: [[Rule]] = [], index: [Int: Int] = [:]
        for rule in rules {
            let own = rule.expression.terms.first.map { top($0.variable) } ?? -1
            if index[own] == nil {
                index[own] = parts.count
                parts.append([])
            }
            parts[index[own]!].append(rule)
        }
        // In each of them the variables are counted anew, in the same order.
        var counts = Array(repeating: 0, count: parts.count)
        solverOf = above.indices.map { number in
            guard let part = index[top(number)] else { return nil }
            counts[part] += 1
            return (part, counts[part] - 1)
        }
        return zip(parts, counts).map { rules, count in
            (rules.map { rule in
                var rule = rule
                rule.expression = rule.expression.renamed { solverOf[$0]!.variable }
                return rule
            }, count)
        }
    }
    func solve() {
        solvers = parts().map { rules, count in
            var solver = LinearSolver(variables: count)
            for rule in rules where rule.priority >= UILayoutPriority.required.rawValue && !solver.require(rule.expression, rule.relation) {
                print("The views cannot be laid out so that all required constraints hold. This one is left out:", rule.constraint?.description ?? "one of the system")
            }
            let wishes = Dictionary(grouping: rules.filter { $0.priority < UILayoutPriority.required.rawValue }, by: \.priority)
            for priority in wishes.keys.sorted(by: >) { solver.prefer(wishes[priority]!.map { ($0.expression, $0.relation, $0.weight) }) }
            return solver
        }
    }
    /// All of its variables are in one part, or it is about none.
    private func value(_ expression: LinearExpression) -> CGFloat {
        guard let first = expression.terms.first, let part = solverOf[first.variable]?.solver else { return CGFloat(expression.constant) }
        return CGFloat(solvers[part].value(of: expression.renamed { solverOf[$0]!.variable }))
    }
    private func rect(_ item: AnyObject) -> CGRect {
        let box = own(item)
        return CGRect(x: value(box.left), y: value(box.top), width: max(0, value(box.width)), height: max(0, value(box.height)))
    }
    func width(of view: UIView) -> CGFloat { rect(view).width }
    var size: CGSize { rect(root).size }

    /// Those that were laid out by rules, and where in the view that they are in.
    func tell(_ view: (UIView, CGRect) -> Void, _ guide: (UILayoutGuide, CGRect) -> Void) {
        func within(_ rect: CGRect, _ around: UIView) -> CGRect {
            // Its coordinates begin where its frame does, and not where it is aligned. That it scrolls makes no difference to them.
            let outer = self.rect(around), origin = around.frame(forAlignmentRect: outer)
            return rect.offsetBy(dx: -origin.minX, dy: -origin.minY)
        }
        for one in views where one !== root && !one.translatesAutoresizingMaskIntoConstraints {
            if let above = one.superview { view(one, one.frame(forAlignmentRect: within(rect(one), above))) }
        }
        for (one, owner) in guides { guide(one, within(rect(one), owner)) }
    }

    func isAmbiguous(_ places: [LayoutPlace]) -> Bool {
        places.contains { place in
            guard let expression = place.item.flatMap({ line($0, place.attribute) }) else { return false }
            return expression.terms.contains { term in solverOf[term.variable].map { solvers[$0.solver].isAmbiguous(LinearExpression(variable: $0.variable)) } ?? true }
        }
    }
    /// The constraints that these lines hang on, directly or by others. What is in the way of nothing is no rule for it.
    func constraints(affecting places: [LayoutPlace]) -> [NSLayoutConstraint] {
        var known = Set(places.flatMap { place in place.item.flatMap { line($0, place.attribute) }?.terms.map(\.variable) ?? [] }), found: [NSLayoutConstraint] = [], rest = rules
        // The root is where it is, whatever is in it.
        let fixed = Set((0..<4).map { numbers[ObjectIdentifier(root)]! + $0 })
        while true {
            let near = rest.filter { $0.expression.terms.contains { known.contains($0.variable) && !fixed.contains($0.variable) } }
            guard !near.isEmpty else { return found }
            rest.removeAll { $0.expression.terms.contains { known.contains($0.variable) && !fixed.contains($0.variable) } }
            found += near.compactMap(\.constraint)
            known.formUnion(near.flatMap { $0.expression.terms.map(\.variable) })
        }
    }
}
