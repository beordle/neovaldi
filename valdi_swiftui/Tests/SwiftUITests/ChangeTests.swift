import Foundation
import Testing
@testable import SwiftUI

/// Several changes in one action, each with what goes along with it, and views that come and go wherever they stand.
@MainActor struct ChangeTests {
    @Observable final class Model { var x = 0.0; var y = 0.0; var name = "a"; var shows = false; var count = 0 }
    /// An app's state, handed out to change it from the test.
    private struct Host<V: View>: View {
        @State var x = 0.0
        @State var y = 0.0
        @State var list = ["a", "b", "c"]
        let handles: Handles
        @ViewBuilder let content: (Values) -> V
        var body: some View {
            (handles.x, handles.y, handles.list) = ($x, $y, $list)
            return content(Values(x: x, y: y, list: list))
        }
    }
    private struct Values { let x: Double, y: Double, list: [String] }
    @MainActor private final class Handles { var x: Binding<Double>!, y: Binding<Double>!, list: Binding<[String]>! }
    private func watched<V: View>(@ViewBuilder _ view: @escaping (Values) -> V) -> (Screen, Handles) {
        let handles = Handles(), screen = Screen { Host(handles: handles, content: view) }
        screen.clock.isWatched = true
        return (screen, handles)
    }
    private func screen<V: View>(@ViewBuilder _ view: @escaping () -> V) -> Screen {
        let screen = Screen { Alone(content: view) }
        screen.clock.isWatched = true
        return screen
    }

    @Test func aWindowThatIsGoneLeavesNothing() {
        final class Held { }
        struct P: View { @State var h: Held; let keep: (Held) -> Void; let model: Model
            var body: some View { let _ = keep(h); Text(verbatim: "x\(model.x)") } }
        let model = Model()
        for (n, v) in [("plain", { v in AnyView(v) }), ("overlay", { v in AnyView(v.overlay { Text(verbatim: "z") }) }), ("trans", { v in AnyView(v.transition(.slide)) }), ("bg", { v in AnyView(Text(verbatim: "q").background { v }) }), ("anim", { v in AnyView(v.animation(.linear, value: 1)) }), ("id", { v in AnyView(v.id(1)) })] as [(String, (P) -> AnyView)] {
            weak var held: Held?
            do {
                let screen = screen { v(P(h: Held(), keep: { held = $0 }, model: model)) }
                screen.session.update()
                #expect(held != nil)
            }
            #expect(held == nil, "\(n)")
        }
    }
    /// An object holds on to those that read it, each with a weak reference to its node.
    @Test func aReadingTakesThePlaceOfTheLast() {
        let model = Model()
        var node: _ViewNode?
        let screen = screen { if !model.shows { TimelineView(.animation) { _ in let _ = (node = ViewGraph.evaluating.last); Text(verbatim: model.name) } } }
        screen.play(0.1)
        let few = _getWeakRetainCount(node!)
        screen.play(1)
        #expect(_getWeakRetainCount(node!) <= few + 1)
        model.name = "b"
        screen.session.update()
        #expect(screen.texts == ["b"])
        // Nor does one that is gone stay behind.
        model.shows = true
        screen.session.update()
        #expect(screen.texts == [] && _getWeakRetainCount(node!) < few)
    }
    @Test func onlyWhatChangesInAnAnimationIsAnimated() {
        let (screen, state) = watched { host in VStack { Text(verbatim: "a").offset(x: host.x); Text(verbatim: "b").offset(y: host.y) } }
        #expect(screen.animates { state.x.wrappedValue = 40; withAnimation(.linear(duration: 1)) { state.y.wrappedValue = 50 } } == ["label.top"])
        #expect(screen.text("a").minX > screen.text("b").minX + 39)
        // The other way round, and one after the other.
        #expect(screen.animates { withAnimation(.linear(duration: 1)) { state.x.wrappedValue = 0 }; state.y.wrappedValue = 0 } == ["label.left"])
        #expect(screen.animates { withAnimation { state.x.wrappedValue = 5 }; state.x.wrappedValue = 9; withAnimation { state.y.wrappedValue = 5 } } == ["label.left", "label.top"])
    }

    @Test func eachAnimationKeepsItsOwnTime() {
        let (screen, state) = watched { host in VStack { Text(verbatim: "a").offset(x: host.x); Text(verbatim: "b").offset(x: host.y) } }
        withAnimation(.linear(duration: 1).delay(0.1)) { state.x.wrappedValue = 100 }
        withAnimation(.linear(duration: 2).delay(0.1)) { state.y.wrappedValue = 100 }
        let start = screen.text("a").minX
        screen.session.update()
        screen.pass(1.1)
        #expect(abs(screen.text("a").minX - start - 100) < 0.01 && abs(screen.text("b").minX - start - 50) < 0.01)
        // One value in several steps, as a row of things that appear one after the other.
        let (row, list) = watched { host in HStack { ForEach(host.list, id: \.self) { Text(verbatim: $0).transition(.opacity) } } }
        for (index, name) in ["d", "e"].enumerated() { withAnimation(.linear(duration: 1).delay(Double(index + 1))) { list.list.wrappedValue.append(name) } }
        row.session.update()
        row.pass(1.5)
        let shown = Dictionary(uniqueKeysWithValues: row.all.compactMap { node in (node.attributes["value"] as? String).map { ($0, node.parent!.number("opacity")) } })
        #expect(shown["d"] == 0.5 && shown["e"] == 0, "\(shown)")
    }

    @Test func changesOfAnObjectAreToldApartByWhoReadsThem() {
        struct Part: View { let model: Model; let isX: Bool; var body: some View { Text(verbatim: isX ? "x" : "y").offset(x: isX ? model.x : model.y) } }
        let model = Model(), screen = screen { VStack { Part(model: model, isX: true); Part(model: model, isX: false) } }
        let start = screen.text("x").minX
        #expect(screen.animates { model.x = 40; withAnimation(.linear(duration: 1).delay(1)) { model.y = 50 } } == [])
        #expect(screen.text("x").minX == start + 40 && screen.text("y").minX == start)
        // One body that reads both sees both at once: it moves, as the later change asks for.
        let one = self.screen { Text(verbatim: "t").offset(x: model.x, y: model.y) }
        #expect(one.animates { model.x = 0; withAnimation(.linear(duration: 1)) { model.y = 0 } } == ["label.left", "label.top"])
    }

    @Observable final class Rows { var names = ["a", "b"]; var chosen: Int? = 1 }
    @Test func aViewSeesAnObjectAndItsRowsTogether() {
        // The rows go with an animation, after a change without one that lays out what is left of them.
        struct Row: View { @Bindable var rows: Rows; let index: Int; var body: some View { TextField("name", text: $rows.names[index]) } }
        struct Choice: View { let rows: Rows; var body: some View { Text(verbatim: rows.chosen.map { rows.names[$0] } ?? "none") } }
        let rows = Rows()
        let screen = screen { VStack { Choice(rows: rows); ForEach(rows.names.indices, id: \.self) { Row(rows: rows, index: $0) } } }
        rows.chosen = nil
        withAnimation { _ = rows.names.removeLast() }
        screen.session.update()
        screen.settle()
        #expect(screen.texts.contains("none") && screen.all.filter { $0.name == "textfield" }.count == 1)
    }

    @Test func whatLiesInAnOverlayComesAndGoesWithItsTransition() {
        let model = Model()
        let views: [(String, AnyView)] = [
            ("overlay", AnyView(Text(verbatim: "o").overlay { Alone { if model.shows { Text(verbatim: "over").transition(.move(edge: .top)) } } })),
            ("background", AnyView(Text(verbatim: "o").background { Alone { if model.shows { Text(verbatim: "over").transition(.move(edge: .top)) } } })),
        ]
        for (name, view) in views {
            model.shows = false
            let screen = screen { view }
            #expect(screen.animates { withAnimation(.linear(duration: 1)) { model.shows = true } } == ["view.translationY"], "\(name)")
            #expect(screen.animates { withAnimation(.linear(duration: 1)) { model.shows = false } } == ["view.translationY"] && Set(screen.texts) == ["o", "over"], "\(name)")
            screen.settle()
            #expect(screen.texts == ["o"], "\(name)")
        }
    }
    /// A view of its own around some content, evaluated by itself.
    private struct Alone<V: View>: View { @ViewBuilder let content: () -> V; var body: some View { content() } }
    @Test func aBannerInAnOverlayMovesIn() {
        let model = Model()
        let screen = screen { Text(verbatim: "o").overlay(alignment: .top) { if model.shows { Text(verbatim: "banner").transition(.move(edge: .top)) } }.animation(.linear(duration: 1).delay(0.2), value: model.shows) }
        model.shows = true
        screen.session.update()
        func shift() -> CGFloat { screen.all.first { $0.attributes["value"] as? String == "banner" }!.parent!.number("translationY") }
        let height = screen.text("banner").height
        #expect(shift() == -height)
        screen.pass(0.7)
        #expect(abs(shift() + height / 2) < 0.01)
    }

    @Test func theAnimationOfATransitionIsNotThatOfItsView() {
        let model = Model()
        var screen = screen { VStack { if model.count == 0 { Text(verbatim: "t").offset(x: model.x).transition(AnyTransition.opacity.animation(.linear(duration: 3))) } } }
        #expect(screen.animates { model.x = 77 } == [])
        #expect(screen.animates { withAnimation(.linear(duration: 1)) { model.x = 7 } } == ["label.left"])
        #expect(screen.animates { model.count = 1 } == ["view.opacity"])
        model.count = 0
        screen = self.screen { VStack { Text(verbatim: "t").offset(x: model.x).transition(AnyTransition.opacity.animation(nil)) } }
        #expect(screen.animates { withAnimation(.linear(duration: 1)) { model.x = 77 } } == ["label.left"])
    }

    @Test func aTransitionAroundWhatChangesIsThatOfEachView() {
        let model = Model()
        func moves(_ view: AnyView) -> (in: [String], texts: [String], out: [String], left: [String]) {
            model.shows = false; model.count = 0
            let screen = screen { VStack { Alone { view } } }
            let arrives = screen.animates { withAnimation(.linear(duration: 1)) { model.shows = true; model.count = 1 } }, both = screen.texts
            screen.pass(2)
            let leaves = screen.animates { withAnimation(.linear(duration: 1)) { model.shows = false; model.count = 0 } }, left = screen.texts
            screen.settle()
            return (arrives, both, leaves, left)
        }
        let group = moves(AnyView(Group { Text(verbatim: "stays"); Alone { if model.shows { Text(verbatim: "over") } } }.transition(.slide)))
        #expect(group.in.filter { $0 != "view.top" } == ["view.translationX"] && group.out.filter { $0 != "view.top" } == ["view.translationX"] && Set(group.left) == ["stays", "over"], "\(group)")
        struct Counted: View { let model: Model; var body: some View { Text(verbatim: "t\(model.count)").id(model.count).transition(.slide) } }
        let other = moves(AnyView(Counted(model: model)))
        #expect(Set(other.texts) == ["t0", "t1"] && other.in == ["view.translationX", "view.translationX"], "\(other)")
        // Each view of the group may have more of its own around it, which goes with it.
        let dimmed = moves(AnyView(Group { Text(verbatim: "stays"); Alone { if model.shows { Text(verbatim: "over").transition(.slide) } } }.opacity(0.9)))
        #expect(dimmed.out.contains("view.translationX") && Set(dimmed.left) == ["stays", "over"], "\(dimmed)")
        // What stands in a container of its own does not take part.
        let inside = moves(AnyView(HStack { Alone { if model.shows { Text(verbatim: "over") } } }.transition(.slide)))
        #expect(!inside.in.contains("view.translationX"))
    }
}
