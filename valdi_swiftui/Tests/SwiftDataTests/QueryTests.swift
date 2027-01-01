import Foundation
import Testing
import SwiftData
@testable import SwiftUI

@MainActor struct QueryTests {
    private struct Titles: View {
        @Query(filter: #Predicate<Book> { $0.number > 0 }, sort: \Book.title) var books: [Book]
        @Query private var all: [Book]
        var body: some View { VStack { Text(verbatim: "of \(all.count)"); ForEach(books) { Row(book: $0) } } }
    }
    private struct Row: View {
        @Bindable var book: Book
        var body: some View { Text(verbatim: $book.title.wrappedValue) }
    }

    @Test func aViewShowsWhatItsQueryFinds() throws {
        let container = try ModelContainer(for: Book.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)), context = container.mainContext
        let screen = Screen { Titles().modelContainer(container) }
        #expect(screen.texts == ["of 0"])
        let b = Book(1, "b")
        context.insert(b)
        context.insert(Book(-1, "c"))
        screen.session.update()
        #expect(screen.texts == ["of 2", "b"])
        context.insert(Book(2, "a"))
        screen.session.update()
        #expect(screen.texts.filter { $0.count == 1 } == ["a", "b"])
        b.title = "0"
        screen.session.update()
        #expect(screen.texts.filter { $0.count == 1 } == ["0", "a"], "It is sorted again")
        let other = ModelContext(container)
        try context.save()
        try other.delete(model: Book.self, where: #Predicate { $0.title == "a" })
        try other.save()
        screen.session.update()
        #expect(screen.texts.filter { $0.count == 1 } == ["0"])
    }

    @Test func aViewMayHaveAnotherQuery() throws {
        struct Chosen: View {
            @Query var books: [Book]
            init(from least: Int) { _books = Query(filter: #Predicate { $0.number >= least }, sort: [SortDescriptor(\.number)]) }
            var body: some View { ForEach(books) { Text(verbatim: "\($0.number)") } }
        }
        struct Page: View {
            @State var least = 0
            var body: some View { VStack { Button("more") { least += 1 }; Chosen(from: least) } }
        }
        let container = try ModelContainer(for: Book.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        for number in 0..<3 { container.mainContext.insert(Book(number, "")) }
        let screen = Screen { Page().modelContainer(container) }
        #expect(screen.texts == ["more", "0", "1", "2"])
        screen.send("onTap", to: "more")
        #expect(screen.texts == ["more", "1", "2"])
    }

    @Test func aContainerIsMadeWithTheView() {
        nonisolated(unsafe) var made = 0
        struct Page: View {
            @Environment(\.modelContext) var context
            @Query var books: [Book]
            var body: some View { Button("\(books.count)") { context.insert(Book(books.count, "")) } }
        }
        let screen = Screen { Page().modelContainer(for: Book.self, inMemory: true) { _ in made += 1 } }
        screen.send("onTap", to: "0")
        screen.send("onTap", to: "1")
        #expect(screen.texts == ["2"] && made == 1)
        #expect(Screen { Page() }.texts == ["0"], "Without one there is nothing")
    }
}
