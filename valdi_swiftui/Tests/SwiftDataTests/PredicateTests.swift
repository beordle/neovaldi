import Foundation
import Testing
import SwiftData

private final class Thing {
    var name = "", count = 0, maybe: Int?, tags: [String] = [], other: Thing?, numbers: [String: Int] = [:]
    init(_ name: String, _ count: Int = 0, maybe: Int? = nil, tags: [String] = [], other: Thing? = nil, numbers: [String: Int] = [:]) { (self.name, self.count, self.maybe, self.tags, self.other, self.numbers) = (name, count, maybe, tags, other, numbers) }
}

/// What a predicate says of a few things is what the same closure says.
struct PredicateTests {
    private let things = [Thing("Ärger", 1), Thing("b \"c\"", 2, maybe: 2, tags: ["a", "bb"], numbers: ["a": 2]), Thing("", -3, maybe: 9, tags: ["b"], other: Thing("x", 5, maybe: 1, other: Thing("y")))]
    private func check(_ predicate: Predicate<Thing>, line: Int = #line, _ says: (Thing) -> Bool) throws {
        for (index, thing) in things.enumerated() { #expect(try predicate.evaluate(thing) == says(thing), "line \(line), \(index)") }
    }

    @Test func itSaysWhatTheClosureSays() throws {
        let search = "arg", least = 1, isOn = true
        try check(#Predicate { $0.name.localizedStandardContains(search) }) { $0.name.localizedStandardContains(search) }
        try check(#Predicate { $0.name.localizedStandardContains("C\"") }) { $0.name.localizedStandardContains("C\"") }
        try check(#Predicate<Thing> { thing in thing.count >= least && thing.count < 2 || !thing.tags.isEmpty }) { $0.count >= least && $0.count < 2 || !$0.tags.isEmpty }
        try check(#Predicate { $0.count * 2 + 1 - $0.count > -3 }) { $0.count * 2 + 1 - $0.count > -3 }
        try check(#Predicate { ($0.maybe ?? 0) > 1 }) { ($0.maybe ?? 0) > 1 }
        try check(#Predicate { $0.maybe != nil && $0.maybe! > 2 }) { $0.maybe != nil && $0.maybe! > 2 }
        try check(#Predicate { $0.other?.name == "x" }) { $0.other?.name == "x" }
        try check(#Predicate { $0.other?.other?.name.count == 1 }) { $0.other?.other?.name.count == 1 }
        try check(#Predicate { $0.tags.contains("a") }) { $0.tags.contains("a") }
        try check(#Predicate { $0.tags.contains { $0.count > 1 } }) { $0.tags.contains { $0.count > 1 } }
        try check(#Predicate { $0.tags.contains(where: { tag in tag == "b" }) }) { $0.tags.contains("b") }
        try check(#Predicate { $0.tags.allSatisfy { $0.starts(with: "b") } }) { $0.tags.allSatisfy { $0.starts(with: "b") } }
        try check(#Predicate { $0.tags.filter { $0 > "a" }.count == 1 }) { $0.tags.filter { $0 > "a" }.count == 1 }
        try check(#Predicate { ["", "z\(least)"].contains($0.name) }) { ["", "z\(least)"].contains($0.name) }
        try check(#Predicate { (1...2).contains($0.count) }) { (1...2).contains($0.count) }
        try check(#Predicate { ($0.count > 0 ? $0.count : 7) == 7 }) { ($0.count > 0 ? $0.count : 7) == 7 }
        try check(#Predicate { $0.numbers["a", default: 1] == 2 }) { $0.numbers["a", default: 1] == 2 }
        try check(#Predicate { $0.tags.max() == "bb" }) { $0.tags.max() == "bb" }
        try check(#Predicate { isOn == ($0.count != 2) /* not two */ }) { isOn == ($0.count != 2) }
    }
    @Test func conditionsAndOtherPredicates() throws {
        let search = "", few = #Predicate<Thing> { $0.count < 2 }
        try check(#Predicate { thing in
            // Without a text all are wanted.
            if search.isEmpty {
                return true
            } else {
                return thing.name.contains(search)
            }
        }) { _ in true }
        try check(#Predicate { if let maybe = $0.maybe { return maybe > 2 } else { return false } }) { $0.maybe.map { $0 > 2 } ?? false }
        try check(#Predicate { thing in if thing.count == 1, thing.maybe == nil { true } else if thing.count == 2 { thing.tags.count == 2 } else { false } }) { $0.count > 0 }
        try check(#Predicate { few.evaluate($0) && $0.maybe != nil }) { $0.count < 2 && $0.maybe != nil }
        let sum = #Expression<Thing, Int> { $0.count + 1 }
        #expect(try sum.evaluate(things[0]) == 2)
    }
}
