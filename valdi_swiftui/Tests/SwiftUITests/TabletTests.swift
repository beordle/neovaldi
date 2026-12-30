import Foundation
import Testing
@testable import SwiftUI

/// Where things stand in the window of a tablet, as they do on iOS 26 in windows of these sizes.
@MainActor struct TabletTests {
    static let upright = CGSize(width: 1032, height: 1376), level = CGSize(width: 1376, height: 1032)
    static let edges = EdgeInsets(top: 32, leading: 0, bottom: 20, trailing: 0)

    struct Shell: View {
        var isInspected = false
        var body: some View {
            NavigationSplitView {
                List {
                    Section { ForEach(0..<2) { row in Label("row \(row)", systemImage: "folder").listRowBackground(Color.green) } }
                    Section("Header") { Text(verbatim: "other").listRowBackground(Color.yellow) }
                }.navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
            } detail: {
                NavigationStack {
                    ScrollView { Color.red.frame(height: 100).padding(20) }.navigationTitle("Title").toolbar {
                        Button {} label: { Image(systemName: "plus") }
                        Button {} label: { Text(verbatim: "AM").frame(width: 30, height: 30) }
                    }
                }.inspector(isPresented: .constant(isInspected)) { ScrollView { Color.blue.frame(height: 50) }.inspectorColumnWidth(min: 280, ideal: 330, max: 420) }
            }.navigationSplitViewStyle(.balanced)
        }
    }
    @Test func theSidebarIsAPaneAsWideAsItAsksToBe() throws {
        let screen = Screen(Self.upright, safeArea: Self.edges) { Shell() }
        let pane = try #require(screen.panes.first { $0.height > 1000 }), toggle = try #require(screen.all.first { $0.attributes["accessibilityLabel"] as? String == "边栏" }).place
        #expect(pane == CGRect(x: 10, y: 32, width: 260, height: 1334))
        #expect(toggle.maxX == 260 && toggle.midY == 54)
        // The page begins beside it, and its bar in the same line.
        #expect(screen.boxes(.red) == [CGRect(x: 290, y: 158, width: 722, height: 100)])
        #expect(screen.text("Title").minX == 290 && screen.text("Title").maxY == 130)
        #expect(screen.panes.filter { $0.height == 44 }.map(\.maxX) == [1022])
    }
    /// Large text leaves a bar as it is; the menu that comes out of it is written in it, with room for its words.
    @Test func largeTextLeavesABarAsItIs() {
        func screen(_ size: DynamicTypeSize) -> Screen {
            Screen(Self.upright, safeArea: Self.edges) {
                NavigationStack {
                    Text("text").navigationTitle("Title").toolbar {
                        Menu { Button("Extraordinary") {}; Button("b") {} } label: { Text("AM") }
                    }
                }.dynamicTypeSize(size)
            }
        }
        let usual = screen(.large), large = screen(.accessibility2)
        #expect(large.text("AM") == usual.text("AM") && large.text("text").height > 1.5 * usual.text("text").height)
        #expect(large.panes == usual.panes)
        for each in [usual, large] { each.send("onTap", to: "AM"); each.settle() }
        #expect(usual.panes.map(\.width).max() == 250)
        #expect(large.text("Extraordinary").height > 1.5 * usual.text("Extraordinary").height && large.text("Extraordinary").height == large.text("b").height)
        #expect(large.panes.map(\.width).max()! > 250 && large.panes.allSatisfy { $0.maxX <= 1032 })
    }
    @Test func theRowsOfASidebarStandOpen() {
        let screen = Screen(Self.upright, safeArea: Self.edges) { Shell() }
        #expect(screen.boxes(.green) == [CGRect(x: 26, y: 86, width: 228, height: 52), CGRect(x: 26, y: 138, width: 228, height: 52)])
        #expect(screen.text("row 0").minX == 76)
        // From the rows to a header and from that to the next ones it takes 54.
        #expect(screen.boxes(.yellow).map(\.minY) == [190 + 34 + screen.text("Header").height] && screen.text("Header").minX == 42, "\(screen.boxes(.yellow)) \(screen.text("Header"))")
    }
    @Test func theBarGoesOnOverAnInspector() throws {
        let level = Screen(Self.level, safeArea: Self.edges) { Shell(isInspected: true) }
        #expect(level.boxes(.blue) == [CGRect(x: 1046, y: 86, width: 330, height: 50)])
        #expect(level.boxes(.red).map { [$0.minX, $0.maxX] } == [[290, 1026]])
        #expect(level.panes.filter { $0.height == 44 }.map(\.maxX) == [1356])
        // The page keeps almost half of the window, as long as the column has what it needs.
        let upright = Screen(Self.upright, safeArea: Self.edges) { Shell(isInspected: true) }
        #expect(upright.boxes(.blue).map { [$0.minX, $0.width] } == [[734, 298]])
        #expect(Screen(CGSize(width: 900, height: 1200), safeArea: Self.edges) { Shell(isInspected: true) }.boxes(.blue).map(\.width) == [280])
    }
    /// The inspector may as well be inside of the stack; and its title and its buttons are those of the bar over both.
    @Test(arguments: [false, true]) func anInspectorSharesTheBar(_ isInside: Bool) {
        struct Page: View {
            let isInside: Bool
            @State var isShown = true
            private var inspector: some View { Text(verbatim: "beside").navigationTitle("Details").toolbar { Button("third") {} } }
            private var page: some View { Text(verbatim: "page").navigationTitle("Page").navigationBarTitleDisplayMode(.inline).toolbar { Button("second") { isShown.toggle() } } }
            var body: some View {
                if isInside { NavigationStack { page.inspector(isPresented: $isShown) { inspector } } } else { NavigationStack { page }.inspector(isPresented: $isShown) { inspector } }
            }
        }
        let screen = Screen(Self.level, safeArea: Self.edges) { Page(isInside: isInside) }
        #expect(screen.texts.contains("Details") && !screen.texts.contains("Page"))
        #expect(screen.text("second").maxX < screen.text("third").minX && screen.text("third").maxX > 1280)
        #expect(screen.text("page").midX == 548 && screen.text("beside").midX == 1236)
        screen.send("onTap", to: "second")
        screen.settle()
        #expect(screen.texts.contains("Page") && !screen.texts.contains("third") && screen.text("page").midX == 688, "\(screen.texts)")
    }
    /// What an app says around a page stands before what the page says itself.
    @Test func buttonsAroundAPageComeFirst() {
        let screen = Screen(Self.upright) { NavigationStack { Text(verbatim: "page").toolbar { Button("inner") {} }.toolbar { Button("outer") {} } } }
        #expect(screen.text("outer").maxX < screen.text("inner").minX)
    }
    /// Each symbol has as much room around it, however wide it is.
    @Test func symbolsOnAPaneHaveTheSameRoomAround() {
        func width(_ sides: [CGFloat]) -> CGFloat {
            Screen(Self.upright) { NavigationStack { Text(verbatim: "page").toolbar { ToolbarItemGroup { ForEach(sides, id: \.self) { side in Button {} label: { Color.red.frame(width: side, height: 20) } } } } } }.panes[0].width
        }
        #expect(width([20, 30]) == 20 + 24 + 8 + 30 + 24 && width([20]) == 44)
    }
    @Test func buttonsShowOnADarkPage() {
        func colors(_ ground: Color, _ tint: Color? = nil) -> [String] {
            let screen = Screen(Self.upright) { NavigationStack { Text(verbatim: "page").frame(maxWidth: .infinity, maxHeight: .infinity).background(ground).toolbar { Button("go") {} } }.tint(tint) }
            return screen.all.filter { $0.attributes["value"] as? String == "go" }.compactMap { $0.attributes["color"] as? String }
        }
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        #expect(colors(.black) == [Color.primary.resolved(in: dark).css] && colors(.white) == [Color.primary.resolved(in: EnvironmentValues()).css])
        #expect(colors(.white, .red) == [Color.red.resolved(in: EnvironmentValues()).css])
    }
    @Test func cardsKeepFartherFromTheEdgesOfAWideWindow() {
        func cards(_ width: CGFloat) -> [CGFloat] { Screen(CGSize(width: width, height: 800)) { List { Text(verbatim: "row") } }.boxes(.card).map(\.minX) }
        #expect(cards(402) == [16] && cards(440) == [20])
    }
    /// The list between the sidebar and the page has no cards: its rows have lines, and the chosen one a box of its own.
    @Test func theColumnAfterTheSidebarHasAnOpenList() {
        struct Page: View {
            @State var chosen: Int? = 1
            var body: some View {
                NavigationSplitView { List { Text(verbatim: "side") }.navigationSplitViewColumnWidth(260) } content: {
                    List(selection: $chosen) { Section("Header") { ForEach(0..<4) { Color.green.frame(width: 100, height: 44).tag($0) } } }.navigationTitle("Rows").navigationSplitViewColumnWidth(340)
                } detail: { Text(verbatim: "page") }
            }
        }
        let screen = Screen(Self.level, safeArea: Self.edges) { Page() }, rows = screen.boxes(.green), box = screen.boxes(.fill)
        #expect(rows.map(\.minX) == [294, 294, 294, 294] && rows[1].minY - rows[0].minY == 66)
        #expect(box == [CGRect(x: 286, y: rows[1].minY - 11, width: 308, height: 66)] && screen.boxes(.card).allSatisfy { $0.height == 1032 }, "\(screen.boxes(.card))")
        // None beside the box.
        #expect(screen.boxes(.rowSeparator).map(\.minY) == [rows[3].minY - 11, rows[3].maxY + 10], "\(screen.boxes(.rowSeparator))")
        #expect(screen.text("Header").minX == 294 && rows[0].minY - screen.text("Header").maxY == 29)
    }
    @Test func aSidebarWithoutAButtonHasNoneAnywhere() {
        for visibility in [NavigationSplitViewVisibility.all, .doubleColumn, .detailOnly] {
            let screen = Screen(Self.level) {
                NavigationSplitView(columnVisibility: .constant(visibility)) { Text(verbatim: "side").toolbar(removing: .sidebarToggle) } content: { Text(verbatim: "rows") } detail: { Text(verbatim: "page") }
            }
            #expect(!screen.all.contains { $0.attributes["accessibilityLabel"] as? String == "边栏" })
        }
    }
    /// What is behind a split view does not show through its columns.
    @Test func aColumnHasAGround() {
        let screen = Screen(Self.level) { NavigationSplitView { Text(verbatim: "side") } detail: { Text(verbatim: "page") }.background(.red) }
        #expect(screen.touched(at: CGPoint(x: 1000, y: 900)).last?.attributes["background"] as? String == Color.background.resolved(in: EnvironmentValues()).css)
    }
    /// A sheet and a popover have the room of a phone, but what comes out of them is what it is in the whole window.
    @Test func whatIsPresentedIsNarrow() {
        struct Says: View { @Environment(\.horizontalSizeClass) private var width; var body: some View { Text(verbatim: "\(width!)") } }
        #expect(Screen(Self.level) { Color.red.sheet(isPresented: .constant(true)) { Says() } }.texts == ["compact"])
        #expect(Screen(Self.level) { Color.red.popover(isPresented: .constant(true)) { Says() } }.texts == ["compact"])
        #expect(Screen(Self.level) { Color.red.fullScreenCover(isPresented: .constant(true)) { Says() } }.texts == ["regular"])
        let nested = Screen(Self.level) { Color.red.sheet(isPresented: .constant(true)) { Color.green.sheet(isPresented: .constant(true)) { Color.blue } } }
        #expect(nested.boxes(.blue)[0].width == nested.boxes(.green)[0].width && nested.boxes(.blue)[0].width < 800)
    }
    /// What a page keeps is kept when the window is turned, or made as narrow as a phone and wide again.
    @Test func aPageKeepsItsStateInEveryWidth() {
        struct Counter: View { let name: String; @State private var count = 0; var body: some View { Button("\(name) \(count)") { count += 1 } } }
        struct Page: View {
            @State private var column = NavigationSplitViewColumn.detail
            var body: some View { NavigationSplitView(preferredCompactColumn: $column) { Text(verbatim: "side") } detail: { Counter(name: "page") } }
        }
        let screen = Screen(Self.level, safeArea: Self.edges) { Page() }
        screen.send("onTap", to: "page 0")
        #expect(screen.texts.contains("page 1"))
        for size in [Self.upright, CGSize(width: 440, height: 1032), Self.level] {
            screen.session.resize(size, safeArea: Self.edges); screen.session.update(); screen.settle()
            #expect(screen.texts.contains("page 1"), "\(size) \(screen.texts)")
        }
    }
    /// The line below a row starts where its text does, whatever stands before that; the app may say otherwise.
    @Test func aLineStartsWithTheText() {
        func start(@ViewBuilder _ row: @escaping () -> some View) -> CGFloat {
            let screen = Screen(CGSize(width: 402, height: 874)) { List { ForEach(0..<2) { _ in row() } }.listStyle(.plain) }
            return screen.boxes(.rowSeparator)[0].minX - 16
        }
        #expect(start { HStack(spacing: 10) { Color.red.frame(width: 20, height: 20); VStack(alignment: .leading) { Text(verbatim: "a"); Text(verbatim: "b").padding(.leading, 5) }; Spacer(); Text(verbatim: "c") } } == 30)
        #expect(start { Color.red.frame(height: 20) } == 0)
        #expect(start { HStack(spacing: 10) { Color.red.frame(width: 20, height: 20); Text(verbatim: "a") }.alignmentGuide(.listRowSeparatorLeading) { _ in 4 } } == 4)
        // The title of a label is a text like another: the first one decides, wherever the label stands.
        let alone = start { Label("a", systemImage: "star") }
        #expect(alone > 24)
        #expect(start { HStack { Text(verbatim: "a"); Spacer(); Label("3", systemImage: "star") } } == 0)
        #expect(start { HStack { Label("a", systemImage: "star"); Spacer(); Label("b", systemImage: "star") } } == alone)
        #expect(start { VStack(alignment: .leading) { Text(verbatim: "a"); Label("b", systemImage: "star") } } == 0)
        #expect(start { Label { Text(verbatim: "a") } icon: { Text(verbatim: "1") } } == alone)
        #expect(start { Label("a", systemImage: "star").alignmentGuide(.listRowSeparatorLeading) { _ in 4 } } == 4)
        #expect(start { HStack { Text(verbatim: "a"); Text(verbatim: "b").alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }; Label("c", systemImage: "star") } } > 0)
    }
    /// A page keeps 464 beside its inspector, which has the least width that it asks for where that is not left; and a line between columns.
    /// The first window is as Apple's; the narrower one only locks what is done here (`InspectorColumn.page`).
    @Test func columnsShareTheWindow() {
        struct Page: View {
            @State private var isShown = true
            var body: some View {
                NavigationSplitView(columnVisibility: .constant(.all)) { Text(verbatim: "side").navigationSplitViewColumnWidth(260) } content: {
                    Text(verbatim: "rows").navigationSplitViewColumnWidth(324)
                } detail: { Color.red.inspector(isPresented: $isShown) { Color.green.inspectorColumnWidth(min: 240, ideal: 300, max: 380) } }
            }
        }
        #expect(Screen(Self.level, safeArea: Self.edges) { Page() }.boxes(.green)[0].minX == 1076)
        let less = Screen(CGSize(width: 1300, height: 1032), safeArea: Self.edges) { Page() }
        #expect(less.boxes(.green)[0].minX == 1058 && less.boxes(.columnLine).map(\.maxX).sorted() == [594, 1058])
    }
}
