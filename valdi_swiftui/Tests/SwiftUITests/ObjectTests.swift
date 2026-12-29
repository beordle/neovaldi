import Foundation
import Testing
@testable import SwiftUI

private final class Model: ObservableObject {
    @Published var count = 0
    var quiet = 0
}

@MainActor struct ObjectTests {
    @Test func aViewFollowsItsObject() {
        struct Page: View {
            @ObservedObject var model: Model
            var body: some View { Text(verbatim: "\(model.count) \(model.quiet)") }
        }
        let model = Model(), screen = Screen { Page(model: model) }
        model.quiet = 5
        screen.session.update()
        #expect(screen.texts == ["0 0"])
        model.count = 1
        screen.session.update()
        #expect(screen.texts == ["1 5"])
    }
    @Test func aStateObjectIsMadeOnce() {
        final class Counted: ObservableObject {
            nonisolated(unsafe) static var made = 0
            @Published var on = false
            init() { Self.made += 1 }
        }
        struct Child: View {
            @StateObject private var object = Counted()
            var body: some View { Toggle("on", isOn: $object.on); Text(verbatim: object.on ? "yes" : "no") }
        }
        struct Page: View {
            @State var n = 0
            var body: some View { Button("n\(n)") { n += 1 }; Child() }
        }
        let screen = Screen { Page() }
        screen.send("onTap", to: "n0")
        screen.send("onTap", to: "n1")
        #expect(Counted.made == 1 && screen.texts.contains("no"))
    }
    @Test func storedValuesAreSharedAndKept() {
        let store = UserDefaults(suiteName: "tests-\(UUID().uuidString)")!
        struct Row: View {
            @AppStorage var on: Bool
            let name: String
            init(_ name: String, _ store: UserDefaults) { self.name = name; _on = AppStorage(wrappedValue: false, "on", store: store) }
            var body: some View { Button("\(name) \(on ? "yes" : "no")") { on.toggle() } }
        }
        let screen = Screen { VStack { Row("a", store); Row("b", store) } }
        screen.send("onTap", to: "a no")
        #expect(screen.texts == ["a yes", "b yes"] && store.bool(forKey: "on"))
    }
    @Test func focusGoesBothWays() {
        enum Field { case a, b }
        struct Page: View {
            @FocusState var field: Field?
            var body: some View {
                VStack {
                    TextField("a", text: .constant("")).focused($field, equals: .a)
                    TextField("b", text: .constant("")).focused($field, equals: .b)
                    Button("b!") { field = .b }
                    Text(verbatim: field.map { "\($0)" } ?? "none")
                }
            }
        }
        let screen = Screen { Page() }
        func field(_ name: String) -> RecordingBackend.Node { screen.all.first { $0.attributes["placeholder"] as? String == name }! }
        func isFocused(_ name: String) -> Bool { field(name).attributes["focused"] as? Bool == true }
        screen.send("onTap", to: "b!")
        #expect(screen.texts.contains("b") && isFocused("b") && !isFocused("a"))
        // The user goes on to the other field, and then away.
        screen.session.event(element: field("a").id, name: "onEditBegin", arguments: "[{}]")
        screen.session.event(element: field("b").id, name: "onEditEnd", arguments: "[{}]")
        screen.session.update()
        #expect(isFocused("a") && !isFocused("b"))
        screen.session.event(element: field("a").id, name: "onEditEnd", arguments: "[{}]")
        screen.session.update()
        #expect(screen.texts.contains("none"))
    }
}
