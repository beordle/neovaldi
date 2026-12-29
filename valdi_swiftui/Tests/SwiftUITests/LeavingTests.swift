import Foundation
import Testing
@testable import SwiftUI

/// What is seen of pages, of what is presented and of the parts of a view while they go, and where animations meet containers.
@MainActor struct LeavingTests {
    @Observable final class Model {
        var path: [Int] = []; var shows = false; var rows = ["a", "b", "c"]; var x: CGFloat = 0; var other = 0; var isWide = false
    }
    private struct Host<V: View>: View { @ViewBuilder let content: () -> V; var body: some View { content() } }
    private func watched<V: View>(_ size: CGSize = CGSize(width: 390, height: 800), @ViewBuilder _ view: @escaping () -> V) -> Screen {
        let screen = Screen(size) { Host(content: view) }
        screen.clock.isWatched = true
        return screen
    }

    @Test func aPageSlidesAwayFromTheOneBelow() {
        struct Pages: View {
            @Bindable var model: Model
            var body: some View { NavigationStack(path: $model.path) { Text(verbatim: "root").navigationDestination(for: Int.self) { Text(verbatim: "page \($0)").onDisappear { model.other += 1 } } } }
        }
        let model = Model(), screen = watched { Pages(model: model) }
        model.path = [1]
        screen.session.update()
        screen.settle()
        let page = screen.all.first { $0.attributes["value"] as? String == "page 1" }!
        #expect(screen.animates { model.path = [] }.contains("view.translationX"))
        var holder = page
        while let parent = holder.parent, parent.attributes["translationX"] == nil { holder = parent }
        #expect(holder.parent?.attributes["translationX"] as? Double == 390 && holder.parent?.attributes["touchEnabled"] as? Bool == false)
        #expect(model.other == 1 && screen.texts.contains("page 1"))
        screen.settle()
        #expect(!screen.texts.contains("page 1"))
        // Without animations it is just not there any more.
        model.path = [2]
        screen.session.update()
        screen.settle()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { model.path = [] }
        screen.session.update()
        #expect(!screen.texts.contains("page 2"))
    }

    @Test(arguments: ["sheet", "alert", "cover", "popover"]) func whatIsPresentedGoesAsItCame(_ kind: String) {
        struct Page: View {
            @Bindable var model: Model
            let kind: String
            var body: some View {
                let text = Text(verbatim: "under")
                switch kind {
                case "sheet": text.sheet(isPresented: $model.shows) { Text(verbatim: "over") }
                case "alert": text.alert("over", isPresented: $model.shows) { Button("ok") {} }
                case "cover": text.fullScreenCover(isPresented: $model.shows) { Text(verbatim: "over") }
                default: text.popover(isPresented: $model.shows) { Text(verbatim: "over").presentationCompactAdaptation(.popover) }
                }
            }
        }
        let model = Model(), screen = watched { Page(model: model, kind: kind) }
        model.shows = true
        screen.session.update()
        screen.settle()
        let there = screen.all.count, moved = screen.animates { model.shows = false }
        #expect(moved.contains { $0.hasSuffix(kind == "sheet" || kind == "cover" ? ".translationY" : ".opacity") }, "\(moved)")
        #expect(screen.texts.contains("over"))
        // It comes again while it still goes: that is another one.
        screen.pass(0.1)
        model.shows = true
        screen.session.update()
        screen.settle()
        #expect(screen.all.count == there && screen.texts.filter { $0 == "over" }.count == 1)
        model.shows = false
        screen.session.update()
        screen.settle()
        #expect(!screen.texts.contains("over"))
    }

    /// Who takes a view apart shows its parts, and it is there that they go.
    @Test func aPartThatGoesIsSeenOnce() {
        let model = Model()
        let screen = watched { Group(subviews: ForEach(model.rows, id: \.self) { Text(verbatim: $0) }) { parts in VStack { ForEach(parts) { $0.padding(3).background(.red) } } } }
        withAnimation(.linear(duration: 1)) { model.rows = ["a", "c"] }
        screen.session.update()
        #expect(screen.texts.sorted() == ["a", "b", "c"])
        screen.pass(0.5)
        #expect(screen.texts.sorted() == ["a", "b", "c"])
        screen.pass(1)
        #expect(screen.texts == ["a", "c"] && !screen.session.isMoving)
    }

    /// The rows of a binding read the object themselves: they may not go by the old rows while what is around them waits for its own change.
    @Test func rowsOfABindingWaitForWhatGivesThem() {
        struct Rows: View {
            @Bindable var model: Model
            struct Reader<Content: View>: View {
                let model: Model
                @ViewBuilder let content: () -> Content
                var body: some View { VStack { content() }.padding(model.x) }
            }
            var body: some View { Reader(model: model) { ForEach($model.rows, id: \.self, editActions: .all) { Text(verbatim: $0.wrappedValue) } } }
        }
        let model = Model(), screen = watched { Rows(model: model) }
        model.rows.removeLast(2)
        withAnimation { model.x = 9 }
        screen.session.update()
        screen.settle()
        #expect(screen.texts == ["a"])
    }

    /// The large title is lent to what scrolls: with another one in its place, it is there and not also in the one that goes.
    @Test func theTitleGoesWithThePage() {
        let model = Model()
        let screen = watched { NavigationStack { Group { if model.isWide { List { Text(verbatim: "x") } } else { ScrollView { Text(verbatim: "y") } } }.navigationTitle("title") } }
        withAnimation(.linear(duration: 1)) { model.isWide = true }
        screen.session.update()
        #expect(screen.texts.contains("x") && screen.texts.contains("y"))
        screen.settle()
        #expect(!screen.texts.contains("y"))
    }

    /// A window that is not brought up to date holds on to what state was. No other window goes back to that.
    @Test func anotherWindowDoesNotHoldThisOneBack() {
        struct Names: PreferenceKey { static var defaultValue: [String] { [] }; static func reduce(value: inout [String], nextValue: () -> [String]) { value += nextValue() } }
        struct Changing: View {
            let model: Model
            @State private var name = "a"
            var body: some View { Button("change") { name += "x" }.preference(key: Names.self, value: [name]).onPreferenceChange(Names.self) { model.rows += $0 } }
        }
        let model = Model(), other = Model()
        model.rows = []
        let idle = watched { Text(verbatim: "\(other.x)") }, screen = watched { Changing(model: model) }
        other.x = 1
        screen.send("onTap", to: "change")
        screen.session.setColorScheme(.dark)
        screen.session.update()
        #expect(model.rows == ["a", "ax"])
        _ = idle
    }

    @Test func aLayoutAndTheEndsOfALineAreMovedFrameByFrame() {
        struct Fan: Layout {
            var way: CGFloat
            var animatableData: CGFloat { get { way } set { way = newValue } }
            func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { CGSize(width: 200, height: 20) }
            func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
                for view in subviews { view.place(at: CGPoint(x: bounds.minX + way * way, y: bounds.minY), proposal: .unspecified) }
            }
        }
        let model = Model()
        let screen = watched(CGSize(width: 200, height: 20)) { AnyLayout(Fan(way: model.x)) { Color.red.frame(width: 5, height: 5) } }
        let start = screen.boxes(.red)[0].minX
        withAnimation(.linear(duration: 1)) { model.x = 10 }
        screen.session.update()
        screen.pass(0.5)
        #expect(abs(screen.boxes(.red)[0].minX - start - 25) < 0.01, "Not half of the way, but the layout for half of the number")

        let line = watched { Circle().inset(by: 2).trim(from: 0, to: model.x / 20).stroke(Color.red, style: StrokeStyle(lineWidth: 1 + model.x, lineCap: .round, lineJoin: .round)) }
        #expect(line.animates { withAnimation(.linear(duration: 1)) { model.x = 18 } } == ["shape.strokeEnd", "shape.strokeWidth"])
        // With ends that the engine does not draw, it is another area in each frame.
        let blunt = watched { Circle().trim(from: 0, to: model.x / 40).stroke(Color.red, lineWidth: 5) }
        func area() -> [Double]? { blunt.all.compactMap { $0.attributes["path"] as? [Double] }.first }
        #expect(blunt.animates { withAnimation(.linear(duration: 1)) { model.x = 40 } }.isEmpty)
        blunt.pass(0.25)
        let quarter = area()
        blunt.pass(0.25)
        #expect(quarter != nil && area() != quarter)
    }

    @Test func aViewComesInWithTheScroll() {
        let model = Model()
        func values(_ screen: Screen) -> [Double] { screen.all.filter { $0.name == "view" }.compactMap { $0.attributes["opacity"] as? Double } }
        var screen = watched(CGSize(width: 100, height: 100)) {
            ScrollView { VStack(spacing: 0) { ForEach(0..<4) { _ in Color.red.frame(height: 50).scrollTransition(.interactive(timingCurve: .linear)) { $0.opacity($1.isIdentity ? 1 : 0) } } } }
        }
        #expect(values(screen) == [1, 1, 0, 0])
        screen.scroll(to: CGPoint(x: 0, y: 20))
        #expect(values(screen).map { ($0 * 100).rounded() } == [60, 100, 40, 0])
        screen = watched(CGSize(width: 100, height: 100)) {
            ScrollView { VStack(spacing: 0) { ForEach(0..<4) { _ in
                Color.red.frame(height: 50).scrollTransition(topLeading: .identity, bottomTrailing: .animated(.linear(duration: 1)).threshold(.visible(0.5))) { $0.opacity($1 == .bottomTrailing ? 0 : 1) }
            } } }
        }
        screen.scroll(to: CGPoint(x: 0, y: 20))
        #expect(values(screen) == [1, 1, 0, 0])
        screen.backend.allAnimated = []
        screen.scroll(to: CGPoint(x: 0, y: 30))
        #expect(values(screen) == [1, 1, 1, 0] && screen.backend.allAnimated == ["view.opacity"])
        _ = model
    }
}
