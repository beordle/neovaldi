import Foundation
import Testing
@testable import SwiftUI

/// The numbers are what SwiftUI on iOS gives for the same view, with a text of `n` characters `5n` wide and 10 high.
@MainActor struct LayoutTests {
    let small = Font.system(size: 10)

    @Test func spacerPushesApart() {
        let screen = Screen { HStack { Text(verbatim: "ab"); Spacer(); Text(verbatim: "cd") }.font(small) }
        #expect(screen.text("ab") == CGRect(x: 0, y: 195, width: 10, height: 10))
        #expect(screen.text("cd").maxX == 200)
    }

    @Test func dividersStandAcrossTheirStack() {
        let row = Screen { HStack(spacing: 0) { Color.red.frame(width: 50, height: 20); Divider().frame(height: 18); Divider().padding(.horizontal, 4) }.frame(height: 40) }
        #expect(row.boxes(.separator).map(\.size) == [CGSize(width: 0.5, height: 18), CGSize(width: 0.5, height: 40)])
        let column = Screen { VStack(spacing: 0) { Color.red.frame(height: 20); Divider(); HStack { VStack { Divider() } } } }
        #expect(column.boxes(.separator).map(\.size) == [CGSize(width: 200, height: 0.5), CGSize(width: 200, height: 0.5)])
        #expect(Screen { ZStack { Divider() } }.boxes(.separator).map(\.size) == [CGSize(width: 200, height: 0.5)])
    }

    @Test func aSpacerTakesWhatTheOthersLeave() {
        let screen = Screen { HStack(spacing: 0) { Color.red.frame(minWidth: 10, maxWidth: 150); Spacer(); Color.blue.frame(width: 20) } }
        #expect(screen.boxes(.red).map(\.width) == [150])
        #expect(screen.boxes(.blue).map(\.minX) == [180])
        // Something that takes all it can leaves a spacer the least it needs.
        let full = Screen { HStack(spacing: 0) { Color.red; Spacer(); Color.blue.frame(width: 20) } }
        #expect(full.boxes(.red).map(\.width) == [172])
    }

    @Test func whatFillsItsStackFillsItInOthersToo() {
        // The outer stack asks each how much it would take of an endless height.
        let fill = Color.red.frame(maxWidth: .infinity, maxHeight: .infinity)
        let box = Color.blue.frame(height: 50)
        let filled = [CGRect(x: 0, y: 50, width: 200, height: 300)]
        #expect(Screen { VStack(spacing: 0) { box; HStack(spacing: 0) { fill }; box } }.boxes(.red) == filled)
        #expect(Screen { VStack(spacing: 0) { box; ZStack(alignment: .bottom) { HStack(spacing: 0) { fill } }; box } }.boxes(.red) == filled)
        #expect(Screen { VStack(spacing: 0) { box; HStack(alignment: .top) { ZStack { fill } }.overlay { Color.green }; box } }.boxes(.red) == filled)
    }

    @Test func theWindowLooksAsItsViewPrefers() {
        let background = { (screen: Screen) in screen.all[0].attributes["background"] as? String }
        let dark = Screen { Text(verbatim: "a").preferredColorScheme(.dark) }
        #expect(background(dark) == Color.black.resolved(in: EnvironmentValues()).css)
        #expect(background(Screen { Text(verbatim: "a").preferredColorScheme(nil) }) == Color.white.resolved(in: EnvironmentValues()).css)
    }

    @Test func aSpacerInAFrameFollowsItsStackToo() {
        let screen = Screen { HStack(spacing: 0) { Color.red.frame(width: 50, height: 20); Spacer().frame(width: 30); Color.blue.frame(width: 50, height: 20) }.background(Color.green) }
        #expect(screen.boxes(.green) == [CGRect(x: 35, y: 190, width: 130, height: 20)])
    }

    @Test func leastFlexibleGoesFirst() {
        // The fixed box takes its 50 whatever its place, and the two colors share the rest.
        let screen = Screen { HStack(spacing: 0) { Color.red; Color.green.frame(width: 50); Color.blue } }
        #expect(screen.boxes(.red) == [CGRect(x: 0, y: 0, width: 75, height: 400)])
        #expect(screen.boxes(.green) == [CGRect(x: 75, y: 0, width: 50, height: 400)])
        #expect(screen.boxes(.blue) == [CGRect(x: 125, y: 0, width: 75, height: 400)])
    }

    @Test func priorityGoesBeforeFlexibility() {
        let screen = Screen(CGSize(width: 60, height: 100)) {
            HStack(spacing: 0) { Text(verbatim: "aaaaaaaaaa").lineLimit(1); Text(verbatim: "bbbbbbbbbb").lineLimit(1).layoutPriority(1) }.font(small)
        }
        #expect(screen.text("bbbbbbbbbb").width == 50)
        #expect(screen.text("aaaaaaaaaa").width == 10)
    }

    @Test func paddingFrameAndBackgroundNest() {
        let screen = Screen { Color.red.frame(width: 40, height: 20).padding(10).background(Color.blue) }
        #expect(screen.boxes(.red) == [CGRect(x: 80, y: 190, width: 40, height: 20)])
        #expect(screen.boxes(.blue) == [CGRect(x: 70, y: 180, width: 60, height: 40)])
        #expect(screen.all.firstIndex { $0.place == screen.boxes(.blue)[0] }! < screen.all.firstIndex { $0.place == screen.boxes(.red)[0] }!)
    }

    @Test func framesAlign() {
        let screen = Screen { Color.red.frame(width: 20, height: 20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing) }
        #expect(screen.boxes(.red) == [CGRect(x: 180, y: 380, width: 20, height: 20)])
    }

    @Test func minimumAndMaximum() {
        #expect(Screen { Color.red.frame(maxWidth: 100, maxHeight: 50) }.boxes(.red)[0].size == CGSize(width: 100, height: 50))
        #expect(Screen { Color.red.frame(minWidth: 300) }.boxes(.red)[0].width == 300)
        let text = Screen { Text(verbatim: "ab").font(small).frame(minWidth: 50).background(Color.red) }
        #expect(text.boxes(.red)[0].width == 50, "Only a maximum lets it grow")
    }

    @Test func textWrapsAndCuts() {
        #expect(Screen(CGSize(width: 50, height: 100)) { Text(verbatim: "aaaaaaaaaaaaaaa").font(small) }.text("aaaaaaaaaaaaaaa").height == 20)
        #expect(Screen(CGSize(width: 50, height: 100)) { Text(verbatim: "aaaaaaaaaaaaaaa").font(small).lineLimit(1) }.text("aaaaaaaaaaaaaaa").height == 10)
        #expect(Screen(CGSize(width: 50, height: 100)) { Text(verbatim: "aaaaaaaaaaaaaaa").font(small).fixedSize() }.text("aaaaaaaaaaaaaaa").width == 75)
    }

    @Test func baselines() {
        let screen = Screen { HStack(alignment: .firstTextBaseline, spacing: 0) { Text(verbatim: "a").font(small); Text(verbatim: "b").font(.system(size: 20)) } }
        #expect(screen.text("a").minY + 8 == screen.text("b").minY + 16)
    }

    @Test func alignmentGuidesMove() {
        let screen = Screen {
            VStack(alignment: .leading, spacing: 0) { Color.red.frame(width: 40, height: 10); Color.blue.frame(width: 40, height: 10).alignmentGuide(.leading) { _ in -20 } }
        }
        #expect(screen.boxes(.blue)[0].minX - screen.boxes(.red)[0].minX == 20)
    }

    @Test func geometryReaderFillsAndStartsTopLeading() {
        let screen = Screen { VStack(spacing: 0) { GeometryReader { Color.red.frame(width: $0.size.width / 2, height: 10) }; Color.blue.frame(height: 100) } }
        #expect(screen.boxes(.red) == [CGRect(x: 0, y: 0, width: 100, height: 10)])
        #expect(screen.boxes(.blue) == [CGRect(x: 0, y: 300, width: 200, height: 100)])
    }

    @Test func aspectRatioFitsAndFills() {
        #expect(Screen { Color.red.aspectRatio(2, contentMode: .fit) }.boxes(.red)[0].size == CGSize(width: 200, height: 100))
        #expect(Screen { Color.red.aspectRatio(1, contentMode: .fill) }.boxes(.red)[0].size == CGSize(width: 400, height: 400))
    }

    @Test func scrollContentKeepsItsHeight() {
        let screen = Screen { ScrollView { ForEach(0..<20) { _ in Color.red.frame(height: 50) } } }
        #expect(screen.boxes(.red).count == 20)
        let document = screen.all.first { $0.name == "scroll" }!.children[0]
        #expect(document.frame.size == CGSize(width: 200, height: 20 * 50 + 19 * 8))
    }

    @Test func nothingTakesNoRoom() {
        let screen = Screen { VStack { Color.red.frame(height: 10); if false { Color.blue }; EmptyView(); Color.green.frame(height: 10) } }
        #expect(screen.boxes(.green)[0].minY - screen.boxes(.red)[0].maxY == 8)
    }
}
