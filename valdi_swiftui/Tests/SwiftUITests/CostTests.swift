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

    /// The buttons of a row that nobody sees are looked at when they change, and not with each layout.
    @Test func actionsAreFoundOnce() {
        struct Row: View { let log: Log; @State var isMarked = false
            var body: some View { Text("row").accessibilityActions { Button { isMarked.toggle() } label: { Counted(log: log)() { Text(isMarked ? "unmark" : "mark") } } } } }
        struct Other: View { @State var count = 0; var body: some View { Button("count \(count)") { count += 1 } } }
        let log = Log(), screen = Screen { VStack { Row(log: log); Other() } }
        func actions() -> [String] { screen.backend.details.values.filter { $0.contains("actions") } }
        #expect(actions() == [#"{"actions":["mark"]}"#] && !log.lines.isEmpty)
        log.lines = []
        screen.send("onTap", to: "count 0")
        screen.session.resize(CGSize(width: 300, height: 420))
        screen.session.update()
        #expect(log.lines.isEmpty && screen.texts.contains("count 1"))
        #expect(screen.session.perform(.named, on: screen.backend.details.first { $0.value.contains("actions") }!.key))
        screen.session.update()
        #expect(!log.lines.isEmpty && actions() == [#"{"actions":["unmark"]}"#])
    }
    /// Counts how often it is laid out.
    private struct Counted: Layout {
        nonisolated(unsafe) let log: Log
        nonisolated init(log: Log) { self.log = log }
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { MainActor.assumeIsolated { log.lines.append("") }; return .zero }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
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

    /// Counts how often it is asked for its items.
    private struct Asked: View {
        let log: Log
        var body: Never { fatalError() }
        static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { Node(view, context) }
        private final class Node: _TypedNode<Asked> {
            override var items: [LayoutItem] { view.log.lines.append(""); return [] }
        }
    }
    @Test func partsOfPartsAreAskedForOnce() {
        func inside(_ depth: Int, _ log: Log) -> AnyView { depth == 0 ? AnyView(Asked(log: log)) : AnyView(Group(subviews: inside(depth - 1, log)) { $0 }) }
        func asked(_ depth: Int) -> Int { let log = Log(); _ = Screen { inside(depth, log) }; return log.lines.count }
        let (four, eight) = (asked(4), asked(8))
        #expect(eight < four * 8, "\(four) for a depth of 4, \(eight) for one of 8")
    }

    /// Nor does that of any other container that asks its views more than once.
    @Test(arguments: ["layout", "grid", "fits", "inset", "lazy", "parts", "preference"]) func nestedContainersAreMeasuredOnceForAProposal(_ kind: String) {
        func inside(_ depth: Int) -> AnyView {
            guard depth > 0 else { return AnyView(Text(verbatim: "x")) }
            let content = inside(depth - 1)
            return switch kind {
            case "layout": AnyView(AnyLayout(HStackLayout()) { content; Text(verbatim: "y") })
            case "grid": AnyView(Grid { GridRow { content; Text(verbatim: "y") }; Text(verbatim: "z") })
            case "fits": AnyView(ViewThatFits { content.frame(minWidth: 1000); content })
            case "inset": AnyView(content.safeAreaInset(edge: .bottom) { Text(verbatim: "y") })
            case "lazy": AnyView(LazyVStack { content; Text(verbatim: "y") })
            case "parts": AnyView(Group(subviews: content) { views in VStack { views; Text(verbatim: "y") } })
            default: AnyView(content.overlayPreferenceValue(GeometryTests.Names.self) { _ in GeometryReader { _ in Text(verbatim: "y") } })
            }
        }
        func measures(_ depth: Int) -> Int { Screen { inside(depth) }.backend.measures }
        // Two views to choose from are made at each level, so there are twice as many of them.
        let (four, eight) = (measures(4), measures(8)), views = kind == "fits" ? 16 : 1
        #expect(eight < four * 6 * views, "\(four) for a depth of 4, \(eight) for one of 8")
    }

    /// Styles put views around a control, and a control in a control doubles nothing.
    @Test func nestedControlsAreMeasuredOnceForAProposal() {
        func boxes(_ depth: Int) -> AnyView {
            depth == 0 ? AnyView(Text(verbatim: "x")) : AnyView(GroupBox("a") { LabeledContent { DisclosureGroup("b", isExpanded: .constant(true)) { boxes(depth - 1) } } label: { Text(verbatim: "c") } })
        }
        func measures(_ depth: Int) -> Int { Screen { boxes(depth) }.backend.measures }
        let (three, six) = (measures(3), measures(6))
        #expect(six < three * 6, "\(three) for a depth of 3, \(six) for one of 6")
    }

    /// The name of a control is read once, whatever is in its label.
    @Test func labelsInLabelsAreReadOnce() {
        struct Row: View { let depth: Int; var body: some View { if depth == 0 { Text(verbatim: "x") } else { Toggle(isOn: .constant(true)) { Row(depth: depth - 1) } } } }
        func measures(_ depth: Int) -> Int { Screen { Row(depth: depth) }.backend.measures }
        let (four, eight) = (measures(4), measures(8))
        #expect(eight < four * 6, "\(four) for a depth of 4, \(eight) for one of 8")
    }

    /// Each row of a list is measured as often as those of a short one, and a tap on one evaluates that one.
    @Test func rowsOfAListCostTheSameEach() {
        let log = Log()
        func open(_ count: Int) -> Screen { Screen(CGSize(width: 400, height: 6000)) { NavigationStack { List { ForEach(0..<count) { Leaf(log: log, name: "row \($0)") } }.navigationTitle("t") } } }
        let (ten, eighty) = (open(10).backend.measures, open(80))
        #expect(eighty.backend.measures < ten * 9, "\(ten) for 10 rows, \(eighty.backend.measures) for 80")
        log.lines = []
        eighty.send("onTap", to: "row 7 0")
        #expect(log.lines == ["row 7"])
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
