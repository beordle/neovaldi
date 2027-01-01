import Foundation
import SafariServices
import StoreKit
@testable import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import UIKit

/// What an app gets from the user and gives to them, and what they feel.
extension SystemModules {
    @MainActor @Suite struct HandingTests {
        @Observable final class Model {
            var pasted: [String] = []; var number = 0; var isMoving = false; var result: Result<URL, any Error>?; var cancelled = 0; var closed = 0
        }
        private func update(_ screen: Screen, until isThere: () -> Bool) async {
            for _ in 0..<200 where !isThere() { try? await Task.sleep(for: .milliseconds(5)); screen.session.update() }
        }

        @Test func aPasteButtonGivesWhatIsCopied() async {
            _ = FakePage()
            let model = Model(), screen = Screen { VStack { PasteButton(payloadType: String.self) { model.pasted += $0 } } }
            UIPasteboard.general.string = "copied here"
            screen.send("onTap", to: "粘贴")
            await update(screen) { !model.pasted.isEmpty }
            #expect(model.pasted == ["copied here"])
            // Nothing of the kind.
            let links = Screen { PasteButton(supportedContentTypes: [.image]) { _ in model.pasted.append("a picture") } }
            links.send("onTap", to: "粘贴")
            try? await Task.sleep(for: .milliseconds(50))
            #expect(model.pasted.count == 1)
        }
        @Test func whatIsSharedIsALinkOrAText() {
            let page = FakePage()
            page.known["files.shareText"] = { NSNull() }
            let link = Screen { ShareLink(LocalizedStringResource("Send"), item: URL(string: "https://example.com/a")!, subject: Text(verbatim: "One"), message: Text(verbatim: "Look")) }
            link.send("onTap", to: "Send")
            let shared = page.asked("files.shareText")[0].values
            #expect(shared["url"] as? String == "https://example.com/a" && shared["text"] as? String == "Look" && shared["title"] as? String == "One" && link.backend.handedOver.isEmpty)
            let texts = Screen { ShareLink("Send", items: ["a", "b"]) }
            texts.send("onTap", to: "Send")
            #expect(page.asked("files.shareText")[1].values["text"] as? String == "a\nb" && page.asked("files.shareText")[1].values["url"] == nil)
            // A browser without a share sheet gives a file.
            page.known = [:]
            page.refused["files.shareText"] = "NotSupportedError"
            texts.send("onTap", to: "Send")
            #expect(texts.backend.handedOver.map(\.content) == ["a\nb"])
        }
        private final class Saver: NSObject {
            var told: [String] = []
            func image(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) { told.append("image \((error as NSError?)?.code ?? 0) \(contextInfo == UnsafeRawPointer(bitPattern: 8))") }
            func video(_ path: NSString, didFinishSavingWithError error: NSError?, contextInfo: UnsafeMutableRawPointer?) { told.append("video \(error?.code ?? 0) \(contextInfo == nil)") }
        }
        @Test func aPhotoIsSavedByTheUser() async throws {
            let page = FakePage(), saver = Saver(), image = UIImage(data: onePixel)!
            page.files["pictures.encode"] = { _, _ in Data([1, 2]) }
            let selector = Selector(Saver.image)
            UIImageWriteToSavedPhotosAlbum(image, saver, selector, UnsafeMutableRawPointer(bitPattern: 8))
            let asked = page.asked("files.handOver")[0].values, path = try #require(asked["path"] as? String)
            #expect(asked["shares"] as? Bool == true && path.hasSuffix(".jpeg") && FileManager.default.fileExists(atPath: path) && saver.told.isEmpty)
            page.end("files.handOver", true)
            await soon { saver.told.count == 1 }
            #expect(!FileManager.default.fileExists(atPath: path))
            UIImageWriteToSavedPhotosAlbum(image, saver, selector, nil)
            page.end("files.handOver", false)
            await soon { saver.told.count == 2 }
            UISaveVideoAtPathToSavedPhotosAlbum("/none.mov", saver, Selector(Saver.video), nil)
            await soon { saver.told.count == 3 }
            #expect(saver.told == ["image 0 true", "image 3072 false", "video 3302 true"] && page.asked("files.handOver").count == 2)
            let film = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
            try Data([1]).write(to: film)
            #expect(UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(film.path) && !UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(film.path + ".txt"))
            UISaveVideoAtPathToSavedPhotosAlbum(film.path, saver, Selector(Saver.video), nil)
            page.end("files.handOver", true)
            await soon { saver.told.count == 4 }
            // The app's own file stays.
            #expect(saver.told.last == "video 0 true" && page.asked("files.handOver").last?.values["path"] as? String == film.path && FileManager.default.fileExists(atPath: film.path))
            try FileManager.default.removeItem(at: film)
        }

        private struct Notes: FileDocument {
            static var readableContentTypes: [UTType] { [.plainText, .json] }
            var text = ""
            init(_ text: String) { self.text = text }
            init(configuration: ReadConfiguration) throws {}
            func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
                if text.isEmpty { throw CocoaError(.fileWriteUnknown) }
                return FileWrapper(regularFileWithContents: Data((text + (configuration.contentType == .json ? " as json" : "")).utf8))
            }
        }
        private final class Diary: ReferenceFileDocument {
            static var readableContentTypes: [UTType] { [.plainText] }
            init() {}
            init(configuration: ReadConfiguration) throws {}
            func snapshot(contentType: UTType) throws -> String { "dear diary" }
            func fileWrapper(snapshot: String, configuration: WriteConfiguration) throws -> FileWrapper {
                let wrapper = FileWrapper(regularFileWithContents: Data(snapshot.utf8))
                wrapper.preferredFilename = "Diary"
                return wrapper
            }
        }
        /// Every form of an exporter writes the files, asks where they go, and says what became of that.
        @Test func whatIsExportedGoesWhereTheUserWants() async throws {
            let shown: [((Model, Binding<Bool>) -> AnyView, [String: String])] = [
                ({ model, isOn in AnyView(Text(verbatim: "x").fileExporter(isPresented: isOn, document: Notes("one"), contentType: .plainText, defaultFilename: "a/b") { model.result = $0 }) }, ["a-b.txt": "one"]),
                ({ model, isOn in AnyView(Text(verbatim: "x").fileExporter(isPresented: isOn, document: Notes("one"), contentTypes: [.png, .json], onCompletion: { model.result = $0 }, onCancellation: { model.cancelled += 1 })) }, ["Untitled.json": "one as json"]),
                ({ model, isOn in AnyView(Text(verbatim: "x").fileExporter(isPresented: isOn, document: Diary(), onCompletion: { model.result = $0 })) }, ["Diary.txt": "dear diary"]),
                ({ model, isOn in AnyView(Text(verbatim: "x").fileExporter(isPresented: isOn, documents: [Notes("one"), Notes("two")], contentType: .plainText) { model.result = $0.map { $0[1] } }) }, ["Untitled.txt": "two"]),
                ({ model, isOn in AnyView(Text(verbatim: "x").fileExporter(isPresented: isOn, item: "a text", defaultFilename: "said", onCompletion: { model.result = $0 })) }, ["said.txt": "a text"]),
                ({ model, isOn in AnyView(Text(verbatim: "x").fileExporter(isPresented: isOn, items: ["a", "b"], onCompletion: { model.result = $0.map { $0[0] } })) }, ["Untitled.txt": "a"]),
                ({ model, isOn in AnyView(Text(verbatim: "x").fileExporter(isPresented: isOn, document: Notes(""), contentType: .plainText) { model.result = $0 }) }, [:]),
            ]
            for (make, files) in shown {
                let page = FakePage(), model = Model()
                let screen = Screen { make(model, Bindable(model).isMoving).fileDialogCustomizationID("notes").fileExporterFilenameLabel("Name") }
                model.isMoving = true
                await update(screen) { !page.asked("files.move").isEmpty || model.result != nil }
                if let (name, content) = files.first {
                    let asked = page.asked("files.move")[0].values
                    #expect(asked["id"] as? String == "notes" && model.isMoving)
                    page.end("files.move", true)
                    screen.session.update()
                    let file = try model.result!.get()
                    #expect(file.lastPathComponent == name)
                    #expect(try String(contentsOf: file, encoding: .utf8) == content)
                } else { #expect(isFailure(model.result) && page.asked("files.move").isEmpty) }
                #expect(!model.isMoving)
            }
            let page = FakePage(), model = Model(), screen = Screen { shown[1].0(model, Bindable(model).isMoving) }
            model.isMoving = true
            screen.session.update()
            page.end("files.move", false)
            #expect(model.cancelled == 1 && model.result == nil && !model.isMoving)
        }
        private struct Edges: View {
            let model: Model
            var body: some View { if model.number < 2 { Text(verbatim: "x").defersSystemGestures(on: model.number == 0 ? .leading : .vertical) } }
        }
        @Test func theEdgesAreHeldWhileTheViewIsThere() {
            let page = FakePage(), model = Model()
            let screen = Screen { Edges(model: model).environment(\.layoutDirection, .rightToLeft) }
            #expect(page.asked("edges.hold").map { $0.values["sides"] as? [String] } == [["right"]])
            model.number = 1
            screen.session.update()
            #expect(page.asked("edges.hold").last?.values["sides"] as? [String] == ["top", "bottom"] && page.cancelled.count == 1)
            model.number = 2
            screen.settle()
            #expect(page.cancelled.count == 2)
        }

        @Test func aFileGoesWhereTheUserWants() async throws {
            let page = FakePage(), model = Model()
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).txt")
            try Data("mine".utf8).write(to: file)
            let screen = Screen {
                Text(verbatim: "x").fileMover(isPresented: Binding { model.isMoving } set: { model.isMoving = $0 }, file: file, onCompletion: { model.result = $0 }, onCancellation: { model.cancelled += 1 })
            }
            func ask() { model.isMoving = true; screen.session.update() }
            ask()
            page.end("files.move", false)
            screen.session.update()
            #expect(model.cancelled == 1 && !model.isMoving && FileManager.default.fileExists(atPath: file.path))
            ask()
            #expect(page.asked("files.move")[1].values["paths"] as? [String] == [file.path])
            page.end("files.move", true)
            screen.session.update()
            let moved = try model.result!.get()
            #expect(moved.lastPathComponent == file.lastPathComponent && !FileManager.default.fileExists(atPath: file.path) && !model.isMoving)
            #expect(try String(contentsOf: moved, encoding: .utf8) == "mine")
            ask()
            #expect(page.asked("files.move").count == 2 && isFailure(model.result))
        }
        private func isFailure(_ result: Result<URL, any Error>?) -> Bool { if case .failure = result { true } else { false } }

        private struct Felt: View {
            let model: Model
            var body: some View {
                Text(verbatim: "\(model.number)").sensoryFeedback(.success, trigger: model.number, condition: { $1 == 1 })
                    .sensoryFeedback(trigger: model.number) { $0 < $1 && $1 == 2 ? .impact(weight: .heavy) : nil }.sensoryFeedback(.start, trigger: model.number)
            }
        }
        @Test func aChangeIsFelt() {
            var felt: [[Int]] = []
            UIFeedbackGenerator._vibrate = { felt.append($0) }
            defer { UIFeedbackGenerator._vibrate = { _ in } }
            let model = Model()
            let screen = Screen { Felt(model: model) }
            #expect(felt.isEmpty)
            for number in 1...3 { model.number = number; screen.session.update() }
            #expect(felt.count == 2 && felt[0].count == 3 && felt[1].count == 1)
            for (feedback, count) in [(SensoryFeedback.selection, 1), (.impact(flexibility: .soft, intensity: 0), 0), (.press(.button), 1), (.selection(.maximum), 1), (.levelChange, 0), (.error, 1)] {
                felt = []
                feedback.play()
                #expect(felt.count == count)
            }
        }

        private final class Closing: NSObject, SFSafariViewControllerDelegate {
            let model: Model
            init(_ model: Model) { self.model = model }
            func safariViewControllerDidFinish(_ controller: SFSafariViewController) { model.closed += 1 }
        }
        private struct Site: UIViewControllerRepresentable {
            let delegate: Closing
            func makeUIViewController(context: Context) -> SFSafariViewController {
                let controller = SFSafariViewController(url: URL(string: "https://example.com/page")!)
                controller.delegate = delegate
                return controller
            }
            func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
        }
        @Test func aSiteOpensInTheBrowser() async {
            let page = FakePage(), model = Model(), delegate = Closing(model)
            let screen = Screen { Site(delegate: delegate) }
            await update(screen) { !page.asked("site.open").isEmpty }
            #expect(page.asked("site.open").map { $0.values["url"] as? String } == ["https://example.com/page"] && screen.texts.contains("example.com"))
            // The browser did not let it.
            page.end("site.open", false)
            screen.session.update()
            screen.send("onTap", to: "打开")
            page.end("site.open", true)
            screen.session.update()
            #expect(page.asked("site.open").count == 2 && screen.texts.contains("再次打开"))
            screen.send("onTap", to: "完成")
            #expect(model.closed == 1)
        }
    }
}
