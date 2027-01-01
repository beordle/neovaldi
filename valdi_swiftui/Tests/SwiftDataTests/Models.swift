import Foundation
import SwiftData

enum Genre: String, Codable { case novel, essay }
struct Place: Codable, Equatable { var shelf = 1, label: String? }

@Model final class Book {
    // Found by its number.
    @Attribute(.unique) var number: Int
    var title: String // what is on the cover
    var genre: Genre = Genre.novel
    var place = Place()
    var added: Date = Date(timeIntervalSinceReferenceDate: 5)
    var isRead = false
    var note: String?
    var tags: [String] = []
    var ratings: [String: Double] = [
        "first": 1.5,
    ]
    @Attribute(.externalStorage)
    var cover: Data?
    var author: Author?
    @Relationship(deleteRule: .cascade, inverse: \Page.book) var pages: [Page] = []
    @Transient var opened = 0
    var summary: String { "\(title) (\(pages.count))" }
    @Attribute(.ephemeral) var isShown: Bool = false

    init(_ number: Int, _ title: String, author: Author? = nil) {
        self.number = number
        self.title = title
        self.author = author
    }
}
@Model class Author {
    var name: String
    // Its books belong to it by there being only one way.
    var books: [Book]
    init(name: String, books: [Book] = []) { self.name = name; self.books = books }
}
@Model final class Page {
    var text: String
    var book: Book?
    init(text: String) { self.text = text }
}
enum Nested {
    @Model final class Club {
        #Unique<Club>([\.city, \.name])
        var city: String
        var name: String
        var size = 0
        @Relationship(inverse: \Member.clubs) var members: [Member]? = [Member]()
        init(city: String, name: String, size: Int = 0) { (self.city, self.name, self.size) = (city, name, size) }
    }
    @Model final class Member {
        var id = UUID()
        var name: String
        var clubs: [Club]?
        init(name: String) { self.name = name }
    }
}
@Model final class Guarded {
    var name = ""
    @Relationship(deleteRule: .deny) var parts: [Part] = []
    init() {}
}
@Model final class Part { var name = ""; init() {} }
