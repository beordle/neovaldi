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
