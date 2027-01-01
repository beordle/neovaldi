import Foundation
import Testing
@testable import SwiftData

func memory(_ types: any PersistentModel.Type...) throws -> ModelContainer { try ModelContainer(for: Schema(types), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]) }
func place(_ name: String = #function) -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SwiftDataTests-\(ProcessInfo.processInfo.processIdentifier)/\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent("a.store")
}

struct ModelTests {
    @Test func aModelHasWhatItWasGivenAndItsDefaults() {
        let author = Author(name: "Ann"), book = Book(1, "One", author: author)
        #expect((book.number, book.title, book.genre, book.isRead) == (1, "One", .novel, false))
        #expect(book.place == Place() && book.note == nil && book.tags == [] && book.ratings == ["first": 1.5] && book.cover == nil)
        #expect(book.added == Date(timeIntervalSinceReferenceDate: 5))
        #expect(book.author === author && book.modelContext == nil && !book.isDeleted)
        book.title = "Two"
        book.place.shelf = 7
        book.tags.append("a")
        #expect(book.summary == "Two (0)" && book.place.shelf == 7 && book.tags == ["a"])
    }

    @Test func theSchemaKnowsWhatIsKept() throws {
        let schema = Schema([Book.self])
        #expect(Set(schema.entities.map(\.name)) == ["Book", "Author", "Page"], "Those that it is related to come along")
        let book = try #require(schema.entity(for: Book.self))
        #expect(Set(book.attributes.map(\.name)) == ["number", "title", "genre", "place", "added", "isRead", "note", "tags", "ratings", "cover", "isShown"])
        #expect(book.uniquenessConstraints == [["number"]])
        #expect(book.relationshipsByName["pages"]?.deleteRule == .cascade)
        #expect(Schema([Nested.Club.self]).entitiesByName["Club"]?.uniquenessConstraints == [["city", "name"]])
    }

    @Test func bothSidesOfARelationshipChangeTogether() throws {
        let context = ModelContext(try memory(Book.self))
        let ann = Author(name: "Ann"), ben = Author(name: "Ben"), book = Book(1, "One"), page = Page(text: "a")
        context.insert(ann)
        context.insert(book)
        book.author = ann
        #expect(ann.books == [book])
        ben.books = [book]
        #expect(book.author === ben && ann.books.isEmpty && ben.modelContext === context, "It came along with the book")
        book.pages.append(page)
        #expect(page.book === book && page.modelContext === context)
        page.book = nil
        #expect(book.pages.isEmpty)
        let club = Nested.Club(city: "a", name: "b"), member = Nested.Member(name: "c")
        club.members?.append(member)
        #expect(member.clubs == [club])
        member.clubs = nil
        #expect(club.members == [])
    }

    @Test func whatIsSavedIsThereForOthers() throws {
        let container = try memory(Book.self), one = ModelContext(container), two = ModelContext(container)
        let book = Book(1, "One", author: Author(name: "Ann"))
        one.insert(book)
        #expect(one.hasChanges && one.insertedModelsArray.count == 2)
        #expect(try two.fetch(FetchDescriptor<Book>()).isEmpty && one.fetch(FetchDescriptor<Book>()) == [book])
        try one.save()
        #expect(!one.hasChanges && !book.hasChanges && book.persistentModelID.storeIdentifier != nil)
        let other = try #require(try two.fetch(FetchDescriptor<Book>()).first)
        #expect(other !== book && other.persistentModelID == book.persistentModelID && other.author?.name == "Ann" && other.author?.books == [other])
        other.title = "Two"
        other.isShown = true
        #expect(two.changedModelsArray.count == 1 && book.title == "One")
        book.note = "mine"
        try two.save()
        #expect(book.title == "Two" && book.note == "mine" && !book.isShown, "What is not changed here is as it was saved there")
        two.delete(other)
        #expect(other.isDeleted && two.deletedModelsArray.count == 1)
        try one.save()
        try two.save()
        #expect(try one.fetchCount(FetchDescriptor<Book>()) == 0 && book.modelContext == nil)
    }

    @Test func deletingFollowsTheRules() throws {
        let context = ModelContext(try memory(Book.self, Guarded.self))
        let author = Author(name: "Ann"), book = Book(1, "One", author: author), page = Page(text: "a")
        book.pages = [page]
        context.insert(book)
        try context.save()
        context.delete(book)
        #expect(author.books.isEmpty && page.isDeleted)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Page>()) == 0 && context.fetchCount(FetchDescriptor<Author>()) == 1)
        let guarded = Guarded(), part = Part()
        guarded.parts = [part]
        context.insert(guarded)
        try context.save()
        context.delete(guarded)
        #expect(throws: CocoaError.self) { try context.save() }
        context.rollback()
        #expect(guarded.parts == [part] && !guarded.isDeleted && !context.hasChanges)
    }

    @Test func anotherWithTheSameValueTakesItsPlace() throws {
        let context = ModelContext(try memory(Book.self, Nested.Club.self))
        let one = Book(1, "One")
        context.insert(one)
        try context.save()
        let two = Book(1, "Two")
        context.insert(two)
        context.insert(Nested.Club(city: "a", name: "b", size: 1))
        context.insert(Nested.Club(city: "a", name: "c", size: 2))
        context.insert(Nested.Club(city: "a", name: "b", size: 3))
        try context.save()
        #expect(try context.fetch(FetchDescriptor<Book>()).map(\.title) == ["Two"])
        #expect(one.title == "Two" && one == two)
        two.title = "Three"
        #expect(one.title == "Three", "They are one now")
        #expect(try context.fetch(FetchDescriptor<Nested.Club>(sortBy: [SortDescriptor(\.size)])).map(\.size) == [2, 3])
    }

    @Test func aFetchFiltersSortsAndCounts() throws {
        let context = ModelContext(try memory(Book.self)), ann = Author(name: "Ann")
        for number in 1...9 {
            let book = Book(number, "Book \(number % 3)", author: number > 6 ? ann : nil)
            context.insert(book)
        }
        var found = FetchDescriptor<Book>(predicate: #Predicate { $0.number > 2 && $0.title != "Book 1" }, sortBy: [SortDescriptor(\.title), SortDescriptor(\.number, order: .reverse)])
        #expect(try context.fetch(found).map(\.number) == [9, 6, 3, 8, 5])
        (found.fetchOffset, found.fetchLimit) = (1, 2)
        #expect(try context.fetch(found).map(\.number) == [6, 3])
        #expect(try context.fetchCount(FetchDescriptor<Book>(predicate: #Predicate { $0.author?.name == "Ann" })) == 3)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<Book>()).map(\.number) == Array(1...9), "As they came")
        try context.delete(model: Book.self, where: #Predicate { $0.number < 9 })
        found = FetchDescriptor()
        found.includePendingChanges = false
        #expect(try context.fetchCount(FetchDescriptor<Book>()) == 1 && context.fetchCount(found) == 9)
        #expect(throws: SwiftDataError.unknownSchema) { try context.fetch(FetchDescriptor<Part>()) }
    }

    @Test func changesAreTakenBack() throws {
        let context = ModelContext(try memory(Book.self)), manager = UndoManager()
        let book = Book(1, "One"), page = Page(text: "a")
        context.insert(book)
        try context.save()
        context.undoManager = manager
        manager.groupsByEvent = false
        func step(_ change: () -> Void) { manager.beginUndoGrouping(); change(); manager.endUndoGrouping() }
        step { book.title = "Two" }
        step { book.pages = [page] }
        step { context.delete(book) }
        #expect(try context.fetchCount(FetchDescriptor<Book>()) == 0)
        manager.undo()
        #expect(try context.fetch(FetchDescriptor<Book>()) == [book] && context.fetchCount(FetchDescriptor<Page>()) == 1)
        manager.undo()
        #expect(book.pages.isEmpty)
        manager.undo()
        #expect(book.title == "One")
        manager.redo()
        #expect(book.title == "Two")
        context.rollback()
        #expect(book.title == "One" && !context.hasChanges)
    }

    @Test func thoseWhoLookAreTold() throws {
        let container = try memory(Book.self), one = ModelContext(container), two = ModelContext(container)
        let book = Book(1, "One"), author = Author(name: "Ann")
        one.insert(book)
        one.insert(author)
        try one.save()
        func isTold(_ look: () -> Void, _ change: () throws -> Void) rethrows -> Bool {
            nonisolated(unsafe) var isTold = false
            withObservationTracking(look) { isTold = true }
            try change()
            return isTold
        }
        #expect(isTold({ _ = book.title }) { book.title = "Two" })
        #expect(!isTold({ _ = book.title }) { book.note = "a" })
        #expect(isTold({ _ = author.books }) { book.author = author })
        #expect(isTold({ _ = book.title }) { one.rollback() })
        let other = try #require(try two.fetch(FetchDescriptor<Book>()).first)
        #expect(try isTold({ _ = book.title }) { other.title = "Three"; try two.save() })
    }

    @Test func anActorWorksBesideTheUser() async throws {
        let container = try memory(Book.self), worker = Worker(modelContainer: container)
        let id = try await worker.add(3)
        let context = ModelContext(container)
        #expect(try context.fetchCount(FetchDescriptor<Book>()) == 3)
        #expect((context.model(for: id) as? Book)?.number == 3)
        #expect(await worker.title(id) == "Book 3")
    }
}
@ModelActor actor Worker {
    func add(_ count: Int) throws -> PersistentIdentifier {
        var last: Book?
        try modelContext.transaction {
            for number in 1...count { last = Book(number, "Book \(number)"); modelContext.insert(last!) }
        }
        return last!.persistentModelID
    }
    func title(_ id: PersistentIdentifier) -> String? { self[id, as: Book.self]?.title }
}
