@testable import UIKit
import Testing

/// Rules for a few numbers, against all places where the best answer can be.
struct LinearSolverTests {
    private struct Rule { var factors: [Double], constant: Double, relation: LinearSolver.Relation, level: Int }
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
    private static func missing(_ rule: Rule, _ place: [Double]) -> Double {
        let value = zip(rule.factors, place).reduce(rule.constant) { $0 + $1.0 * $1.1 }
        return switch rule.relation { case .equal: abs(value); case .atLeast: max(0, -value); case .atMost: max(0, value) }
    }
    /// Where as many planes meet as there are numbers. The sum of what is missing is the least at one of these places.
    private static func corners(_ rules: [Rule], _ count: Int) -> [[Double]] {
        var found: [[Double]] = []
        func choose(_ from: Int, _ chosen: [Rule]) {
            guard chosen.count < count else {
                if let place = meet(chosen, count) { found.append(place) }
                return
            }
            for index in from..<max(from, rules.count) { choose(index + 1, chosen + [rules[index]]) }
        }
        choose(0, [])
        return found
    }
    private static func meet(_ rules: [Rule], _ count: Int) -> [Double]? {
        var rows = rules.map { $0.factors + [-$0.constant] }
        for column in 0..<count {
            guard let pivot = (column..<count).max(by: { abs(rows[$0][column]) < abs(rows[$1][column]) }), abs(rows[pivot][column]) > 1e-9 else { return nil }
            rows.swapAt(column, pivot)
            for row in 0..<count where row != column {
                let factor = rows[row][column] / rows[column][column]
                for index in column...count { rows[row][index] -= factor * rows[column][index] }
            }
        }
        return (0..<count).map { rows[$0][count] / rows[$0][$0] }
    }
    @Test(arguments: 1...400) func whatMattersMoreComesFirst(seed: Int) {
        var random = Dice(state: UInt64(seed))
        let count = Int.random(in: 1...3, using: &random)
        // One around all of them, so that there is always an end.
        var rules = (0..<count).map { index in Rule(factors: (0..<count).map { $0 == index ? 1 : 0 }, constant: 0, relation: .equal, level: 3) }
        for _ in 0..<Int.random(in: 1...7, using: &random) {
            let factors = (0..<count).map { _ in Double([0, 1, -1, 2, 0.5].randomElement(using: &random)!) }
            guard factors.contains(where: { $0 != 0 }) else { continue }
            rules.append(Rule(factors: factors, constant: Double(Int.random(in: -9...9, using: &random)), relation: [.equal, .atLeast, .atMost].randomElement(using: &random)!, level: Int.random(in: 0...2, using: &random)))
        }
        func expression(_ rule: Rule) -> LinearExpression { rule.factors.indices.reduce(LinearExpression(rule.constant)) { $0 + LinearExpression(variable: $1) * rule.factors[$1] } }
        var solver = LinearSolver(variables: count), kept: [Rule] = []
        let all = Self.corners(rules, count)
        for rule in rules where rule.level == 0 {
            // It is left out only if it cannot be with those before.
            let isPossible = all.contains { place in (kept + [rule]).allSatisfy { Self.missing($0, place) < 1e-7 } }
            #expect(solver.require(expression(rule), rule.relation) == isPossible)
            if isPossible { kept.append(rule) }
        }
        for level in 1...3 { solver.prefer(rules.filter { $0.level == level }.map { (expression($0), $0.relation, 1) }) }
        let place = (0..<count).map { solver.value(of: LinearExpression(variable: $0)) }
        func score(_ place: [Double]) -> [Double] { (1...3).map { level in rules.filter { $0.level == level }.reduce(0) { $0 + Self.missing($1, place) } } }
        #expect(kept.allSatisfy { Self.missing($0, place) < 1e-6 }, "\(place)")
        let mine = score(place)
        for other in all where kept.allSatisfy({ Self.missing($0, other) < 1e-7 }) {
            let theirs = score(other)
            for level in 0..<3 {
                if mine[level] < theirs[level] - 1e-6 { break }
                #expect(mine[level] < theirs[level] + 1e-6, "\(place) \(mine), and \(other) \(theirs) of \(rules.count)")
                if mine[level] > theirs[level] + 1e-6 { return }
            }
        }
    }
}
