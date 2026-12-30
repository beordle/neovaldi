import Foundation
import Testing
@testable import SwiftUI

/// Rows, bars, sheets, dialogs and columns, each in one thing that the documentation says of it.
@MainActor struct ContainerDetailTests {
    static let phone = CGSize(width: 400, height: 800), wide = CGSize(width: 1000, height: 700)
    private func swipes(_ screen: Screen) -> [RecordingBackend.Node] { screen.all.filter { $0.name == "scroll" && $0.attributes["horizontal"] as? Bool == true } }
    private func offset(_ node: RecordingBackend.Node) -> Double { (node.attributes["contentOffsetX"] as? NSNumber)?.doubleValue ?? 0 }
    private func color(_ color: Color) -> String { color.resolved(in: EnvironmentValues()).css }

    // MARK: Bars

    /// A list goes on under the bar over it, but a finger on the bar is not for the list: it pulls down the sheet.
    @Test func aBarIsNotTouchedThrough() {
        let screen = Screen(Self.phone) {
            Text(verbatim: "below").sheet(isPresented: .constant(true)) {
                NavigationStack { List { Text(verbatim: "row") }.navigationTitle("Title").navigationBarTitleDisplayMode(.inline) }.presentationDetents([.large])
            }
        }
        let onBar = screen.touched(at: CGPoint(x: Self.phone.width / 2, y: screen.text("Title").midY)), onList = screen.touched(at: CGPoint(x: Self.phone.width / 2, y: screen.text("row").midY))
        #expect(!onBar.contains { $0.name == "scroll" } && onBar.contains { $0.attributes["onDrag"] != nil })
        #expect(onList.contains { $0.name == "scroll" })
    }

    // MARK: Rows

    @Test func actionsAddUpFromTheEdge() {
        let screen = Screen(Self.phone) { List { Text(verbatim: "row").swipeActions(allowsFullSwipe: false) { Button("one") {} }.swipeActions { Button("two") {} } } }
        #expect(screen.text("one").minX > screen.text("two").maxX)
    }
    @Test func aRowShutsAfterItsActionAndWhenAnotherOpens() {
        struct Rows: View {
            @State var n = 0
            var body: some View { List { Section { Text(verbatim: "a \(n)").swipeActions { Button("act") { n += 1 } } }; Section { Text(verbatim: "b").swipeActions { Button("other") {} } } } }
        }
        let screen = Screen(Self.phone) { Rows() }
        func open(_ index: Int) {
            screen.session.event(element: swipes(screen)[index].id, name: "onDragEnd", arguments: #"[{"x":60,"y":0,"velocityX":0}]"#)
            screen.session.update()
        }
        open(0)
        #expect(offset(swipes(screen)[0]) > 60)
        open(1)
        #expect(offset(swipes(screen)[0]) < 0.1 && offset(swipes(screen)[1]) > 60)
        open(0)
        screen.send("onTap", toNamed: "act")
        #expect(screen.texts.contains("a 1") && offset(swipes(screen)[0]) < 0.1)
        // So does one that was swiped all the way.
        screen.session.event(element: swipes(screen)[0].id, name: "onDragEnd", arguments: #"[{"x":300,"y":0,"velocityX":0}]"#)
        screen.session.update()
        #expect(screen.texts.contains("a 2") && offset(swipes(screen)[0]) < 0.1)
    }
    @Test func aWholeCollectionCanBeKeptFromDeletion() {
        func names(_ isDisabled: Bool) -> Int { swipes(Screen(Self.phone) { List { ForEach(["a", "b"], id: \.self) { Text(verbatim: $0) }.onDelete { _ in }.deleteDisabled(isDisabled) } }).count }
        #expect(names(false) == 2 && names(true) == 0)
    }
    @Test func aRowSaysWhereTheLineBelowItIs() {
        let screen = Screen(Self.phone) {
            List {
                HStack(spacing: 10) { Color.red.frame(width: 30, height: 10); Text(verbatim: "name").alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }.alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] } }
                Text(verbatim: "next")
                Text(verbatim: "last")
            }
        }
        let lines = screen.boxes(.rowSeparator)
        #expect(lines.count == 2 && abs(lines[0].minX - screen.text("name").minX) < 0.1 && abs(lines[0].maxX - screen.text("name").maxX) < 0.1)
        #expect(abs(lines[1].minX - screen.text("next").minX) < 0.1)
    }

    // MARK: Scrolling

    @Test func aViewThatIsSeenIsNotScrolledTo() {
        struct Rows: View { var body: some View { ScrollViewReader { proxy in VStack(spacing: 0) { Button("near") { proxy.scrollTo(3) }; Button("far") { proxy.scrollTo(30) }; ScrollView { VStack(spacing: 0) { ForEach(0..<40) { Text(verbatim: "row \($0)").frame(height: 50) } } } } } } }
        let screen = Screen(Self.phone) { Rows() }
        func offset() -> Double { (screen.all.first { $0.name == "scroll" }!.attributes["contentOffsetY"] as? NSNumber)?.doubleValue ?? 0 }
        screen.send("onTap", to: "near")
        #expect(offset() == 0)
        screen.send("onTap", to: "far")
        let room = Double(screen.all.first { $0.name == "scroll" }!.place.height)
        #expect(abs(offset() - (31 * 50 - room)) < 0.1)
        // The user has gone back since.
        let scroll = screen.all.first { $0.name == "scroll" }!
        screen.session.event(element: scroll.id, name: "onScroll", arguments: #"[{"x":0,"y":400}]"#)
        screen.send("onTap", to: "near")
        #expect(abs(offset() - 150) < 0.1)
    }
    @Test func targetsAreTheOutermostViews() {
        final class Seen { var ids: [Int] = [] }
        let seen = Seen()
        _ = Screen(Self.phone) { ScrollView { VStack(spacing: 0) { ForEach(0..<30) { row in VStack(spacing: 0) { ForEach(100..<102) { _ in Color.red.frame(height: 25) } }.id(row) } }.scrollTargetLayout() }.onScrollTargetVisibilityChange(idType: Int.self) { seen.ids = $0 } }
        #expect(seen.ids == Array(0..<16), "\(seen.ids)")
    }
    @Test func aTargetLayoutCostsAsMuchAsItsRows() {
        func time(_ count: Int) -> Duration {
            let clock = ContinuousClock()
            return (0..<3).map { _ in clock.measure { _ = Screen(Self.phone) { ScrollView { VStack(spacing: 0) { ForEach(0..<count, id: \.self) { _ in Color.red.frame(height: 20) } }.scrollTargetLayout() } } } }.min()!
        }
        // Four times the rows take about four times as long, not sixteen times.
        #expect(time(4000) < time(1000) * 9)
    }

    // MARK: Bars

    @Test func anAutomaticTitleIsAsOnThePageBefore() {
        func height(_ mode: NavigationBarItem.TitleDisplayMode?) -> CGFloat {
            Screen(Self.phone) { NavigationView { if let mode { Text(verbatim: "x").navigationBarTitle("T", displayMode: mode) } else { Text(verbatim: "x").navigationBarTitle("T") } } }.text("T").height
        }
        #expect(height(.automatic) == height(nil) && height(.inline) < height(nil))
    }
    @Test func theBackgroundOfABarCanBeHidden() {
        func bars(_ visibility: Visibility) -> Int {
            Screen(Self.phone) { NavigationStack { Text(verbatim: "x").navigationTitle("T").toolbarBackground(Color.red, for: .navigationBar).toolbarBackground(visibility, for: .navigationBar) } }.boxes(.red).count
        }
        #expect(bars(.hidden) == 0 && bars(.visible) == 1 && bars(.automatic) == 1)
    }
    @Test func theOtherBarsHaveBackgroundsAndColorsToo() {
        struct Tabs: View {
            let isPlain: Bool
            var body: some View {
                TabView {
                    NavigationStack {
                        Text(verbatim: "x").toolbar { ToolbarItem(placement: .bottomBar) { Text(verbatim: "low").foregroundStyle(.primary) } }
                            .toolbarBackground(isPlain ? AnyShapeStyle(.clear) : AnyShapeStyle(Color.red), for: .tabBar).toolbarColorScheme(isPlain ? nil : .dark, for: .tabBar, .bottomBar).toolbarBackground(isPlain ? .automatic : .visible, for: .bottomBar)
                    }.tabItem { Text(verbatim: "tab") }
                    Text(verbatim: "y").tabItem { Text(verbatim: "other") }
                }
            }
        }
        let plain = Screen(Self.phone) { Tabs(isPlain: true) }, screen = Screen(Self.phone) { Tabs(isPlain: false) }
        let bar = screen.boxes(.red)
        #expect(bar.count == 1 && bar[0].maxY == 800 && bar[0].minX == 0 && bar[0].contains(screen.text("other")))
        #expect(plain.boxes(.red).isEmpty)
        func ink(_ screen: Screen, _ text: String) -> String? { screen.all.first { $0.attributes["value"] as? String == text }?.attributes["color"] as? String }
        #expect(ink(screen, "other") != ink(plain, "other") && ink(screen, "low") != ink(plain, "low"))
        // The other page says nothing about it.
        screen.send("onTap", to: "other")
        #expect(screen.boxes(.red).isEmpty && ink(screen, "tab") == ink(plain, "other"))
    }
    @Test func aTabThatSearchesTellsWhatOthersTell() {
        struct Tabs: View {
            let isDisabled: Bool
            @State var chosen = 1
            var body: some View {
                TabView(selection: $chosen) { Tab("A", systemImage: "house", value: 1) { Text(verbatim: "page 1") }; Tab(value: 2, role: .search) { Text(verbatim: "page 2") }.badge(3).accessibilityIdentifier("find").disabled(isDisabled) }
            }
        }
        let screen = Screen(Self.phone) { Tabs(isDisabled: true) }, tab = screen.all.first { $0.attributes["accessibilityId"] as? String == "find" }
        #expect(tab?.attributes["accessibilityStateDisabled"] as? Bool == true && tab?.attributes["accessibilityLabel"] as? String == "搜索" && screen.texts.contains("3"))
        screen.send("onTap", toNamed: "搜索")
        #expect(screen.texts.contains("page 1"))
        let live = Screen(Self.phone) { Tabs(isDisabled: false) }
        live.send("onTap", toNamed: "搜索")
        #expect(live.texts.contains("page 2"))
    }

    // MARK: Search

    @Test func aSearchWithoutResultsNamesWhatWasLookedFor() {
        struct Page: View {
            @State var text = "Bob"
            let isInside: Bool
            var body: some View {
                NavigationStack {
                    if isInside { VStack { ContentUnavailableView.search; Button("other") { text = "Al" } }.searchable(text: $text) } else {
                        Button("other") { text = "Al" }.searchable(text: $text).overlay(alignment: .bottom) { ContentUnavailableView.search.fixedSize() }
                    }
                }
            }
        }
        for isInside in [true, false] {
            let screen = Screen(Self.phone) { Page(isInside: isInside) }
            #expect(screen.texts.contains("“Bob”无结果"), "\(isInside)")
            screen.send("onTap", to: "other")
            #expect(screen.texts.contains("“Al”无结果"), "\(isInside)")
        }
        #expect(Screen(Self.phone) { ContentUnavailableView.search }.texts.contains("无结果"))
        #expect(Screen(Self.phone) { ContentUnavailableView.search(text: "Cy") }.texts.contains("“Cy”无结果"))
    }

    // MARK: Presentation

    private struct NoHeight: CustomPresentationDetent { static func height(in context: Context) -> CGFloat? { nil } }
    @Test func aSheetWithoutAHeightIsALargeOne() {
        func top(_ detents: Set<PresentationDetent>) -> CGFloat { Screen(Self.phone) { Text(verbatim: "x").sheet(isPresented: .constant(true)) { Text(verbatim: "sheet").frame(maxHeight: .infinity, alignment: .top).presentationDetents(detents) } }.text("sheet").minY }
        #expect(top([]) == top([.large]) && top([.custom(NoHeight.self)]) == top([.large]) && top([.custom(NoHeight.self), .medium]) == top([.medium]))
        #expect(top([.medium]) > top([.large]) + 100)
    }
    @MainActor @Observable final class Model { var name = "first"; var shows = true }
    @Test func aDialogAboutAValueSaysWhatItSaidWhenItCame() {
        struct Page: View {
            @Bindable var model: Model
            let isAlert: Bool
            var body: some View {
                if isAlert { Text(verbatim: "x").alert("title \(model.name)", isPresented: $model.shows, presenting: model.name) { Button("ok \($0)") {} } message: { Text(verbatim: "message \($0)") } } else {
                    Text(verbatim: "x").confirmationDialog("title \(model.name)", isPresented: $model.shows, titleVisibility: .visible, presenting: model.name) { Button("ok \($0)") {} } message: { Text(verbatim: "message \($0)") }
                }
            }
        }
        for isAlert in [true, false] {
            let model = Model(), screen = Screen(Self.phone) { Page(model: model, isAlert: isAlert) }
            model.name = "second"
            screen.session.update()
            #expect(screen.texts.contains("message first") && screen.texts.contains("ok first") && !screen.texts.contains { $0.hasSuffix("second") })
            // The next one is about the new value.
            model.shows = false
            screen.session.update()
            model.shows = true
            screen.session.update()
            #expect(screen.texts.contains("message second") && !screen.texts.contains("message first"))
        }
    }

    // MARK: Tables

    @Test func aColumnIsAsWideAsItWantsToBe() {
        struct Person: Identifiable { let id: Int }
        let screen = Screen(Self.wide) {
            Table([Person(id: 1)]) {
                TableColumn("A") { _ in Text(verbatim: "a") }.width(min: 50, ideal: 100, max: 500)
                TableColumn("B") { _ in Text(verbatim: "b") }
                if #available(iOS 17, *) { TableColumn("C") { _ in Text(verbatim: "c") }.width() }
            }
        }
        #expect(screen.text("B").minX < 150 && screen.text("c").minX > 500)
    }

    // MARK: What can be read and called

    nonisolated private struct Square: PresentationSizing { func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(root.sizeThatFits(ProposedViewSize(width: 300, height: 300))) } }
    nonisolated private struct Tenths: ScrollTargetBehavior { func updateTarget(_ target: inout ScrollTarget, context: TargetContext) { target.rect.origin.x = (target.rect.minX / 10).rounded() * 10 } }
    nonisolated private func go(_ proxy: ScrollViewProxy) { proxy.scrollTo(1, anchor: .top) }
    @Test func documentedMembers() {
        let position = ScrollPosition(id: "a")
        #expect(position.viewID as? String == "a" && ScrollPosition(y: 3).viewID == nil)
        var scroll = ScrollView { Text(verbatim: "in") }
        #expect(scroll.showsIndicators)
        scroll.showsIndicators = false
        #expect(!scroll.showsIndicators && scroll.content == Text(verbatim: "in"))
        #expect(TableColumnAlignment.numeric(Locale.NumberingSystem("latn")) == .trailing)
        struct Reads: View { @Environment(\.navigationLinkIndicatorVisibility) var visibility; var body: some View { Text(verbatim: "\(visibility == .hidden)") } }
        let screen = Screen(Self.phone) { NavigationStack { Reads().navigationLinkIndicatorVisibility(.hidden).toolbar { ToolbarItem(id: "one", placement: .topBarLeading) { Text(verbatim: "item") } } } }
        #expect(screen.texts.contains("true") && screen.texts.contains("item"))
        let sheet = Screen(Self.wide) { Text(verbatim: "x").sheet(isPresented: .constant(true)) { Color.red.presentationSizing(Square()) } }
        #expect(sheet.boxes(.red).first?.size == CGSize(width: 300, height: 300))
    }
    @Test func aPageStandsOnWhatItsViewSays() {
        struct Page: View {
            @State var isBlue = false
            var body: some View {
                NavigationStack {
                    VStack { Button("turn") { isBlue.toggle() }; NavigationLink("go") { Text(verbatim: "next").containerBackground(for: .navigation, alignment: .bottom) { Color.yellow.frame(height: 30) } } }
                        .navigationTitle("T").containerBackground(isBlue ? .blue : .red, for: .navigation)
                }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        #expect(screen.boxes(.red).map(\.size) == [Self.phone])
        screen.send("onTap", to: "turn")
        #expect(screen.boxes(.red).isEmpty && screen.boxes(.blue).map(\.size) == [Self.phone])
        screen.send("onTap", to: "go")
        #expect(screen.boxes(.yellow) == [CGRect(x: 0, y: Self.phone.height - 30, width: Self.phone.width, height: 30)])
    }
}
