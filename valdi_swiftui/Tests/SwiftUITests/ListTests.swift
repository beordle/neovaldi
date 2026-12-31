import Foundation
import Testing
@testable import SwiftUI

/// Rows that are chosen, deleted, moved, opened and swiped.
@MainActor struct ListTests {
    private func rows(_ screen: Screen) -> [String] { screen.texts.filter { $0.hasPrefix("row ") } }

    /// The title stands where the others do until the icon would come too near; then it gives way.
    @Test func aWideIconLiesOverItsRoom() {
        func row(_ width: CGFloat) -> (icon: CGRect, title: CGRect) {
            let screen = Screen(CGSize(width: 400, height: 200)) { List { Label { Text("title") } icon: { Color.red.frame(width: width, height: 10) } } }
            return (screen.boxes(.red)[0], screen.text("title"))
        }
        let usual = row(20)
        for width in stride(from: CGFloat(4), through: 40, by: 4) {
            let wide = row(width)
            #expect(abs(wide.title.minX - usual.title.minX) < 0.01 && abs(wide.icon.midX - usual.icon.midX) < 0.01, "\(width)")
        }
        for width in [CGFloat(44), 60, 100] { let wide = row(width); #expect(abs(wide.title.minX - wide.icon.maxX - 8) < 0.01 && wide.title.minX > usual.title.minX, "\(width)") }
    }
    @Test func aRowThatIsTappedIsChosen() {
        struct Rows: View {
            @State var chosen: String?
            var body: some View { VStack { Text(verbatim: chosen ?? "none"); List(["a", "b"], id: \.self, selection: $chosen) { Text(verbatim: "row \($0)") } } }
        }
        let screen = Screen { Rows() }
        #expect(screen.texts.first == "none")
        screen.send("onTap", to: "row b")
        #expect(screen.texts.first == "b")
        #expect(screen.all.filter { $0.attributes["accessibilityStateSelected"] as? Bool == true }.map { $0.attributes["accessibilityLabel"] as? String } == ["row b"])
    }
    @Test func tagsOfTheRightTypeAreValues() {
        struct Rows: View {
            @State var chosen: Int? = 2
            var body: some View { List(selection: $chosen) { Text(verbatim: "row 1").tag(1); Text(verbatim: "row 2").tag(2).selectionDisabled(); Text(verbatim: "row x").tag("x"); Text(verbatim: "\(chosen ?? 0)") } }
        }
        let screen = Screen { Rows() }
        screen.send("onTap", to: "row 1")
        #expect(screen.texts.contains("1"))
    }
    @Test func severalAreChosenWhileTheListIsEdited() {
        struct Rows: View {
            @State var chosen: Set<String> = []
            var body: some View { VStack { Text(verbatim: chosen.sorted().joined()); EditButton(); List(["a", "b", "c"], id: \.self, selection: $chosen) { Text(verbatim: "row \($0)") } } }
        }
        let screen = Screen { Rows() }
        let before = screen.text("row a").minX
        #expect(screen.all.allSatisfy { $0.attributes["accessibilityLabel"] as? String != "row a" || $0.attributes["onTap"] == nil })
        screen.send("onTap", to: "编辑")
        #expect(screen.text("row a").minX == before + 38 && screen.texts.contains("完成"))
        screen.send("onTap", to: "row a")
        screen.send("onTap", to: "row c")
        #expect(screen.texts.first == "ac")
        screen.send("onTap", to: "row a")
        #expect(screen.texts.first == "c")
    }

    struct Names: View {
        @State var names = ["a", "b", "c", "d"]
        @State var mode = EditMode.active
        var body: some View {
            List { ForEach($names, id: \.self, editActions: .all) { $name in Text(verbatim: "row \(name)").deleteDisabled(name == "b").moveDisabled(name == "d") } }.environment(\.editMode, $mode)
        }
    }
    @Test func anEditedListDeletesInTwoSteps() {
        let screen = Screen { Names() }
        #expect(["a", "c", "d"].allSatisfy { screen.names.contains("移除“row \($0)”") } && !screen.names.contains("移除“row b”"))
        screen.send("onTap", toNamed: "移除“row a”")
        let swipe = screen.all.first { $0.attributes["horizontal"] as? Bool == true }!
        #expect((swipe.attributes["contentOffsetX"] as? NSNumber)!.doubleValue > 60)
        screen.send("onTap", toNamed: "删除")
        #expect(rows(screen) == ["row b", "row c", "row d"])
    }
    @Test func aGripMovesARow() {
        let screen = Screen { Names() }
        #expect(["a", "b", "c"].allSatisfy { screen.names.contains("重新排序“row \($0)”") } && !screen.names.contains("重新排序“row d”"))
        let first = screen.text("row a"), second = screen.text("row b")
        screen.send("onDrag", toNamed: "重新排序“row a”", #"{"deltaX":0,"deltaY":58,"state":1}"#)
        // The next one has made room for it.
        #expect(screen.text("row b").minY == first.minY)
        screen.send("onDrag", toNamed: "重新排序“row a”", #"{"deltaX":0,"deltaY":58,"state":2}"#)
        #expect(rows(screen) == ["row b", "row a", "row c", "row d"] && screen.text("row a").minY == second.minY)
    }
    @Test func aRowIsNotMovedOutOfItsCollection() {
        struct Rows: View {
            @State var names = ["a", "b"]
            var body: some View { List { Text(verbatim: "row 0"); ForEach(names, id: \.self) { Text(verbatim: "row \($0)") }.onMove { names.move(fromOffsets: $0, toOffset: $1) }; Text(verbatim: "row 9") }.environment(\.editMode, .constant(.active)) }
        }
        let screen = Screen { Rows() }
        screen.send("onDrag", toNamed: "重新排序“row b”", #"{"deltaY":-200,"state":2}"#)
        #expect(rows(screen) == ["row 0", "row b", "row a", "row 9"])
        screen.send("onDrag", toNamed: "重新排序“row b”", #"{"deltaY":300,"state":2}"#)
        #expect(rows(screen) == ["row 0", "row a", "row b", "row 9"])
    }
    @Test func aSwipeToEitherSideHasItsActions() {
        struct Rows: View {
            @State var said = "none"
            var body: some View {
                List {
                    Text(verbatim: "row \(said)").swipeActions(edge: .leading) { Button("pin") { said = "pin" } }
                        .swipeActions { Button("first") { said = "first" }; Button("second") { said = "second" } }
                }
            }
        }
        let screen = Screen { Rows() }
        func swipe() -> RecordingBackend.Node { screen.all.first { $0.attributes["horizontal"] as? Bool == true }! }
        func letGo(_ x: Double) { screen.session.event(element: swipe().id, name: "onDragEnd", arguments: #"[{"x":\#(x),"y":0,"velocityX":0}]"#); screen.session.update() }
        // Shut, the row is in the middle: the actions of its beginning lie before it.
        let lead = swipe().attributes["contentOffsetX"] as! Double
        #expect(lead > 60 && screen.text("row none").minX > 0)
        #expect(screen.text("second").minX < screen.text("first").minX)
        letGo(1)
        #expect(swipe().attributes["contentOffsetX"] as? Double == 0)
        letGo(-70)
        #expect(screen.texts.contains("row pin"))
        letGo(lead + 400)
        #expect(screen.texts.contains("row first"))
    }
    @Test func aSwipeThatMayNotGoOnOnlyUncovers() {
        struct Rows: View {
            @State var said = "none"
            var body: some View { List { Text(verbatim: "row \(said)").swipeActions(allowsFullSwipe: false) { Button("first") { said = "first" } } } }
        }
        let screen = Screen { Rows() }
        screen.session.event(element: screen.all.first { $0.attributes["horizontal"] as? Bool == true }!.id, name: "onDragEnd", arguments: #"[{"x":900,"y":0,"velocityX":0}]"#)
        screen.session.update()
        #expect(screen.texts.contains("row none"))
    }
    /// The engine brings a row that was pulled past the end of its actions back to that, where it stands open like any other.
    @Test(arguments: [60.0, 90, 130, 400]) func openingARowShutsTheOther(_ x: Double) {
        let screen = Screen {
            List { ForEach(["a", "b"], id: \.self) { Text(verbatim: "row \($0)").swipeActions(edge: .leading, allowsFullSwipe: false) { Button("pin") {} }.swipeActions(allowsFullSwipe: false) { Button("remove") {} } } }
        }
        func swipes() -> [RecordingBackend.Node] { screen.all.filter { $0.attributes["horizontal"] as? Bool == true } }
        func offset(_ row: Int) -> Double { swipes()[row].attributes["contentOffsetX"] as? Double ?? 0 }
        func letGo(_ row: Int, _ x: Double) { screen.session.event(element: swipes()[row].id, name: "onDragEnd", arguments: #"[{"x":\#(x),"y":0,"velocityX":0}]"#); screen.session.update() }
        let shut = offset(0)
        for side in [1.0, -1] {
            letGo(0, shut + side * x)
            #expect((offset(0) - shut) * side > 50)
            letGo(1, shut + side * x)
            #expect(abs(offset(0) - shut) < 0.1 && (offset(1) - shut) * side > 50)
        }
    }

    struct Item: Identifiable { let id: String; var inside: [Item]? }
    @Test func aTreeOpensItsRows() {
        let tree = [Item(id: "row 1", inside: [Item(id: "row 1.1", inside: [Item(id: "row 1.1.1")]), Item(id: "row 1.2")]), Item(id: "row 2")]
        let screen = Screen { List(tree, children: \.inside) { Text(verbatim: $0.id) } }
        #expect(rows(screen) == ["row 1", "row 2"])
        screen.send("onTap", to: "row 1")
        #expect(rows(screen) == ["row 1", "row 1.1", "row 1.2", "row 2"] && screen.text("row 1.1").minX == screen.text("row 1").minX + 20)
        screen.send("onTap", to: "row 1.1")
        #expect(screen.text("row 1.1.1").minX == screen.text("row 1").minX + 40)
        screen.send("onTap", to: "row 1")
        #expect(rows(screen) == ["row 1", "row 2"])
    }
    @Test func sectionsFoldInASidebar() {
        struct Rows: View {
            let isSidebar: Bool
            @State var isOpen = true
            var body: some View { if isSidebar { list.listStyle(.sidebar) } else { list } }
            var list: some View { List { Section("head", isExpanded: $isOpen) { Text(verbatim: "row 1") } } }
        }
        let screen = Screen { Rows(isSidebar: true) }
        screen.send("onTap", to: "head")
        #expect(rows(screen).isEmpty && screen.texts.contains("head"))
        #expect(rows(Screen { Rows(isSidebar: false, isOpen: false) }) == ["row 1"])
    }

    @Test func theRowsOfAFoldedSectionAreNotThere() {
        struct Rows: View {
            let log: Log
            @State var isOpen = false
            var body: some View {
                List { Section("head", isExpanded: $isOpen) { Text(verbatim: "row").onAppear { log.lines.append("came") }.onDisappear { log.lines.append("went") } } }.listStyle(.sidebar)
            }
        }
        let log = Log(), screen = Screen { Rows(log: log) }
        #expect(log.lines.isEmpty)
        screen.send("onTap", to: "head")
        #expect(log.lines == ["came"])
        screen.send("onTap", to: "head")
        #expect(log.lines == ["came", "went"])
    }

    // MARK: Looks

    private func cards(@ViewBuilder _ view: @escaping () -> some View) -> [CGRect] { Screen(CGSize(width: 400, height: 800), view).boxes(.card) }
    @Test func theStylesOfAList() {
        @ViewBuilder func list() -> some View { List { Section { Text(verbatim: "a"); Text(verbatim: "b") }; Section { Text(verbatim: "c") } } }
        #expect(cards { list() } == [CGRect(x: 16, y: 20, width: 368, height: 104), CGRect(x: 16, y: 159, width: 368, height: 52)])
        #expect(cards { list().listStyle(.grouped) }.map(\.width) == [400, 400])
        // Its ground is the window's, which is as white as a card.
        #expect(cards { list().listStyle(.plain) }.map(\.height) == [800])
        #expect(cards { list().listSectionSpacing(.compact) }[1].minY == 134)
        #expect(cards { list().listRowSpacing(6) }.map(\.minY) == [20, 78, 165])
        #expect(cards { list().listSectionMargins(.horizontal, 40) }.map(\.width) == [320, 320])
        #expect(cards { list().environment(\.defaultMinListRowHeight, 60) }[0].height == 120)
    }
    @Test func linesBetweenRowsCanBeHiddenAndColored() {
        func lines(_ color: Color, @ViewBuilder _ rows: @escaping () -> some View) -> [CGRect] { Screen { List(content: rows) }.boxes(color) }
        #expect(lines(.rowSeparator) { Text(verbatim: "a"); Text(verbatim: "b"); Text(verbatim: "c") }.count == 2)
        #expect(lines(.rowSeparator) { Text(verbatim: "a"); Text(verbatim: "b").listRowSeparator(.hidden, edges: .top); Text(verbatim: "c") }.count == 1)
        #expect(lines(.red) { Text(verbatim: "a"); Text(verbatim: "b").listRowSeparatorTint(.red); Text(verbatim: "c") }.count == 2)
        #expect(lines(.red) { Text(verbatim: "a").listRowSeparatorTint(.red, edges: .bottom); Text(verbatim: "b") }.count == 1)
    }
    /// Titles stand below each other however wide their icons are, and lines begin where they do. A tile does not make its row higher than an icon does.
    @Test func labelsInRowsShareAColumn() {
        let screen = Screen(CGSize(width: 400, height: 800)) {
            List { Section {
                Label { Text(verbatim: "tile") } icon: { Color.red.frame(width: 28, height: 28) }
                Label { Text(verbatim: "dot") } icon: { Color.blue.frame(width: 10, height: 10) }
                Label { Text(verbatim: "any") } icon: { GeometryReader { _ in Color.green } }
                Text(verbatim: "none")
            } }
        }
        let lines = screen.boxes(.rowSeparator)
        #expect(screen.text("tile").minX == 76 && screen.text("dot").minX == 76 && screen.boxes(.red)[0].midX == 48 && screen.boxes(.blue)[0].midX == 48)
        // One of any size takes the room of an icon, and no more.
        #expect(screen.boxes(.green)[0].size == CGSize(width: 28, height: 28) && screen.boxes(.green)[0].midX == 48 && screen.text("any").minX == 76)
        #expect(lines.map(\.minX) == [76, 76, 76] && lines.allSatisfy { $0.maxX == 364 && $0.height == 1 } && lines[1].minY - lines[0].minY == 52)
    }
    /// What is said above and below a card, and the room to the next one.
    @Test func notesStandCloseToTheirCard() {
        let screen = Screen(CGSize(width: 400, height: 800)) { List {
            Section { Text(verbatim: "a") } header: { Text(verbatim: "head") } footer: { Text(verbatim: "foot") }
            Section { Text(verbatim: "b") }
            Section { Text(verbatim: "c") }
            Section("title") { Text(verbatim: "d") }
        } }
        let cards = screen.boxes(.card), head = screen.text("head"), foot = screen.text("foot")
        #expect(head.minY == 28 && cards[0].minY == head.maxY + 6 && foot.minY == cards[0].maxY + 8 && cards[1].minY == foot.maxY + 24)
        #expect(cards[2].minY == cards[1].maxY + 35 && screen.text("title").minY == cards[2].maxY + 28 && head.height > foot.height)
    }
    /// The first card begins where a large title ends; a header stays apart from it.
    @Test func cardsBeginBelowALargeTitle() {
        func top(_ header: String?) -> CGFloat {
            Screen(CGSize(width: 400, height: 800)) { NavigationStack { List { if let header { Section(header) { Text(verbatim: "a") } } else { Section { Text(verbatim: "a") } } }.navigationTitle("page") } }.boxes(.card)[0].minY
        }
        let plain = top(nil), headed = top("head")
        #expect(plain == 106 && headed > plain + 20)
    }
    /// What is said under a large title comes right after it, and the room to the page after both.
    @Test func aSubtitleBelongsToTheLargeTitle() {
        let screen = Screen(CGSize(width: 400, height: 800)) { NavigationStack { List { Section { Text(verbatim: "a") } }.navigationTitle("page").navigationSubtitle("under it") } }
        let title = screen.boxes(.card)[0].minY - 8 - 20
        #expect(screen.text("under it").minY == title && screen.all.contains { $0.attributes["value"] as? String == "page" && $0.place.maxY == title })
    }
    @Test func rowsHaveInsetsAndGrounds() {
        let screen = Screen { List { Text(verbatim: "a").listRowInsets(.leading, 40).listRowBackground(Color.red); Text(verbatim: "b") } }
        #expect(screen.text("a").minX == 56 && screen.text("b").minX == 36 && screen.boxes(.red)[0].size == CGSize(width: 168, height: 52))
        #expect(Screen { List { Text(verbatim: "a") }.scrollContentBackground(.hidden) }.boxes(.groupedBackground).isEmpty)
    }
    /// What an app puts behind a row stands in place of the card, and leaves that of the others.
    @Test(arguments: [0, 8] as [CGFloat]) func theGroundOfARowReplacesItsCard(_ spacing: CGFloat) {
        let screen = Screen { List { Text(verbatim: "a"); Text(verbatim: "b").listRowBackground(Color.clear); Text(verbatim: "c") }.listRowSpacing(spacing) }
        let cards = screen.boxes(.card)
        #expect(cards.count == 2 && cards[0].contains(screen.text("a")) && cards[1].contains(screen.text("c")) && !cards.contains { $0.intersects(screen.text("b")) })
    }
    @Test func badgesStandAtTheEndOfARow() {
        let screen = Screen { List { Text(verbatim: "a").badge(3); Text(verbatim: "b").badge(0); Text(verbatim: "c").badge("new").badgeProminence(.increased) } }
        #expect(screen.texts == ["a", "3", "b", "c", "new"] && screen.text("3").maxX == 164 && screen.boxes(.red).count == 1)
    }
    /// The arrow is the row's last, and what else is said of the row does not keep it from being a link.
    @Test func aBadgeOfALinkStandsBeforeItsArrow() {
        let screen = Screen { NavigationStack { List { NavigationLink("row") { Text(verbatim: "page") }.badge(3); NavigationLink("plain") { Text(verbatim: "other") }.navigationLinkIndicatorVisibility(.hidden).badge(4) } } }
        #expect(screen.text("3").maxX < screen.text("4").maxX && screen.text("4").maxX == 164)
        screen.send("onTap", to: "row")
        #expect(screen.texts.contains("page"))
    }
    @Test func aLinkBesideOtherViewsIsOneOfTheRow() {
        let screen = Screen { NavigationStack { List { HStack { Text(verbatim: "a"); NavigationLink("b") { Text(verbatim: "page") } } } } }
        screen.send("onTap", to: "a")
        #expect(screen.texts.contains("page"))
    }
    @Test func aLinkInAListIsItsWholeRow() {
        let screen = Screen { NavigationStack { List { NavigationLink("row") { Text(verbatim: "page") } } } }
        let row = screen.text("row")
        #expect(screen.touched(at: CGPoint(x: 150, y: row.midY)).contains { $0.attributes["accessibilityLabel"] as? String == "row" && $0.attributes["accessibilityCategory"] as? String == "button" })
        screen.send("onTap", to: "row")
        #expect(screen.texts.contains("page"))
    }
    @Test func aMenuOfAListIsForItsRows() {
        struct Page: View { @State var chosen: Int? = 1; @State var said = "none"
            var body: some View {
                Text(verbatim: said)
                List(1..<3, id: \.self, selection: $chosen) { Text(verbatim: "row \($0)") }
                    .contextMenu(forSelectionType: Int.self) { rows in Button("about \(rows.sorted())") { said = "asked" } } primaryAction: { said = "opened \($0.sorted())" }
            }
        }
        let screen = Screen(CGSize(width: 400, height: 600)) { VStack { Page() } }
        screen.send("onTap", to: "row 2")
        #expect(screen.texts.contains("opened [2]"))
        screen.send("onLongPress", to: "row 2")
        #expect(screen.texts.contains("about [2]"))
        screen.send("onTap", to: "about [2]")
        #expect(screen.texts == ["asked", "row 1", "row 2"])
    }
    @Observable final class ColoredRows { var isRed = false; var rows = 1 }
    struct ColoredList: View {
        let model: ColoredRows
        var body: some View {
            List { Section("a") { ForEach(0..<model.rows, id: \.self) { Text(verbatim: "row \($0)") } }.listRowBackground(model.isRed ? Color.red : nil).padding(.leading, 10) }
        }
    }
    @Test func whatIsSaidOfASectionIsSaidOfItsRows() {
        let model = ColoredRows(), red = Color.red.resolved(in: EnvironmentValues()).css
        let screen = Screen(CGSize(width: 390, height: 700)) { ColoredList(model: model) }
        func cards() -> Int { screen.all.filter { $0.attributes["borderRadius"] as? Double == 26 }.count }
        func reds() -> Int { screen.all.filter { $0.attributes["background"] as? String == red }.count }
        #expect(cards() == 1 && reds() == 0)
        (model.isRed, model.rows) = (true, 2)
        screen.session.update()
        #expect(cards() == 1 && reds() == 2)
        let places = screen.all.filter { ($0.attributes["value"] as? String)?.hasPrefix("row") == true }.map(\.place.minX)
        #expect(places == [46, 46])
    }

    @Test func theSymbolsOfRowsAreTinted() {
        let screen = Screen(CGSize(width: 400, height: 600)) { List { Label("a", systemImage: "star"); Label("b", systemImage: "star").listItemTint(.red) } }
        let colors = screen.all.filter { $0.name == "shape" }.compactMap { ($0.attributes["fillColor"] ?? $0.attributes["strokeColor"]) as? String }
        #expect(colors.count == 2 && colors[0] != colors[1])
    }
    @Test func theIndexLeadsToASection() {
        func page(_ visibility: Visibility) -> Screen {
            Screen(CGSize(width: 400, height: 600)) {
                List(["A", "B", "C"], id: \.self) { letter in Section { ForEach(0..<20) { Text(verbatim: "\(letter)\($0)") } }.sectionIndexLabel(letter) }.listSectionIndexVisibility(visibility)
            }
        }
        let screen = page(.automatic), first = screen.text("C0").minY
        screen.send("onTap", toNamed: "分区索引", #"{"x":10,"y":40}"#)
        // The section begins at the top of the list.
        let offset = screen.all.first { $0.name == "scroll" }!.attributes["contentOffsetY"] as! Double
        #expect(first - offset > 0 && first - offset < 40)
        #expect(!page(.hidden).texts.contains("A"))
    }
}
