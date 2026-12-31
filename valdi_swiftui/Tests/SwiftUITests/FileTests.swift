import Foundation
import Testing
import UniformTypeIdentifiers
@testable import SwiftUI

@MainActor struct FileTests {
    @Test func kindsOfFiles() {
        #expect(UTType(filenameExtension: "STL")!.conforms(to: .threeDContent) && UTType(filenameExtension: "zip") == .zip && UTType.zip.conforms(to: .item))
        let own = UTType(filenameExtension: "3mf")!
        #expect(own.isDynamic && own.conforms(to: .data) && own.preferredFilenameExtension == "3mf" && own == UTType(filenameExtension: "3mf"))
        #expect(UTType.image._filenameExtensions.contains("jpg") && !UTType.text.conforms(to: .plainText) && UTType("no.such") == nil && UTType(filenameExtension: "") == nil)
    }

    private struct Desk: View {
        @State var imports = false; @State var said = "nothing"
        let types: [UTType]
        var body: some View {
            VStack { Text(verbatim: said); Button("import") { imports = true }; Text(verbatim: "\(imports)") }
                .fileImporter(isPresented: $imports, allowedContentTypes: types, allowsMultipleSelection: true) { said = (try? $0.get().map(\.lastPathComponent).joined(separator: "+")) ?? "failed" }
                .fileDialogCustomizationID("desk").fileDialogDefaultDirectory(FileManager.default.temporaryDirectory)
        }
    }
    @Test func theUserChoosesFiles() {
        let screen = Screen { Desk(types: [.zip, .jpeg]) }
        #expect(screen.backend.asked.isEmpty)
        screen.send("onTap", to: "import")
        #expect(screen.backend.asked.map(\.extensions) == [["zip", "jpeg", "jpg", "jpe"]] && screen.backend.asked[0].allowsMultiple && screen.backend.places == [["id": "desk"]])
        // They change their mind, and may ask again.
        screen.backend.asked[0].answer([])
        screen.session.update()
        #expect(screen.texts.contains("nothing") && screen.texts.contains("false"))
        screen.send("onTap", to: "import")
        screen.backend.asked[1].answer([URL(fileURLWithPath: "/tmp/a.zip"), URL(fileURLWithPath: "/tmp/b.zip")])
        screen.session.update()
        #expect(screen.texts.contains("a.zip+b.zip") && screen.backend.asked.count == 2)
        let any = Screen { Desk(types: [.zip, .data]) }
        any.send("onTap", to: "import")
        #expect(any.backend.asked[0].extensions.isEmpty)
    }
    @Test func aFileIsShared() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).txt")
        try Data("shared".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let screen = Screen { ShareLink(item: file) { Text(verbatim: "share") } }
        screen.send("onTap", to: "share")
        #expect(screen.backend.handedOver.map(\.content) == ["shared"] && screen.backend.handedOver[0].shares)
    }

    @Test func aSwipeUncoversDelete() {
        struct Rows: View {
            @State var names = ["a", "b", "c"]
            var body: some View { List { ForEach(names, id: \.self) { Text(verbatim: $0) }.onDelete { names.remove(atOffsets: $0) } }.environment(\.locale, Locale(identifier: "en")) }
        }
        let screen = Screen { Rows() }
        let swipes = screen.all.filter { $0.attributes["horizontal"] as? Bool == true }
        #expect(swipes.count == 3)
        // The row fills the width, and the button is after it.
        #expect(swipes[1].children[0].place.width > swipes[1].place.width + 70)
        // Let go of on its way, a row goes to the nearer end, and with a flick to where that sends it.
        let row = swipes[1].id
        func letGo(at x: Double, _ velocity: Double = 0) -> Double? {
            screen.session.event(element: row, name: "onDragEnd", arguments: #"[{"x": \#(x), "y": 0, "velocityX": \#(velocity)}]"#)
            screen.session.update()
            return (screen.all.first { $0.id == row }?.attributes["contentOffsetX"] as? NSNumber)?.doubleValue
        }
        let open = letGo(at: 100) ?? 0
        #expect(open > 70)
        let again = letGo(at: 60) ?? 0
        #expect(again != open && abs(again - open) < 0.1)
        #expect(letGo(at: 10) == 0)
        #expect(letGo(at: 10, 900) == open)
        screen.send("onTap", toNamed: "Delete", "{}", 1)
        #expect(screen.texts.filter { $0.count == 1 } == ["a", "c"])
    }

    /// The engine draws an app in Display P3: a color keeps its look, and one that sRGB has no room for comes through whole.
    @Test func aColorReachesTheEngineInDisplayP3() {
        func css(_ color: Color) -> String { color.resolved(in: EnvironmentValues()).css }
        #expect(css(Color(red: 1, green: 0, blue: 0)) == "rgba(234, 51, 35, 1.0)")
        #expect(css(Color(white: 0.5)) == "rgba(128, 128, 128, 1.0)")
        for (red, green, blue) in [(1.0, 0.0, 0.0), (0, 1, 0), (0, 0, 1), (0.2, 0.8, 0.4), (1, 1, 1)] {
            let expected = "rgba(" + [red, green, blue].map { "\(Int(($0 * 255).rounded()))" }.joined(separator: ", ") + ", 1.0)"
            #expect(css(Color(.displayP3, red: red, green: green, blue: blue)) == expected)
        }
        // In terms of sRGB it is redder than red.
        #expect(Color(.displayP3, red: 1, green: 0, blue: 0).resolve(in: EnvironmentValues()).red > 1.09)
    }

    @Test func aColorIsMadeOfItsParts() {
        struct Paint: View { @State var color = Color(hue: 0.5, saturation: 0.5, brightness: 0.8); var body: some View { ColorPicker("paint", selection: $color, supportsOpacity: false); Color(red: 0, green: 0, blue: 0).frame(height: 1); color.frame(width: 7, height: 7) } }
        let screen = Screen(CGSize(width: 390, height: 844)) { VStack { Paint() } }
        func color() -> String { screen.all.first { $0.place.size == CGSize(width: 7, height: 7) }!.attributes["background"] as! String }
        #expect(color() == "rgba(128, 202, 203, 1.0)")
        screen.send("onTap", toNamed: "paint")
        // The ring and the three lines show the colors that they give: evenly in the numbers of a display.
        let gradients = screen.all.compactMap { $0.attributes["background"] as? String }.filter { $0.contains("gradient(") }
        #expect(gradients.filter { $0.hasPrefix("linear-gradient(") }.count == 3 && !gradients.contains { $0.contains("oklab") })
        func drag(_ name: String, _ x: Double) {
            screen.send("onTouch", toNamed: name, #"{"state": 0, "x": \#(x), "y": 5, "deltaX": 0, "deltaY": 0}"#)
        }
        // To grey, and back: the hue is still there.
        drag("饱和度", 0)
        #expect(color() == "rgba(204, 204, 204, 1.0)")
        drag("饱和度", 1000)
        #expect(color() == "rgba(92, 201, 202, 1.0)")
    }
    /// What follows a dot in a name says what kind of file it is only where files of that kind end so.
    @Test func aNameGetsTheEndingOfItsKind() async throws {
        for (name, type, expected) in [("Report", UTType.plainText, "Report.txt"), ("Report 1.5", .plainText, "Report 1.5.txt"), ("Dr. Who", .plainText, "Dr. Who.txt"), ("Report.txt", .plainText, "Report.txt"),
                                       ("Report.TXT", .plainText, "Report.TXT"), ("photo.png", .jpeg, "photo.png.jpeg"), ("photo.jpg", .jpeg, "photo.jpg"), ("photo.png", .image, "photo.png"), ("a.b", .item, "a.b"), (".hidden", .json, ".hidden.json"), ("dot.", .json, "dot..json")] {
            let name = type._filename(name)
            #expect(name == expected || type == .jpeg && name == expected.replacingOccurrences(of: ".jpeg", with: ".jpg"), "\(name)")
        }
        // The same wherever a file is written.
        let provider = NSItemProvider()
        provider.suggestedName = "Version 1.5"
        provider.registerDataRepresentation(for: .json) { done in done(Data("{}".utf8), nil); return nil }
        let name: String = await withCheckedContinuation { next in _ = provider.loadFileRepresentation(for: .json) { url, _, _ in next.resume(returning: url?.lastPathComponent ?? "") } }
        #expect(name == "Version 1.5.json")
        struct Note: Transferable {
            static var transferRepresentation: some TransferRepresentation { DataRepresentation(exportedContentType: .json) { _ in Data("{}".utf8) }.suggestedFileName("Dr. Who") }
        }
        let file: String = try await Note().withExportedFile(contentType: .json) { $0.lastPathComponent }
        #expect(file == "Dr. Who.json")
    }
}
