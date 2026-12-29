import Foundation
import Testing
@testable import SwiftUI

@MainActor struct CustomLayoutTests {
    private let small = Font.system(size: 10)
    /// Each view lower and further in than the one before.
    struct Steps: Layout {
        var by: CGFloat = 10
        struct Offset: LayoutValueKey { static let defaultValue: CGFloat = 0 }
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
            let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
            return CGSize(width: (sizes.map(\.width).max() ?? 0) + by * CGFloat(max(subviews.count - 1, 0)), height: sizes.map(\.height).reduce(0, +))
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
            var y = bounds.minY
            for (index, subview) in subviews.enumerated() {
                let size = subview.sizeThatFits(.unspecified)
                subview.place(at: CGPoint(x: bounds.minX + CGFloat(index) * by + subview[Offset.self], y: y), proposal: ProposedViewSize(size))
                y += size.height
            }
        }
    }

    @Test func aLayoutPlacesItsViews() {
        let screen = Screen {
            Steps { Color.red.frame(width: 50, height: 20); Color.blue.frame(width: 30, height: 20).layoutValue(key: Steps.Offset.self, value: 3).padding(0) }.background(Color.green)
        }
        #expect(screen.boxes(.green) == [CGRect(x: 70, y: 180, width: 60, height: 40)])
        #expect(screen.boxes(.red) == [CGRect(x: 70, y: 180, width: 50, height: 20)])
        #expect(screen.boxes(.blue) == [CGRect(x: 83, y: 200, width: 30, height: 20)])
    }

    @Test func aViewThatIsNotPlacedIsInTheMiddle() {
        struct Lazy: Layout {
            func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { CGSize(width: 100, height: 100) }
            func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
                subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY), proposal: .unspecified)
                // The last word counts.
                subviews[0].place(at: CGPoint(x: bounds.maxX, y: bounds.maxY), anchor: .bottomTrailing, proposal: .unspecified)
            }
        }
        let screen = Screen { Lazy { Color.red.frame(width: 20, height: 10); Color.blue.frame(width: 20, height: 10) } }
        #expect(screen.boxes(.red) == [CGRect(x: 130, y: 240, width: 20, height: 10)])
        #expect(screen.boxes(.blue) == [CGRect(x: 90, y: 195, width: 20, height: 10)])
    }

    @Test func guidesOfWhatIsInALayoutCount() {
        let screen = Screen { HStack(alignment: .bottom, spacing: 0) {
            Steps { Color.red.frame(width: 10, height: 40).alignmentGuide(.bottom) { _ in 15 } }
            Color.blue.frame(width: 10, height: 10)
        } }
        #expect(screen.boxes(.blue)[0].maxY - screen.boxes(.red)[0].minY == 15)
    }

    final class Counts: @unchecked Sendable { var made = 0, updated = 0 }
    struct Counting: Layout {
        let counts: Counts
        func makeCache(subviews: Subviews) -> [CGSize] { counts.made += 1; return subviews.map { $0.sizeThatFits(.unspecified) } }
        func updateCache(_ cache: inout [CGSize], subviews: Subviews) { counts.updated += 1; cache = subviews.map { $0.sizeThatFits(.unspecified) } }
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) -> CGSize { cache.first ?? .zero }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) {}
    }
    @Test func aCacheIsMadeOnceAndThenUpdated() {
        @MainActor struct Changing: View {
            let counts: Counts
            @State private var length: CGFloat = 10
            var body: some View { Counting(counts: counts) { Color.red.frame(width: length, height: 10); Button("more") { length += 5 } }.font(.system(size: 10)) }
        }
        let counts = Counts(), screen = Screen { Changing(counts: counts) }
        screen.send("onTap", toNamed: "more")
        #expect(screen.boxes(.red)[0].width == 15)
        #expect(counts.made == 1)
        #expect(counts.updated >= 1)
    }

    @Test func aStackAsALayoutIsTheStack() {
        @ViewBuilder func content() -> some View { Color.red.frame(minWidth: 20, maxHeight: 30); Spacer(); Text(verbatim: "abcd").font(.system(size: 10)); Divider(); Color.blue.frame(width: 20, height: 15) }
        func boxes(_ screen: Screen) -> [CGRect] { screen.boxes(.red) + screen.boxes(.blue) + screen.boxes(.separator) + [screen.text("abcd")] }
        #expect(boxes(Screen { HStack(alignment: .top, spacing: 3) { content() } }) == boxes(Screen { HStackLayout(alignment: .top, spacing: 3) { content() } }))
        #expect(boxes(Screen { VStack(alignment: .trailing) { content() } }) == boxes(Screen { VStackLayout(alignment: .trailing) { content() } }))
        #expect(boxes(Screen { ZStack(alignment: .bottomLeading) { content() } }) == boxes(Screen { ZStackLayout(alignment: .bottomLeading) { content() } }))
    }

    @Test func anotherLayoutKeepsTheViews() {
        struct Counter: View { @State private var count = 0; var body: some View { Button("count \(count)") { count += 1 } } }
        struct Turning: View {
            @State private var isDown = false
            var body: some View {
                let layout = isDown ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
                layout { Counter(); Button("turn") { isDown.toggle() } }.font(.system(size: 10))
            }
        }
        let screen = Screen { Turning() }
        screen.send("onTap", to: "count 0")
        #expect(screen.text("count 1").midY == screen.text("turn").midY)
        screen.send("onTap", to: "turn")
        #expect(screen.text("count 1").maxY <= screen.text("turn").minY)
        #expect(screen.text("count 1").midX == screen.text("turn").midX)
        #expect(screen.backend.created == 0)
    }

    @Test func spacingIsTheLargerWish() {
        #expect(ViewSpacing().distance(to: ViewSpacing(), along: .horizontal) == 8)
        #expect(ViewSpacing.zero.distance(to: ViewSpacing(), along: .vertical) == 8)
        #expect(ViewSpacing.zero.distance(to: .zero, along: .vertical) == 0)
        #expect(ViewSpacing.zero.union(ViewSpacing(), edges: .top).distance(to: .zero, along: .vertical) == 0)
    }

    @Test func theFirstThatFitsIsShown() {
        @ViewBuilder func texts() -> some View { Text(verbatim: String(repeating: "a", count: 50)); Text(verbatim: String(repeating: "b", count: 30)); Text(verbatim: "c") }
        #expect(Screen { ViewThatFits { texts() }.font(small) }.texts == [String(repeating: "b", count: 30)])
        #expect(Screen { ViewThatFits { texts() }.font(small).frame(width: 2) }.texts == ["c"])
        #expect(Screen { ViewThatFits(in: .vertical) { texts() }.font(small) }.texts == [String(repeating: "a", count: 50)])
        // A height that does not fit counts too, unless only the width is asked for.
        #expect(Screen { ViewThatFits { Color.red.frame(width: 10, height: 90); Color.blue.frame(width: 10, height: 10) }.frame(height: 50) }.boxes(.blue).count == 1)
        #expect(Screen { ViewThatFits(in: .horizontal) { Color.red.frame(width: 10, height: 90); Color.blue.frame(width: 10, height: 10) }.frame(height: 50) }.boxes(.red).count == 1)
    }
}

@MainActor struct GridTests {
    private func box(_ color: Color, _ width: CGFloat, _ height: CGFloat = 10) -> some View { color.frame(width: width, height: height) }

    @Test func cellsStandInColumns() {
        let screen = Screen { Grid(alignment: .topLeading, horizontalSpacing: 5, verticalSpacing: 7) {
            GridRow { box(.red, 20); box(.blue, 30, 25) }
            GridRow { box(.red, 40); box(.blue, 10) }
        }.background(Color.green) }
        #expect(screen.boxes(.green) == [CGRect(x: 62.5, y: 179, width: 75, height: 42)])
        #expect(screen.boxes(.red).map(\.origin) == [CGPoint(x: 62.5, y: 179), CGPoint(x: 62.5, y: 211)])
        #expect(screen.boxes(.blue).map(\.origin) == [CGPoint(x: 107.5, y: 179), CGPoint(x: 107.5, y: 211)])
    }

    @Test func flexibleColumnsShareTheRest() {
        let screen = Screen { Grid(horizontalSpacing: 0, verticalSpacing: 0) { GridRow { Color.red; box(.green, 50, 50); Color.blue } } }
        #expect(screen.boxes(.red) == [CGRect(x: 0, y: 0, width: 75, height: 400)])
        #expect(screen.boxes(.blue) == [CGRect(x: 125, y: 0, width: 75, height: 400)])
    }

    @Test func aViewInNoRowSpansAll() {
        let screen = Screen { Grid(horizontalSpacing: 10, verticalSpacing: 0) {
            GridRow { box(.red, 20); box(.red, 20) }
            box(.blue, 90)
        } }
        // It makes both columns wider by the same.
        #expect(screen.boxes(.blue).map(\.minX) == [55])
        #expect(screen.boxes(.red).map(\.midX) == [75, 125])
        let line = Screen { Grid(horizontalSpacing: 0, verticalSpacing: 0) { GridRow { box(.red, 20); box(.red, 20) }; Divider().gridCellUnsizedAxes(.horizontal) }.background(Color.green) }
        #expect(line.boxes(.green)[0].width == 40)
        #expect(line.boxes(.separator)[0].width == 40)
    }

    @Test func cellsSayWhereTheyStand() {
        let screen = Screen { Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow(alignment: .bottom) { box(.red, 10).gridColumnAlignment(.trailing); box(.green, 20, 40) }
            GridRow { box(.blue, 50, 30); box(.orange, 4, 4).gridCellAnchor(.topTrailing) }
            GridRow { box(.purple, 10).gridCellColumns(2) }
        } }
        let left: CGFloat = 65
        #expect(screen.boxes(.red).map(\.origin) == [CGPoint(x: left + 40, y: 190)])
        #expect(screen.boxes(.orange) == [CGRect(x: left + 66, y: 200, width: 4, height: 4)])
        // Two columns wide, it stands where the guide of the first is in all of its cell.
        #expect(screen.boxes(.purple).map(\.minX) == [left + 60])
    }

    @Test func aCellInSeveralColumnsGoesByAPoint() {
        let screen = Screen { Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow { box(.red, 50).gridColumnAlignment(.trailing); box(.red, 50) }
            GridRow { box(.blue, 10).gridCellColumns(2).alignmentGuide(.trailing) { _ in -20 } }
            box(.green, 10).alignmentGuide(.trailing) { _ in -20 }
        } }
        // Its own guides have no say.
        #expect(screen.boxes(.blue).map(\.minX) == [140])
        #expect(screen.boxes(.green).map(\.minX) == [140])
    }

    @Test func whatIsOnARowIsOnItsCells() {
        let screen = Screen { Grid(horizontalSpacing: 0, verticalSpacing: 0) { GridRow { box(.red, 10); box(.red, 10); EmptyView() }.padding(5) } }
        #expect(screen.boxes(.red).map(\.minX) == [85, 105])
        // Outside of a grid it is a group.
        #expect(Screen { VStack(spacing: 0) { GridRow { box(.red, 10); box(.red, 10) } } }.boxes(.red).map(\.minY) == [190, 200])
    }

    @Test func linesOfTextMeetInARow() {
        let screen = Screen { Grid(horizontalSpacing: 0) { GridRow(alignment: .firstTextBaseline) { Text(verbatim: "a").font(.system(size: 30)); Text(verbatim: "b").font(.system(size: 10)) } } }
        #expect(screen.text("a").minY + 24 == screen.text("b").minY + 8)
    }
}
