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
    mutating func add(_ other: LinearExpression, times factor: Double = 1) { add(other, times: factor) { _ in } }
    /// Tells of the variables that were not in it before.
    mutating func add(_ other: LinearExpression, times factor: Double, _ isNew: (Int) -> Void) {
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
                isNew(other.terms[two].variable)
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
    /// With other names for its variables, which are in the same order.
    func renamed(_ name: (Int) -> Int) -> LinearExpression {
        var other = self
        for index in terms.indices { other.terms[index].variable = name(terms[index].variable) }
        return other
    }
    /// Of many terms, in any order.
    init(_ constant: Double, _ all: [(variable: Int, factor: Double)]) {
        self.constant = constant
        for term in all.sorted(by: { $0.variable < $1.variable }) {
            if let last = terms.last, last.variable == term.variable { terms[terms.count - 1].factor += term.factor } else {
                if let last = terms.last, abs(last.factor) <= Self.least { terms.removeLast() }
                terms.append(term)
            }
        }
        if let last = terms.last, abs(last.factor) <= Self.least { terms.removeLast() }
    }
    static func + (a: Self, b: Self) -> Self { var sum = a; sum.add(b); return sum }
    static func - (a: Self, b: Self) -> Self { var sum = a; sum.add(b, times: -1); return sum }
    static func * (a: Self, factor: Double) -> Self { var product = Self(); product.add(a, times: factor); return product }
    static func + (a: Self, b: Double) -> Self { a + Self(b) }
    static func - (a: Self, b: Double) -> Self { a + Self(-b) }
}

/// Finds values for variables that must obey some rules, and are to obey others as nearly as they can: those that matter more first, whatever that
/// costs the ones that matter less. Of rules that matter as much, the sum of what is missing is the least.
///
/// This is the simplex method, with the one goal after the other. After each goal those that would spoil it when they became more than nothing are nothing
/// for good. What a step costs goes by how many sums it changes, and not by how many there are: each variable knows the sums that it is in, and the caller's
/// variables, which never stand in the way of a step, are only worked out when someone asks for them.
struct LinearSolver {
    enum Relation { case equal, atLeast, atMost }
    /// Variables below this number are the caller's and may have any value. The others are what is between the two sides of a rule, and at least nothing.
    private let count: Int
    /// What the caller's variables are, once something is known of them: as it was found, by variables that may since have become known themselves.
    private var known: [LinearExpression?]
    /// Of the others, by their number less `count`: what those are that are not nothing, by those that are.
    private var rows: [LinearExpression?] = []
    /// The sums that each of them may be in. Not all still have it, and some may be named twice.
    private var places: [[Int]] = []
    /// Those that stay nothing.
    private var isNothing: [Bool] = []
    /// How many terms were gone through.
    private(set) var work = 0
    init(variables count: Int) { (self.count, known) = (count, Array(repeating: nil, count: count)) }

    private mutating func makeVariable() -> Int {
        rows.append(nil)
        places.append([])
        isNothing.append(false)
        return count + rows.count - 1
    }

    // MARK: What is known

    private func isSettled(_ expression: LinearExpression) -> Bool {
        for term in expression.terms { if term.variable >= count { return true } else if known[term.variable] != nil { return false } }
        return true
    }
    /// With the caller's variables put in that are known.
    private func filled(_ expression: LinearExpression) -> LinearExpression {
        var constant = expression.constant, terms: [(variable: Int, factor: Double)] = []
        for (variable, factor) in expression.terms {
            guard variable < count, let own = known[variable] else {
                if variable < count || !isNothing[variable - count] { terms.append((variable, factor)) }
                continue
            }
            constant += own.constant * factor
            for term in own.terms where term.variable < count || !isNothing[term.variable - count] { terms.append((term.variable, term.factor * factor)) }
        }
        return LinearExpression(constant, terms)
    }
    /// Has what is known of a variable of the caller go without others that are known. They may hang on each other in a long row, too long to go down in calls.
    private mutating func settle(_ variable: Int) {
        var way = [variable]
        while let here = way.last {
            guard let own = known[here], !isSettled(own) else { way.removeLast(); continue }
            let first = way.count
            for term in own.terms where term.variable < count { if let other = known[term.variable], !isSettled(other) { way.append(term.variable) } }
            if way.count == first {
                known[here] = filled(own)
                work += known[here]!.terms.count
                way.removeLast()
            }
        }
    }
    /// By nothing but variables of the caller that are not known, and others that are nothing at the moment.
    private mutating func resolved(_ expression: LinearExpression) -> LinearExpression {
        for term in expression.terms where term.variable < count { settle(term.variable) }
        let own = filled(expression)
        work += own.terms.count
        guard own.terms.contains(where: { $0.variable >= count && rows[$0.variable - count] != nil }) else { return own }
        var constant = own.constant, terms: [(variable: Int, factor: Double)] = []
        for (variable, factor) in own.terms {
            guard variable >= count, let row = rows[variable - count] else { terms.append((variable, factor)); continue }
            constant += row.constant * factor
            for term in row.terms { terms.append((term.variable, term.factor * factor)) }
        }
        return LinearExpression(constant, terms)
    }
    private mutating func keep(_ variable: Int, _ row: LinearExpression) {
        rows[variable - count] = row
        for term in row.terms { places[term.variable - count].append(variable) }
    }
    /// Has a variable stay nothing from now on.
    private mutating func drop(_ variable: Int) {
        isNothing[variable - count] = true
        for place in places[variable - count] { rows[place - count]?.remove(variable) }
        places[variable - count] = []
    }
    /// Of `expression`, which is nothing, what `variable` is.
    private func solved(_ expression: LinearExpression, for variable: Int) -> LinearExpression {
        let factor = expression.factor(of: variable)
        var rest = expression
        rest.remove(variable)
        return rest * (-1 / factor)
    }
    /// `leaving` becomes nothing, and `entering` is known in its place, which is returned.
    @discardableResult private mutating func swap(_ leaving: Int, _ entering: Int) -> LinearExpression {
        var row = rows[leaving - count]!
        rows[leaving - count] = nil
        row.add(LinearExpression(variable: leaving), times: -1)
        let now = solved(row, for: entering), near = places[entering - count]
        places[entering - count] = []
        for place in near {
            guard var other = rows[place - count] else { continue }
            let factor = other.factor(of: entering)
            guard factor != 0 else { continue }
            // Not two of them at once, or each change would copy it.
            rows[place - count] = nil
            work += other.terms.count
            other.remove(entering)
            other.add(now, times: factor) { places[$0 - count].append(place) }
            rows[place - count] = other
        }
        keep(entering, now)
        return now
    }

    /// The least that a sum can be. What it is then made of is all that would make it more again.
    private mutating func minimize(_ goal: LinearExpression) -> LinearExpression {
        var goal = resolved(goal)
        // The one that helps most, which is soon there. After a step that led nowhere the first that helps: so it never goes round in circles.
        var isStuck = false
        func next() -> Int? { (isStuck ? goal.terms.first { $0.factor < -LinearExpression.least } : goal.terms.min { $0.factor < $1.factor }).flatMap { $0.factor < -LinearExpression.least ? $0.variable : nil } }
        while let entering = next() {
            var best: (row: Int, room: Double)?
            for key in places[entering - count] {
                guard let row = rows[key - count] else { continue }
                let factor = row.factor(of: entering)
                guard factor < -LinearExpression.least else { continue }
                let room = max(0, row.constant) / -factor
                if best == nil || room < best!.room - 1e-12 || room <= best!.room + 1e-12 && key < best!.row { best = (key, min(room, best?.room ?? room)) }
            }
            // Nothing that is missing can be less than nothing, so there is an end to it.
            guard let best else { return goal }
            isStuck = best.room <= LinearExpression.least
            let factor = goal.factor(of: entering), now = swap(best.row, entering)
            goal.remove(entering)
            goal.add(now, times: factor)
        }
        return goal
    }

    // MARK: Rules

    /// A rule that must hold: the expression is nothing, or on that side of it. False, and nothing is changed, where that cannot be with those before it.
    mutating func require(_ expression: LinearExpression, _ relation: Relation) -> Bool {
        var expression = resolved(expression)
        if relation == .atMost { expression = expression * -1 }
        if relation != .equal {
            // What it is more than nothing.
            let more = makeVariable()
            if expression.terms.first.map({ $0.variable >= count }) ?? true, expression.constant >= 0 {
                keep(more, expression)
                return true
            }
            expression.add(LinearExpression(variable: more), times: -1)
        }
        // A variable that is not known yet is the first.
        if let first = expression.terms.first, first.variable < count {
            known[first.variable] = solved(expression, for: first.variable)
            return true
        }
        if expression.constant < 0 { expression = expression * -1 }
        let missing = makeVariable()
        keep(missing, expression)
        let left = minimize(LinearExpression(variable: missing)).constant
        if let row = rows[missing - count] {
            if left <= 1e-6, let other = row.terms.max(by: { abs($0.factor) < abs($1.factor) })?.variable { swap(missing, other) } else { rows[missing - count] = nil }
        }
        drop(missing)
        return left <= 1e-6
    }

    /// Rules that are to hold as nearly as they can, all as much as each other, and less than all that came before. Each may count for more than another.
    mutating func prefer(_ rules: [(expression: LinearExpression, relation: Relation, weight: Double)]) {
        var goal: [(variable: Int, factor: Double)] = []
        for rule in rules {
            var expression = resolved(rule.expression)
            // What it is more than nothing, and less.
            let more = makeVariable(), less = makeVariable()
            if rule.relation != .atLeast { goal.append((more, rule.weight)) }
            if rule.relation != .atMost { goal.append((less, rule.weight)) }
            if let first = expression.terms.first, first.variable < count {
                expression.add(LinearExpression(variable: more), times: -1)
                expression.add(LinearExpression(variable: less))
                known[first.variable] = solved(expression, for: first.variable)
            } else if expression.constant >= 0 { keep(more, expression + LinearExpression(variable: less)) } else { keep(less, expression * -1 + LinearExpression(variable: more)) }
        }
        for term in minimize(LinearExpression(0, goal)).terms where term.factor > LinearExpression.least { drop(term.variable) }
    }

    // MARK: Asking

    /// Nothing for a variable that no rule is about.
    mutating func value(of expression: LinearExpression) -> Double {
        for term in expression.terms where term.variable < count { settle(term.variable) }
        func own(_ expression: LinearExpression) -> Double { expression.terms.reduce(expression.constant) { $1.variable < count ? $0 : $0 + $1.factor * (rows[$1.variable - count]?.constant ?? 0) } }
        return expression.terms.reduce(expression.constant) { $0 + $1.factor * (known[$1.variable].map(own) ?? 0) }
    }
    /// Whether all of the rules leave it another value, too.
    mutating func isAmbiguous(_ expression: LinearExpression) -> Bool {
        resolved(expression).terms.contains { variable, _ in
            variable < count || places[variable - count].allSatisfy { place in rows[place - count].map { $0.constant > 1e-6 || $0.factor(of: variable) >= -LinearExpression.least } ?? true }
        }
    }
}
