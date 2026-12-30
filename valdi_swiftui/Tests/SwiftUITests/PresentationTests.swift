import Foundation
import Testing
@testable import SwiftUI

@MainActor struct PresentationTests {
    /// The tap's place in the window, for a menu to open beside.
    private func tap(_ x: Int, _ y: Int) -> String { #"{"x":5,"y":5,"absoluteX":\#(x + 5),"absoluteY":\#(y + 5)}"# }

    @Test func aLinkInAMenuOpensOnTheStackOfItsPage() {
        let screen = Screen(CGSize(width: 400, height: 800)) {
            NavigationStack {
                Menu("menu") { NavigationLink("open", value: 7) }.navigationDestination(for: Int.self) { Text(verbatim: "page \($0)") }
            }
        }
        screen.send("onTap", to: "menu")
        screen.send("onTap", to: "open")
        screen.settle()
        #expect(screen.texts.contains("page 7") && !screen.texts.contains("open"), "\(screen.texts)")
    }
    @Test func aSheetComesAndGoes() {
        let log = Log()
        struct Inside: View {
            @Environment(\.dismiss) var dismiss
            var body: some View { Button("close") { dismiss() }.presentationDetents([.medium]) }
        }
        struct Parent: View {
            let log: Log
            @State var shows = false
            var body: some View { Button("open") { shows = true }.font(.caption).sheet(isPresented: $shows, onDismiss: { log.lines.append("gone") }) { Inside() } }
        }
        let screen = Screen { Parent(log: log) }
        screen.send("onTap", to: "open")
        #expect(screen.backend.animated.contains("LiquidGlassView.translationY"))
        #expect(screen.texts == ["open", "close"])
        // What is behind is not there for a screen reader or a test, until the sheet is gone.
        func hidden() -> [Bool] { screen.backend.root!.children.map { $0.attributes["accessibilityNavigation"] as? String == "ignored" } }
        #expect(hidden().first == true && hidden().last == false)
        // It floats, a pane of glass over the lower half of the window.
        #expect(screen.panes == [CGRect(x: 8, y: 198, width: 184, height: 194)])
        screen.send("onTap", to: "close")
        #expect(screen.texts == ["open"] && hidden() == [false])
        #expect(log.lines == ["gone"])
    }

    @Test func aSheetOfAnItem() {
        struct Item: Identifiable { let id: Int }
        struct Parent: View {
            @State var item: Item?
            var body: some View { Button("open") { item = Item(id: 7) }.sheet(item: $item) { Text(verbatim: "item \($0.id)") } }
        }
        let screen = Screen { Parent() }
        screen.send("onTap", to: "open")
        #expect(screen.texts.last == "item 7")
        // A tap beside the sheet closes it.
        let scrim = screen.backend.root!.children.dropFirst().first!
        screen.session.event(element: scrim.id, name: "onTap", arguments: "[{}]")
        screen.session.update()
        #expect(screen.texts == ["open"])
    }

    @Test func anAlertClosesWithItsButtons() {
        struct Parent: View {
            @State var asks = false
            @State var count = 1
            var body: some View {
                Button("left \(count)") { asks = true }.alert("Delete?", isPresented: $asks) {
                    Button("Delete", role: .destructive) { count -= 1 }
                    Button("Cancel", role: .cancel) {}
                } message: { Text(verbatim: "It is gone then.") }
            }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Parent() }
        screen.send("onTap", to: "left 1")
        #expect(screen.texts == ["left 1", "Delete?", "It is gone then.", "Cancel", "Delete"])
        // Both fit beside each other.
        let places = ["Cancel", "Delete"].map { text in screen.all.first { $0.attributes["value"] as? String == text }!.place }
        #expect(places[0].midY == places[1].midY && places[0].maxX < places[1].minX)
        screen.send("onTap", to: "Delete")
        #expect(screen.texts == ["left 0"])
    }

    @Test func anAlertWithoutButtonsHasOne() {
        struct Parent: View { @State var shows = true; var body: some View { Text(verbatim: "x").alert("Done", isPresented: $shows) {} } }
        let screen = Screen { Parent() }
        #expect(screen.texts == ["x", "Done", "好"])
        screen.send("onTap", to: "好")
        #expect(screen.texts == ["x"])
    }

    @Test func aMenuOpensWhereThereIsRoom() {
        struct Parent: View {
            @State var done = ""
            var body: some View { Menu { Button("first") { done = "first" }; Button("second") { done = "second" } } label: { Text(verbatim: "menu \(done)") } }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Parent() }
        screen.send("onTap", to: "menu ", tap(100, 100))
        // Over the label, and no closer to the side than on a phone.
        #expect(screen.panes == [CGRect(x: 27, y: 97, width: 250, height: 104)])
        screen.send("onTap", to: "second")
        #expect(screen.texts == ["menu second"])
        screen.send("onTap", to: "menu second", tap(100, 760))
        #expect(screen.panes[0].maxY > 760 && screen.panes[0].maxY < 800)
    }

    /// Sections, dividers and the choices of a picker are groups, with a line between two of them.
    @Test func aMenuShowsItsGroups() {
        struct Parent: View {
            @State var kind = 1
            var body: some View {
                Menu {
                    Section { Button("a") {}; Button("b") {} }
                    Section("title") { Button("c") {} }
                    Divider()
                    Picker("kind", selection: $kind) { Text(verbatim: "one").tag(1); Text(verbatim: "two").tag(2) }
                    Button("d") {}
                } label: { Text(verbatim: "menu") }
            }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Parent() }
        screen.send("onTap", to: "menu", tap(100, 100))
        #expect(screen.texts == ["menu", "a", "b", "title", "c", "one", "two", "d"])
        let top = screen.panes[0].minY, lines = screen.boxes(.rowSeparator).map { $0.midY - top }
        #expect(lines.count == 3 && lines[0] == 10 + 2 * 42 + 10.5)
        #expect(screen.boxes(.rowSeparator).allSatisfy { $0.minX == screen.panes[0].minX + 24 })
    }

    /// Out of a button of a bar a menu opens where that begins, and its glass is that of the button.
    @Test func aMenuTakesThePlaceOfAButtonInABar() {
        let screen = Screen(CGSize(width: 400, height: 800)) { NavigationStack { Color.red.toolbar { ToolbarItem { Menu("more", systemImage: "ellipsis") { Button("a") {} } } } } }
        let button = screen.panes[0], control = screen.all.last { $0.attributes["onTap"] != nil }!
        screen.session.event(element: control.id, name: "onTap", arguments: "[\(tap(Int(button.minX), Int(button.minY)))]")
        screen.session.update()
        #expect(screen.texts == ["a"] && screen.panes.count == 1 && screen.panes[0].width == 250 && screen.panes[0].minY == button.minY)
    }

    @Test func theButtonsOfAnAlertThatAreLongStandBelowEachOther() {
        struct Parent: View {
            @State var shows = true
            @State var name = "name"
            var body: some View {
                Text(verbatim: "x").alert("Save?", isPresented: $shows) {
                    TextField("Name", text: $name)
                    Button("Cancel", role: .cancel) {}
                    Button("Save it with a name that takes a lot of room") {}
                }
            }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Parent() }
        #expect(screen.texts.suffix(2) == ["Save it with a name that takes a lot of room", "Cancel"])
    }

    @Test func aChoiceInAMenuInsideAMenuClosesBoth() {
        struct Choices: View {
            @State var done = "nothing"
            var body: some View { Menu { Menu("inner") { Button("choice") { done = "choice" } }; Button("other") {} } label: { Text(verbatim: "menu \(done)") } }
        }
        let screen = Screen { Choices() }
        screen.send("onTap", to: "menu nothing")
        screen.send("onTap", to: "inner")
        // The title of the inner one goes back to the outer one.
        #expect(screen.texts == ["menu nothing", "inner", "other", "inner", "choice"])
        let title = screen.all.last { $0.attributes["value"] as? String == "inner" }!
        var button = title
        while button.attributes["onTap"] == nil { button = button.parent! }
        screen.session.event(element: button.id, name: "onTap", arguments: "[{}]")
        screen.session.update()
        #expect(screen.texts == ["menu nothing", "inner", "other"])
        screen.send("onTap", to: "inner")
        screen.send("onTap", to: "choice")
        #expect(screen.texts == ["menu choice"])
    }

    /// The glass of a control becomes that of its menu, and comes back.
    @Test func aControlOfGlassIsTheMenuWhileThatIsOpen() {
        struct Parent: View { var body: some View { Menu { Button("choice") {} } label: { Text(verbatim: "menu") }.frame(width: 36, height: 36).glassEffect() } }
        let screen = Screen(CGSize(width: 400, height: 800)) { Parent() }
        #expect(screen.panes.count == 1 && screen.texts == ["menu"])
        screen.send("onTap", to: "menu", tap(100, 100))
        #expect(screen.panes.count == 1 && screen.panes[0].width == 250 && screen.texts == ["choice"])
        screen.send("onTap", to: "choice")
        #expect(screen.panes.count == 1 && screen.panes[0].width == 36 && screen.texts == ["menu"])
    }

    @Test func aPickerIsAMenuByDefault() {
        struct Parent: View {
            @State var kind = "PLA"
            var body: some View { Form { Picker("Material", selection: $kind) { ForEach(["PLA", "ABS"], id: \.self) { Text(verbatim: $0) } } } }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Parent() }
        #expect(screen.texts == ["Material", "PLA"])
        screen.send("onTap", to: "PLA", tap(300, 40))
        #expect(screen.texts == ["Material", "PLA", "PLA", "ABS"])
        screen.send("onTap", to: "ABS")
        #expect(screen.texts == ["Material", "ABS"])
    }
    /// Only what can be used has the tint: behind a sheet it is gray, in it and behind a menu it is not.
    @Test func theTintLosesItsColorBehindASheet() {
        struct Page: View {
            @State var shows = false
            var body: some View {
                VStack {
                    Button("open") { shows = true }
                    Text(verbatim: "accent").foregroundStyle(Color.accentColor)
                    Text(verbatim: "tint").foregroundStyle(.tint)
                    Text(verbatim: "blue").foregroundStyle(Color.blue)
                }.sheet(isPresented: $shows) { VStack { Text(verbatim: "inside").foregroundStyle(.tint); Button("close") { shows = false } } }.tint(.red)
            }
        }
        let screen = Screen { Page() }
        func color(_ text: String) -> [Int] {
            let css = screen.all.first { $0.attributes["value"] as? String == text }!.attributes["color"] as! String
            return css.dropFirst(5).split(separator: ",").prefix(3).map { Int($0.trimmingCharacters(in: .whitespaces))! }
        }
        let before = ["accent", "tint", "blue"].map(color)
        #expect(Set(before[0]).count > 1 && Set(before[1]).count > 1)
        screen.send("onTap", to: "open")
        #expect(Set(color("accent")).count == 1 && Set(color("tint")).count == 1 && color("blue") == before[2] && color("inside") == before[1])
        screen.send("onTap", to: "close")
        #expect(["accent", "tint", "blue"].map(color) == before)
    }

    /// Glass under a sheet has no light along its edge, that of the sheet has, and a menu leaves all as it is.
    @Test func glassUnderASheetIsFlat() {
        struct Page: View {
            @State var shows = false
            var body: some View {
                VStack {
                    Button("open") { shows = true }.glassEffect()
                    Menu("menu") { Button("row") {} }
                }.sheet(isPresented: $shows) { Button("close") { shows = false }.glassEffect() }
            }
        }
        let screen = Screen { Page() }
        func rims() -> [Double] { screen.all.compactMap { $0.attributes["rimIntensity"] as? Double } }
        #expect(rims() == [GlassPaint.brightRim])
        screen.send("onTap", to: "menu")
        #expect(rims().first == GlassPaint.brightRim)
        screen.send("onTap", to: "row")
        screen.send("onTap", to: "open")
        #expect(rims().first == 0 && rims().last == GlassPaint.brightRim)
        screen.send("onTap", to: "close")
        #expect(rims() == [GlassPaint.brightRim])
    }
}
