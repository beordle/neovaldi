import Foundation
import Testing
@testable import SwiftUI

/// Links and choices in a column, for the next one.
@MainActor struct SplitViewTests {
    static let phone = CGSize(width: 400, height: 800), wide = CGSize(width: 1000, height: 700)
    @MainActor @Observable final class Model { var id: Int?; init(_ id: Int? = nil) { self.id = id } }

    struct Deep: View {
        var body: some View {
            NavigationSplitView { List { NavigationLink("go", value: 5); NavigationLink("on", value: 6) } } detail: {
                NavigationStack { Text(verbatim: "root").navigationDestination(for: Int.self) { Text(verbatim: "page \($0)") } }
            }
        }
    }
    @Test func aValueGoesToTheStackOfTheNextColumn() {
        let screen = Screen(Self.wide) { Deep() }
        screen.send("onTap", to: "go")
        #expect(screen.texts.contains("page 5") && screen.texts.contains("go"))
        // It is over the root, not over the last one.
        screen.send("onTap", to: "on")
        #expect(screen.texts.contains("page 6") && !screen.texts.contains("page 5"))
        screen.send("onTap", toNamed: "返回")
        #expect(!screen.texts.contains("page 6") && screen.texts.contains("root"))

        let phone = Screen(Self.phone) { Deep() }
        phone.send("onTap", to: "go")
        #expect(phone.texts.contains("page 5"))
    }
    @Test func aColumnCanDeclareThePagesOfItsOwnValues() {
        struct Page: View {
            var body: some View {
                NavigationSplitView { List { NavigationLink("go", value: 5) }.navigationDestination(for: Int.self) { Text(verbatim: "page \($0)") } } detail: { Text(verbatim: "nothing") }
            }
        }
        for size in [Self.wide, Self.phone] {
            let screen = Screen(size) { Page() }
            screen.send("onTap", to: "go")
            #expect(screen.texts.contains("page 5") && !screen.texts.contains("nothing"), "\(size)")
        }
    }

    struct Chosen: View {
        @Bindable var model: Model
        var body: some View {
            NavigationSplitView { List([1, 2], id: \.self, selection: $model.id) { NavigationLink("row \($0)", value: $0) } } detail: { Text(verbatim: "detail \(model.id ?? 0)") }
        }
    }
    @Test func columnsKeepTheirStateWhileTheSidebarHides() {
        struct Counter: View { let name: String; @State var n = 0; var body: some View { Button("\(name) \(n)") { n += 1 } } }
        struct Two: View { var body: some View { NavigationSplitView { Counter(name: "side") } detail: { Counter(name: "detail") } } }
        struct Three: View {
            @State var visibility = NavigationSplitViewVisibility.all
            var body: some View { NavigationSplitView(columnVisibility: $visibility) { Counter(name: "side") } content: { Counter(name: "content") } detail: { VStack { Counter(name: "detail"); Button("only") { visibility = .detailOnly }; Button("all") { visibility = .all } } } }
        }
        let two = Screen(Self.wide) { Two() }
        for name in ["side", "detail"] { two.send("onTap", to: "\(name) 0") }
        two.send("onTap", toNamed: "边栏")
        #expect(!two.texts.contains { $0.hasPrefix("side") } && two.texts.contains("detail 1") && abs(two.text("detail 1").midX - 500) < 1)
        two.send("onTap", toNamed: "边栏")
        #expect(two.texts.contains("side 1") && two.texts.contains("detail 1") && two.text("detail 1").midX > 600)

        let three = Screen(CGSize(width: 1300, height: 700)) { Three() }
        for name in ["side", "content", "detail"] { three.send("onTap", to: "\(name) 0") }
        three.send("onTap", to: "only")
        #expect(three.texts.contains("detail 1") && !three.texts.contains { $0.hasPrefix("side") || $0.hasPrefix("content") })
        three.send("onTap", to: "all")
        #expect(three.texts.contains("side 1") && three.texts.contains("content 1") && three.texts.contains("detail 1"))
    }
    @Test func whatTheAppChoosesOpensOnAPhone() {
        let model = Model(), screen = Screen(Self.phone) { Chosen(model: model) }
        #expect(!screen.texts.contains { $0.hasPrefix("detail") })
        model.id = 1
        screen.session.update()
        #expect(screen.texts.contains("detail 1"))
        // The way back takes the choice back, and does not open it again.
        screen.send("onTap", toNamed: "返回")
        #expect(model.id == nil && !screen.texts.contains { $0.hasPrefix("detail") })
        screen.send("onTap", to: "row 2")
        #expect(model.id == 2 && screen.texts.contains("detail 2"))
    }
    @Test func aChoiceThatWasKeptOpensAtOnce() {
        let screen = Screen(Self.phone) { Chosen(model: Model(1)) }
        #expect(screen.texts.contains("detail 1"))
        // Unless the app says which column comes first.
        struct Told: View {
            @State var id: Int? = 1
            @State var column = NavigationSplitViewColumn.sidebar
            var body: some View { NavigationSplitView(preferredCompactColumn: $column) { List([1], id: \.self, selection: $id) { Text(verbatim: "row \($0)") } } detail: { Text(verbatim: "detail") } }
        }
        #expect(!Screen(Self.phone) { Told() }.texts.contains("detail"))
    }
}
