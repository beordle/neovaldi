import Foundation
import Testing
@testable import SwiftUI

@MainActor struct PresentationTests {
    /// The tap's place in the window, for a menu to open beside.
    private func tap(_ x: Int, _ y: Int) -> String { #"{"x":5,"y":5,"absoluteX":\#(x + 5),"absoluteY":\#(y + 5)}"# }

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
        #expect(screen.texts == ["open", "close"])
        // What is behind is not there for a screen reader or a test, until the sheet is gone.
        func hidden() -> [Bool] { screen.backend.root!.children.map { $0.attributes["accessibilityNavigation"] as? String == "ignored" } }
        #expect(hidden().first == true && hidden().last == false)
        // It floats, a pane of glass over the lower half of the window.
        #expect(screen.panes == [CGRect(x: 8, y: 198, width: 184, height: 194)])
        #expect(screen.backend.animated.contains("LiquidGlassView.translationY"))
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
        #expect(screen.texts == ["left 1", "Delete?", "It is gone then.", "Delete", "Cancel"])
        screen.send("onTap", to: "Delete")
        #expect(screen.texts == ["left 0"])
    }

    @Test func anAlertWithoutButtonsHasOne() {
        struct Parent: View { @State var shows = true; var body: some View { Text(verbatim: "x").alert("Done", isPresented: $shows) {} } }
        let screen = Screen { Parent() }
        #expect(screen.texts == ["x", "Done", "OK"])
        screen.send("onTap", to: "OK")
        #expect(screen.texts == ["x"])
    }

    @Test func aMenuOpensWhereThereIsRoom() {
        struct Parent: View {
            @State var done = ""
            var body: some View { Menu { Button("first") { done = "first" }; Button("second") { done = "second" } } label: { Text(verbatim: "menu \(done)") } }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Parent() }
        screen.send("onTap", to: "menu ", tap(100, 100))
        #expect(screen.boxes(.card)[0].minY > 100 && screen.boxes(.card)[0].height == 88)
        screen.send("onTap", to: "second")
        #expect(screen.texts == ["menu second"])
        screen.send("onTap", to: "menu second", tap(100, 760))
        #expect(screen.boxes(.card)[0].maxY < 760)
    }

    @Test func aChoiceInAMenuInsideAMenuClosesBoth() {
        struct Choices: View {
            @State var done = "nothing"
            var body: some View { Menu { Menu("inner") { Button("choice") { done = "choice" } }; Button("other") {} } label: { Text(verbatim: "menu \(done)") } }
        }
        let screen = Screen { Choices() }
        screen.send("onTap", to: "menu nothing")
        screen.send("onTap", to: "inner")
        screen.send("onTap", to: "choice")
        #expect(screen.texts == ["menu choice"])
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
}
