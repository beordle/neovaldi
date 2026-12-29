import Foundation
@testable import SwiftUI
import Testing
@testable import UIKit

/// Keeps the pictures that it is told to show.
@MainActor private final class PictureRenderer: _MeshRenderer {
    var shown: [UInt32: CGImage] = [:], times = 0
    func setProgram(_ id: UInt32, _ source: String) {}
    func setMesh(_ id: UInt32, corners: UnsafeRawBufferPointer, indices: UnsafeRawBufferPointer) {}
    func setPicture(_ id: UInt32, _ image: CGImage) {}
    func draw(_ id: UInt32, _ size: CGSize, background: SIMD4<Float>, _ draws: [_MeshDraw], uniforms: [UInt8]) {}
    func show(_ id: UInt32, _ image: CGImage) { shown[id] = image; times += 1 }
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
        #expect(size(Self.jpeg(0, 9)) == nil && size(Data()) == nil && size(Data("GIF89a, or anything else that is long".utf8)) == nil)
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
