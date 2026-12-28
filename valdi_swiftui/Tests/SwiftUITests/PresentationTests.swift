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
        // It floats, a pane of glass over the lower half of the window.
        #expect(screen.panes == [CGRect(x: 8, y: 200, width: 184, height: 192)])
        #expect(screen.backend.animated.contains("LiquidGlassView.translationY"))
        screen.send("onTap", to: "close")
        #expect(screen.texts == ["open"])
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
}
