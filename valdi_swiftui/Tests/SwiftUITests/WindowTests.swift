import Foundation
import Testing
@testable import SwiftUI

/// Texts in little room, what lies beside the safe area, tabs, pages, and what the window tells its views.
@MainActor struct WindowTests {
    private let small = Font.system(size: 10)

    @Test func textsShrinkAsFarAsTheyMay() {
        let screen = Screen { Text(verbatim: "aaaaaaaaaa").font(small).lineLimit(1).minimumScaleFactor(0.5).frame(width: 40) }
        let font = screen.all.first { $0.name == "label" }!.attributes["font"] as! String
        let size = Double(font.split(separator: " ").last!)!
        #expect(size <= 8 && size > 7.5 && screen.text("aaaaaaaaaa").width <= 40)
        // One word is made smaller as well, though it takes no second line.
        let word = Screen { Text(verbatim: "80%").font(small).lineLimit(1).minimumScaleFactor(0.5).frame(width: 12) }
        let wordFont = word.all.first { $0.name == "label" }!.attributes["font"] as! String, wordSize = Double(wordFont.split(separator: " ").last!)!
        // Half a point more than its place is not seen.
        #expect(wordSize < 8.4 && wordSize > 7.5)
        let roomy = Screen { Text(verbatim: "aaaa").font(small).lineLimit(1).minimumScaleFactor(0.5).frame(width: 40) }
        #expect(roomy.all.first { $0.name == "label" }!.attributes["font"] as? String == "system 10.0")
    }
    @Test func longTextsAreCutInTheMiddle() {
        let screen = Screen { Text(verbatim: "abcdefghij").font(small).lineLimit(1).truncationMode(.middle).frame(width: 30) }
        #expect(screen.texts == ["abc…ij"])
        #expect(screen.all.first { $0.name == "label" }!.attributes["accessibilityLabel"] as? String == "abcdefghij")
        #expect(Screen { Text(verbatim: "abcdefghij").font(small).lineLimit(1).truncationMode(.head).frame(width: 30) }.texts == ["…fghij"])
    }
    @Test func textsAreWrittenAsTold() {
        let screen = Screen { VStack { Text(verbatim: "Ab").textCase(.uppercase); Text(0.25, format: .percent) }.environment(\.locale, Locale(identifier: "en_US")) }
        #expect(screen.texts[0] == "AB" && screen.texts[1].contains("25"))
        #expect(Screen { Text(verbatim: "a").lineLimit(3, reservesSpace: true).font(small) }.text("a").height == 30)
    }

    private func phone<V: View>(@ViewBuilder _ view: @escaping () -> V) -> Screen {
        let screen = Screen(CGSize(width: 200, height: 400), view)
        screen.session.resize(CGSize(width: 200, height: 400), safeArea: EdgeInsets(top: 40, leading: 0, bottom: 20, trailing: 0))
        screen.session.update()
        return screen
    }
    @Test func backgroundsGoOnBesideTheSafeArea() {
        let whole = CGRect(x: 0, y: 0, width: 200, height: 400)
        #expect(phone { Color.clear.background(Color.red) }.boxes(.red) == [whole])
        #expect(phone { Color.clear.background(Color.red, ignoresSafeAreaEdges: .top) }.boxes(.red) == [CGRect(x: 0, y: 0, width: 200, height: 380)])
        #expect(phone { Color.red }.boxes(.red) == [CGRect(x: 0, y: 40, width: 200, height: 340)])
        #expect(phone { Color.red.ignoresSafeArea() }.boxes(.red) == [whole])
        // What does not touch its edge stays as it is.
        #expect(phone { Color.red.frame(width: 50, height: 50).ignoresSafeArea() }.boxes(.red)[0].size == CGSize(width: 50, height: 50))
        #expect(phone { Text(verbatim: "a").font(small).background(Color.red) }.boxes(.red)[0].size == CGSize(width: 5, height: 10))
    }

    private struct Tabs: View {
        @State var chosen = 1
        let log: (String) -> Void
        var body: some View {
            TabView(selection: $chosen) {
                Tab("first", systemImage: "house", value: 1) { Text(verbatim: "page 1").onAppear { log("+1") }.onDisappear { log("-1") } }
                Tab("second", systemImage: "gear", value: 2) { Counter().onAppear { log("+2") }.onDisappear { log("-2") } }.badge(3)
            }
        }
    }
    private struct Counter: View { @State private var count = 0; var body: some View { Button("count \(count)") { count += 1 } } }
    private final class Log { var lines: [String] = [] }

    @Test func tabsKeepWhatTheyShowed() {
        let log = Log()
        let screen = Screen { Tabs { log.lines.append($0) } }
        #expect(screen.texts.contains("page 1") && !screen.texts.contains("count 0") && screen.texts.contains("3"))
        #expect(log.lines == ["+1"])
        screen.send("onTap", to: "second")
        #expect(log.lines == ["+1", "-1", "+2"])
        screen.send("onTap", to: "count 0")
        screen.send("onTap", to: "first")
        #expect(screen.texts.contains("page 1") && !screen.texts.contains("count 1"))
        screen.send("onTap", to: "second")
        #expect(screen.texts.contains("count 1"))
        // Which of two that change at once is told first is not said.
        #expect(log.lines.sorted() == ["+1", "+1", "+2", "+2", "-1", "-1", "-2"].sorted())
    }
    @Test func tabBarsAreBelowAPhonesPageAndAboveAWideOne() {
        let narrow = Screen { Tabs { _ in } }, wide = Screen(CGSize(width: 900, height: 600)) { Tabs { _ in } }
        #expect(narrow.text("first").minY > 340 && wide.text("first").maxY < 60)
        #expect(narrow.text("page 1").midY < 200 && wide.text("page 1").midY > 300)
    }
    @Test func viewsWithTabItemsAreTabs() {
        struct Old: View {
            @State var chosen = "b"
            var body: some View {
                TabView(selection: $chosen) {
                    Text(verbatim: "page a").tabItem { Label("a", systemImage: "house") }.tag("a")
                    Text(verbatim: "page b").tabItem { Label("b", systemImage: "gear") }.tag("b")
                }
            }
        }
        let screen = Screen { Old() }
        #expect(screen.texts.contains("page b") && !screen.texts.contains("page a"))
        screen.send("onTap", to: "a")
        #expect(screen.texts.contains("page a"))
    }

    @Test func theChosenTabHasTheTint() {
        let screen = Screen(CGSize(width: 402, height: 874)) { Tabs { _ in } }
        func color(_ text: String) -> String? { screen.all.first { $0.attributes["value"] as? String == text }?.attributes["color"] as? String }
        let (tint, primary) = (Color.blue.resolved(in: EnvironmentValues()).css, Color.primary.resolved(in: EnvironmentValues()).css)
        #expect(color("first") == tint && color("second") == primary)
        // As far from the lower edge as from the sides of a phone.
        #expect(screen.panes[0].maxY == 853 && screen.panes[0].height == 62)
        screen.send("onTap", to: "second")
        #expect(color("first") == primary && color("second") == tint)
    }

    private struct Pages: View {
        @State var shown = false
        var body: some View {
            NavigationStack {
                Button("open") { shown = true }.navigationTitle("root").navigationBarTitleDisplayMode(.inline)
                    .navigationDestination(isPresented: $shown) { Inner().navigationTitle("inner").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar) }
            }
        }
        struct Inner: View { @Environment(\.dismiss) var dismiss; var body: some View { Button("close") { dismiss() } } }
    }
    @Test func pagesComeOverEachOther() {
        let screen = Screen { Pages() }
        screen.send("onTap", to: "open")
        #expect(screen.texts.contains("inner") && screen.touched(at: CGPoint(x: 100, y: 222)).contains { $0.attributes["accessibilityLabel"] as? String == "close" })
        // The one below is covered.
        let open = screen.text("open")
        #expect(!screen.touched(at: CGPoint(x: open.midX, y: open.midY + 60)).contains { $0.attributes["accessibilityLabel"] as? String == "open" })
        screen.send("onTap", to: "close")
        #expect(!screen.texts.contains("inner"))
        screen.send("onTap", to: "open")
        let back = screen.touched(at: CGPoint(x: 20, y: 22)).last!
        #expect(back.attributes["accessibilityLabel"] as? String == "返回")
        screen.session.event(element: back.id, name: "onTap", arguments: "[{}]")
        screen.session.update()
        #expect(!screen.texts.contains("inner"))
    }
    @Test func aPageHidesTheTabBar() {
        struct Both: View { @State var chosen = 1; var body: some View { TabView(selection: $chosen) { Tab("tab", systemImage: "house", value: 1) { Pages() } } } }
        let screen = Screen { Both() }
        #expect(screen.texts.contains("tab"))
        screen.send("onTap", to: "open")
        #expect(!screen.texts.contains("tab"))
    }
    @Test func aHiddenBarTakesNoRoom() {
        let screen = Screen { NavigationStack { Color.red.navigationTitle("title").toolbar(.hidden, for: .navigationBar) } }
        #expect(screen.boxes(.red)[0].height == 400 && screen.texts.isEmpty)
    }

    private struct Told: View {
        @Environment(\.scenePhase) var phase; @Environment(\.horizontalSizeClass) var width; @Environment(\.openURL) var openURL
        @State var opened = "none"
        var body: some View {
            VStack {
                Text(verbatim: "\(phase) \(width!)")
                Text(verbatim: opened).onOpenURL { opened = $0.lastPathComponent }
                Link("link", destination: URL(string: "https://example.com/a")!)
            }
        }
    }
    @Test func theWindowTellsItsViews() {
        let screen = Screen { Told() }
        #expect(screen.texts.contains("active compact"))
        screen.session.setActive(false)
        screen.session.resize(CGSize(width: 800, height: 500))
        screen.session.update()
        #expect(screen.texts.contains("background regular"))
        screen.session.open(URL(string: "file:///b.3mf")!)
        screen.session.update()
        #expect(screen.texts.contains("b.3mf"))
        screen.send("onTap", to: "link")
        #expect(screen.backend.openedURLs.map(\.absoluteString) == ["https://example.com/a"])
    }

    @Test func scrollsToAView() {
        struct Long: View {
            var body: some View {
                ScrollViewReader { proxy in
                    ScrollView { VStack(spacing: 0) { Button("go") { proxy.scrollTo(30, anchor: .top) }.frame(height: 20); ForEach(0..<50) { Text(verbatim: "row \($0)").frame(height: 20) } } }
                }
            }
        }
        let screen = Screen { Long() }
        func offset() -> Double? { screen.all.first { $0.name == "scroll" }!.attributes["contentOffsetY"] as? Double }
        #expect(offset() == nil)
        screen.send("onTap", to: "go")
        let first = offset()!
        #expect(abs(first - 620) < 0.02)
        // Again, after the user scrolled away: the engine must see another value.
        screen.send("onTap", to: "go")
        #expect(offset() != first && abs(offset()! - 620) < 0.02)
    }
    /// The rows go on behind the bar and to the window's edge; the last still comes to rest above the bar.
    @Test func whatScrollsGoesOnBehindTheTabBar() {
        struct Page: View {
            @State var tab = 0
            var body: some View {
                TabView(selection: $tab) {
                    ScrollViewReader { proxy in
                        ScrollView { VStack(spacing: 0) { Button("go") { proxy.scrollTo(29, anchor: .bottom) }.frame(height: 20); ForEach(0..<30) { Text(verbatim: "row \($0)").frame(height: 40) } } }
                    }.tabItem { Text(verbatim: "first") }.tag(0)
                }
            }
        }
        let screen = Screen(CGSize(width: 402, height: 874)) { Page() }
        let scroll = screen.all.first { $0.name == "scroll" }!, bar = screen.panes[0]
        #expect(scroll.place.maxY == 874)
        let covered = scroll.place.maxY - bar.minY
        #expect(scroll.attributes["scrollIndicatorEndInset"] as? Double == Double(covered))
        #expect(scroll.children[0].place.height == 20 + 30 * 40 + covered)
        screen.send("onTap", to: "go")
        let offset = screen.all.first { $0.name == "scroll" }!.attributes["contentOffsetY"] as! Double
        #expect(abs(offset - Double(20 + 30 * 40 - (bar.minY - scroll.place.minY))) < 0.02)
    }
    @Test func alertsOfAnItem() {
        struct Item: Identifiable { let id = 1 }
        struct Asks: View {
            @State var item: Item? = Item()
            @State var said = "nothing"
            var body: some View {
                Text(verbatim: said).alert(item: $item) { _ in
                    Alert(title: Text("title"), message: Text("message"), primaryButton: .default(Text("yes")) { said = "yes" }, secondaryButton: .cancel(Text("no")))
                }
            }
        }
        let screen = Screen { Asks() }
        #expect(["title", "message", "yes", "no"].allSatisfy(screen.texts.contains))
        screen.send("onTap", to: "yes")
        #expect(screen.texts == ["yes"])
    }
    @Test func aLongTouchOpensAMenu() {
        struct Row: View { @State var said = "row"; var body: some View { Text(verbatim: said).contextMenu { Button("rename") { said = "renamed" } } } }
        let screen = Screen { Row() }
        screen.send("onLongPress", to: "row", #"{"state": 0}"#)
        screen.send("onTap", to: "rename")
        #expect(screen.texts == ["renamed"])
    }
    @Test func aCoverIsTheWholeWindowAndOnlyTheAppClosesIt() {
        struct Covered: View { @State var shown = true; var body: some View { Text(verbatim: "below").fullScreenCover(isPresented: $shown) { Button("done") { shown = false } } } }
        let screen = Screen { Covered() }
        #expect(screen.boxes(.background).contains(CGRect(x: 0, y: 0, width: 200, height: 400)))
        screen.send("onTap", to: "done")
        #expect(screen.texts == ["below"])
    }
}
