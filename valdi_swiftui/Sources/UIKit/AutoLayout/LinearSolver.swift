/// A sum of variables, each times a factor, and a constant.
struct LinearExpression {
    var constant = 0.0
    /// In the order of the variables, none twice and none times nothing.
    private(set) var terms: [(variable: Int, factor: Double)] = []
    init(_ constant: Double = 0) { self.constant = constant }
    init(variable: Int) { terms = [(variable, 1)] }
    /// What is less than this is nothing: lengths are in points, and are drawn in pixels.
    static let least = 1e-8

    func factor(of variable: Int) -> Double {
        let index = position(of: variable)
        return index < terms.count && terms[index].variable == variable ? terms[index].factor : 0
    }
    private func position(of variable: Int) -> Int {
        var low = 0, high = terms.count
        while low < high {
            let middle = (low + high) / 2
            if terms[middle].variable < variable { low = middle + 1 } else { high = middle }
        }
        return low
    }
    mutating func add(_ other: LinearExpression, times factor: Double = 1) {
        constant += other.constant * factor
        guard factor != 0 else { return }
        var sum: [(variable: Int, factor: Double)] = [], one = 0, two = 0
        sum.reserveCapacity(terms.count + other.terms.count)
        while one < terms.count || two < other.terms.count {
            if two == other.terms.count || one < terms.count && terms[one].variable < other.terms[two].variable {
                sum.append(terms[one])
                one += 1
            } else if one == terms.count || other.terms[two].variable < terms[one].variable {
                sum.append((other.terms[two].variable, other.terms[two].factor * factor))
                two += 1
            } else {
                let value = terms[one].factor + other.terms[two].factor * factor
                if abs(value) > Self.least { sum.append((terms[one].variable, value)) }
                one += 1
                two += 1
            }
        }
        terms = sum
    }
    mutating func remove(_ variable: Int) {
        let index = position(of: variable)
        if index < terms.count, terms[index].variable == variable { terms.remove(at: index) }
    }
    mutating func removeAll(where isGone: (Int) -> Bool) { terms.removeAll { isGone($0.variable) } }
    static func + (a: Self, b: Self) -> Self { var sum = a; sum.add(b); return sum }
    static func - (a: Self, b: Self) -> Self { var sum = a; sum.add(b, times: -1); return sum }
    static func * (a: Self, factor: Double) -> Self { var product = Self(); product.add(a, times: factor); return product }
    static func + (a: Self, b: Double) -> Self { a + Self(b) }
    static func - (a: Self, b: Double) -> Self { a + Self(-b) }
}

/// Finds values for variables that must obey some rules, and are to obey others as nearly as they can: those that matter more first, whatever that
/// costs the ones that matter less. Of rules that matter as much, the sum of what is missing is the least.
///
/// This is the simplex method, with the one goal after the other. Every variable is known as a sum of a few others, which are nothing at the moment. After
/// each goal those that would spoil it when they became more than nothing are nothing for good.
struct LinearSolver {
    enum Relation { case equal, atLeast, atMost }
    /// Variables below this number are the caller's and may have any value. The others are what is between the two sides of a rule, and at least nothing.
    private let count: Int
    private var last: Int
    /// What the variables are that are not nothing.
    private var rows: [Int: LinearExpression] = [:]
    init(variables count: Int) { (self.count, last) = (count, count - 1) }

    private mutating func makeVariable() -> Int {
        last += 1
        return last
    }
    /// With what is known put in.
    private func resolved(_ expression: LinearExpression) -> LinearExpression {
        var result = LinearExpression(expression.constant)
        for (variable, factor) in expression.terms { result.add(rows[variable] ?? LinearExpression(variable: variable), times: factor) }
        return result
    }
    /// Has a variable be this, wherever it is.
    private mutating func know(_ variable: Int, _ expression: LinearExpression) {
        for (key, row) in rows {
            let factor = row.factor(of: variable)
            guard factor != 0 else { continue }
            var row = row
            row.remove(variable)
            row.add(expression, times: factor)
            rows[key] = row
        }
        rows[variable] = expression
    }
    /// Of `expression`, which is nothing, what `variable` is.
    private func solved(_ expression: LinearExpression, for variable: Int) -> LinearExpression {
        let factor = expression.factor(of: variable)
        var rest = expression
        rest.remove(variable)
        return rest * (-1 / factor)
    }
    /// `leaving` becomes nothing, and `entering` is known in its place.
    private mutating func swap(_ leaving: Int, _ entering: Int) {
        var row = rows.removeValue(forKey: leaving)!
        row.add(LinearExpression(variable: leaving), times: -1)
        know(entering, solved(row, for: entering))
    }

    /// The least that a sum can be. What it is then made of is all that would make it more again.
    private mutating func minimize(_ goal: LinearExpression) -> LinearExpression {
        var goal = goal
        while true {
            goal = resolved(goal)
            // The first that helps: so it never goes round in circles.
            guard let entering = goal.terms.first(where: { $0.factor < -LinearExpression.least })?.variable else { return goal }
            var best: (row: Int, room: Double)?
            for (key, row) in rows where key >= count {
                let factor = row.factor(of: entering)
                guard factor < -LinearExpression.least else { continue }
                let room = max(0, row.constant) / -factor
                if best == nil || room < best!.room - 1e-12 || room <= best!.room + 1e-12 && key < best!.row { best = (key, min(room, best?.room ?? room)) }
            }
            // Nothing that is missing can be less than nothing, so there is an end to it.
            guard let best else { return goal }
            swap(best.row, entering)
        }
    }

    /// A rule that must hold: the expression is nothing, or on that side of it. False, and nothing is changed, where that cannot be with those before it.
    mutating func require(_ expression: LinearExpression, _ relation: Relation) -> Bool {
        var expression = resolved(expression)
        if relation == .atMost { expression = expression * -1 }
        if relation != .equal {
            // What it is more than nothing.
            let more = makeVariable()
            if expression.terms.first.map({ $0.variable >= count }) ?? true, expression.constant >= 0 {
                rows[more] = expression
                return true
            }
            expression.add(LinearExpression(variable: more), times: -1)
        }
        // A variable that is not known yet is the first.
        if let first = expression.terms.first, first.variable < count {
            know(first.variable, solved(expression, for: first.variable))
            return true
        }
        if expression.constant < 0 { expression = expression * -1 }
        let missing = makeVariable()
        rows[missing] = expression
        let left = minimize(LinearExpression(variable: missing)).constant
        if let row = rows[missing] {
            if left <= 1e-6, let other = row.terms.max(by: { abs($0.factor) < abs($1.factor) })?.variable { swap(missing, other) } else { rows[missing] = nil }
        }
        for key in rows.keys { rows[key]!.remove(missing) }
        return left <= 1e-6
    }

    /// Rules that are to hold as nearly as they can, all as much as each other, and less than all that came before. Each may count for more than another.
    mutating func prefer(_ rules: [(expression: LinearExpression, relation: Relation, weight: Double)]) {
        var goal = LinearExpression()
        for rule in rules {
            var expression = resolved(rule.expression)
            // What it is more than nothing, and less.
            let more = makeVariable(), less = makeVariable()
            if rule.relation != .atLeast { goal.add(LinearExpression(variable: more), times: rule.weight) }
            if rule.relation != .atMost { goal.add(LinearExpression(variable: less), times: rule.weight) }
            if let first = expression.terms.first, first.variable < count {
                expression.add(LinearExpression(variable: more), times: -1)
                expression.add(LinearExpression(variable: less))
                know(first.variable, solved(expression, for: first.variable))
            } else if expression.constant >= 0 { rows[more] = expression + LinearExpression(variable: less) } else { rows[less] = expression * -1 + LinearExpression(variable: more) }
        }
        let costs = Set(minimize(goal).terms.filter { $0.factor > LinearExpression.least }.map(\.variable))
        guard !costs.isEmpty else { return }
        for key in rows.keys { rows[key]!.removeAll(where: costs.contains) }
    }

    /// Nothing for a variable that no rule is about.
    func value(of expression: LinearExpression) -> Double { expression.terms.reduce(expression.constant) { $0 + $1.factor * (rows[$1.variable]?.constant ?? 0) } }
    /// Whether all of the rules leave it another value, too.
    func isAmbiguous(_ expression: LinearExpression) -> Bool {
        resolved(expression).terms.contains { variable, _ in
            variable < count || rows.allSatisfy { $0.key < count || $0.value.constant > 1e-6 || $0.value.factor(of: variable) >= -LinearExpression.least }
        }
    }
}
