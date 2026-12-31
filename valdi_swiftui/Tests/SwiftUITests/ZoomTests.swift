import Foundation
import Testing
@testable import SwiftUI

@Observable final class PageWords { var word = "one" }

/// Pages and sheets that grow out of a view, and go back into it.
@MainActor struct ZoomTests {
    static let phone = CGSize(width: 400, height: 800)
    struct Cards: View {
        var way = "zoom"
        @Namespace private var space
        @State private var shown: [Int] = []
        @State private var sheet = false
        @State private var cover = false
        @State private var ids = [1, 2]
        var transition: AnyNavigationTransition { way == "fade" ? AnyNavigationTransition(.crossFade) : AnyNavigationTransition(.zoom(sourceID: way == "none" ? 77 : 2, in: space)) }
        var body: some View {
            NavigationStack(path: $shown) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(ids, id: \.self) { id in
                        Button("card \(id)") { shown.append(id) }.frame(width: 100, height: 50).background(.red)
                            .matchedTransitionSource(id: id, in: space) { $0.clipShape(RoundedRectangle(cornerRadius: 12)).shadow(radius: 4).background(.green) }
                    }
                    Button("sheet") { sheet = true }; Button("cover") { cover = true }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).toolbar(.hidden)
                .navigationDestination(for: Int.self) { id in
                    VStack { Text("page \(id)"); Button("back") { shown = [] }; Button("drop") { ids = [1]; shown = [] }; Button("swap") { ids = [2, 1]; shown = [] } }.navigationTransition(transition)
                }
                .sheet(isPresented: $sheet) { Button("close") { sheet = false }.navigationTransition(transition) }
                .fullScreenCover(isPresented: $cover) { Button("shut") { cover = false }.navigationTransition(transition) }
            }
        }
    }
    /// The shape that something grows in, wherever it is now: also of what is going.
    private func shape(_ screen: Screen) -> RecordingBackend.Node? {
        let clipped = screen.backend.root!.all.filter { $0.attributes["slowClipping"] as? Bool == true }
        return clipped.first { $0.attributes["boxShadow"] != nil } ?? clipped.first { $0.frame.size == Self.phone }
    }
    private func source(_ screen: Screen, _ name: String = "card 2") -> Double? {
        var node = screen.all.first { $0.attributes["value"] as? String == name }
        guard node != nil else { return nil }
        var opacity = 1.0
        while let here = node { opacity *= here.attributes["opacity"] as? Double ?? 1; node = here.parent }
        return opacity
    }
    private func start(_ way: String, _ tap: String) -> (Screen, first: [CGRect], place: CGRect) {
        let screen = Screen(Self.phone) { Cards(way: way) }, place = screen.boxes(.red)[1]
        screen.send("onTap", to: tap)
        return (screen, screen.backend.firstFrames, place)
    }

    @Test func aPageGrowsOutOfTheViewAndGoesBackIntoIt() throws {
        let (screen, first, place) = start("zoom", "card 2")
        // The page begins as the view: there, as large, as round.
        #expect(place.size == CGSize(width: 100, height: 50) && first.contains(place))
        screen.settle()
        var zoomed = try #require(shape(screen))
        #expect(zoomed.frame == CGRect(origin: .zero, size: Self.phone) && zoomed.number("borderRadius") == 0 && screen.texts.contains("page 2"))
        #expect(source(screen) == 0 && source(screen, "card 1") == 1)
        // The page below stays where it is.
        #expect(!screen.all.contains { $0.number("translationX") != 0 })
        screen.send("onTap", to: "back")
        zoomed = try #require(shape(screen))
        #expect(zoomed.frame == place && zoomed.number("borderRadius") == 12)
        let content = try #require(zoomed.children.first?.children.first)
        #expect(content.frame.size == Self.phone && content.number("scaleX") == 0.25 && content.number("translationX") == -150 && content.number("translationY") == -300)
        screen.settle()
        #expect(shape(screen) == nil && source(screen) == 1 && !screen.texts.contains("page 2"))
    }
    @Test func itGoesBackToWhereTheViewIsByThen() throws {
        let (screen, _, place) = start("zoom", "card 2")
        screen.settle()
        screen.send("onTap", to: "swap")
        #expect(shape(screen)?.frame.origin == CGPoint(x: place.minX, y: place.minY - 50))
    }
    @Test func withoutTheViewItFadesAway() throws {
        for (way, tap) in [("zoom", "drop"), ("none", "back")] {
            let (screen, _, _) = start(way, "card 2")
            screen.settle()
            screen.send("onTap", to: tap)
            let zoomed = try #require(shape(screen))
            #expect(zoomed.frame.size == Self.phone && zoomed.number("opacity") == 0 && zoomed.number("scaleX") == 0.85)
            screen.settle()
            #expect(!screen.texts.contains("page 2"))
        }
    }
    @Test func itTurnsBackOnItsWay() {
        let (screen, _, place) = start("zoom", "card 2")
        screen.pass(0.1)
        screen.send("onTap", to: "back")
        #expect(shape(screen)?.frame == place)
        screen.pass(0.1)
        // And once more, while the first one is still going.
        screen.send("onTap", to: "card 2")
        screen.settle()
        #expect(screen.texts.filter { $0 == "page 2" }.count == 1 && shape(screen)?.frame.size == Self.phone && source(screen) == 0)
    }
    @Test func aFingerPullsItAway() throws {
        let (screen, _, place) = start("zoom", "card 2")
        screen.settle()
        func drag(_ state: Int, _ x: Double, _ y: Double) {
            let element = screen.all.last { $0.attributes["onDrag"] != nil }!
            screen.session.event(element: element.id, name: "onDrag", arguments: "[{\"state\":\(state),\"deltaX\":\(x),\"deltaY\":\(y),\"x\":\(200 + x),\"y\":\(400 + y),\"absoluteX\":\(200 + x),\"absoluteY\":\(400 + y),\"velocityX\":0,\"velocityY\":0}]")
            screen.session.update()
        }
        // The engine counts from where it knew of the drag: its first event is of no way.
        drag(0, 0, 0); drag(1, 0, 10); drag(1, 5, 120)
        var zoomed = try #require(shape(screen))
        #expect(zoomed.number("translationY") == 120 && zoomed.number("translationX") == 5 && zoomed.number("scaleX") < 1 && zoomed.number("borderRadius") == 40)
        // Too little to go.
        drag(2, 5, 120); screen.settle()
        zoomed = try #require(shape(screen))
        #expect(zoomed.number("translationY") == 0 && zoomed.attributes["scaleX"] == nil && screen.texts.contains("page 2"))
        // Not to the left, whatever it does after that.
        drag(0, 0, 0); drag(1, -20, 5); drag(1, 200, 50)
        #expect(shape(screen)?.number("translationX") == 0)
        drag(2, 200, 50)
        drag(0, 0, 0); drag(1, 200, 50); drag(2, 200, 50)
        zoomed = try #require(shape(screen))
        #expect(zoomed.frame == place && zoomed.number("translationX") == 0)
        screen.settle()
        #expect(!screen.texts.contains("page 2"))
    }
    @Test func sheetsAndCoversGrowToo() throws {
        for (tap, close) in [("sheet", "close"), ("cover", "shut")] {
            let (screen, first, place) = start("zoom", tap)
            #expect(first.contains(place), "\(tap)")
            screen.settle()
            #expect(source(screen) == 0 && screen.texts.contains(close))
            screen.send("onTap", to: close)
            #expect(shape(screen)?.frame == place, "\(tap)")
            screen.settle()
            #expect(source(screen) == 1 && !screen.texts.contains(close))
        }
    }
    @Test func aCrossFadeMovesNothing() {
        for (tap, close) in [("card 2", "back"), ("sheet", "close"), ("cover", "shut")] {
            let (screen, _, _) = start("fade", tap)
            #expect(screen.backend.allAnimated.contains { $0.hasSuffix(".opacity") } && !screen.backend.allAnimated.contains { $0.hasSuffix(".translationX") || $0.hasSuffix(".translationY") })
            screen.settle()
            screen.send("onTap", to: close)
            screen.settle()
            #expect(!screen.texts.contains(close) && source(screen) == 1)
        }
    }
    @Test func aButtonInABarIsASource() throws {
        struct Page: View {
            @Namespace var space
            @State var isShown = false
            var body: some View {
                NavigationStack { Text("x").toolbar { ToolbarItem { Button("add", systemImage: "plus") { isShown = true } }.matchedTransitionSource(id: "add", in: space) }
                    .sheet(isPresented: $isShown) { Text("sheet").navigationTransition(.zoom(sourceID: "add", in: space)) } }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", toNamed: "add")
        #expect(screen.backend.firstFrames.contains { $0.size == CGSize(width: 44, height: 44) && $0.minX > 300 })
    }
    /// Nothing else reads what the page of a value is made of.
    @Test func aPageFollowsWhatOnlyItsMakerReads() {
        let words = PageWords()
        let screen = Screen(Self.phone) { NavigationStack(path: .constant([1])) { Text("root").navigationDestination(for: Int.self) { _ in Text(verbatim: words.word) } } }
        words.word = "two"
        screen.session.update()
        #expect(screen.texts.contains("two") && !screen.texts.contains("one"))
    }
    @Observable final class Places { var ids = [1, 2, 3]; var path: [Int] = []; var tab = 0; var isCovered = false; var direction = LayoutDirection.leftToRight }
    struct Grid: View {
        let places: Places
        @Namespace private var space
        var body: some View {
            NavigationStack(path: Binding(get: { places.path }, set: { places.path = $0 })) {
                // By their places, so that a card is another one when one before it goes.
                VStack(alignment: .leading, spacing: 0) { ForEach(places.ids.indices, id: \.self) { Color.red.frame(width: 100, height: 50).matchedTransitionSource(id: places.ids[$0], in: space) } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).toolbar(.hidden)
                    .navigationDestination(for: Int.self) { id in Text("page \(id)").navigationTransition(.zoom(sourceID: id, in: space)) }
            }.environment(\.layoutDirection, places.direction)
        }
    }
    private func large(_ screen: Screen) -> RecordingBackend.Node? { screen.backend.root!.all.first { $0.attributes["slowClipping"] as? Bool == true && $0.children.count > 0 } }
    /// The view in a place may be called otherwise than before; then what grew out of the one it was has no way back into it.
    @Test func aSourceHasOnlyTheNameThatItHasNow() throws {
        for (ids, frame) in [([2, 3], nil), ([3, 2, 1], CGRect(x: 0, y: 100, width: 100, height: 50)), ([4, 1, 2], CGRect(x: 0, y: 50, width: 100, height: 50)), ([], nil)] as [([Int], CGRect?)] {
            let places = Places(), screen = Screen(Self.phone) { Grid(places: places) }
            withAnimation { places.path = [1] }
            screen.session.update(); screen.settle()
            places.ids = ids
            screen.session.update(); screen.settle()
            withAnimation { places.path = [] }
            screen.session.update()
            let shape = try #require(large(screen))
            if let frame { #expect(shape.frame == frame && shape.attributes["opacity"] as? Double ?? 1 != 0, "\(ids)") } else { #expect(shape.frame.size == Self.phone && shape.number("opacity") == 0, "\(ids)") }
        }
    }
    /// A view on a tab that is away is not where it was drawn last.
    @Test func nothingGoesBackIntoWhatNobodySees() throws {
        struct Page: View {
            let places: Places
            @Namespace private var space
            var body: some View {
                TabView(selection: Binding(get: { places.tab }, set: { places.tab = $0 })) {
                    Tab("a", systemImage: "star", value: 0) { Color.red.frame(width: 100, height: 50).matchedTransitionSource(id: 1, in: space) }
                    Tab("b", systemImage: "star", value: 1) { Text("other") }
                }.fullScreenCover(isPresented: Binding(get: { places.isCovered }, set: { places.isCovered = $0 })) { Text("cover").navigationTransition(.zoom(sourceID: 1, in: space)) }
            }
        }
        for tab in [0, 1] {
            let places = Places(), screen = Screen(Self.phone) { Page(places: places) }, card = screen.boxes(.red)[0]
            withAnimation { places.isCovered = true }
            screen.session.update(); screen.settle()
            places.tab = tab
            screen.session.update(); screen.settle()
            withAnimation { places.isCovered = false }
            screen.session.update()
            let shape = try #require(large(screen))
            if tab == 0 { #expect(shape.frame == card) } else { #expect(shape.frame.size == Self.phone && shape.number("opacity") == 0) }
        }
    }
    private func drag(_ screen: Screen, _ state: Int, from start: CGPoint, _ x: Double, _ y: Double = 0, isMirrored: Bool = false) {
        let element = screen.all.last { $0.attributes["onDrag"] != nil }!, at = CGPoint(x: start.x + (isMirrored ? -x : x), y: start.y + y)
        screen.session.event(element: element.id, name: "onDrag",
                             arguments: "[{\"state\":\(state),\"deltaX\":\(x),\"deltaY\":\(y),\"x\":\(at.x),\"y\":\(at.y),\"absoluteX\":\(at.x),\"absoluteY\":\(at.y),\"velocityX\":0,\"velocityY\":0}]")
        screen.session.update()
    }
    /// The page gets smaller, and the finger stays on the place that it took hold of: else it would slip off the page near an edge.
    @Test func theFingerKeepsThePlaceThatItTouched() throws {
        for isMirrored in [false, true] {
            for x in [4.0, 100, 200, 396] {
                let places = Places()
                places.direction = isMirrored ? .rightToLeft : .leftToRight
                let screen = Screen(Self.phone) { Grid(places: places) }
                withAnimation { places.path = [2] }
                screen.session.update(); screen.settle()
                for (index, way) in [0.0, 20, 150, 300].enumerated() {
                    drag(screen, index == 0 ? 0 : 1, from: CGPoint(x: x, y: 500), way, way / 10, isMirrored: isMirrored)
                    guard way > 0 else { continue }
                    let shape = try #require(large(screen)), scale = shape.number("scaleX"), side = isMirrored ? -1.0 : 1
                    // The engine turns the way to the side with the language.
                    let there = 200 + (x - 200) * scale + shape.number("translationX") * side, below = 400 + 100 * scale + shape.number("translationY")
                    #expect(abs(there - (x + side * way)) < 0.01 && abs(below - (500 + way / 10)) < 0.01 && scale < 1, "from \(x) by \(way), mirrored \(isMirrored)")
                }
                drag(screen, 2, from: CGPoint(x: x, y: 500), 300, 30, isMirrored: isMirrored)
                #expect(places.path == [])
            }
        }
    }
    /// What a finger did to a page is not done to the one that takes its place.
    @Test func aPullEndsWithItsPage() {
        for next in [[2], [1, 2], [3], []] {
            let places = Places(), screen = Screen(Self.phone) { Grid(places: places) }
            withAnimation { places.path = [1] }
            screen.session.update(); screen.settle()
            for (state, way) in [(0, 0.0), (1, 200)] { drag(screen, state, from: CGPoint(x: 100, y: 400), way) }
            #expect(large(screen)?.number("translationX") != 0)
            places.path = next
            screen.session.update(); screen.settle()
            #expect(!screen.all.contains { $0.number("translationX") > 1 }, "\(next)")
            guard !next.isEmpty else { continue }
            drag(screen, 2, from: CGPoint(x: 100, y: 400), 200)
            screen.settle()
            #expect(places.path == next)
        }
    }
    /// What takes a page away is how the finger went, and not what the engine takes for its speed.
    @Test func aFingerThatGoesFarTakesThePageAlong() {
        for (step, end, goes) in [(0.06, 0.07, true), (0.12, 0.12, true), (0.01, 0.01, true), (0.06, 1, true)] {
            let places = Places(), screen = Screen(Self.phone) { Grid(places: places) }
            withAnimation { places.path = [1] }
            screen.session.update(); screen.settle()
            let element = screen.all.last { $0.attributes["onDrag"] != nil }!
            var time = 5.0
            for index in 0...8 {
                let way = Double(min(index, 7)) * 35
                screen.session.event(element: element.id, name: "onDrag", arguments: "[{\"state\":\(index == 0 ? 0 : index == 8 ? 2 : 1),\"deltaX\":\(way),\"deltaY\":0,\"x\":\(39 + way),\"y\":500,\"absoluteX\":\(39 + way),\"absoluteY\":500,\"velocityX\":\(index == 8 ? 0 : -17500),\"velocityY\":0,\"eventTime\":\(time)}]")
                screen.session.update()
                time += index == 7 ? end : step
            }
            #expect(places.path.isEmpty == goes, "\(step) \(end)")
        }
    }
}
