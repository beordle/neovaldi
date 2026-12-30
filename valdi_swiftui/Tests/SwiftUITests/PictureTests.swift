import Foundation
@testable import SwiftUI
import Testing
@testable import UIKit

/// Keeps the pictures that it is told to show.
@MainActor private final class PictureRenderer: _MeshRenderer {
    var shown: [UInt32: CGImage] = [:], fits: [UInt32: CGImage._Fit] = [:], times = 0
    func setProgram(_ id: UInt32, _ source: String) {}
    func setMesh(_ id: UInt32, corners: UnsafeRawBufferPointer, indices: UnsafeRawBufferPointer) {}
    func setPicture(_ id: UInt32, _ image: CGImage) {}
    func draw(_ id: UInt32, _ size: CGSize, background: SIMD4<Float>, _ draws: [_MeshDraw], uniforms: [UInt8]) {}
    func show(_ id: UInt32, _ image: CGImage, _ fit: CGImage._Fit?) { fits[id] = fit; shown[id] = image; times += 1 }
    func drop(_ id: UInt32) { shown[id] = nil }
}

/// The renderer belongs to the whole program, so these do not run beside each other.
@MainActor @Suite(.serialized) struct PictureTests {
    /// The beginning of files, as far as the size goes.
    private static func jpeg(_ width: UInt8, _ height: UInt8, before: [UInt8] = [0xFF, 0xE0, 0, 4, 1, 2]) -> Data {
        Data([0xFF, 0xD8] + before + [0xFF, 0xC2, 0, 11, 8, 0, height, 0, width, 1, 1, 0x11, 0])
    }
    private static func png(_ width: UInt8, _ height: UInt8) -> Data {
        Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, width, 0, 0, 0, height, 8, 6, 0, 0, 0])
    }

    @Test func aFileTellsTheSizeOfItsPicture() {
        func size(_ data: Data) -> CGSize? { UIImage(data: data)?.size }
        #expect(size(Self.jpeg(160, 90)) == CGSize(width: 160, height: 90))
        #expect(size(Self.png(7, 200)) == CGSize(width: 7, height: 200))
        // Fill bytes, and a table that is not the frame.
        #expect(size(Self.jpeg(3, 4, before: [0xFF, 0xFF, 0xC4, 0, 5, 1, 2, 3])) == CGSize(width: 3, height: 4))
        // As a part of other data, which does not start at 0.
        #expect(size((Data([1, 2, 3]) + Self.jpeg(5, 6)).dropFirst(3)) == CGSize(width: 5, height: 6))
        #expect(size(Self.jpeg(0, 9)) == nil && size(Data()) == nil && size(Data("GIF87, or anything else that is long".utf8)) == nil)
        #expect(size(Data("GIF89a".utf8) + [5, 1, 3, 0, 0, 0, 0, 0, 0, 0]) == CGSize(width: 261, height: 3))
        #expect(size(Data("RIFF".utf8) + [22, 0, 0, 0] + Data("WEBPVP8X".utf8) + [10, 0, 0, 0, 0, 0, 0, 0, 6, 0, 0, 8, 0, 0]) == CGSize(width: 7, height: 9))
        // Lying on its side, as the camera of a phone writes it.
        let turned = [0xFF, 0xE1, 0, 34] + Array("Exif".utf8) + [0, 0] + Array("MM".utf8) + [0, 42, 0, 0, 0, 8, 0, 1, 1, 0x12, 0, 3, 0, 0, 0, 1, 0, 6, 0, 0, 0, 0, 0, 0]
        #expect(size(Self.jpeg(160, 90, before: turned)) == CGSize(width: 90, height: 160))
        for file in [Self.jpeg(160, 90), Self.png(7, 200)] {
            for end in 0..<file.count { _ = size(file.prefix(end)) }
        }
        #expect(size(Self.jpeg(160, 90).prefix(16)) == nil)
        // A segment without a length that leads on, or one that leads out of the file.
        #expect(size(Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])) == nil)
        #expect(size(Data([0xFF, 0xD8, 0xFF, 0xE0, 0xFF, 0xFF, 0, 0, 0, 0, 0, 0, 0, 0])) == nil)
    }

    @Test func aPictureIsAsLargeAsItsPixelsOrTakesTheRoom() {
        let image = CGImage(_file: Self.jpeg(160, 80))!
        func box(_ view: some View) -> CGRect? { Screen { view }.all.first { $0.name == "ExternalTextureView" }?.place }
        // The screen is 200 by 400.
        #expect(box(Image(decorative: image, scale: 1)) == CGRect(x: 20, y: 160, width: 160, height: 80))
        #expect(box(Image(decorative: image, scale: 2)) == CGRect(x: 60, y: 180, width: 80, height: 40))
        #expect(box(Image(decorative: image, scale: 1).resizable()) == CGRect(x: 0, y: 0, width: 200, height: 400))
        #expect(box(Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit)) == CGRect(x: 0, y: 150, width: 200, height: 100))
        #expect(box(Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill)) == CGRect(x: -300, y: 0, width: 800, height: 400))
    }

    /// The boxes that show a picture, with what else they have.
    private func pictures(_ view: some View) -> [RecordingBackend.Node] { Screen { view }.all.filter { $0.name == "ExternalTextureView" } }
    private static func image(_ width: UInt8, _ height: UInt8, scale: CGFloat = 1) -> UIImage { UIImage(data: png(width, height), scale: scale)! }

    @Test func aPictureOfUIKitHasItsScale() {
        #expect(UIImage(data: Self.png(40, 20), scale: 2)?.size == CGSize(width: 20, height: 10))
        #expect(pictures(Image(uiImage: Self.image(40, 20, scale: 2))).first?.place.size == CGSize(width: 20, height: 10))
        #expect(pictures(Image(uiImage: UIImage())).isEmpty)
        #expect(UIImage(systemName: "star")!.isSymbolImage && UIImage(systemName: "no.such.symbol") == nil)
        #expect(!Screen { Image(uiImage: UIImage(systemName: "star")!) }.all.contains { $0.name == "ExternalTextureView" })
    }

    @Test func aTurnedPictureTakesTheRoomOfWhatIsSeen() {
        let image = CGImage(_file: Self.png(40, 20))!
        let right = pictures(Image(decorative: image, scale: 1, orientation: .right).border(.red)).first!
        // The box has the shape of the file and is turned about its middle.
        #expect(right.place == CGRect(x: 80, y: 190, width: 40, height: 20) && right.number("rotation") == .pi / 2)
        #expect(Screen { Image(decorative: image, scale: 1, orientation: .right).accessibilityIdentifier("it").accessibilityElement() }.all.contains { $0.place.size == CGSize(width: 20, height: 40) })
        let mirrored = pictures(Image(decorative: image, scale: 1, orientation: .upMirrored)).first!
        #expect(mirrored.number("scaleX") == -1 && mirrored.attributes["rotation"] == nil)
    }

    @Test func capsKeepTheirSizeAndTilesRepeat() {
        let picture = Image(uiImage: Self.image(30, 30))
        let caps = EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        let whole = pictures(picture.resizable().frame(width: 100, height: 60))
        #expect(whole.map(\.place.size) == [CGSize(width: 100, height: 60)])
        // Nine parts, of which the corners are as they are in the file.
        let parted = Screen { picture.resizable(capInsets: caps).frame(width: 100, height: 60) }.all
        let sizes = parted.map(\.place.size)
        #expect(sizes.filter { $0 == CGSize(width: 10, height: 10) }.count >= 4)
        #expect(sizes.contains(CGSize(width: 80, height: 40)))
        let tiled = Screen { picture.resizable(resizingMode: .tile).frame(width: 90, height: 60) }.all
        #expect(tiled.count > 1)
    }

    @Test func aTurnedPictureIsTurnedInEachOfItsParts() {
        let image = Image(decorative: CGImage(_file: Self.png(40, 20))!, scale: 1, orientation: .right)
        func turned(_ view: some View) -> [RecordingBackend.Node] {
            let all = pictures(view)
            #expect(!all.isEmpty && all.allSatisfy { $0.number("rotation") == .pi / 2 })
            return all
        }
        let parted = turned(image.resizable(capInsets: EdgeInsets(top: 5, leading: 5, bottom: 5, trailing: 5)).frame(width: 60, height: 120))
        #expect(parted.count == 9)
        // A corner is as it is in the file, which lies on its side: the whole of it, of which the box around shows a part.
        #expect(parted.contains { $0.frame.size == CGSize(width: 40, height: 20) && $0.frame.midX == 10 && $0.frame.midY == 20 })
        let tiled = turned(image.resizable(resizingMode: .tile).frame(width: 60, height: 120))
        #expect(tiled.count == 9 && tiled.allSatisfy { $0.frame.size == CGSize(width: 40, height: 20) })
        #expect(turned(Rectangle().fill(ImagePaint(image: image)).frame(width: 40, height: 40)).count == 2)
        #expect(pictures(Image(decorative: CGImage(_file: Self.png(40, 20))!, scale: 1, orientation: .upMirrored).resizable(resizingMode: .tile).frame(width: 80, height: 20)).allSatisfy { $0.number("scaleX") == -1 })
    }

    @Test func aTemplateIsInTheColorOfTheForeground() {
        func described(_ view: some View) -> [String] { Screen { view }.all.map { "\($0.name) \($0.attributes.sorted { $0.key < $1.key }.filter { $0.key != "externalTextureId" })" } }
        let picture = Image(uiImage: Self.image(30, 30))
        let plain = described(picture.foregroundStyle(.red))
        #expect(plain == described(picture.foregroundStyle(.blue)))
        let red = described(picture.renderingMode(.template).foregroundStyle(.red)), blue = described(picture.renderingMode(.template).foregroundStyle(.blue))
        #expect(red != plain && red != blue)
        #expect(described(Image(uiImage: Self.image(30, 30).withRenderingMode(.alwaysTemplate)).foregroundStyle(.red)) == red)
        // What the view says comes before what the picture says.
        #expect(described(Image(uiImage: Self.image(30, 30).withRenderingMode(.alwaysTemplate)).renderingMode(.original).foregroundStyle(.red)) == plain)
    }

    @Test func theRendererHearsHowLargeAndHowSmoothAPictureIsShown() {
        let renderer = PictureRenderer()
        UIDisplay._renderer = renderer
        defer { UIDisplay._renderer = nil }
        func fit(_ interpolation: Image.Interpolation) -> (isShown: Bool, fit: CGImage._Fit?) {
            let screen = Screen { Image(uiImage: Self.image(200, 100)).resizable().interpolation(interpolation).frame(width: 50, height: 25) }
            let id = UInt32(screen.all.first { $0.name == "ExternalTextureView" }!.number("externalTextureId"))
            UIDisplay._frame(at: 0)
            return (renderer.shown[id] != nil, renderer.fits[id])
        }
        // Made as small as it is shown, which takes no more memory than that, unless its own pixels are asked for.
        let high = fit(.high).fit
        #expect(high.map { [CGFloat($0.width), CGFloat($0.height)] } == [50 * UIScreen.main.scale, 25 * UIScreen.main.scale] && high?.smoothing == .high)
        #expect(fit(.none).isShown && fit(.none).fit?.smoothing != .high)
        #expect(fit(.none).fit.map { $0.smoothing == .some(.none) } ?? true)
    }

    @Observable final class Zoom { var scale: CGFloat = 1; var other = 0 }
    private struct Zoomed: View {
        let zoom: Zoom
        let picture = PictureTests.image(200, 200)
        var body: some View { Image(uiImage: picture).resizable().frame(width: 25, height: 25).scaleEffect(zoom.scale).padding(CGFloat(zoom.other)) }
    }
    @Test func aPictureHasThePixelsForWhatIsDoneToIt() {
        let renderer = PictureRenderer()
        UIDisplay._renderer = renderer
        defer { UIDisplay._renderer = nil }
        let zoom = Zoom(), screen = Screen { Zoomed(zoom: zoom) }
        func width() -> CGFloat {
            UIDisplay._frame(at: 0)
            let id = UInt32(screen.backend.root!.all.first { $0.name == "ExternalTextureView" }!.number("externalTextureId"))
            return CGFloat(renderer.fits[id]?.width ?? 200) / UIScreen.main.scale
        }
        #expect(width() == 25)
        zoom.scale = 4
        screen.session.update()
        #expect(width() == 100)
        // While it gets smaller it is still seen large.
        withAnimation(.linear(duration: 1)) { zoom.scale = 1 }
        screen.session.update()
        #expect(width() == 100)
        screen.pass(2)
        zoom.other = 1
        screen.session.update()
        #expect(width() == 25)
        // Smaller than laid out, it stays as it is laid out: a transition begins with nothing.
        zoom.scale = 0
        screen.session.update()
        #expect(width() == 25)
    }

    @Test func aDrawingIsMadeNoLargerThanThereIsRoomFor() {
        let drawing = CGImage(_path: "a.svg", width: 24, height: 12, isVector: true)
        let small = drawing._fit(CGSize(width: 48, height: 24), .medium)!, large = drawing._fit(CGSize(width: 240_000, height: 120_000), .medium)!
        #expect(small.width == 48 && large.width > 5000 && large.width * large.height < 17 << 20)
    }

    @Observable final class Camera { var picture: CGImage?; var symbol: String?; var isOn = true }
    private struct CameraView: View {
        let camera: Camera
        var body: some View {
            if camera.isOn { (camera.symbol.map { Image(systemName: $0) } ?? Image(decorative: camera.picture!, scale: 1)).resizable() }
        }
    }
    @Test func theNextPictureTakesThePlaceOfTheLast() {
        let renderer = PictureRenderer(), camera = Camera(), first = CGImage(_file: Self.jpeg(16, 9))!, second = CGImage(_file: Self.png(16, 9))!
        UIDisplay._renderer = renderer
        defer { UIDisplay._renderer = nil }
        camera.picture = first
        let screen = Screen { CameraView(camera: camera) }
        func update() { screen.session.update(); UIDisplay._frame(at: 0) }
        var number: UInt32? { screen.all.first { $0.name == "ExternalTextureView" }.map { UInt32($0.attributes["externalTextureId"] as! Double) } }
        update()
        let id = number!
        #expect(renderer.shown[id] === first)
        let batches = screen.backend.batches
        camera.picture = second
        update()
        // The renderer has another picture, and the engine is told of nothing.
        #expect(number == id && renderer.shown[id] === second && screen.backend.batches == batches)
        let times = renderer.times
        update()
        #expect(renderer.times == times)
        renderer.shown = [:]
        UIDisplay._rendererWasReset()
        update()
        #expect(renderer.shown[id] === second)

        camera.symbol = "star"
        update()
        UIDisplay._frame(at: 0)
        #expect(number == nil && renderer.shown[id] == nil)
        camera.symbol = nil
        update()
        let again = number!
        #expect(renderer.shown[again] === second)
        camera.isOn = false
        update()
        UIDisplay._frame(at: 0)
        #expect(number == nil && renderer.shown[again] == nil)
    }

    @Test func aHeldPictureIsGivenBackOnce() {
        final class Log: @unchecked Sendable { var released: [UInt32] = [] }
        let log = Log()
        var image: CGImage? = CGImage(_held: _HeldPicture(7) { log.released.append($0) }, width: 2, height: 3)
        var other: UIImage? = UIImage(cgImage: image!)
        if case .held(7) = image!._source {} else { Issue.record("Not the picture") }
        image = nil
        #expect(log.released.isEmpty && other!.size == CGSize(width: 2, height: 3))
        other = nil
        #expect(log.released == [7])
    }
}
