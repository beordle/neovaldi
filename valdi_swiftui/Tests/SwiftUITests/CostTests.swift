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

    @MainActor @Observable final class Model { var x = 0.0 }
    /// Neither do scopes of animations, transitions and gestures in one another cost more than each by itself.
    @Test func nestedScopesAskOnce() {
        func moving(_ depth: Int, _ model: Model, _ log: Log) -> AnyView {
            if depth == 0 { return AnyView(Text(verbatim: "x").opacity(model.x)) }
            return AnyView(ZStack { if model.x >= 0 { moving(depth - 1, model, log).transition(.scale(scale: 0.5, anchor: .top).combined(with: .opacity)) } }
                .transaction { log.lines.append("\($0.isContinuous)") }
                .animation(.easeIn) { $0.scaleEffect(1 - model.x / 100) }.contentTransition(.numericText())
                .gesture(TapGesture().exclusively(before: LongPressGesture().sequenced(before: DragGesture()))).geometryGroup())
        }
        func asked(_ depth: Int) -> (scopes: Int, bytes: Int, measures: Int) {
            let model = Model(), log = Log()
            let screen = Screen { moving(depth, model, log) }
            log.lines = []
            let measures = screen.backend.measures
            withAnimation(.linear(duration: 1).delay(1)) { model.x = 1 }
            screen.session.update()
            return (log.lines.count, screen.backend.changed, screen.backend.measures - measures)
        }
        let (three, twelve) = (asked(3), asked(12))
        #expect(twelve.scopes <= three.scopes * 5 && twelve.bytes <= three.bytes * 5 && twelve.measures <= max(three.measures, 1) * 5, "\(three) and \(twelve)")
    }
}
