import Foundation
import HostServices
import PhotosUI
@testable import SwiftUI
import Testing
import UIKit

@Observable @MainActor private final class Album {
    var one: PhotosPickerItem?
    var many: [PhotosPickerItem] = []
    var isPresented = false
}
private struct Note: Transferable, Equatable {
    let text: String
    static var transferRepresentation: some TransferRepresentation { DataRepresentation(contentType: .plainText) { Data($0.text.utf8) } importing: { Note(text: String(decoding: $0, as: UTF8.self)) } }
}
/// A movie as apps receive it: by its file.
private struct Movie: Transferable {
    let size: Int, name: String
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { _ in SentTransferredFile(URL(fileURLWithPath: "/")) } importing: { received in Movie(size: try Data(contentsOf: received.file).count, name: received.file.lastPathComponent) }
    }
}

extension SystemModules {
    @MainActor @Suite struct PhotosTests {
        private func photo(_ number: Int, _ name: String = "a.png", _ type: String = "image/png", converts: Bool = false) -> [String: Any] {
            ["number": number, "name": name, "type": type, "size": 100 + number, "modified": 5, "converts": converts]
        }
        /// What the page wrote for the app.
        private func write(_ content: Data, _ name: String) -> String {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try! content.write(to: folder.appendingPathComponent(name))
            return folder.appendingPathComponent(name).path
        }

        @Test func theUserPicksOne() async throws {
            let page = FakePage(), album = Album()
            let screen = Screen { PhotosPicker("pick", selection: Bindable(album).one, matching: .images) }
            screen.send("onTap", to: "pick")
            let asked = page.asked("photos.choose")[0].values
            #expect(asked["images"] as? Bool == true && asked["videos"] as? Bool == false && asked["multiple"] as? Bool == false && asked["isCompatible"] as? Bool == false)
            #expect(album.one == nil)
            page.end("photos.choose", [photo(4)])
            screen.session.update()
            let item = try #require(album.one)
            #expect(item.supportedContentTypes == [.png] && item.itemIdentifier == nil)
            // Neither a text nor a movie can be made of it, and nothing is loaded for that.
            #expect(try await item.loadTransferable(type: Note.self) == nil && page.asked("photos.load").isEmpty)
            let path = write(onePixel, "a.png")
            async let data = item.loadTransferable(type: Data.self)
            await soon { !page.asked("photos.load").isEmpty }
            #expect(page.asked("photos.load")[0].values["number"] as? Int == 4 && page.asked("photos.load")[0].values["type"] == nil)
            page.end("photos.load", ["path": path])
            let loaded = try await data
            #expect(loaded == onePixel)
            // It does not stay beside what was made of it.
            #expect(!FileManager.default.fileExists(atPath: path))
            async let image = item.loadTransferable(type: Image.self)
            await soon { page.asked("photos.load").count == 2 }
            page.end("photos.load", ["path": write(onePixel, "a.png")])
            let picture = try await image
            #expect(picture != nil)
            let refused = Task { try await item.loadTransferable(type: Data.self) }
            await soon { page.asked("photos.load").count == 3 }
            page.fail("photos.load", "NotFoundError")
            await #expect(throws: HostFailure.self) { try await refused.value }
        }

        @Test func aMovieComesAsAFile() async throws {
            let page = FakePage(), album = Album()
            let screen = Screen { PhotosPicker("pick", selection: Bindable(album).one, matching: .any(of: [.videos, .livePhotos]), photoLibrary: .shared()) }
            screen.send("onTap", to: "pick")
            page.end("photos.choose", [photo(1, "trip.mov", "video/quicktime")])
            screen.session.update()
            let item = try #require(album.one)
            #expect(item.supportedContentTypes == [.quickTimeMovie] && item.itemIdentifier?.isEmpty == false)
            #expect(item == PhotosPickerItem(itemIdentifier: item.itemIdentifier!))
            let path = write(Data(count: 12), "trip.mov")
            let result: Result<Movie?, any Error> = await withCheckedContinuation { done in
                let progress = item.loadTransferable(type: Movie.self) { done.resume(returning: $0) }
                Task {
                    await soon { !page.asked("photos.load").isEmpty }
                    page.tell("photos.load", ["done": 0.5])
                    #expect(progress.fractionCompleted > 0.4 && progress.fractionCompleted < 0.6)
                    page.end("photos.load", ["path": path])
                }
            }
            let movie = try result.get()
            #expect(movie?.size == 12 && movie?.name == "trip.mov")
        }

        @Test func aPickerStandsInTheView() {
            for style in [PhotosPickerStyle.inline, .compact] {
                let page = FakePage(), album = Album()
                let screen = Screen { PhotosPicker("pick", selection: Bindable(album).many, maxSelectionCount: 2, matching: .images).photosPickerStyle(style).frame(height: style == .compact ? 200 : nil).environment(\.locale, Locale(identifier: "en")) }
                #expect(page.asked("photos.choose").isEmpty && !screen.texts.contains("pick"))
                screen.send("onTap", to: "Choose…")
                page.end("photos.choose", [photo(1, "a.png"), photo(2, "b.png"), photo(3, "c.png")])
                screen.session.update()
                // As many as may be are selected, and the app has them once the user says so.
                #expect(screen.all.filter { $0.attributes["accessibilityLabel"] as? String == "c.png" }.count == 1 && album.many.isEmpty)
                screen.send("onTap", to: "Add")
                #expect(album.many.count == 2)
                screen.send("onTap", toNamed: "a.png")
                screen.send("onTap", toNamed: "c.png")
                #expect(album.many.count == 2)
                screen.session.update()
                // It is still there, and changing one's mind goes back to what the app has.
                screen.send("onTap", to: "Add")
                #expect(album.many.count == 2 && page.asked("photos.choose").count == 1)
            }
        }
        @Test func aPickerWithoutItsBarTellsEachTouch() {
            let page = FakePage(), album = Album()
            let screen = Screen {
                PhotosPicker("pick", selection: Bindable(album).many, selectionBehavior: .continuous).photosPickerStyle(.inline).photosPickerDisabledCapabilities([.selectionActions, .search]).photosPickerAccessoryVisibility(.hidden)
                    .environment(\.locale, Locale(identifier: "en"))
            }
            screen.send("onTap", to: "Choose…")
            page.end("photos.choose", [photo(1, "a.png"), photo(2, "b.png")])
            screen.session.update()
            #expect(album.many.count == 2 && !screen.texts.contains("Add") && !screen.texts.contains("Photos"))
            screen.send("onTap", toNamed: "a.png")
            #expect(album.many.count == 1)
        }
        @Test func aFilterSaysWhatTheBrowserOffers() {
            func offered(_ filter: PHPickerFilter?) -> [Bool]? {
                let page = FakePage(), album = Album()
                let screen = Screen { Text(verbatim: "page").photosPicker(isPresented: Bindable(album).isPresented, selection: Bindable(album).many, matching: filter) }
                album.isPresented = true
                screen.session.update()
                return page.asked("photos.choose").first.map { [$0.values["images"] as! Bool, $0.values["videos"] as! Bool, $0.values["multiple"] as! Bool] }
            }
            #expect(offered(nil) == [true, true, true] && offered(.images) == [true, false, true] && offered(.not(.images)) == [false, true, true])
            #expect(offered(.all(of: [.images, .not(.livePhotos)])) == [true, false, true])
            // Which of the pictures are screenshots is for the user to see: neither they nor the others are kept back.
            #expect(offered(.screenshots) == [true, false, true] && offered(.all(of: [.images, .not(.screenshots)])) == [true, false, true])
            #expect(offered(.not(.images)) == offered(.all(of: [.videos, .not(.screenshots)])) && offered(.all(of: [.screenshots, .not(.images)])) == nil)
            // No photo that moves is given to a page.
            #expect(offered(.livePhotos) == nil && offered(.all(of: [.images, .videos])) == nil)
        }

        @Test func whoChangesTheirMindLeavesTheSelection() {
            let page = FakePage(), album = Album()
            let screen = Screen { Text(verbatim: "page").photosPicker(isPresented: Bindable(album).isPresented, selection: Bindable(album).many, maxSelectionCount: 3) }
            album.isPresented = true
            screen.session.update()
            page.end("photos.choose", [photo(1), photo(2)])
            screen.session.update()
            #expect(album.many.count == 2 && !album.isPresented)
            album.isPresented = true
            screen.session.update()
            page.end("photos.choose", [])
            screen.session.update()
            #expect(album.many.count == 2 && !album.isPresented && page.asked("photos.choose").count == 2)
        }

        @Test func moreThanThereMayBeAreSelectedFrom() {
            let page = FakePage(), album = Album()
            let screen = Screen(CGSize(width: 400, height: 800)) {
                Text(verbatim: "page").photosPicker(isPresented: Bindable(album).isPresented, selection: Bindable(album).many, maxSelectionCount: 2, selectionBehavior: .ordered, matching: .images)
            }
            album.isPresented = true
            screen.session.update()
            page.end("photos.choose", [photo(1, "a.png"), photo(2, "b.png"), photo(3, "c.png")])
            screen.session.update()
            #expect(album.many.isEmpty && screen.texts.contains("已选 0 项，最多 2 项"))
            for name in ["c.png", "a.png", "b.png"] { screen.send("onTap", toNamed: name) }
            // The third is one too many.
            #expect(screen.texts.contains("已选 2 项，最多 2 项") && screen.texts.contains("1") && screen.texts.contains("2") && !screen.texts.contains("3"))
            screen.send("onTap", to: "添加")
            #expect(album.many.map(\.supportedContentTypes) == [[.png], [.png]] && !album.isPresented)
            #expect(Set(page.asked("photos.release").compactMap { $0.values["number"] as? Int }).isSubset(of: [2]))
        }

        @Test func aBrowserThatWantsATouchHasAButton() {
            let page = FakePage(), album = Album()
            let screen = Screen(CGSize(width: 400, height: 800)) { Text(verbatim: "page").photosPicker(isPresented: Bindable(album).isPresented, selection: Bindable(album).one) }
            album.isPresented = true
            screen.session.update()
            page.fail("photos.choose", "NotAllowedError")
            screen.send("onTap", to: "选取…")
            #expect(page.asked("photos.choose").count == 2)
            page.end("photos.choose", [photo(6)])
            screen.session.update()
            #expect(album.one != nil && !album.isPresented && !screen.texts.contains("选取…"))
        }

        @Test func aControllerGivesProviders() async throws {
            final class Listener: PHPickerViewControllerDelegate {
                var results: [[PHPickerResult]] = []
                func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
                    self.results.append(results)
                    picker.dismiss(animated: true)
                }
            }
            struct Picker: UIViewControllerRepresentable {
                let listener: Listener
                func makeUIViewController(context: Context) -> PHPickerViewController {
                    var configuration = PHPickerConfiguration(photoLibrary: .shared())
                    (configuration.selectionLimit, configuration.filter, configuration.preferredAssetRepresentationMode) = (0, .images, .compatible)
                    let picker = PHPickerViewController(configuration: configuration)
                    picker.delegate = listener
                    return picker
                }
                func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}
            }
            let page = FakePage(), album = Album(), listener = Listener()
            let screen = Screen(CGSize(width: 400, height: 800)) { Text(verbatim: "page").sheet(isPresented: Bindable(album).isPresented) { Picker(listener: listener) } }
            album.isPresented = true
            screen.session.update()
            #expect(page.asked("photos.choose")[0].values["multiple"] as? Bool == true && page.asked("photos.choose")[0].values["isCompatible"] as? Bool == true)
            page.end("photos.choose", [photo(1, "a.heic", "image/heic", converts: true), photo(2)])
            screen.session.update()
            #expect(!album.isPresented && listener.results.count == 1)
            let result = listener.results[0][0]
            #expect(result.itemProvider.registeredTypeIdentifiers == ["public.jpeg", "public.heic"] && result.assetIdentifier != nil && result.itemProvider.canLoadObject(ofClass: UIImage.self))
            let path = write(onePixel, "a.jpeg")
            let image: UIImage? = await withCheckedContinuation { done in
                result.itemProvider.loadObject(ofClass: UIImage.self) { image, _ in done.resume(returning: image as? UIImage) }
                Task {
                    await soon { !page.asked("photos.load").isEmpty }
                    #expect(page.asked("photos.load")[0].values["type"] as? String == "image/jpeg")
                    page.end("photos.load", ["path": path])
                }
            }
            #expect(image?.size == CGSize(width: 1, height: 1) && !FileManager.default.fileExists(atPath: path))
        }

        @Test func nobodyMayLookIntoTheLibrary() async {
            #expect(PHPhotoLibrary.authorizationStatus(for: .readWrite) == .restricted)
            #expect(await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .restricted)
        }
    }
}
