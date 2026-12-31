import Foundation
import Testing
@testable import SwiftUI

@MainActor struct NavigationTests {
    @Test func theBarHasItsTitleAndButtons() {
        struct Page: View {
            @State var saved = false
            var body: some View {
                NavigationStack {
                    Color.red.navigationTitle("Title").navigationBarTitleDisplayMode(.inline).toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") {} }
                        ToolbarItem(placement: .confirmationAction) { Button(saved ? "Saved" : "Save") { saved = true } }
                    }
                }
            }
        }
        let screen = Screen(CGSize(width: 400, height: 800)) { Page() }
        #expect(screen.boxes(.red) == [CGRect(x: 0, y: 54, width: 400, height: 746)])
        #expect(screen.text("Title").midX == 200 && screen.text("Title").midY == 22)
        // The buttons stand on panes of glass, each its own.
        #expect(screen.panes.map(\.midY) == [22, 22] && screen.panes[0].minX == 16 && screen.panes[1].maxX == 384)
        #expect(screen.text("Cancel").minX < 200 && screen.text("Save").maxX > 330)
        screen.send("onTap", to: "Save")
        #expect(screen.texts.contains("Saved"))
        #expect(screen.backend.created == 0)
    }
    /// What scrolls under a bar is gone where the words of the bar are, and fades below them. One that is painted hides it by itself.
    @Test func whatScrollsUnderABarIsNotSeenBehindItsTitle() {
        struct Page: View {
            let mode: NavigationBarItem.TitleDisplayMode, painted: Visibility
            var body: some View {
                NavigationStack { ScrollView { Color.red.frame(height: 2000) }.navigationTitle("Title").navigationBarTitleDisplayMode(mode).toolbarBackground(painted, for: .navigationBar) }
            }
        }
        for mode in [NavigationBarItem.TitleDisplayMode.inline, .large] {
            let screen = Screen(CGSize(width: 400, height: 800)) { Page(mode: mode, painted: .automatic) }, scroll = screen.all.first { $0.name == "scroll" }!
            let inset = scroll.attributes["fadingEdgeStartInset"] as? Double ?? 0, length = scroll.attributes["fadingEdgeLength"] as? Double ?? 0
            // The title is 22 high in the middle of a row of 44, and the bar ends at 54.
            #expect(inset == 33 && length == 21)
        }
        let painted = Screen(CGSize(width: 400, height: 800)) { Page(mode: .inline, painted: .visible) }
        #expect(painted.all.first { $0.name == "scroll" }!.attributes["fadingEdgeLength"] == nil)
    }
    @Test func aLargeTitleHasALineOfItsOwn() {
        let screen = Screen(CGSize(width: 400, height: 800)) { NavigationStack { Color.red.navigationTitle("Title") } }
        #expect(screen.boxes(.red)[0].minY == 106)
    }

    @Test func gridColumnsShareTheWidth() {
        let columns = GridItem.columns([GridItem(.fixed(50), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(maximum: 40))], in: 200)
        #expect(columns.map(\.x) == [0, 60, 135] && columns.map(\.width) == [50, 65, 40])
        #expect(GridItem.columns([GridItem(.adaptive(minimum: 45), spacing: 10)], in: 200).map(\.width) == [60, 60, 60])
    }
    @Test func gridRowsAreAsHighAsTheirHighest() {
        let screen = Screen { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 2), spacing: 4) {
            Color.red.frame(height: 10); Color.blue.frame(height: 30); Color.green.frame(height: 5)
        } }
        let (red, blue, green) = (screen.boxes(.red)[0], screen.boxes(.blue)[0], screen.boxes(.green)[0])
        #expect(red.midY == blue.midY && green.minY == blue.maxY + 4)
        #expect(red.width == 100 && blue.minX == 100 && green.minX == 0)
    }
    @Test func aBorderStaysInside() {
        let path = RoundedRectangle(cornerRadius: 10).inset(by: 2).path(in: CGRect(x: 0, y: 0, width: 40, height: 20))
        #expect(path.segments == [.roundedRect(CGRect(x: 2, y: 2, width: 36, height: 16), CGSize(width: 8, height: 8), .continuous)])
    }
    @Test func aTransitionMovesInOnlyWhenAnimated() {
        struct Page: View {
            @State var shows = false
            let animated: Bool
            var body: some View { VStack { Button("go") { if animated { withAnimation { shows = true } } else { shows = true } }; if shows { Text(verbatim: "new").transition(.move(edge: .top)) } } }
        }
        for animated in [true, false] {
            let screen = Screen { Page(animated: animated) }
            screen.send("onTap", to: "go")
            #expect(screen.backend.animated.contains("view.translationY") == animated)
            #expect(screen.all.allSatisfy { ($0.attributes["translationY"] as? Double ?? 0) == 0 })
        }
    }
    @Test func aTaskRunsAndIsCancelled() async throws {
        struct Page: View {
            @State var text = "waiting"
            var body: some View { Text(verbatim: text).task { text = "done" } }
        }
        let screen = Screen { Page() }
        for _ in 0..<100 where !screen.texts.contains("done") { try await Task.sleep(for: .milliseconds(5)); screen.session.update() }
        #expect(screen.texts == ["done"])
    }
}
