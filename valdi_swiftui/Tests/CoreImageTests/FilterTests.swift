import CoreImage.CIFilterBuiltins
import Foundation
import HostServices
import Testing
import UIKit
@testable import CoreImage

/// The bytes of a picture, the topmost row first.
private func bytes(_ image: CIImage, _ rect: CGRect? = nil) -> [UInt8] {
    let rect = rect ?? image.extent, count = Int(rect.width * rect.height) * 4
    var bytes = [UInt8](repeating: 9, count: count)
    CIContext().render(image, toBitmap: &bytes, rowBytes: Int(rect.width) * 4, bounds: rect, format: .RGBA8, colorSpace: nil)
    return bytes
}
private func picture(_ width: Int, _ height: Int, _ color: (Int, Int) -> [UInt8]) -> CIImage {
    CIImage(bitmapData: Data((0..<height).flatMap { y in (0..<width).flatMap { x in color(x, y) } }), bytesPerRow: width * 4, size: CGSize(width: width, height: height), format: .RGBA8, colorSpace: nil)
}
private func near(_ a: [UInt8], _ b: [UInt8], _ most: Int = 1) -> Bool { a.count == b.count && zip(a, b).allSatisfy { abs(Int($0) - Int($1)) <= most } }

struct FilterTests {
    private let few = picture(4, 2) { x, y in [UInt8(x * 60), UInt8(y * 200), 77, x == 3 ? 0 : 255] }

    @Test func pixelsComeBackAsTheyWere() {
        var all: [UInt8] = []
        for y in 0..<2 { for x in 0..<4 { all += x == 3 ? [0, 0, 0, 0] : [UInt8(x * 60), UInt8(y * 200), 77, 255] } }
        #expect(bytes(few) == all)
        #expect(Array(bytes(few, CGRect(x: 0, y: 0, width: 1, height: 1))) == [0, 200, 77, 255], "The origin is at the bottom")
        #expect(bytes(few, CGRect(x: -1, y: -1, width: 1, height: 1)) == [0, 0, 0, 0])
    }
    @Test func aFilterHasItsKeysAndItsUsualValues() throws {
        let sepia = CIFilter.sepiaTone()
        #expect(sepia.name == "CISepiaTone" && sepia.inputKeys == [kCIInputImageKey, kCIInputIntensityKey] && sepia.intensity == 1 && sepia.outputImage == nil)
        sepia.setValue(0.25, forKey: kCIInputIntensityKey)
        #expect(sepia.intensity == 0.25 && sepia.value(forKey: "inputIntensity") as? Double == 0.25)
        let plain: CIFilter = sepia
        #expect((plain.copy() as? CIFilter & CISepiaTone)?.intensity == 0.25)
        #expect(CIFilter(name: "CINothing") == nil)
        let blur = try #require(CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: 3]))
        #expect((blur.attributes["inputRadius"] as? [String: Any])?[kCIAttributeSliderMax] as? Double == 100 && (blur.value(forKey: kCIInputRadiusKey) as? Int) == 3)
        #expect(CIFilter.filterNames(inCategory: kCICategorySharpen) == ["CISharpenLuminance", "CIUnsharpMask"])
        #expect(CIFilter.localizedName(forFilterName: "CIQRCodeGenerator") == "QR Code Generator")
    }
    /// With nothing asked of it a filter changes nothing.
    @Test(arguments: [("CISepiaTone", ["inputIntensity": 0]), ("CIColorControls", [:]), ("CIExposureAdjust", [:]), ("CIGammaAdjust", [:]), ("CIHueAdjust", [:]), ("CIHueAdjust", ["inputAngle": 2 * Double.pi]), ("CIVibrance", [:]),
                      ("CIWhitePointAdjust", [:]), ("CIColorMatrix", [:]), ("CIColorClamp", [:]), ("CIColorPolynomial", [:]), ("CIVignette", [:]), ("CIGaussianBlur", ["inputRadius": 0]), ("CIPixellate", ["inputScale": 1]),
                      ("CIUnsharpMask", ["inputIntensity": 0]), ("CISharpenLuminance", ["inputSharpness": 0]), ("CILanczosScaleTransform", [:]), ("CIAffineTransform", [:]), ("CIDissolveTransition", ["inputTargetImage": CIImage.red]),
                      ("CISourceOverCompositing", ["inputBackgroundImage": CIImage.clear])] as [(String, [String: Any])]) func nothingIsDoneWithoutNeed(_ name: String, _ values: [String: Any]) {
        #expect(near(bytes(few.applyingFilter(name, parameters: values), few.extent), bytes(few)))
    }
    @Test func colorsChange() {
        let one = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(bytes(one.applyingFilter("CIColorInvert")) == [0, 255, 255, 255])
        #expect(near(bytes(one.applyingFilter("CIHueAdjust", parameters: ["inputAngle": 2 * Double.pi / 3])), [0, 255, 0, 255]))
        #expect(near(bytes(one.applyingFilter("CIColorControls", parameters: ["inputSaturation": 0])), [127, 127, 127, 255]), "As bright as red is: 21% of the light")
        #expect(bytes(CIImage.gray.applyingFilter("CIExposureAdjust", parameters: ["inputEV": 1]), one.extent) == [175, 175, 175, 255], "Twice the light")
        let mask = CIFilter.blendWithMask()
        (mask.inputImage, mask.backgroundImage, mask.maskImage) = (one, CIImage.blue, CIImage.white)
        #expect(bytes(mask.outputImage!, one.extent) == [255, 0, 0, 255])
        mask.maskImage = .black
        #expect(bytes(mask.outputImage!, one.extent) == [0, 0, 255, 255])
        let screen = CIFilter.screenBlendMode()
        (screen.inputImage, screen.backgroundImage) = (one, CIImage.green)
        #expect(bytes(screen.outputImage!, one.extent) == [255, 255, 0, 255])
    }
    @Test func aBlurSpreadsWhatThereIs() {
        let dot = picture(41, 41) { x, y in x == 20 && y == 20 ? [255, 255, 255, 255] : [0, 0, 0, 255] }
        for radius in [1.0, 2, 4, 6] {
            let blurred = dot.applyingGaussianBlur(sigma: radius), area = Area(dot.extent), tile = blurred.tile(area)
            #expect(blurred.extent == dot.extent.insetBy(dx: -3 * radius, dy: -3 * radius))
            let sum = tile.pixels.reduce(Float(0)) { $0 + $1.x }
            var spread: Float = 0
            for x in 0..<41 { for y in 0..<41 { spread += tile[x, y].x * Float((x - 20) * (x - 20)) } }
            #expect(abs(sum - 1) < 0.02 && abs(spread - Float(radius * radius)) < 0.1 * Float(radius * radius), "\(radius): \(sum), \(spread)")
            #expect(tile[17, 20] == tile[23, 20] && abs(tile[17, 20].x - tile[20, 23].x) < 1e-6)
        }
        #expect(near(bytes(CIImage.red.applyingFilter("CIBoxBlur").applyingFilter("CIDiscBlur").applyingFilter("CIMotionBlur"), CGRect(x: 0, y: 0, width: 2, height: 2)), [UInt8](repeating: 0, count: 4).enumerated().flatMap { _ in [255, 0, 0, 255] as [UInt8] }))
    }
    /// A large picture is made in pieces, which must not be seen.
    @Test(arguments: ["CIGaussianBlur", "CIPixellate", "CICrystallize", "CIPointillize", "CIEdges", "CIUnsharpMask", "CIMedianFilter", "CIMotionBlur", "CIVignette"]) func piecesFitTogether(_ name: String) {
        let image = picture(40, 40) { x, y in [UInt8(x * 6), UInt8(y * 6), UInt8((x * y) % 256), 255] }.applyingFilter(name), whole = image.tile(Area(0, 0, 40, 40))
        for part in [Area(0, 0, 40, 13), Area(0, 13, 40, 40), Area(7, 9, 22, 31)] {
            let tile = image.tile(part)
            #expect(tile.pixels.indices.allSatisfy { index in
                let difference = tile.pixels[index] - whole[part.left + index % part.width, part.bottom + index / part.width]
                return (difference * difference).sum() < 1e-6
            }, "\(part)")
        }
    }
    @Test func cellsHaveOneColor() {
        let image = picture(8, 8) { x, _ in x % 2 == 0 ? [0, 0, 0, 255] : [255, 255, 255, 255] }, cells = CIFilter.pixellate()
        (cells.inputImage, cells.center, cells.scale) = (image, .zero, 4)
        #expect(bytes(cells.outputImage!) == Array(repeating: [188, 188, 188, 255], count: 64).flatMap { $0 }, "Half of the light")
        let average = CIFilter.areaAverage()
        (average.inputImage, average.extent) = (image, image.extent)
        #expect(average.outputImage?.extent == CGRect(x: 0, y: 0, width: 1, height: 1) && bytes(average.outputImage!) == [188, 188, 188, 255])
    }
    @Test func picturesMove() {
        let moved = few.transformed(by: CGAffineTransform(translationX: 10, y: 5))
        #expect(moved.extent == CGRect(x: 10, y: 5, width: 4, height: 2) && bytes(moved) == bytes(few))
        let large = few.transformed(by: CGAffineTransform(scaleX: 3, y: 3))
        #expect(large.extent.size == CGSize(width: 12, height: 6))
        #expect(bytes(few.samplingNearest().transformed(by: CGAffineTransform(scaleX: 2, y: 2)), CGRect(x: 2, y: 2, width: 2, height: 2)) == Array(repeating: [60, 0, 77, 255], count: 4).flatMap { $0 })
        // A camera on its side: the top is where the right was.
        let turned = few.oriented(.right)
        #expect(turned.extent.size == CGSize(width: 2, height: 4))
        #expect(Array(bytes(turned).prefix(8)) == [0, 200, 77, 255, 0, 0, 77, 255])
        #expect(few.oriented(.right).oriented(.left).tile(Area(few.extent)).pixels == few.tile(Area(few.extent)).pixels)
        #expect(bytes(few.clampedToExtent(), CGRect(x: -9, y: 40, width: 1, height: 1)) == [0, 0, 77, 255])
        let scale = CIFilter.lanczosScaleTransform()
        (scale.inputImage, scale.scale) = (CIImage.red.cropped(to: CGRect(x: 0, y: 0, width: 20, height: 10)), 0.5)
        #expect(scale.outputImage?.extent.size == CGSize(width: 10, height: 5) && near(Array(bytes(scale.outputImage!).prefix(4)), [255, 0, 0, 255]))
    }

    // MARK: Codes

    private func rows(_ text: String, _ level: String = "M") -> [String] {
        let filter = CIFilter.qrCodeGenerator()
        (filter.message, filter.correctionLevel) = (Data(text.utf8), level)
        let image = filter.outputImage!, bytes = bytes(image), width = Int(image.extent.width)
        return (0..<width).map { row in String((0..<width).map { bytes[(row * width + $0) * 4] == 0 ? "#" : "." }) }
    }
    @Test func aQRCodeIsAsTheStandardHasIt() {
        // Read with another program's reader when this was written; the corners, the white around and the size follow from the standard.
        let code = rows("https://example.com/a?b=c")
        #expect(code.count == 27 && code[0] == String(repeating: ".", count: 27) && code[1].hasPrefix(".#######.") && code[7].hasSuffix(".#######."))
        #expect(code.dropFirst().dropLast().map { $0.dropFirst().dropLast() } == Self.link)
        #expect(rows("01234567").count == 23 && rows("HELLO WORLD", "Q").count == 23 && rows(String(repeating: "a", count: 2000), "L").count == 2 + 17 + 4 * 33)
        let tooMuch = CIFilter.qrCodeGenerator()
        tooMuch.message = Data(count: 3000)
        #expect(tooMuch.outputImage == nil)
    }
    private static let link: [Substring] = """
        #######..###.#..#.#######
        #.....#...#.#####.#.....#
        #.###.#.#.###.#...#.###.#
        #.###.#.#....###..#.###.#
        #.###.#.#..###..#.#.###.#
        #.....#.#.###.##..#.....#
        #######.#.#.#.#.#.#######
        ........#...#.#.#........
        #.#####...##.#....#####..
        #.#.#...###..#...#.#...#.
        #####.#.#.#.#####..#.#.##
        ####.#.....#..###.##....#
        .####.##.##.####.##.#.###
        #.####.#........#..#.#.#.
        #...#.##.####..#..####.##
        #..##...####..#######...#
        #.##..##.#.###..#####.#..
        ........#.#.#####...##...
        #######..#...##.#.#.#.###
        #.....#.#####.#.#...##.##
        #.###.#.###.#########.#..
        #.###.#.#..#...#.##.#####
        #.###.#.###..#.#.....##.#
        #.....#..##.....##.###..#
        #######.####.#...########
        """.split(separator: "\n")
    @Test func barsHaveTheirCheckSign() {
        let filter = CIFilter.code128BarcodeGenerator()
        filter.message = Data("PJJ123C".utf8)
        // Eleven to each sign, and thirteen to the last: start, seven letters, the check, the stop.
        #expect(filter.outputImage?.extent == CGRect(x: 0, y: 0, width: 9 * 11 + 13 + 14, height: 32 + 14))
        // START-B P J J 1 2 3 C, check 55 (W), STOP
        let widths = ["211214", "313121", "112133", "112133", "123221", "223211", "221132", "131321", "311321", "2331112"].joined()
        var bars: [Bool] = []
        for (index, width) in widths.enumerated() { bars += Array(repeating: index % 2 == 0, count: width.wholeNumberValue!) }
        #expect(Code128.bars(Array("PJJ123C".utf8)) == bars)
    }
}

extension CoreImagePages {
    @Test func theContextHandsPicturesToThePage() throws {
        let page = Page()
        let image = CIImage.red.cropped(to: CGRect(x: 0, y: 0, width: 2, height: 1)), made = try #require(CIContext().createCGImage(image, from: image.extent))
        #expect((made.width, made.height) == (2, 1) && page.pictures[1]?.content == Data([255, 0, 0, 255, 255, 0, 0, 255]))
        #expect(made._fit(CGSize(width: 20, height: 10), .none)?.width == 20, "Its pixels are squares when it is shown larger")
        #expect(CIImage(cgImage: made).extent == image.extent && bytes(CIImage(cgImage: made)) == bytes(image))
        #expect(CIContext().createCGImage(.red, from: .infinite) == nil)
        #expect(UIImage(ciImage: image, scale: 2).size == CGSize(width: 1, height: 0.5))
    }
}
@MainActor @Suite(.serialized) struct CoreImagePages {}
@MainActor private final class Page: HostServiceProvider {
    var pictures: [UInt32: (width: Int, height: Int, content: Data)] = [:]
    init() { HostServices.provider = self }
    func call(_ call: Int32, _ function: String, _ values: Data, _ content: Data) {
        let values = try! JSONSerialization.jsonObject(with: values) as! [String: Any]
        if function == "pictures.hold" {
            let (width, height) = (values["width"] as! Int, values["height"] as! Int), number = UInt32(pictures.count + 1)
            pictures[number] = (width, height, content)
            HostServices.answer(call, .ended(HostAnswer(picture: CGImage(_held: _HeldPicture(number) { _ in }, width: width, height: height))))
        } else if function == "pictures.read", let one = pictures[UInt32(values["held"] as! Int)] {
            HostServices.answer(call, .ended(HostAnswer(values: Data("{\"width\":\(one.width),\"height\":\(one.height)}".utf8), content: one.content)))
        }
    }
    func cancel(_ call: Int32) {}
}
