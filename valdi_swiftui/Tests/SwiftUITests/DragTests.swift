import CoreTransferable
import Foundation
import Testing
@testable import SwiftUI

private struct Card: Codable, Transferable, Identifiable, Equatable {
    var id: Int
    var name: String
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
        ProxyRepresentation(exporting: \.name)
    }
}

@MainActor struct DragTests {
    /// Moves a finger that has rested on a text until it lifted what it is on.
    private struct Finger {
        let screen: Screen
        let element: UInt32
        let corner: CGPoint
        @MainActor init(_ screen: Screen, on text: String) {
            self.screen = screen
            var node = screen.all.first { $0.attributes["value"] as? String == text }!
            while node.attributes["onLongPress"] == nil { node = node.parent! }
            (element, corner) = (node.id, node.place.origin)
            let place = screen.text(text)
            tell(0, CGPoint(x: place.midX, y: place.midY))
        }
        @MainActor func tell(_ state: Int, _ point: CGPoint) {
            screen.session.event(element: element, name: state == 0 ? "onLongPress" : "onTouch", arguments: "[{\"state\": \(state), \"x\": \(point.x - corner.x), \"y\": \(point.y - corner.y), \"absoluteX\": \(point.x), \"absoluteY\": \(point.y)}]")
            screen.session.update()
        }
        @MainActor func move(to text: String) { let place = screen.text(text); tell(1, CGPoint(x: place.midX, y: place.midY)) }
        @MainActor func letGo() { tell(2, .zero) }
    }

    @Test func aCardGoesFromOnePlaceToAnother() {
        struct Board: View {
            @State var here = [Card(id: 1, name: "one"), Card(id: 2, name: "two")]
            @State var there: [Card] = []
            @State var isOver = false
            var body: some View {
                VStack {
                    VStack { Text("here"); ForEach(here) { card in Text(verbatim: card.name).draggable(card) } }
                    VStack { Text(verbatim: isOver ? "over" : "there"); ForEach(there) { Text(verbatim: "got \($0.name)") } }
                        .dropDestination(for: Card.self) { cards, place in
                            there += cards
                            here.removeAll { cards.contains($0) }
                            return true
                        } isTargeted: { isOver = $0 }
                }
            }
        }
        let screen = Screen { Board() }
        let finger = Finger(screen, on: "one")
        // What is carried is over the window and lets every touch through.
        let carried = screen.backend.root!.children.last!
        #expect(carried.attributes["touchEnabled"] as? Bool == false && carried.all.contains { $0.attributes["value"] as? String == "one" })
        finger.move(to: "there")
        #expect(screen.texts.contains("over"))
        finger.letGo()
        #expect(screen.texts == ["here", "two", "there", "got one"])
    }

    @Test func aPlaceThatRunsFromTheRightCountsFromThere() {
        var places: [CGPoint] = []
        let screen = Screen(CGSize(width: 200, height: 100)) {
            VStack(spacing: 0) {
                Text("card").draggable("card")
                Text("place").frame(width: 200, height: 50, alignment: .leading).dropDestination(for: String.self) { (_: [String], place: CGPoint) in places.append(place); return true }
            }.environment(\.layoutDirection, .rightToLeft)
        }
        let finger = Finger(screen, on: "card"), place = screen.text("place")
        #expect(screen.backend.root!.children.last!.all.first { $0.attributes["value"] as? String == "card" }.map { abs($0.place.midX - screen.text("card").midX) < 1 } == true)
        finger.move(to: "place")
        finger.letGo()
        #expect(places.count == 1 && abs((places.first?.x ?? 0) - (200 - place.midX)) < 0.01)
    }

    @Test func aRowMovesWhileItIsDragged() {
        struct Rows: View {
            @State var names = ["a", "b", "c"]
            @State var dragged: String?
            struct Mover: DropDelegate {
                let name: String
                @Binding var names: [String]
                @Binding var dragged: String?
                func dropEntered(info: DropInfo) {
                    guard let dragged, dragged != name, let from = names.firstIndex(of: dragged), let to = names.firstIndex(of: name) else { return }
                    names.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
                }
                func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
                func performDrop(info: DropInfo) -> Bool { dragged = nil; return true }
            }
            var body: some View {
                VStack {
                    ForEach(names, id: \.self) { name in
                        Text(verbatim: name).onDrag { dragged = name; return NSItemProvider(object: NSString(string: name)) }
                            .onDrop(of: [.text], delegate: Mover(name: name, names: $names, dragged: $dragged))
                    }
                    Text(verbatim: "dragged \(dragged ?? "-")")
                }
            }
        }
        let screen = Screen { Rows() }
        let finger = Finger(screen, on: "a")
        #expect(screen.texts.contains("dragged a"))
        finger.move(to: "c")
        #expect(screen.texts.prefix(4) == ["b", "c", "a", "dragged a"])
        finger.letGo()
        #expect(screen.texts == ["b", "c", "a", "dragged -"])
    }

    @Test func whatNoOneTakesGoesBack() async throws {
        struct Page: View {
            @State var phases: [String] = []
            var body: some View {
                VStack {
                    Text("card").draggable(Card(id: 1, name: "card")).onDragSessionUpdated { phases.append("\($0.phase)") }
                    Text("numbers").dropDestination(for: Data.self) { _, _ in }.disabled(true)
                    Text(verbatim: "\(phases.count) \(phases.last ?? "")")
                }
            }
        }
        let screen = Screen { Page() }
        let finger = Finger(screen, on: "card")
        finger.move(to: "numbers")
        finger.letGo()
        #expect(screen.texts.contains { $0.hasSuffix("ended(SwiftUI.DropOperation.cancel)") })
        #expect(screen.texts.count { $0 == "card" } == 2 && screen.backend.animated.contains("view.top"))
        for _ in 0..<1000 where screen.texts.count(where: { $0 == "card" }) > 1 {
            try await Task.sleep(nanoseconds: 10_000_000)
            screen.session.update()
        }
        #expect(screen.texts.count { $0 == "card" } == 1)
    }

    @Test func aCardThatWentOutOfUseIsStillLetGoOf() {
        struct Page: View {
            @State var isDragged = false
            @State var got = "nothing"
            var body: some View {
                VStack {
                    Text("card").draggable("x").disabled(isDragged).onDragSessionUpdated { isDragged = $0.phase == .active }
                    Text("place").dropDestination(for: String.self) { items, _ in got = items.first ?? "" }
                    Text(verbatim: "got \(got)")
                }
            }
        }
        let screen = Screen { Page() }
        let finger = Finger(screen, on: "card")
        finger.move(to: "place")
        finger.letGo()
        #expect(screen.texts.contains("got x") && screen.texts.count { $0 == "card" } == 1)
        // One that is out of use is not lifted.
        let off = Screen { Text("card").draggable("x").disabled(true) }
        #expect(!off.all.contains { $0.attributes["onLongPress"] != nil })
    }
    @Test func aDragHearsWhenItsThingsHaveArrived() async throws {
        final class Log { var phases: [DragSession.Phase] = [], places: [CGPoint] = [] }
        // What is a text already is there at once, and of a card one is made first.
        for isMade in [false, true] {
            let log = Log()
            let screen = Screen {
                VStack {
                    Group { if isMade { Text("card").draggable(Card(id: 1, name: "x")) } else { Text("card").draggable("x") } }.onDragSessionUpdated { log.phases.append($0.phase); log.places.append($0.location) }
                    Text("place").dropDestination(for: String.self) { _, _ in }
                }
            }
            let finger = Finger(screen, on: "card"), place = screen.text("place")
            finger.move(to: "place")
            finger.letGo()
            for _ in 0..<1000 where log.phases.last != .dataTransferCompleted { try await Task.sleep(nanoseconds: 5_000_000) }
            #expect(log.phases.suffix(3) == [.ending(.copy), .ended(.copy), .dataTransferCompleted] && log.phases.count { $0 == .dataTransferCompleted } == 1)
            #expect(log.places.last == CGPoint(x: place.midX, y: place.midY))
        }
    }

    @Test func anItemComesInTheFormThatIsWanted() async throws {
        final class Got { var texts: [String] = [] }
        let got = Got()
        let screen = Screen { VStack { Text("card").draggable(Card(id: 1, name: "name")); Text("texts").dropDestination(for: String.self) { texts, session in got.texts += texts; #expect(session.localSession!.draggedItemIDs(for: Int.self) == [1]) } } }
        let finger = Finger(screen, on: "card")
        finger.move(to: "texts")
        finger.letGo()
        for _ in 0..<1000 where got.texts.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
        #expect(got.texts == ["name"])
        let card = Card(id: 3, name: "x")
        #expect(Card.exportedContentTypes() == [.json, .utf8PlainText] && Card.importedContentTypes() == [.json])
        #expect(try await Card(importing: card.exported(as: .json), contentType: .json) == card)
        #expect(try await card.withExportedFile(contentType: .plainText) { try String(contentsOf: $0, encoding: .utf8) } == "x")
        await #expect(throws: (any Error).self) { try await card.exported(as: .png) }
    }

    private struct Bookmark: Transferable {
        let url: URL
        static var transferRepresentation: some TransferRepresentation { ProxyRepresentation(exporting: \.url) }
    }
    /// One that takes its time to say what it stands for.
    private struct SlowBookmark: Transferable {
        let url: URL
        static var transferRepresentation: some TransferRepresentation { ProxyRepresentation(exporting: { (mark: SlowBookmark) async throws -> URL in mark.url }) }
    }
    private struct Note: Transferable {
        static var transferRepresentation: some TransferRepresentation { DataRepresentation(exportedContentType: .json) { (_: Note) in Data("{}".utf8) }.suggestedFileName("note") }
    }
    private struct Page: Transferable {
        static var transferRepresentation: some TransferRepresentation { ProxyRepresentation(exporting: { (_: Page) in Note() }) }
    }
    private struct SlowPage: Transferable {
        static var transferRepresentation: some TransferRepresentation { ProxyRepresentation(exporting: { (_: SlowPage) async throws -> Note in Note() }) }
    }
    @Test func aProxyIsOfferedAsWhatItStandsForIs() async throws {
        let address = URL(string: "https://a.invalid/x")!, data = Data("https://a.invalid/x".utf8)
        #expect(Bookmark(url: address).exportedContentTypes() == [.url])
        #expect(try await Bookmark(url: address).exported(as: nil) == data)
        #expect(try await SlowBookmark(url: address).exported(as: nil) == data)
        #expect(Page().suggestedFilename == "note")
        #expect(try await Page().withExportedFile(contentType: nil) { $0.lastPathComponent }.hasPrefix("note"))
        #expect(try await SlowPage().withExportedFile(contentType: nil) { $0.lastPathComponent }.hasPrefix("note"))
    }
    @Test func aFileOnItsWayLeavesNothing() async throws {
        let manager = FileManager.default, folder = manager.temporaryDirectory
        // Other tests have files on their way as well: their folders are not empty for long.
        func empty() throws -> Set<String> {
            Set(try manager.contentsOfDirectory(atPath: folder.path).filter { UUID(uuidString: $0) != nil && (try? manager.contentsOfDirectory(atPath: folder.appendingPathComponent($0).path))?.isEmpty == true })
        }
        let before = try empty()
        try await "x".withExportedFile(contentType: nil) { _ in }
        for _ in 0..<100 {
            if try empty().subtracting(before).isEmpty { break }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(try empty().subtracting(before).isEmpty)
    }

    @Test func aPlaceThatScrolledIsFoundWhereItIs() {
        struct Page: View {
            @State var got = "none"
            var body: some View {
                VStack {
                    Text("card").draggable("x")
                    ScrollView { VStack(spacing: 0) { ForEach(0..<20) { row in Text(verbatim: "row \(row)").frame(height: 40).dropDestination(for: String.self) { _, _ in got = "row \(row)" } } } }
                    Text(verbatim: "got \(got)")
                }
            }
        }
        let screen = Screen { Page() }
        let scroll = screen.all.first { $0.name == "scroll" }!
        screen.session.event(element: scroll.id, name: "onScroll", arguments: "[{\"x\": 0, \"y\": 80}]")
        let finger = Finger(screen, on: "card")
        finger.move(to: "row 1")
        finger.letGo()
        #expect(screen.texts.contains("got row 3"))
    }

    @Test func whatIsScrolledOutOfSightTakesNothing() {
        struct Page: View {
            @State var got = "none"
            var body: some View {
                VStack(spacing: 0) {
                    Text("card").draggable("x").frame(height: 50)
                    ScrollView { VStack(spacing: 0) { ForEach(0..<9) { row in Text(verbatim: "row \(row)").frame(height: 50).dropDestination(for: String.self) { _, _ in got = "row \(row)" } } } }.frame(height: 100)
                    Text(verbatim: "got \(got)").frame(height: 50)
                }
            }
        }
        let screen = Screen { Page() }
        var finger = Finger(screen, on: "card")
        finger.move(to: "row 3")
        finger.letGo()
        #expect(screen.texts.contains("got none"))
        let scroll = screen.all.first { $0.name == "scroll" }!
        screen.session.event(element: scroll.id, name: "onScroll", arguments: "[{\"x\": 0, \"y\": 100}]")
        finger = Finger(screen, on: "card")
        finger.move(to: "row 1")
        finger.letGo()
        #expect(screen.texts.contains("got row 3"))
    }

    @Test func aProposalStaysUntilThereIsAnother() {
        struct Mover: DropDelegate {
            final class Log { var updates = 0 }
            let log = Log()
            func dropUpdated(info: DropInfo) -> DropProposal? { log.updates += 1; return log.updates == 1 ? DropProposal(operation: .move) : nil }
            func performDrop(info: DropInfo) -> Bool { true }
        }
        struct Silent: DropDelegate { func performDrop(info: DropInfo) -> Bool { true } }
        final class Log { var phases: [DragSession.Phase] = [] }
        func ending(_ places: [String]) -> DragSession.Phase? {
            let log = Log(), mover = Mover()
            let screen = Screen { VStack { Text("card").draggable("x").onDragSessionUpdated { log.phases.append($0.phase) }; Text("mover").onDrop(of: [.text], delegate: mover); Text("silent").onDrop(of: [.text], delegate: Silent()) } }
            let finger = Finger(screen, on: "card")
            places.forEach { finger.move(to: $0) }
            finger.letGo()
            #expect(log.phases.last == .dataTransferCompleted)
            return log.phases.dropLast().last
        }
        #expect(ending(["mover", "mover"]) == .ended(.move) && ending(["mover", "silent"]) == .ended(.copy))
    }

    @Test func objectsOfTheAppAreGivenAsDocumented() async throws {
        final class Thing: NSObject, NSItemProviderWriting {
            static var writableTypeIdentifiersForItemProvider: [String] { ["com.example.thing", UTType.utf8PlainText.identifier] }
            func loadData(withTypeIdentifier typeIdentifier: String, forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
                completionHandler(Data(typeIdentifier.utf8), nil)
                return nil
            }
        }
        let provider = NSItemProvider(object: Thing())
        #expect(provider.registeredTypeIdentifiers == Thing.writableTypeIdentifiersForItemProvider && provider.hasItemConformingToTypeIdentifier("com.example.thing"))
        for type in Thing.writableTypeIdentifiersForItemProvider {
            let data = await withCheckedContinuation { answer in provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in answer.resume(returning: data) } }
            #expect(data == Data(type.utf8))
        }
        let address = URL(string: "https://a.b/c")!, link = NSItemProvider(object: NSURL(string: "https://a.b/c")!)
        #expect(link.canLoadObject(ofClass: URL.self) && link.canLoadObject(ofClass: NSURL.self) && !link.canLoadObject(ofClass: String.self))
        let url = await withCheckedContinuation { answer in _ = link.loadObject(ofClass: URL.self) { url, _ in answer.resume(returning: url) } }
        #expect(url == address)
        let object = await withCheckedContinuation { answer in link.loadObject(ofClass: NSURL.self) { url, _ in answer.resume(returning: (url as? NSURL)?.absoluteString) } }
        #expect(object == "https://a.b/c")
        // As closures of `onDrop` read an address. (The compiler takes the cast without `Any` to fail, and is wrong.)
        let read = await withCheckedContinuation { answer in link.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in answer.resume(returning: (item as Any? as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }) } }
        #expect(read == address)
        let given = NSItemProvider(item: NSString(string: "x"), typeIdentifier: UTType.plainText.identifier)
        #expect(try await given.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? NSString == "x")
        await #expect(throws: (any Error).self) { try await given.loadItem(forTypeIdentifier: UTType.png.identifier) }
        #expect(NSItemProvider(object: NSURL(fileURLWithPath: "/a")).registeredTypeIdentifiers == ["public.file-url", "public.url"])
    }

    @Test func anItemOfAContainerIsKnownByItsIdentifier() {
        struct Page: View {
            let cards = [Card(id: 1, name: "one"), Card(id: 2, name: "two"), Card(id: 3, name: "three")]
            @Namespace var shelf
            @State var got = "none"
            var body: some View {
                VStack {
                    Text("one").draggable(cards[0], containerNamespace: shelf)
                    Text("two").draggable(cards[1], containerNamespace: shelf) { Text("carried") }
                    Text("three").draggable(item: cards[2], containerNamespace: shelf)
                    Text("alone").draggable(cards[0])
                    Text("empty").draggable(id: \.id, item: nil as Card?)
                    Text(verbatim: "got \(got)").dropDestination(for: Card.self) { cards, _ in got = cards.map(\.name).joined(separator: "+") }
                }
                .dragContainer(for: Card.self, in: shelf) { ids in cards.filter { ids.contains($0.id) } }.dragContainerSelection([1, 3], containerNamespace: shelf)
                .dragConfiguration(DragConfiguration(operationsWithinApp: .init(allowMove: true), operationsOutsideApp: .init(allowCopy: false)))
            }
        }
        for (name, wanted) in [("one", "one+three"), ("two", "two"), ("three", "one+three"), ("alone", "one"), ("empty", "none")] {
            let screen = Screen { Page() }
            let finger = Finger(screen, on: name)
            #expect(screen.texts.contains("carried") == (name == "two"))
            finger.move(to: "got none")
            finger.letGo()
            #expect(screen.texts.contains("got \(wanted)"))
        }
    }

    @Test func chosenItemsGoTogether() {
        struct Page: View {
            let cards = [Card(id: 1, name: "one"), Card(id: 2, name: "two"), Card(id: 3, name: "three")]
            @State var got = "none"
            var body: some View {
                VStack {
                    ForEach(cards) { card in Text(verbatim: card.name).draggable(containerItemID: card.id) }
                    Text(verbatim: "got \(got)").dropDestination(for: Card.self) { cards, _ in got = cards.map(\.name).joined(separator: "+") }
                }
                .dragContainer(for: Card.self) { ids in cards.filter { ids.contains($0.id) } }.dragContainerSelection([1, 3])
            }
        }
        for (name, wanted) in [("one", "got one+three"), ("two", "got two")] {
            let screen = Screen { Page() }
            let finger = Finger(screen, on: name)
            finger.move(to: "got none")
            finger.letGo()
            #expect(screen.texts.contains(wanted))
        }
    }
}
