import Foundation
import Testing
@testable import SwiftUI

@MainActor struct TableTests {
    struct Person: Identifiable { let id: Int; let name: String; let age: Int; var friends: [Person]? = nil }
    static let people = [Person(id: 1, name: "Bo", age: 30, friends: [Person(id: 3, name: "Cy", age: 5)]), Person(id: 2, name: "Al", age: 40)]
    static let narrow = CGSize(width: 400, height: 600), wide = CGSize(width: 1000, height: 600)

    struct Page: View {
        @State var order = [KeyPathComparator(\Person.name)]
        @State var chosen: Int?
        @State var columns = TableColumnCustomization<Person>()
        var body: some View {
            Table(TableTests.people.sorted(using: order), selection: $chosen, sortOrder: $order, columnCustomization: $columns) {
                TableColumn("Name", value: \.name)
                TableColumn("Age", value: \.age) { Text(verbatim: "\($0.age)") }.width(100).alignment(.trailing).customizationID("age")
                TableColumn("Hidden") { _ in Text(verbatim: "hidden") }.defaultVisibility(.hidden)
            }
            Text(verbatim: "chosen \(chosen ?? 0)")
            Button("fold") { columns[visibility: "age"] = .hidden }
        }
    }
    @Test func aNarrowWindowShowsTheFirstColumn() {
        let screen = Screen(Self.narrow) { VStack { Page() } }
        #expect(screen.texts == ["Al", "Bo", "chosen 0", "fold"])
        screen.send("onTap", to: "Bo")
        #expect(screen.texts.contains("chosen 1"))
    }
    @Test func aWideOneShowsAllBelowTheirNames() {
        let screen = Screen(Self.wide) { VStack { Page() } }
        #expect(screen.texts == ["Name", "Age", "Al", "40", "Bo", "30", "chosen 0", "fold"])
        // Numbers end where the name of their column does.
        #expect(abs(screen.text("40").maxX - screen.text("Age").maxX) < 1 && abs(screen.text("Name").minX - screen.text("Al").minX) < 1)
        screen.send("onTap", to: "Age")
        #expect(screen.texts.prefix(6) == ["Name", "Age", "Bo", "30", "Al", "40"])
        screen.send("onTap", to: "Age")
        #expect(screen.texts.prefix(6) == ["Name", "Age", "Al", "40", "Bo", "30"])
        screen.send("onTap", to: "fold")
        #expect(screen.texts.prefix(3) == ["Name", "Al", "Bo"])
    }
    @Test func rowsAreGivenOneByOne() {
        let screen = Screen(Self.narrow) {
            Table(of: Person.self) { TableColumn("Name", value: \.name) } rows: {
                Section("Old") { TableRow(TableTests.people[1]) }
                ForEach(TableTests.people) { person in if person.age < 35 { DisclosureTableRow(person, isExpanded: .constant(true)) { ForEach(person.friends ?? []) } } }
            }
        }
        #expect(screen.texts == ["Old", "Al", "Bo", "Cy"])
    }
    @Test func aTreeOpens() {
        let screen = Screen(Self.narrow) { Table(TableTests.people, children: \.friends) { TableColumn("Name", value: \.name) } }
        #expect(screen.texts == ["Bo", "Al"])
        screen.send("onTap", to: "Bo")
        #expect(screen.texts == ["Bo", "Cy", "Al"])
    }
    /// What a cell would have before its neighbours, and what is in it, moves no column.
    @Test func columnsStandBelowEachOtherWhateverIsInThem() throws {
        let screen = Screen(Self.wide) {
            Table(TableTests.people) {
                TableColumn("Name") { Text(verbatim: $0.name).frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1) }
                TableColumn("Age") { Text(verbatim: "\($0.age)") }
                TableColumn("More") { _ in Label("more", systemImage: "star") }.width(60)
            }
        }
        for (name, cell) in [("Name", "Al"), ("Age", "40")] { #expect(abs(screen.text(name).minX - screen.text(cell).minX) < 1) }
        let inset = Screen(Self.wide) { Table(TableTests.people) { TableColumn("Name", value: \.name) }.tableStyle(.inset) }
        #expect(abs(inset.text("Name").minX - inset.text("Al").minX) < 1)
        // The line between two rows goes under all of them.
        let line = try #require(screen.all.first { $0.place.height <= 1 && $0.place.height > 0 && $0.place.minY > 40 })
        #expect(abs(line.place.minX - screen.text("Al").minX) < 1 && line.place.maxX > 900, "\(line.place)")
    }
}
