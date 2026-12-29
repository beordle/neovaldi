import Foundation
import Testing
@testable import SwiftUI

extension EnvironmentValues {
    @Entry var distance: CGFloat = 12
    @Entry fileprivate var names: [String: [Int]] = ["a": [1, 2], "b": []] // A comment = with, signs: in it
    @Entry var maybe: String?
    @Entry var guessed = 3.5
    @Entry var action: (Int, String) -> String = { number, text in "\(number) \(text == "" ? "=" : text)" }
}

@MainActor struct EntryTests {
    @Test func anEntryHasItsDefaultUntilItIsSet() {
        struct Reader: View {
            @Environment(\.distance) var distance
            @Environment(\.maybe) var maybe
            @Environment(\.action) var action
            var body: some View { Text(verbatim: "\(distance) \(maybe ?? "-") \(action(1, ""))") }
        }
        let screen = Screen { VStack { Reader(); Reader().environment(\.distance, 3).environment(\.maybe, "x").environment(\.action) { "\($0 + 1)\($1)" } } }
        #expect(screen.texts == ["12.0 - 1 =", "3.0 x 2"])
        #expect(EnvironmentValues().names == ["a": [1, 2], "b": []])
        #expect(EnvironmentValues().guessed == 3.5)
    }
}

// A file of an app has previews beside its views, which must build and leave nothing behind.
private struct Previewed: View { @Binding var name: String; var body: some View { Text(verbatim: name) } }
#Preview { Previewed(name: .constant("a")) }
#Preview("Named", traits: .sizeThatFitsLayout, .landscapeLeft) {
    @Previewable @State var name = "a"
    Previewed(name: $name)
}
private struct Previewed_Previews: PreviewProvider {
    static var previews: some View {
        Previewed(name: .constant("a")).previewDisplayName("a").previewLayout(.fixed(width: 100, height: 100))
        Previewed(name: .constant("b")).previewDevice("iPhone 17")
    }
}
@MainActor struct ContentBuilderTests {
    @ContentBuilder private func some(_ isFirst: Bool) -> some View { if isFirst { Text("first") } else { Text("second"); Text("third") } }
    @Test func aBuilderByItsNewName() { #expect(Screen { VStack { some(true); some(false) } }.texts == ["first", "second", "third"]) }
}
