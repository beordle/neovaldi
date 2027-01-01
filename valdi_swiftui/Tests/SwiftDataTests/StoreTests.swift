import Foundation
import Testing
@testable import SwiftData

enum One: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [Person.self] }
    @Model final class Person { var name: String; var age: Int = 0; init(name: String) { self.name = name } }
}
enum Two: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { [Person.self] }
    @Model final class Person {
        @Attribute(originalName: "name") var fullName: String
        var age: Double = 0
        var city: String = "nowhere"
        init(fullName: String) { self.fullName = fullName }
    }
}
enum Three: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)
    static var models: [any PersistentModel.Type] { [Person.self] }
    @Model final class Person { var fullName: String; var must: Int; init() { (fullName, must) = ("", 0) } }
}
enum Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [One.self, Two.self] }
    static var stages: [MigrationStage] {
        [.custom(fromVersion: One.self, toVersion: Two.self) { context in
            for person in try context.fetch(FetchDescriptor<One.Person>()) where person.name.isEmpty { context.delete(person) }
            try context.save()
        } didMigrate: { context in
            for person in try context.fetch(FetchDescriptor<Two.Person>()) { person.city = person.fullName.uppercased() }
            try context.save()
        }]
    }
}

struct StoreTests {
    private func open(_ url: URL, allowsSave: Bool = true) throws -> ModelContext {
        ModelContext(try ModelContainer(for: Schema([Book.self, Nested.Club.self]), configurations: [ModelConfiguration(url: url, allowsSave: allowsSave)]))
    }

    @Test func everythingIsThereTheNextTime() throws {
        let url = place(), cover = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0) })
        func first() throws -> PersistentIdentifier {
            let context = try open(url), book = Book(7, "Seven \u{1F4D6}", author: Author(name: "Ann"))
            (book.genre, book.place, book.added, book.tags, book.ratings, book.cover, book.opened) = (.essay, Place(shelf: 3, label: "x"), Date(timeIntervalSinceReferenceDate: 1.25), ["a", ""], ["b": .infinity], cover, 9)
            book.pages = [Page(text: "a"), Page(text: "b")]
            context.insert(book)
            try context.save()
            return book.persistentModelID
        }
        let id = try first(), context = try open(url), book = try #require(context.model(for: id) as? Book)
        #expect((book.number, book.title, book.genre, book.opened) == (7, "Seven \u{1F4D6}", .essay, 0))
        #expect(book.place == Place(shelf: 3, label: "x") && book.added == Date(timeIntervalSinceReferenceDate: 1.25) && book.tags == ["a", ""] && book.ratings == ["b": .infinity] && book.note == nil)
        #expect(book.cover == cover && book.author?.name == "Ann" && book.pages.map(\.text) == ["a", "b"] && book.pages.allSatisfy { $0.book === book })
        #expect(try Data(contentsOf: url).count < 10_000, "The picture is in a file of its own")
        let text = try JSONEncoder().encode(id)
        #expect(try JSONDecoder().decode(PersistentIdentifier.self, from: text) == id)
    }

    @Test func aSaveThatWasCutOffIsNone() throws {
        let url = place()
        func write(_ number: Int) throws -> Int {
            let context = try open(url)
            context.insert(Book(number, "Book"))
            try context.save()
            return try Data(contentsOf: url).count
        }
        let first = try write(1), second = try write(2), whole = try Data(contentsOf: url)
        for length in [first, first + 1, (first + second) / 2, second - 1] {
            try whole.prefix(length).write(to: url)
            #expect(try open(url).fetch(FetchDescriptor<Book>()).map(\.number) == [1])
        }
        _ = try write(3)
        #expect(try open(url).fetch(FetchDescriptor<Book>()).map(\.number) == [1, 3])
        try Data("something else".utf8).write(to: url)
        #expect(throws: SwiftDataError.loadIssueModelContainer) { try open(url) }
    }

    @Test func theFileDoesNotGrowForEver() throws {
        let url = place(), context = try open(url), book = Book(1, String(repeating: "a", count: 20_000))
        context.insert(book)
        for number in 1...100 { book.number = number; try context.save() }
        #expect(try Data(contentsOf: url).count < 600_000)
        #expect(try open(url).fetch(FetchDescriptor<Book>()).map(\.number) == [100])
    }

    @Test func aReadOnlyStoreIsNotChanged() throws {
        let url = place()
        func write() throws { let context = try open(url); context.insert(Book(1, "One")); try context.save() }
        try write()
        let context = try open(url, allowsSave: false), book = try #require(try context.fetch(FetchDescriptor<Book>()).first)
        book.title = "Two"
        #expect(throws: CocoaError.self) { try context.save() }
        #expect(context.hasChanges)
    }

    @Test func dataGoesFromOneVersionToTheNext() throws {
        let url = place()
        func container(_ version: any VersionedSchema.Type, _ plan: (any SchemaMigrationPlan.Type)? = nil) throws -> ModelContainer {
            try ModelContainer(for: Schema(versionedSchema: version), migrationPlan: plan, configurations: [ModelConfiguration(url: url)])
        }
        func write() throws {
            let context = ModelContext(try container(One.self))
            for name in ["Ann", "", "Ben"] { let person = One.Person(name: name); person.age = 4; context.insert(person) }
            try context.save()
        }
        try write()
        func read() throws {
            let people = try ModelContext(try container(Two.self, Plan.self)).fetch(FetchDescriptor<Two.Person>(sortBy: [SortDescriptor(\.fullName)]))
            #expect(people.map(\.fullName) == ["Ann", "Ben"] && people.map(\.city) == ["ANN", "BEN"] && people.map(\.age) == [4, 4])
        }
        try read()
        #expect(throws: SwiftDataError.loadIssueModelContainer) { _ = try container(Three.self) }
        try read()
        #expect(throws: SwiftDataError.backwardMigration) { _ = try container(One.self, Plan.self) }
    }

    /// Two contexts do at random what an app does. What a third one finds is what they saved, and so it is after the file is opened anew.
    @Test(arguments: 0..<20) func anyChangesArriveInTheStore(_ seed: Int) throws {
        var random = Seeded(state: UInt64(seed + 1))
        let url = place()
        var context = try open(url)
        /// What is to be there: the titles of the books, their author and how many pages they have.
        struct Want: Equatable { var title: String, author: String?, pages: Set<String> }
        var wanted: [Int: Want] = [:], saved = wanted, next = 0
        func seen(_ context: ModelContext) throws -> [Int: Want] {
            Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Book>()).map { book in
                for page in book.pages { #expect(page.book === book) }
                if let author = book.author { #expect(author.books.filter { $0 === book }.count == 1) }
                return (book.number, Want(title: book.title, author: book.author?.name, pages: Set(book.pages.map(\.text))))
            })
        }
        for _ in 0..<60 {
            let books = try context.fetch(FetchDescriptor<Book>(sortBy: [SortDescriptor(\.number)])), authors = try context.fetch(FetchDescriptor<Author>(sortBy: [SortDescriptor(\.name)]))
            let book = books.randomElement(using: &random), author = authors.randomElement(using: &random)
            next += 1
            switch Int.random(in: 0..<11, using: &random) {
            case 0, 1:
                let number = Int.random(in: 0..<12, using: &random)
                guard books.allSatisfy({ $0.number != number }) else { break }
                context.insert(Book(number, "t\(next)", author: author))
                wanted[number] = Want(title: "t\(next)", author: author?.name, pages: [])
            case 2: context.insert(Author(name: "a\(next)"))
            case 3: if let book { book.title = "t\(next)"; wanted[book.number]!.title = book.title }
            case 4: if let book { book.author = author; wanted[book.number]!.author = author?.name }
            case 5: if let book { book.pages.append(Page(text: "p\(next)")); wanted[book.number]!.pages.insert("p\(next)") }
            case 6: if let book, let page = book.pages.randomElement(using: &random) { wanted[book.number]!.pages.remove(page.text); context.delete(page) }
            case 7: if let book { wanted[book.number] = nil; context.delete(book) }
            case 8: if let author { for book in author.books { wanted[book.number]!.author = nil }; context.delete(author) }
            case 9: context.rollback(); wanted = saved
            default:
                try context.save()
                saved = wanted
                #expect(try seen(ModelContext(context.container)) == saved)
                if Bool.random(using: &random) { context = try open(url) }
            }
            #expect(try seen(context) == wanted)
        }
        try context.save()
        #expect(try seen(open(url)) == wanted)
        #expect(try context.fetchCount(FetchDescriptor<Page>()) == wanted.values.map(\.pages.count).reduce(0, +), "A page goes with its book")
    }
}
private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
}
