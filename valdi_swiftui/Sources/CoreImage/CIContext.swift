import CoreGraphics
import HostServices
import UIKit

/// Makes the pixels of pictures, with this device's processor.
open class CIContext: NSObject, @unchecked Sendable {
    public override init() {}
    public init(options: [CIContextOption: Any]?) {}

    /// The bytes of a part, the topmost row first. It is made piece by piece: the numbers that filters reckon with take four times as much room.
    private func bytes(_ image: CIImage, _ area: Area) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: area.width * area.height * 4)
        let rows = max(64, (1 << 22) / max(1, area.width))
        for bottom in stride(from: area.bottom, to: area.top, by: rows) {
            let part = Area(area.left, bottom, area.right, min(bottom + rows, area.top)), tile = image.tile(part)
            var index = 0
            for y in part.bottom..<part.top {
                var at = (area.top - 1 - y) * area.width * 4
                for _ in 0..<area.width {
                    let color = tile.pixels[index], opacity = min(max(color.w, 0), 1)
                    if opacity > 0 { (bytes[at], bytes[at + 1], bytes[at + 2]) = (Light.byte(color.x / opacity), Light.byte(color.y / opacity), Light.byte(color.z / opacity)) }
                    bytes[at + 3] = UInt8((opacity * 255).rounded())
                    (index, at) = (index + 1, at + 4)
                }
            }
        }
        return bytes
    }
    /// Nil where there is nothing, and for one without an end.
    open func createCGImage(_ image: CIImage, from fromRect: CGRect) -> CGImage? {
        let area = Area(fromRect)
        guard !area.isEmpty, area.width <= 16384, area.height <= 16384 else { return nil }
        return CGImage(_width: area.width, height: area.height, bytes: Data(bytes(image, area)))
    }
    open func createCGImage(_ image: CIImage, from fromRect: CGRect, format: CIFormat, colorSpace: CGColorSpace?) -> CGImage? { createCGImage(image, from: fromRect) }

    /// Into the memory of the app.
    open func render(_ image: CIImage, toBitmap data: UnsafeMutableRawPointer, rowBytes: Int, bounds: CGRect, format: CIFormat, colorSpace: CGColorSpace?) {
        let area = Area(bounds), order = format == .BGRA8 ? [2, 1, 0, 3] : format == .ARGB8 ? [3, 0, 1, 2] : [0, 1, 2, 3]
        guard !area.isEmpty else { return }
        let bytes = bytes(image, area)
        for y in 0..<area.height {
            for x in 0..<area.width {
                let at = (y * area.width + x) * 4, opacity = Int(bytes[at + 3]), to = data + y * rowBytes + x * 4
                // The opacity is in the colors there.
                for part in 0..<4 {
                    let from = order[part]
                    (to + part).storeBytes(of: from == 3 ? bytes[at + 3] : UInt8((Int(bytes[at + from]) * opacity + 127) / 255), as: UInt8.self)
                }
            }
        }
    }
    open func pngRepresentation(of image: CIImage, format: CIFormat, colorSpace: CGColorSpace, options: [CIImageRepresentationOption: Any] = [:]) -> Data? {
        createCGImage(image, from: image.extent).flatMap { UIImage(cgImage: $0).pngData() }
    }
    open func jpegRepresentation(of image: CIImage, colorSpace: CGColorSpace, options: [CIImageRepresentationOption: Any] = [:]) -> Data? {
        let quality = CIFilter.number(options[.lossyCompressionQuality]) ?? 0.8
        return createCGImage(image, from: image.extent).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: CGFloat(quality)) }
    }
    open func clearCaches() {}
}
public struct CIContextOption: Hashable, RawRepresentable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let useSoftwareRenderer = Self(rawValue: "software_renderer"), workingColorSpace = Self(rawValue: "working_color_space"), outputColorSpace = Self(rawValue: "output_color_space")
    public static let highQualityDownsample = Self(rawValue: "high_quality_downsample"), cacheIntermediates = Self(rawValue: "cache_intermediates"), priorityRequestLow = Self(rawValue: "low_priority")
}
public struct CIImageRepresentationOption: Hashable, RawRepresentable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    /// From 0 to 1.
    public static let lossyCompressionQuality = Self(rawValue: "kCGImageDestinationLossyCompressionQuality")
}
