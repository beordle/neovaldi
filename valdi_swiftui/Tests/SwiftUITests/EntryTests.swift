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
