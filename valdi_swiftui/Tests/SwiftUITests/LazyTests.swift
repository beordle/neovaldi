import Foundation
import Testing
@testable import SwiftUI

@MainActor struct LazyTests {
    private struct Row: View {
        let log: Log, number: Int
        var height: CGFloat = 40
        var body: some View { let _ = log.lines.append("\(number)"); Text(verbatim: "row \(number)").frame(height: height).id("named \(number)") }
    }
    /// How high all of it is, as far as that is known.
    private func length(_ screen: Screen) -> CGFloat { screen.all.first { $0.name == "scroll" }!.children[0].frame.height }

    @Test func onlyWhatIsInSightIsMade() {
        let log = Log()
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { ForEach(0..<10_000) { Row(log: log, number: $0) } } } }
        #expect(log.lines.count < 30)
        #expect(length(screen) == 400_000)
        #expect(screen.text("row 3").midY == 140)
        screen.scroll(to: CGPoint(x: 0, y: 100_000))
        #expect(log.lines.count < 60)
        #expect(screen.text("row 2500").minY < 100_040)
        #expect(!screen.texts.contains("row 3"))
        screen.scroll(to: .zero)
        #expect(screen.text("row 3").midY == 140)
    }

    @Test func aStepOfAScrollLaysOutNothingNew() {
        let log = Log()
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { ForEach(0..<100) { Row(log: log, number: $0) } } } }
        let batches = screen.backend.batches
        screen.scroll(to: CGPoint(x: 0, y: 30))
        #expect(screen.backend.batches == batches)
        screen.scroll(to: CGPoint(x: 0, y: 300))
        #expect(screen.backend.batches == batches + 1)
    }

    @Test func heightsThatAreNotTheSameAreLearnt() {
        let log = Log()
        let screen = Screen { ScrollView { LazyVStack(alignment: .leading, spacing: 10) { ForEach(0..<12) { Row(log: log, number: $0, height: $0 % 2 == 0 ? 20 : 60) } } } }
        // All of them are known or in reach.
        #expect(screen.text("row 1").midY == 60)
        screen.scroll(to: CGPoint(x: 0, y: 190))
        #expect(abs(length(screen) - 590) < 0.01)
    }

    @Test func stateStaysWithARowThatWentOutOfSight() {
        struct Counter: View { let number: Int; @State private var count = 0; var body: some View { Button("\(number): \(count)") { count += 1 }.frame(height: 40) } }
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { ForEach(0..<1000) { Counter(number: $0) } } } }
        screen.send("onTap", to: "0: 0")
        screen.scroll(to: CGPoint(x: 0, y: 8000))
        #expect(!screen.texts.contains("0: 1"))
        screen.scroll(to: .zero)
        #expect(screen.texts.contains("0: 1"))
    }

    @Test func aScrollReachesWhatIsNotMadeYet() {
        let log = Log()
        struct Jump: View {
            let log: Log
            var body: some View {
                ScrollViewReader { proxy in
                    VStack(spacing: 0) {
                        Button("go") { proxy.scrollTo(500, anchor: .top) }.frame(height: 40)
                        ScrollView { LazyVStack(spacing: 0) { ForEach(0..<1000) { Row(log: log, number: $0, height: $0 < 20 ? 40 : 50) } } }
                    }
                }
            }
        }
        let screen = Screen { Jump(log: log) }
        screen.send("onTap", to: "go")
        #expect(screen.texts.contains("row 500"))
        guard screen.texts.contains("row 500") else { return }
        #expect(log.lines.count < 80)
        let scroll = screen.all.first { $0.name == "scroll" }!, there = scroll.number("contentOffsetY")
        #expect(abs(screen.text("row 500").midY - 25 - scroll.place.minY - there) < 1)
    }

    /// The usual end of a chat, and other views with a name of their own.
    @Test func aScrollReachesNamedViewsOutOfSight() {
        struct Jump<Rows: View>: View {
            let id: String
            @ViewBuilder let rows: Rows
            var body: some View { ScrollViewReader { proxy in VStack(spacing: 0) { Button("go") { proxy.scrollTo(id, anchor: .top) }.frame(height: 40); ScrollView { LazyVStack(spacing: 0) { rows } } } } }
        }
        func offset<Rows: View>(_ id: String, before: CGFloat? = nil, @ViewBuilder _ rows: @escaping () -> Rows) -> CGFloat {
            let screen = Screen { Jump(id: id, rows: rows) }
            if let before { screen.scroll(to: CGPoint(x: 0, y: before)) }
            screen.send("onTap", to: "go")
            return screen.all.first { $0.name == "scroll" }!.number("contentOffsetY")
        }
        // Its last screen is 360 high.
        #expect(abs(offset("bottom") { ForEach(0..<50) { _ in Color.red.frame(height: 100) }; Color.green.frame(height: 10).id("bottom") } - 4650) < 0.1)
        #expect(abs(offset("head") { ForEach(0..<50) { _ in Color.red.frame(height: 100) }; Section { Color.blue.frame(height: 900) } header: { Color.green.frame(height: 10).id("head") } } - 5000) < 0.1)
        // One that was made and went, deep in its row.
        #expect(abs(offset("in 1", before: 3000) { ForEach(0..<50) { index in HStack { Color.red; Color.blue.id("in \(index)") }.frame(height: 100) } } - 100) < 0.1)
// A part of something else. How long the rows are together is only guessed here, but it shows at the top.
        let screen = Screen { Jump(id: "part") { Group(subviews: Group { ForEach(0..<50) { _ in Color.red.frame(height: 100) }; Color.green.frame(height: 900).id("part") }) { $0 } } }
        screen.send("onTap", to: "go")
        let scroll = screen.all.first { $0.name == "scroll" }!
        #expect(screen.boxes(.green).map { abs($0.minY - scroll.place.minY - scroll.number("contentOffsetY")) < 0.1 } == [true])
    }

    @Test func gridsAreLazyToo() {
        let log = Log()
        let screen = Screen { ScrollView { LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) { ForEach(0..<5000) { Row(log: log, number: $0) } } } }
        #expect(log.lines.count < 60)
        #expect(length(screen) == 100_000)
        #expect(screen.text("row 1").midX == 150)
        #expect(screen.text("row 2").midY == 60)
    }

    @Test func columnsOfNoWidthAreOne() {
        #expect(Screen { LazyVGrid(columns: [GridItem(.adaptive(minimum: 0), spacing: 0)]) { Color.red.frame(height: 10) } }.boxes(.red).map(\.width) == [200])
        #expect(GridItem.columns([GridItem(.adaptive(minimum: 5), spacing: -5)], in: 100).count == 1)
        #expect(GridItem.columns([GridItem(.adaptive(minimum: 1e-12), spacing: 0)], in: 100).count == 100)
        #expect(GridItem.columns([GridItem(.adaptive(minimum: 0), spacing: 0)], in: 0).count == 1)
    }

    @Test func rowsOfAGridGoAcross() {
        let screen = Screen { ScrollView(.horizontal) { LazyHGrid(rows: [GridItem(.fixed(30), spacing: 10), GridItem(.fixed(50))], spacing: 5) {
            ForEach(0..<4) { index in Color.red.frame(width: index == 0 ? 60 : 20, height: 20) } } } }
        #expect(screen.boxes(.red) == [CGRect(x: 0, y: 160, width: 60, height: 20), CGRect(x: 20, y: 210, width: 20, height: 20),
                                       CGRect(x: 65, y: 160, width: 20, height: 20), CGRect(x: 65, y: 210, width: 20, height: 20)])
    }

    @Test func aRowOfViewsIsLazyAcross() {
        let log = Log()
        let screen = Screen { ScrollView(.horizontal) { LazyHStack(alignment: .top, spacing: 0) { ForEach(0..<1000) { Row(log: log, number: $0).frame(width: 50) } } } }
        #expect(log.lines.count < 20)
        #expect(screen.text("row 2").midX == 125)
        screen.scroll(to: CGPoint(x: 5000, y: 0))
        #expect(screen.texts.contains("row 100"))
    }

    @Test func headersStayAtTheTop() {
        let screen = Screen { ScrollView { LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders, .sectionFooters]) {
            ForEach(0..<3) { section in Section { ForEach(0..<10) { Color.red.frame(height: 40).id($0) } } header: { Text(verbatim: "head \(section)").frame(height: 20) } footer: { Text(verbatim: "foot \(section)").frame(height: 30) } }
        } } }
        let scroll = screen.all.first { $0.name == "scroll" }!
        #expect(scroll.attributes["nativeStickyEnabled"] as? Bool == true)
        let header = screen.all.filter { $0.attributes["stickyPosition"] as? String == "top" }
        // The engine moves it within its parent, which is the section.
        #expect(header[0].parent!.place == CGRect(x: 0, y: 0, width: 200, height: 450))
        #expect(screen.text("foot 0").midY == 385)
        screen.scroll(to: CGPoint(x: 0, y: 30))
        #expect(screen.text("foot 0").midY == 415)
        screen.scroll(to: CGPoint(x: 0, y: 200))
        #expect(screen.text("foot 0").midY == 435)
    }

    /// Under a bar what goes on is blurred once it does, and behind the header that stays below the bar.
    @Test func whatGoesOnUnderABarIsBlurred() {
        let screen = Screen(CGSize(width: 400, height: 800)) { NavigationStack { ScrollView { LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
            ForEach(0..<9) { section in Section { Color.red.frame(height: 200) } header: { Text(verbatim: "head \(section)").frame(height: 20) } }
        } }.navigationTitle("page").navigationBarTitleDisplayMode(.inline) } }
        func blurs() -> [CGRect] { screen.all.filter { $0.name == "ValdiVariableBlurView" }.map(\.place) }
        #expect(blurs().isEmpty)
        screen.scroll(to: CGPoint(x: 0, y: 30))
        #expect(blurs().count == 2 && blurs().contains(CGRect(x: 0, y: 0, width: 400, height: 54)) && blurs().contains { $0.height == 20 && $0.width == 400 })
        // The next header takes over where the section ends.
        let first = screen.all.first { $0.name == "ValdiVariableBlurView" }!.id
        screen.scroll(to: CGPoint(x: 0, y: 230))
        #expect(blurs().count == 2 && screen.all.first { $0.name == "ValdiVariableBlurView" }!.id != first)
        screen.scroll(to: .zero)
        #expect(blurs().isEmpty)
    }

    @Test func outsideOfAScrollViewAllIsMade() {
        #expect(Screen { LazyVStack(spacing: 0) { ForEach(0..<50) { _ in Color.red.frame(height: 40) } } }.boxes(.red).count == 50)
    }

    @Test func aListOfNothingAndOfWhatChanges() {
        struct Changing: View { @State private var count = 0
            var body: some View { ScrollView { Button("more") { count += 1 }.frame(height: 40); LazyVStack(spacing: 0) { ForEach(0..<count, id: \.self) { Text(verbatim: "row \($0)").frame(height: 40) } } } } }
        let screen = Screen { Changing() }
        #expect(screen.texts == ["more"])
        screen.send("onTap", to: "more")
        screen.send("onTap", to: "more")
        #expect(screen.texts == ["more", "row 0", "row 1"])
        #expect(screen.text("row 1").midY - screen.text("row 0").midY == 40)
    }

    @Test func sectionsAreLazyToo() {
        let log = Log()
        struct Named: Identifiable { let number: Int; var id: String { "section \(number)" } }
        struct Sections: View {
            let log: Log
            var body: some View { ScrollViewReader { proxy in VStack(spacing: 0) {
                Button("go") { proxy.scrollTo("section 49", anchor: .top) }.frame(height: 30)
                ScrollView { LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) { ForEach((0..<100).map { Named(number: $0) }) { section in
                    Section { ForEach(0..<100) { Row(log: log, number: section.number * 100 + $0) } } header: { Text(verbatim: "head \(section.number)").frame(height: 40) }
                } } }.frame(height: 300)
            } } }
        }
        let screen = Screen { Sections(log: log) }
        #expect(log.lines.count < 60, "\(log.lines.count)")
        #expect(abs(length(screen) - 404_000) < 1)
        screen.send("onTap", to: "go")
        #expect(abs(screen.all.first { $0.name == "scroll" }!.number("contentOffsetY") - 197_960) < 1)
        #expect(screen.texts.contains("row 4900"))
        #expect(log.lines.count < 180, "\(log.lines.count)")
    }

    @Test func aRowThatIsTakenAwayAboveMovesTheOthers() {
        struct Rows: View { @State private var rows = Array(0..<200)
            var body: some View { VStack(spacing: 0) { Button("less") { rows.removeFirst() }; ScrollView { LazyVStack(spacing: 0) { ForEach(rows, id: \.self) { Text(verbatim: "row \($0)").frame(height: 40) } } }.frame(height: 200) } } }
        let screen = Screen { Rows() }
        screen.scroll(to: CGPoint(x: 0, y: 2000))
        let before = screen.text("row 51").minY
        screen.send("onTap", to: "less")
        #expect(screen.text("row 51").minY == before - 40)
        #expect(abs(length(screen) - 7960) < 0.1)
    }
}
