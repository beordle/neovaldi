import Foundation
import HostServices
@testable import SwiftUI
import Testing
@testable import UIKit

/// The page as a test needs it: it keeps what it is asked, answers at once what a page does, and the rest when the test says so.
@MainActor final class FakePage: HostServiceProvider {
    struct Call {
        let number: Int32, function: String, values: [String: Any], content: Data
    }
    private(set) var calls: [Call] = [], cancelled: Set<Int32> = []
    /// What is known at once.
    var known: [String: () -> Any] = [:]
    /// The picture that comes with what is known at once.
    var pictures: [String: CGImage] = [:]
    /// What fails at once, and how.
    var refused: [String: String] = [:]
    var files: [String: ([String: Any], Data) -> Data] = [:]

    init() {
        // The one before may still hold pictures, and says to the page that it lets go of them.
        let last = HostServices.provider
        HostServices.provider = self
        withExtendedLifetime(last) {}
    }
    func call(_ call: Int32, _ function: String, _ values: Data, _ content: Data) {
        let values = try! JSONSerialization.jsonObject(with: values) as! [String: Any]
        calls.append(Call(number: call, function: function, values: values, content: content))
        if let name = refused[function] { return HostServices.answer(call, .failed(HostFailure(name: name, message: "The page says no"))) }
        if let known = known[function] { HostServices.answer(call, .ended(HostAnswer(values: json(known()), picture: pictures[function]))) }
        if let file = files[function] { HostServices.answer(call, .ended(HostAnswer(content: file(values, content)))) }
    }
    func cancel(_ call: Int32) { cancelled.insert(call) }
    private func json(_ values: Any) -> Data { try! JSONSerialization.data(withJSONObject: values, options: .fragmentsAllowed) }

    func asked(_ function: String) -> [Call] { calls.filter { $0.function == function } }
    private func last(_ function: String) -> Int32 { asked(function).last!.number }
    /// To the last call of a function, or to one of them.
    func tell(_ function: String, _ values: Any = [:] as [String: Any], picture: CGImage? = nil, to call: Int32? = nil) { HostServices.answer(call ?? last(function), .came(HostAnswer(values: json(values), picture: picture))) }
    func end(_ function: String, _ values: Any = [:] as [String: Any], content: Data = Data(), picture: CGImage? = nil) {
        HostServices.answer(last(function), .ended(HostAnswer(values: json(values), content: content, picture: picture)))
    }
    func fail(_ function: String, _ name: String) { HostServices.answer(last(function), .failed(HostFailure(name: name, message: "The page says no"))) }
}
/// Lets what was handed to other tasks happen.
@MainActor func soon(_ isThere: () -> Bool) async {
    for _ in 0..<400 where !isThere() { try? await Task.sleep(for: .milliseconds(5)) }
}

/// The page belongs to the whole program, so these do not run beside each other.
@MainActor @Suite(.serialized) struct SystemModules {}

/// The smallest file of its kind: one white pixel.
let onePixel = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGP4DwQACfsD/fteaysAAAAASUVORK5CYII=")!

extension SystemModules {
    @MainActor @Suite struct ServiceTests {
        @Test func aCallLastsAsLongAsItIsHeld() {
            let page = FakePage()
            var heard: [String] = []
            var call: HostCall? = HostServices.call("a.many", ["x": 1]) { event in
                switch event { case .came(let answer): heard.append(try! answer.read()); case .ended: heard.append("end"); case .failed(let failure): heard.append(failure.name) }
            }
            #expect(page.asked("a.many")[0].values["x"] as? Int == 1 && call != nil)
            page.tell("a.many", "one")
            page.tell("a.many", "two")
            #expect(heard == ["one", "two"])
            call = nil
            #expect(page.cancelled == [page.calls[0].number])
            page.tell("a.many", "three")
            #expect(heard == ["one", "two"])
        }
        @Test func whatIsThereAtOnceIsKnownAtOnce() {
            let page = FakePage()
            page.known["a.now"] = { 5 }
            #expect(try! HostServices.now("a.now")?.read(Int.self) == 5)
            // Nobody waits for what is not.
            #expect(HostServices.now("a.later") == nil && page.cancelled.count == 1)
            HostServices.provider = nil
            #expect(HostServices.now("a.now") == nil)
        }
        @Test func aTaskThatIsCancelledStopsItsCall() async {
            let page = FakePage()
            let task = Task { try await HostServices.ask("a.later") }
            await soon { !page.calls.isEmpty }
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
            await soon { !page.cancelled.isEmpty }
            #expect(page.cancelled == [page.calls[0].number])
        }
        @Test func aPictureOfThePageIsGivenBack() {
            let page = FakePage()
            var picture: CGImage? = CGImage(_heldByHost: 9, width: 4, height: 3)
            #expect(picture?.width == 4 && page.calls.isEmpty)
            picture = nil
            #expect(page.asked("pictures.release").map { $0.values["number"] as? Int } == [9] && page.calls[0].number == 0)
        }
    }

    @MainActor @Suite struct PictureFileTests {
        private func page() -> FakePage {
            let page = FakePage()
            page.files["pictures.encode"] = { values, _ in Data((values["type"] as! String).utf8) }
            return page
        }
        @Test func aPNGIsAlreadyOne() {
            let page = page(), image = UIImage(data: onePixel)!
            #expect(image.pngData() == onePixel && page.calls.isEmpty)
        }
        @Test func theHostWritesThePixelsOfAFile() {
            let page = page(), image = UIImage(data: onePixel)!
            #expect(image.jpegData(compressionQuality: 7) == Data("image/jpeg".utf8))
            let call = page.asked("pictures.encode")[0], pixels = call.values["pixels"] as! [String: Any]
            #expect(call.values["quality"] as? Double == 1 && pixels["width"] as? Int == 1 && pixels["height"] as? Int == 1 && pixels["turn"] as? Int == 1 && pixels["isWide"] as? Bool == false)
            #expect(Array(call.content) == [255, 255, 255, 255])
        }
        @Test func aHeldOneIsNamedAndADrawingIsSent() {
            let page = page()
            #expect(UIImage(cgImage: CGImage(_heldByHost: 3, width: 1, height: 1)).pngData() == Data("image/png".utf8))
            #expect(page.asked("pictures.encode")[0].values["held"] as? Int == 3)
        }
        @Test func whatCannotBeDecodedHasNone() {
            _ = page()
            let webP = Data("RIFF".utf8) + [22, 0, 0, 0] + Data("WEBPVP8X".utf8) + [10, 0, 0, 0, 0, 0, 0, 0, 6, 0, 0, 8, 0, 0]
            #expect(UIImage(data: webP)?.jpegData(compressionQuality: 1) == nil && UIImage().pngData() == nil && UIImage(systemName: "star")?.pngData() == nil)
            // Without a host there is none either.
            HostServices.provider = nil
            #expect(UIImage(data: onePixel)!.jpegData(compressionQuality: 1) == nil)
        }
        @Test func aProfileSaysWhichColorsTheyAre() {
            func jpeg(_ profile: String) -> Data { Data([0xFF, 0xD8, 0xFF, 0xE2, 0, UInt8(profile.utf8.count + 2)] + Array(profile.utf8) + [0xFF, 0xDA]) }
            #expect(PicturePixels.isWide(jpeg("ICC_PROFILE Display P3")) && !PicturePixels.isWide(jpeg("ICC_PROFILE sRGB")) && !PicturePixels.isWide(onePixel))
            let ofPNG = onePixel.prefix(33) + [0, 0, 0, 4, 0x63, 0x49, 0x43, 0x50, 12, 13, 0, 1, 0, 0, 0, 0] + onePixel.dropFirst(33)
            #expect(PicturePixels.isWide(ofPNG))
        }
    }
}
