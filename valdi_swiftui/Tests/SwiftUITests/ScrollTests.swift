import Foundation
import Testing
@testable import SwiftUI

/// Where scroll views stand, are sent and come to rest.
@MainActor struct ScrollTests {
    private func scroll(_ screen: Screen) -> RecordingBackend.Node { screen.all.first { $0.name == "scroll" }! }
    private func tell(_ screen: Screen, _ event: String, _ x: Double, _ y: Double, _ speed: Double = 0) {
        screen.session.event(element: scroll(screen).id, name: event, arguments: #"[{"x":\#(x),"y":\#(y),"velocityX":\#(speed),"velocityY":\#(speed)}]"#)
        screen.session.update()
    }
    private func offset(_ screen: Screen, _ name: String = "contentOffsetY") -> Double? { (scroll(screen).attributes[name] as? NSNumber)?.doubleValue }

    @Test func aPositionSendsAndIsTold() {
        struct Page: View {
            @State var position: Int?
            var body: some View {
                VStack(spacing: 0) {
                    Button("at \(position ?? -1)") { position = 7 }.frame(height: 100)
                    ScrollView { VStack(spacing: 0) { ForEach(0..<20, id: \.self) { Color.red.frame(height: 100).id($0) } }.scrollTargetLayout() }.scrollPosition(id: $position)
                }
            }
        }
        let screen = Screen { Page() }
        screen.send("onTap", to: "at -1")
        #expect(offset(screen) == 500 && screen.texts.contains("at 7"))
        tell(screen, "onDragStart", 0, 500)
        tell(screen, "onScroll", 0, 260)
        #expect(screen.texts.contains("at 3"))
        #expect(offset(screen) == 500, "what the user does is not sent back")
    }
    @Test func aScrollPositionGoesToEdgesAndPoints() {
        struct Page: View {
            @State var position = ScrollPosition(edge: .bottom)
            var body: some View {
                VStack(spacing: 0) {
                    HStack { Button("top") { position.scrollTo(edge: .top) }; Button("point") { position.scrollTo(y: 120) }; Text(verbatim: "\(position.isPositionedByUser)") }.frame(height: 100)
                    ScrollView { Color.red.frame(height: 1000) }.scrollPosition($position)
                }
            }
        }
        let screen = Screen { Page() }
        #expect(offset(screen) == 700)
        screen.send("onTap", to: "top")
        #expect(offset(screen) == 0)
        screen.send("onTap", to: "point")
        #expect(offset(screen) == 120 && screen.texts.contains("false"))
        tell(screen, "onDragStart", 0, 120)
        #expect(screen.texts.contains("true"))
        screen.send("onTap", to: "point")
        // The same place again is another value for the engine.
        #expect(offset(screen) != 120 && abs(offset(screen)! - 120) < 0.02)
    }
    /// What the engine tells of the two ways to move a scroll view: only a finger is told of when it comes and goes.
    enum Hand: CaseIterable { case finger, wheel }
    private func move(_ screen: Screen, _ hand: Hand, to y: Double) {
        if hand == .finger { tell(screen, "onDragStart", 0, offset(screen) ?? 0) }
        tell(screen, "onScroll", 0, y)
        if hand == .finger { tell(screen, "onDragEnd", 0, y) }
        tell(screen, "onScrollEnd", 0, y)
    }
    @Test(arguments: Hand.allCases) func whatIsReadStaysAsMoreComes(_ hand: Hand) {
        struct Page: View {
            @State var count = 10
            var body: some View { VStack(spacing: 0) { Button("more") { count += 5 }.frame(height: 100); ScrollView { Color.red.frame(height: CGFloat(count) * 100) }.defaultScrollAnchor(.bottom) } }
        }
        let screen = Screen { Page() }
        #expect(offset(screen) == 700)
        // The engine counts in whole pixels, which is nobody's doing.
        tell(screen, "onScroll", 0, 699.6)
        screen.send("onTap", to: "more")
        #expect(offset(screen) == 1200)
        move(screen, hand, to: 200)
        screen.send("onTap", to: "more")
        #expect(offset(screen) == 1200, "the reader is not sent back to the end")
    }
    @Test(arguments: Hand.allCases) func aPositionFollowsTheUser(_ hand: Hand) {
        struct Page: View {
            @State var row: Int?
            var body: some View {
                VStack(spacing: 0) {
                    Text(verbatim: "at \(row ?? -1)").frame(height: 100)
                    ScrollView { VStack(spacing: 0) { ForEach(0..<20, id: \.self) { Color.red.frame(height: 100).id($0) } }.scrollTargetLayout() }.scrollPosition(id: $row)
                }
            }
        }
        let screen = Screen { Page() }
        move(screen, hand, to: 260)
        #expect(screen.texts.contains("at 3"))
    }
    @Test(arguments: Hand.allCases) func aPositionBringsBackWhatTheUserMoved(_ hand: Hand) {
        struct Page: View {
            @State var position = ScrollPosition(edge: .top)
            var body: some View {
                VStack(spacing: 0) {
                    HStack { Button("top") { position.scrollTo(edge: .top) }; Text(verbatim: "\(position.isPositionedByUser)") }.frame(height: 100)
                    ScrollView { Color.red.frame(height: 1000) }.scrollPosition($position)
                }
            }
        }
        let screen = Screen { Page() }
        #expect(screen.texts.contains("false") && offset(screen) == nil)
        for _ in 0..<2 {
            move(screen, hand, to: 200)
            #expect(screen.texts.contains("true"))
            let before = offset(screen)
            screen.send("onTap", to: "top")
            // Another value than before, or the engine would not hear of it.
            #expect(screen.texts.contains("false") && offset(screen) != before && abs(offset(screen) ?? 200) < 0.02)
        }
    }
    @MainActor private final class Phases { var all: [ScrollPhase] = [] }
    @Test func goingWhereItIsIsNoAnimation() {
        let phases = Phases()
        let screen = Screen {
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    Button("near") { withAnimation { proxy.scrollTo(1) } }.frame(height: 50)
                    Button("far") { withAnimation { proxy.scrollTo(9) } }.frame(height: 50)
                    ScrollView { VStack(spacing: 0) { ForEach(0..<20, id: \.self) { Color.red.frame(height: 100).id($0) } } }.onScrollPhaseChange { _, new in phases.all.append(new) }
                }
            }
        }
        // The engine tells nothing of an offset that it already has.
        screen.send("onTap", to: "near")
        #expect(phases.all.isEmpty)
        screen.send("onTap", to: "far")
        #expect(phases.all == [.animating])
        tell(screen, "onScroll", 0, 300)
        tell(screen, "onScroll", 0, 700)
        tell(screen, "onScrollEnd", 0, 700)
        #expect(phases.all == [.animating, .idle])
        screen.send("onTap", to: "far")
        #expect(phases.all == [.animating, .idle])
    }
    @Test func eachAxisArrivesByItself() {
        let phases = Phases()
        let screen = Screen {
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    Button("go") { withAnimation { proxy.scrollTo(5) } }.frame(height: 50)
                    ScrollView([.horizontal, .vertical]) { HStack(spacing: 0) { ForEach(0..<10, id: \.self) { Color.red.frame(width: 100, height: 1000).id($0) } } }.onScrollPhaseChange { _, new in phases.all.append(new) }
                }
            }
        }
        screen.send("onTap", to: "go")
        #expect(phases.all == [.animating])
        let sideways = screen.all.filter { $0.name == "scroll" }[1]
        for event in ["onScroll", "onScrollEnd"] {
            screen.session.event(element: sideways.id, name: event, arguments: #"[{"x":400,"y":0}]"#)
            screen.session.update()
        }
        #expect(phases.all == [.animating, .idle])
    }
    @Test func aScrollViewComesToRestAtItsTargets() {
        let screen = Screen { ScrollView(.horizontal) { HStack(spacing: 10) { ForEach(0..<10, id: \.self) { Color.red.frame(width: 90, height: 50).id($0) } }.scrollTargetLayout() }.scrollTargetBehavior(.viewAligned) }
        tell(screen, "onDragStart", 0, 0)
        tell(screen, "onScroll", 130, 0)
        tell(screen, "onDragEnd", 130, 0)
        #expect(offset(screen, "contentOffsetX") == 100)
        tell(screen, "onDragStart", 100, 0)
        tell(screen, "onScroll", 130, 0)
        tell(screen, "onDragEnd", 130, 0, 500)
        #expect(offset(screen, "contentOffsetX")! > 200)
    }
    @Test func pagesAreTheEnginesWhereItCan() {
        #expect(scroll(Screen { ScrollView { Color.red.frame(height: 1000) }.scrollTargetBehavior(.paging) }).attributes["pagingEnabled"] as? Bool == true)
    }
    @Test func someOfWhatIsSaidOfAScrollViewIsSaidOfThoseInIt() {
        let screen = Screen { ScrollView { ScrollView(.horizontal) { Text(verbatim: "a") } }.scrollDisabled(true).scrollIndicators(.hidden).scrollClipDisabled().scrollBounceBehavior(.basedOnSize) }
        let all = screen.all.filter { $0.name == "scroll" }
        #expect(all[0].attributes["scrollEnabled"] as? Bool == false && all[1].attributes["scrollEnabled"] as? Bool == false)
        #expect(all[0].attributes["slowClipping"] as? Bool == false && all[1].attributes["slowClipping"] as? Bool == false)
        #expect(all[0].attributes["bouncesVerticalWithSmallContent"] as? Bool == false)
    }
    @Test func anAnchorSaysWhereItBegins() {
        #expect(offset(Screen { ScrollView { Color.red.frame(height: 1000) }.defaultScrollAnchor(.bottom) }) == 600)
        #expect(Screen { ScrollView { Color.red.frame(height: 100) }.defaultScrollAnchor(.bottom, for: .alignment) }.boxes(.red)[0].minY == 300)
        struct Growing: View { @State var count = 10; var body: some View { ScrollView { Button("more") { count += 5 }; Color.red.frame(height: CGFloat(count) * 100) }.defaultScrollAnchor(.bottom) } }
        let screen = Screen { Growing() }
        let before = offset(screen)!
        screen.session.event(element: screen.all.first { $0.attributes["onTap"] != nil }!.id, name: "onTap", arguments: "[{}]")
        screen.session.update()
        #expect(offset(screen) == before + 500)
    }
    @Test func whoWaitsForItIsToldHowItScrolls() {
        final class Log { var lines: [String] = [] }
        let log = Log()
        let screen = Screen {
            ScrollView { Color.red.frame(height: 500).onScrollVisibilityChange(threshold: 0.5) { log.lines.append("seen \($0)") }; Color.blue.frame(height: 1000) }
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 100 } action: { log.lines.append("\($0) \($1)") }
                .onScrollPhaseChange { log.lines.append("\($0) \($1)") }
        }
        #expect(log.lines == ["seen true"])
        log.lines = []
        tell(screen, "onDragStart", 0, 0)
        tell(screen, "onScroll", 0, 50)
        tell(screen, "onScroll", 0, 150)
        tell(screen, "onDragEnd", 0, 150)
        tell(screen, "onScroll", 0, 400)
        tell(screen, "onScrollEnd", 0, 400)
        #expect(log.lines == ["idle interacting", "false true", "interacting decelerating", "seen false", "decelerating idle"])
    }
    @Test func pulledDownItRefreshes() async throws {
        struct Page: View {
            @State var count = 0
            let gate: AsyncStream<Void>
            var body: some View { ScrollView { Text(verbatim: "count \(count)") }.refreshable { for await _ in gate { break }; count += 1 } }
        }
        let (gate, open) = AsyncStream<Void>.makeStream()
        let screen = Screen { Page(gate: gate) }
        let place = screen.text("count 0").minY
        tell(screen, "onDragStart", 0, 0)
        tell(screen, "onScroll", 0, -40)
        tell(screen, "onDragEnd", 0, -40)
        #expect(screen.text("count 0").minY == place)
        tell(screen, "onDragStart", 0, 0)
        tell(screen, "onScroll", 0, -90)
        tell(screen, "onDragEnd", 0, -90)
        // It waits below the spinner.
        #expect(screen.text("count 0").minY == place + 60)
        open.yield()
        for _ in 0..<100 where !(screen.texts.contains("count 1") && screen.text("count 1").minY == place) { try await Task.sleep(for: .milliseconds(5)); screen.session.update() }
        #expect(screen.text("count 1").minY == place)
    }
    /// The bars light up where they are, for a moment.
    @Test func theBarsFlash() {
        @MainActor struct Page: View {
            var onAppear = false, shows = ScrollIndicatorVisibility.automatic, tall: CGFloat = 1000
            @State var count = 0
            var body: some View {
                VStack(spacing: 0) {
                    Button("flash") { count += 1 }
                    ScrollView { Color.red.frame(height: tall) }.frame(height: 400).scrollIndicators(shows).scrollIndicatorsFlash(onAppear: onAppear).scrollIndicatorsFlash(trigger: count)
                }
            }
        }
        func bars(_ screen: Screen) -> [RecordingBackend.Node] { screen.backend.root!.all.filter { $0.frame.width == ScrollBar.thickness } }
        let quiet = Screen(CGSize(width: 300, height: 500)) { Page() }
        #expect(bars(quiet).isEmpty)
        for _ in 0..<2 {
            quiet.send("onTap", to: "flash")
            #expect(bars(quiet).count == 1)
            #expect(bars(quiet).first.map { $0.frame.minX == 300 - ScrollBar.fromEdge && ($0.start["opacity"] as? Double ?? 0) == ScrollBar.flash } == true)
            quiet.settle()
            #expect(bars(quiet).isEmpty)
        }
        let first = Screen(CGSize(width: 300, height: 500)) { Page(onAppear: true) }
        #expect(bars(first).count == 1)
        // One that is hidden, or has nothing to scroll, does not.
        for page in [Page(shows: .hidden), Page(tall: 100)] {
            let screen = Screen(CGSize(width: 300, height: 500)) { page }
            screen.send("onTap", to: "flash")
            #expect(bars(screen).isEmpty)
        }
        #expect(ScrollBar.place(extent: 400, less: 0, range: 600, offset: 0)?.lowerBound == 6)
        #expect(ScrollBar.place(extent: 400, less: 0, range: 600, offset: 600)?.upperBound == 394)
    }
}
