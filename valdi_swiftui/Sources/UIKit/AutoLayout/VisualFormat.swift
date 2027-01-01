import CoreGraphics

extension NSLayoutConstraint {
    /// The constraints that a line of signs draws: `H:|-[one(>=20)]-8-[two(one)]-|` are two views beside each other in the view around, the second as wide as the first.
    public class func constraints(withVisualFormat format: String, options opts: FormatOptions = [], metrics: [String: Any]?, views: [String: Any]) -> [NSLayoutConstraint] {
        var reader = VisualFormat(format: Array(format), options: opts, metrics: metrics ?? [:], views: views)
        return reader.read()
    }
}

@MainActor private struct VisualFormat {
    let format: [Character], options: NSLayoutConstraint.FormatOptions, metrics: [String: Any], views: [String: Any]
    private var at = 0, isAcross = true
    init(format: [Character], options: NSLayoutConstraint.FormatOptions, metrics: [String: Any], views: [String: Any]) {
        (self.format, self.options, self.metrics, self.views) = (format, options, metrics, views)
    }

    /// `>=20@750`: how it is compared, and with what.
    private struct Predicate { var relation = NSLayoutConstraint.Relation.equal, constant: CGFloat = 0, view: (any LayoutItemOfUIKit)?, attribute: NSLayoutConstraint.Attribute?, multiplier: CGFloat = 1, priority = UILayoutPriority.required }
    private enum Connection { case flush, standard, by([Predicate]) }
    private enum End { case around, view(any LayoutItemOfUIKit) }

    private func fail(_ what: String) -> Never { preconditionFailure("Unable to parse constraint format: \(what)\n\(String(format))\n\(String(repeating: " ", count: at))^") }
    private var next: Character? { at < format.count ? format[at] : nil }
    private mutating func take(_ text: String) -> Bool {
        guard format[at...].starts(with: text) else { return false }
        at += text.count
        return true
    }
    private mutating func expect(_ text: String) { if !take(text) { fail("Expected '\(text)' here") } }
    private mutating func word(_ isPart: (Character) -> Bool) -> String {
        let start = at
        while let next, isPart(next) { at += 1 }
        return String(format[start..<at])
    }
    private mutating func name() -> String { word { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "$" } }
    private func view(_ name: String) -> any LayoutItemOfUIKit {
        guard let view = views[name] as? any LayoutItemOfUIKit else { fail("\(name) is not a key in the views dictionary.") }
        return view
    }
    private func metric(_ name: String) -> CGFloat? {
        switch metrics[name] {
        case nil: nil
        case let number as CGFloat: number
        case let number as Double: CGFloat(number)
        case let number as Float: CGFloat(number)
        case let number as Int: CGFloat(number)
        case let number as UILayoutPriority: CGFloat(number.rawValue)
        case let number as NSNumber: CGFloat(number.doubleValue)
        default: fail("The metric \(name) is no number.")
        }
    }
    /// A number, or a metric by its name.
    private mutating func number() -> CGFloat? {
        let start = at, sign = take("-") ? "-" : "", text = sign + word { $0.isNumber || $0 == "." }
        if let number = Double(text) { return CGFloat(number) }
        at = start
        let name = name()
        if !name.isEmpty, let metric = metric(name) { return metric }
        at = start
        return nil
    }

    private mutating func predicate(isLength: Bool) -> Predicate {
        var made = Predicate()
        if take("==") { made.relation = .equal } else if take(">=") { made.relation = .greaterThanOrEqual } else if take("<=") { made.relation = .lessThanOrEqual }
        if let number = number() { made.constant = number } else {
            guard isLength else { fail("Expected a number or a metric here") }
            made.view = view(name())
            if take(".") {
                let known: [String: NSLayoutConstraint.Attribute] = ["width": .width, "height": .height]
                guard let attribute = known[name()] else { fail("Only width and height are lengths") }
                made.attribute = attribute
            }
            // Written after it: `[one(two*2)]`, `[one(two/2+5)]`.
            while let sign = next, "*/+-".contains(sign) {
                at += 1
                guard let number = number() else { fail("Expected a number here") }
                switch sign { case "*": made.multiplier *= number; case "/": made.multiplier /= number; case "+": made.constant += number; default: made.constant -= number }
            }
        }
        if take("@") {
            guard let priority = number() else { fail("Expected a priority here") }
            made.priority = UILayoutPriority(Float(priority))
        }
        return made
    }
    private mutating func predicates(isLength: Bool) -> [Predicate] {
        var all = [predicate(isLength: isLength)]
        while take(",") { all.append(predicate(isLength: isLength)) }
        expect(")")
        return all
    }
    private mutating func connection() -> Connection {
        guard take("-") else { return .flush }
        if let next, "[|".contains(next) { return .standard }
        let all = take("(") ? predicates(isLength: false) : [predicate(isLength: false)]
        expect("-")
        return .by(all)
    }

    private var direction: NSLayoutConstraint.FormatOptions { options.intersection(.directionMask) }
    private var lines: (start: NSLayoutConstraint.Attribute, end: NSLayoutConstraint.Attribute) {
        guard isAcross else { return (.top, .bottom) }
        return direction == .directionLeftToRight ? (.left, .right) : direction == .directionRightToLeft ? (.right, .left) : (.leading, .trailing)
    }
    private func margin(_ line: NSLayoutConstraint.Attribute) -> NSLayoutConstraint.Attribute {
        switch line { case .top: .topMargin; case .bottom: .bottomMargin; case .left: .leftMargin; case .right: .rightMargin; case .leading: .leadingMargin; default: .trailingMargin }
    }
    private func join(_ first: End, _ connection: Connection, _ second: End, _ home: UIView) -> [NSLayoutConstraint] {
        let goesByBaselines = !isAcross && options.contains(.spacingBaselineToBaseline)
        var from: LayoutPlace, to: LayoutPlace, isAtEdge = false
        switch first { case .around: (from, isAtEdge) = (LayoutPlace(home, lines.start), true); case .view(let view): from = LayoutPlace(view, goesByBaselines ? .lastBaseline : lines.end) }
        switch second { case .around: (to, isAtEdge) = (LayoutPlace(home, lines.end), true); case .view(let view): to = LayoutPlace(view, goesByBaselines ? .firstBaseline : lines.start) }
        // To the left is less.
        let sign: CGFloat = lines.start == .right ? -1 : 1
        func constraint(_ relation: NSLayoutConstraint.Relation, _ constant: CGFloat) -> NSLayoutConstraint {
            NSLayoutConstraint(to, sign > 0 ? relation : NSLayoutConstraint.Relation(rawValue: -relation.rawValue)!, from, constant: constant * sign)
        }
        switch connection {
        case .flush: return [constraint(.equal, 0)]
        case .standard:
            guard isAtEdge else { return [constraint(.equal, _systemSpacing(from, to))] }
            if case .around = first { from = LayoutPlace(home, margin(lines.start)) } else { to = LayoutPlace(home, margin(lines.end)) }
            return [constraint(.equal, 0)]
        case .by(let all): return all.map { predicate in
                let made = constraint(predicate.relation, predicate.constant)
                made.priority = predicate.priority
                return made
            }
        }
    }

    mutating func read() -> [NSLayoutConstraint] {
        if take("V:") { isAcross = false } else { _ = take("H:") }
        var made: [NSLayoutConstraint] = [], seen: [any LayoutItemOfUIKit] = [], joints: [(End, Connection, End)] = []
        var last: End?
        if take("|") { last = .around }
        while next != nil {
            let connection = connection()
            if take("|") {
                guard let last else { fail("Expected a view here") }
                joints.append((last, connection, .around))
                if next != nil { fail("Nothing comes after the end of the view around") }
                break
            }
            expect("[")
            let view = view(name())
            if take("(") {
                for predicate in predicates(isLength: true) {
                    let length: NSLayoutConstraint.Attribute = isAcross ? .width : .height
                    let constraint = NSLayoutConstraint(LayoutPlace(view, length), predicate.relation, predicate.view.map { LayoutPlace($0, predicate.attribute ?? length) }, multiplier: predicate.multiplier, constant: predicate.constant)
                    constraint.priority = predicate.priority
                    made.append(constraint)
                }
            }
            expect("]")
            if let last { joints.append((last, connection, .view(view))) }
            seen.append(view)
            last = .view(view)
        }
        if !joints.isEmpty {
            let isInside = joints.contains { if case .around = $0.0 { true } else if case .around = $0.2 { true } else { false } }
            let around = seen.lazy.compactMap { ($0 as? UIView).map(\.superview) ?? $0._homeOfLayout }.first
            // Without an edge there is nothing said of the view around.
            guard let home = around ?? (isInside ? nil : seen[0]._homeOfLayout) else { fail("Unable to interpret '|' character, because the related view doesn't have a superview") }
            made += joints.flatMap { join($0.0, $0.1, $0.2, home) }
        }
        return made + alignments(seen)
    }
    /// Those that the options say of all views in the line.
    private func alignments(_ views: [any LayoutItemOfUIKit]) -> [NSLayoutConstraint] {
        NSLayoutConstraint.FormatOptions.attributes.filter { options.contains($0.0) }.flatMap { option in
            zip(views, views.dropFirst()).map { NSLayoutConstraint(LayoutPlace($1, option.1), .equal, LayoutPlace($0, option.1)) }
        }
    }
}
