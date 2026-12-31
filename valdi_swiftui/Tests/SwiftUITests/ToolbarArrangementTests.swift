import Foundation
import Testing
@testable import SwiftUI

@Observable private final class Store { var count = 0 }
/// Toolbars that the user arranges, and that have too little room.
@MainActor struct ToolbarArrangementTests {
    static let wide = CGSize(width: 1180, height: 820), phone = CGSize(width: 390, height: 844)
    struct Tools: View {
        var role = ToolbarRole.editor
        var isDecorated = false
        @State private var log = ""
        var body: some View {
            NavigationStack {
                Text(verbatim: "log \(log)").navigationTitle("Page")
                    .toolbar(id: "tools") {
                        ToolbarItem(id: "bold", placement: .secondaryAction) { Button("bold", systemImage: "bold") { log += "b" } }
                        ToolbarItem(id: "size", placement: .secondaryAction) { Button("size", systemImage: "textformat") { log += "s" } }.customizationBehavior(.reorderable)
                        ToolbarItem(id: "fixed", placement: .secondaryAction) { Button("fixed", systemImage: "lock") { log += "f" } }.customizationBehavior(.disabled)
                        ToolbarItem(id: "rare", placement: .secondaryAction) { Button("rare", systemImage: "star") { log += "r" } }.defaultCustomization(.hidden)
                        ToolbarItem(id: "always", placement: .secondaryAction) { Button("always", systemImage: "trash") { log += "a" } }.defaultCustomization(options: .alwaysAvailable)
                        ToolbarItem(id: "share", placement: .primaryAction) { Button("share", systemImage: "square.and.arrow.up") {} }
                    }
                    .toolbarRole(role)
            }
        }
    }
    private func screen(_ size: CGSize, _ store: UserDefaults = UserDefaults(suiteName: "tools \(UUID())")!, role: ToolbarRole = .editor) -> Screen { Screen(size) { Tools(role: role).defaultAppStorage(store) } }
    private func place(_ screen: Screen, _ name: String) -> CGRect? { screen.all.first { $0.attributes["accessibilityLabel"] as? String == name || $0.attributes["value"] as? String == name }?.place }

    @Test func secondaryActionsStandInTheMiddleOfAWideBarOrInOneMenu() {
        let wide = screen(Self.wide)
        #expect(["bold", "size", "fixed", "always", "share", "更多"].allSatisfy { place(wide, $0) != nil } && place(wide, "rare") == nil)
        #expect(abs((place(wide, "bold")!.minX + place(wide, "always")!.maxX) / 2 - 590) < 30 && place(wide, "Page")!.minX < 30)
        for other in [screen(Self.phone), screen(Self.wide, role: .automatic)] {
            #expect(place(other, "bold") == nil && Set(other.all.filter { $0.attributes["accessibilityLabel"] as? String == "更多" }.map { $0.place.midX }).count == 1)
            other.send("onTap", toNamed: "更多")
            other.settle()
            #expect(["bold", "size", "fixed", "always"].allSatisfy(other.texts.contains) && !other.texts.contains("rare") && !other.texts.contains("自定工具栏…"))
            other.send("onTap", to: "size")
            other.settle()
            #expect(other.texts.contains("log s"))
        }
    }
    @Test func theUserTakesOutAddsAndGetsItBack() {
        let store = UserDefaults(suiteName: "tools \(UUID())")!, screen = screen(Self.wide, store)
        screen.send("onTap", toNamed: "更多"); screen.settle()
        screen.send("onTap", to: "自定工具栏…"); screen.settle()
        #expect(screen.texts.contains("工具栏里的") && screen.names.contains("移除“bold”") && screen.names.contains("加上“rare”"))
        for name in ["移除“bold”", "加上“rare”", "移除“always”"] { screen.send("onTap", toNamed: name); screen.settle() }
        screen.send("onTap", toNamed: "完成"); screen.settle()
        #expect(place(screen, "bold") == nil && place(screen, "always") == nil && place(screen, "rare") != nil)
        // What is always to be had is in the menu then.
        screen.send("onTap", toNamed: "更多"); screen.settle()
        #expect(screen.texts.contains("always") && !screen.texts.contains("bold"))
        // It is so the next time as well.
        let next = self.screen(Self.wide, store)
        #expect(place(next, "bold") == nil && place(next, "rare") != nil)
        next.send("onTap", toNamed: "更多"); next.settle()
        next.send("onTap", to: "自定工具栏…"); next.settle()
        next.send("onTap", to: "还原"); next.settle()
        next.send("onTap", toNamed: "完成"); next.settle()
        #expect(place(next, "bold") != nil && place(next, "rare") == nil)
    }
    @Test func whatIsMovedSaysNothingOfThoseThatStay() {
        func item(_ id: String, _ behavior: ToolbarCustomizationBehavior = .default, isShown: Bool = true) -> ToolbarEditor.Item { .init(id: id, custom: ToolbarCustom(id: id, behavior: behavior), isShown: isShown, view: AnyView(EmptyView())) }
        let editor = ToolbarEditor(id: "x", items: [item("a"), item("b", .disabled), item("c", .reorderable), item("d", isShown: false)], changes: ToolbarChanges(), change: { _ in })
        #expect(editor.moving([2], 0).order == ["c", "a", "d"])
        #expect(editor.showing("d", true) == ToolbarChanges(order: ["a", "c", "d"], isShown: ["d": true]))
        #expect(editor.showing("a", false) == ToolbarChanges(isShown: ["a": false]))
    }
    @Test func thoseOfALowPriorityLeaveFirst() {
        struct Page: View {
            var body: some View {
                NavigationStack {
                    Text("x").toolbar {
                        ToolbarItem { Button("words one") {} }.visibilityPriority(.low)
                        ToolbarItem { Button("words two") {} }.visibilityPriority(.high)
                        ToolbarItem { Button("words three") {} }
                        ToolbarItem { Button("words four") {} }
                        ToolbarItem(placement: .topBarPinnedTrailing) { Button("pinned") {} }.visibilityPriority(.low)
                        ToolbarOverflowMenu { Button("always") {} }
                    }.toolbarOverflowMenu { Button("too") {} }
                }
            }
        }
        #expect(["words one", "words two", "words three", "words four", "pinned"].allSatisfy(Screen(Self.wide) { Page() }.texts.contains))
        let screen = Screen(Self.phone) { Page() }
        #expect(screen.texts.contains("words two") && screen.texts.contains("pinned") && !screen.texts.contains("words one") && !screen.texts.contains("words four"))
        #expect(place(screen, "更多")!.maxX < 390 && place(screen, "words two")!.minX > 0)
        screen.send("onTap", toNamed: "更多"); screen.settle()
        #expect(["words one", "words four", "always", "too"].allSatisfy(screen.texts.contains))
    }
    @Test func prioritiesBetweenTheKnownOnes() {
        typealias P = ToolbarItemVisibilityPriority
        #expect(P.low < .automatic && P.automatic < .high && P(higherThan: .high) > .high && P(lowerThan: .low) < .low)
        #expect(P(lowerThan: .high) < .high && P(lowerThan: .high) > .automatic && P(higherThan: .automatic) < .high)
        #expect(P(higherThan: P(higherThan: .automatic)) < .high && P(higherThan: .high) == P(higherThan: .high))
    }
    @Test func theTitleKeepsToTheEdgeItIsAskedFor() {
        struct Title: View { @Environment(\.toolbarTitleAlignment) var alignment; var body: some View { Text(verbatim: "own \(alignment == .leading) \(alignment == .center)") } }
        struct Page: View {
            let alignment: ToolbarTitleAlignment; var isOwn = false
            var body: some View {
                NavigationStack { Text("x").navigationTitle("Page").navigationBarTitleDisplayMode(.inline).toolbar { if isOwn { ToolbarItem(placement: .principal) { Title() } } }.toolbarTitleAlignment(alignment) }
            }
        }
        func x(_ alignment: ToolbarTitleAlignment) -> CGRect { Screen(Self.phone) { Page(alignment: alignment) }.text("Page") }
        #expect(x(.automatic).midX == 195 && x(.center) == x(.automatic) && x(.leading).minX == 16)
        #expect(Screen(Self.phone) { Page(alignment: .leading, isOwn: true) }.texts.contains("own true false"))
        #expect(Screen(Self.phone) { Page(alignment: .automatic, isOwn: true) }.texts.contains("own false true"))
    }
    /// The rows of the menu are those of the page, whatever is around the stack.
    @Test func theMenuKnowsWhatThePageIsGiven() {
        struct Row: View { @Environment(Store.self) var store; var body: some View { Button("count \(store.count)") { store.count += 1 } } }
        struct Page: View {
            @State var store = Store()
            var body: some View { NavigationStack { Text("x").toolbar { ToolbarItem(placement: .secondaryAction) { Row() } }.navigationTitle("t").toolbarTitleMenu { Row() }.environment(store) } }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", toNamed: "更多"); screen.settle()
        screen.send("onTap", to: "count 0"); screen.settle()
        screen.send("onTap", toNamed: "更多"); screen.settle()
        #expect(screen.texts.contains("count 1"))
    }
    /// Those that the user can neither move nor take out come first, wherever the code has them and whatever the user does with the others.
    @Test func whatStaysStandsBeforeWhatCanBeMoved() {
        func order(_ screen: Screen) -> [String] {
            ["bold", "size", "fixed", "rare", "always"].compactMap { name in place(screen, name).map { (name, $0.minX) } }.sorted { $0.1 < $1.1 }.map(\.0)
        }
        let screen = screen(Self.wide)
        #expect(order(screen) == ["fixed", "bold", "size", "always"])
        screen.send("onTap", toNamed: "更多"); screen.settle()
        screen.send("onTap", to: "自定工具栏…"); screen.settle()
        for name in ["加上“rare”", "移除“bold”", "加上“bold”"] { screen.send("onTap", toNamed: name); screen.settle() }
        screen.send("onTap", toNamed: "完成"); screen.settle()
        #expect(order(screen).first == "fixed" && Set(order(screen)) == ["fixed", "bold", "size", "rare", "always"])
        // Where there is nothing to choose, they stand as they are written.
        struct Plain: View {
            var body: some View {
                NavigationStack { Text("x").toolbar { ToolbarItem { Button("one") {} }; ToolbarItem { Button("two") {} } } }
            }
        }
        let plain = Screen(Self.wide) { Plain() }
        #expect(plain.text("one").minX < plain.text("two").minX)
    }
}
