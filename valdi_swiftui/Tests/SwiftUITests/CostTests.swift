import Foundation
import Testing
@testable import SwiftUI

/// What an update costs, counted and not timed: a count is the same on every machine.
@MainActor struct CostTests {
    private struct Leaf: View { let log: Log; let name: String; @State var count = 0
        var body: some View { let _ = log.lines.append(name); Button("\(name) \(count)") { count += 1 } } }

    @Test func aTapEvaluatesOneBody() {
        let log = Log()
        let screen = Screen(CGSize(width: 200, height: 3000)) { VStack { ForEach(0..<50) { Leaf(log: log, name: "row \($0)") } } }
        log.lines = []
        screen.send("onTap", to: "row 7 0")
        #expect(log.lines == ["row 7"])
        #expect(screen.backend.changed <= 6)
    }

    /// The cost of measuring grows with the depth, not as a power of it.
    @Test func nestedStacksAreMeasuredOnceForAProposal() {
        func texts(_ depth: Int) -> AnyView {
            depth == 0 ? AnyView(Text(verbatim: "x")) : AnyView(HStack { VStack { texts(depth - 1); Text(verbatim: "y") }; Spacer() }.padding(1).frame(maxWidth: .infinity))
        }
        func measures(_ depth: Int) -> Int { Screen { texts(depth) }.backend.measures }
        let (four, eight) = (measures(4), measures(8))
        #expect(eight < four * 6, "\(four) for a depth of 4, \(eight) for one of 8")
    }
}
