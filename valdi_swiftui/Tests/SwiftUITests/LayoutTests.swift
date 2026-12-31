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
        #expect(row.boxes(.separator).map(\.size) == [CGSize(width: 1, height: 18), CGSize(width: 1, height: 40)])
        let column = Screen { VStack(spacing: 0) { Color.red.frame(height: 20); Divider(); HStack { VStack { Divider() } } } }
        #expect(column.boxes(.separator).map(\.size) == [CGSize(width: 200, height: 1), CGSize(width: 200, height: 1)])
        #expect(Screen { ZStack { Divider() } }.boxes(.separator).map(\.size) == [CGSize(width: 200, height: 1)])
    }

    @Test func aSpacerTakesWhatTheOthersLeave() {
        let screen = Screen { HStack(spacing: 0) { Color.red.frame(minWidth: 10, maxWidth: 150); Spacer(); Color.blue.frame(width: 20) } }
        #expect(screen.boxes(.red).map(\.width) == [150])
        #expect(screen.boxes(.blue).map(\.minX) == [180])
        // Something that takes all it can leaves a spacer the least it needs.
        let full = Screen { HStack(spacing: 0) { Color.red; Spacer(); Color.blue.frame(width: 20) } }
        #expect(full.boxes(.red).map(\.width) == [172])
    }

    @Test func aLeastHeightIsGivenToWhatScrolls() {
        let screen = Screen { ScrollView { VStack(spacing: 0) {
            Color.red.frame(minHeight: 180)
            VStack(spacing: 0) { Color.blue.frame(height: 20); Spacer(minLength: 0); Color.blue.frame(height: 20) }.frame(minHeight: 100)
            // What needs more has it, and what may not have as much as it likes has the most.
            Color.green.frame(height: 90).frame(minHeight: 50)
            ScrollView { Color.yellow.frame(height: 500) }.frame(maxHeight: 60)
        } } }
        #expect(screen.boxes(.red).map(\.height) == [180] && screen.boxes(.blue).map(\.minY) == [180, 260])
        #expect(screen.boxes(.green) == [CGRect(x: 0, y: 280, width: 200, height: 90)] && screen.boxes(.yellow).map(\.minY) == [370])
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
        // A bar beside a text of its ideal height goes as far as the text does.
        let quote = Screen(CGSize(width: 60, height: 200)) { HStack(spacing: 0) { Color.red.frame(width: 10); Text(verbatim: "aaaaaaaaaaaaaaaaaaaa").font(small) }.fixedSize(horizontal: false, vertical: true) }
        #expect(quote.boxes(.red).map(\.height) == [quote.text("aaaaaaaaaaaaaaaaaaaa").height] && quote.boxes(.red)[0].height > 10)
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

    @Test("What lies in front does so within its container only, whatever is around it") func depth() {
        func front(@ViewBuilder _ view: @escaping () -> some View) -> Color? {
            let boxes = Screen { view() }.all.compactMap { $0.attributes["background"] as? String }
            return [Color.red, .green, .blue].first { $0.resolved(in: EnvironmentValues()).css == boxes.last }
        }
        #expect(front { ZStack { Color.red; Color.green } } == .green)
        #expect(front { ZStack { Color.red.zIndex(1); Color.green } } == .red)
        #expect(front { ZStack { Color.red; Color.green.zIndex(-1) } } == .red)
        #expect(front { ZStack { Color.red.zIndex(1).padding(5).opacity(0.5); Color.green } } == .red)
        #expect(front { ZStack { VStack { Color.red.zIndex(5) }; Color.green } } == .green)
        #expect(front { HStack(spacing: -20) { Color.red.zIndex(2); Color.green.zIndex(1); Color.blue } } == .red)
        #expect(front { Color.red.zIndex(5).overlay { Color.blue } } == .blue)
        #expect(front { LazyVStack(spacing: -20) { Color.red.frame(height: 40).zIndex(1); Color.green.frame(height: 40) } } == .red)
        #expect(front { ZStackLayout() { Color.red.zIndex(1); Color.green } } == .red)
    }
    @Test func nothingTakesNoRoom() {
        let screen = Screen { VStack { Color.red.frame(height: 10); if false { Color.blue }; EmptyView(); Color.green.frame(height: 10) } }
        #expect(screen.boxes(.green)[0].minY - screen.boxes(.red)[0].maxY == 8)
    }

    /// Of an em, in a semibold font: what these symbols measure on iOS 26.
    @Test("Symbols are as large as on iOS", arguments: [
        ("plus", 0.82, 0.82), ("ellipsis", 0.93, 0.2), ("scissors", 1.31, 0.975), ("cursorarrow.and.square.on.square.dashed", 1.17, 1.22),
        ("arrow.up.left.and.arrow.down.right", 0.94, 0.94), ("square.and.arrow.down.on.square", 1.11, 1.275), ("square.and.arrow.down", 0.9, 1.06),
        ("slider.horizontal.3", 1.02, 0.89), ("arrow.up.arrow.down", 1.19, 0.98), ("list.bullet", 1.02, 0.75), ("folder.fill", 1.135, 0.92),
        ("cube", 1.0, 1.11), ("building.2", 1.02, 1.19), ("iphone", 0.69, 1.11), ("globe", 1.02, 1.02), ("printer", 1.125, 1.11),
        ("chevron.right", 0.44, 0.86), ("paintpalette", 1.18, 0.98), ("circle.hexagongrid", 1.08, 1.01), ("magnifyingglass", 0.96, 0.96),
        ("rotate.3d", 1.05, 1.05), ("plus.circle.fill", 1.02, 1.02),
    ])
    func sizesOfSymbols(_ name: String, _ width: Double, _ height: Double) {
        let drawn = Screen { Image(systemName: name).font(.system(size: 100, weight: .semibold)) }.all.first { $0.attributes["path"] != nil }!.place
        // The room at the sides of a symbol belongs to it, as it does to a letter.
        let room: Double = switch name { case "folder.fill": 10; case "plus.circle.fill": 18; case "square.and.arrow.down", "square.and.arrow.down.on.square": 23.5; default: 15 }
        #expect(abs(drawn.width - 18 - width * 100) < 7 && abs(drawn.height - room - height * 100) < 7, "\(name) is \((drawn.width - 18) / 100) by \((drawn.height - room) / 100)")
    }

    @Test("A line is one pixel wide, also after the window went to another display") func pixels() {
        let screen = Screen { VStack { Divider(); Text(verbatim: "a") } }
        #expect(screen.boxes(.separator).map(\.height) == [1])
        screen.session.resize(CGSize(width: 200, height: 400), displayScale: 4)
        screen.session.update()
        #expect(screen.boxes(.separator).map(\.height) == [0.25])
    }
}
