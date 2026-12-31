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
            screen.session.event(element: element.id, name: "onDrag", arguments: "[{\"state\":\(state),\"deltaX\":\(x),\"deltaY\":\(y),\"velocityX\":0,\"velocityY\":0}]")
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
}
