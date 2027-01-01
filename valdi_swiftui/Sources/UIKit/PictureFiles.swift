import CoreGraphics
import CoreTransferable
internal import CPictures
import HostServices

/// Files are made of pictures by the host. An app waits for them, so the host is given what it needs no time to decode.
extension UIImage {
    /// Nil if the picture cannot be made a file of: a symbol, a vector, or one in a file that is none of JPEG, PNG and GIF.
    public func pngData() -> Data? { cgImage.flatMap { Self.file($0, "image/png") } }
    /// The same, without what is transparent. `compressionQuality` goes from 0, the smallest file, to 1, the best picture.
    public func jpegData(compressionQuality: CGFloat) -> Data? { cgImage.flatMap { Self.file($0, "image/jpeg", quality: Double(min(max(compressionQuality, 0), 1))) } }

    /// A part of it, in its pixels, on its own.
    public func _part(_ part: CGRect) -> UIImage? {
        guard let cgImage else { return nil }
        let (width, height) = (Double(cgImage.width), Double(cgImage.height))
        return Self.file(cgImage, "image/jpeg", quality: 0.95, part: [part.minX / width, part.minY / height, part.width / width, part.height / height]).flatMap { UIImage(data: $0, scale: scale) }
    }

    private static func file(_ image: CGImage, _ type: String, quality: Double = 1, part: [Double] = [0, 0, 1, 1]) -> Data? {
        var values: [String: Any] = ["type": type, "quality": quality, "part": part], content = Data()
        switch image._source {
        case .steps(let json): values["steps"] = try? JSONSerialization.jsonObject(with: Data(json.utf8))
        case .held(let number): values["held"] = number
        case .file, .path:
            guard let file = image._file else { return nil }
            // It is one already, as good as another could be.
            if type == "image/png", file.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return file }
            guard let pixels = PicturePixels(file) else {
                print("No \(type) can be made at once of a picture in a file that is neither a JPEG, a PNG nor a GIF")
                return nil
            }
            values["pixels"] = ["width": pixels.width, "height": pixels.height, "turn": CGImage._turn(ofFile: file), "isWide": PicturePixels.isWide(file)] as [String: Any]
            content = pixels.bytes
        }
        guard let answer = nowOnMain({ [values = Sent(values), content] in HostServices.now("pictures.encode", values.content, content: content) }), !answer.content.isEmpty else { return nil }
        return answer.content
    }
}
extension UIImage: NSItemProviderReading, NSItemProviderWriting {
    public static var readableTypeIdentifiersForItemProvider: [String] { [UTType.image.identifier] }
    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self {
        guard let image = Self(data: data) else { throw CocoaError(.fileReadCorruptFile) }
        return image
    }
    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.png.identifier, UTType.jpeg.identifier] }
    public func loadData(withTypeIdentifier typeIdentifier: String, forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
        let data = typeIdentifier == UTType.jpeg.identifier ? jpegData(compressionQuality: 0.9) : pngData()
        completionHandler(data, data == nil ? CocoaError(.fileWriteUnknown) : nil)
        return nil
    }
}
extension CGImage {
    /// The bytes of the file that it is in.
    public var _file: Data? {
        switch _source {
        case .file(let data): data
        case .path(let path): FileManager.default.contents(atPath: path)
        case .steps, .held: nil
        }
    }
}

extension CGImage {
    /// Its pixels, the topmost row first: red, green, blue and opacity, which is not in the colors. `isWide` says that they are of Display P3. Nil for a picture in a file that
    /// only the page can decode, which takes time.
    public func _pixels() -> (width: Int, height: Int, bytes: Data, isWide: Bool)? {
        guard let file = _file else {
            var values: [String: Any] = [:]
            switch _source {
            case .steps(let json): values["steps"] = try? JSONSerialization.jsonObject(with: Data(json.utf8))
            case .held(let number): values["held"] = number
            case .file, .path: return nil
            }
            struct Size: Decodable { let width, height: Int }
            guard let answer = nowOnMain({ [values = Sent(values)] in HostServices.now("pictures.read", values.content) }), let size = try? answer.read(Size.self) else { return nil }
            return (size.width, size.height, answer.content, false)
        }
        guard let pixels = PicturePixels(file) else { return nil }
        let turn = Self._turn(ofFile: file), isWide = PicturePixels.isWide(file)
        guard turn > 1 else { return (pixels.width, pixels.height, pixels.bytes, isWide) }
        let (width, height) = turn > 4 ? (pixels.height, pixels.width) : (pixels.width, pixels.height), from = [UInt8](pixels.bytes)
        var bytes = [UInt8](repeating: 0, count: from.count)
        for y in 0..<height {
            for x in 0..<width {
                // Where it lies in the file, by how the camera was held.
                let (column, row) = switch turn {
                case 2: (width - 1 - x, y)
                case 3: (width - 1 - x, height - 1 - y)
                case 4: (x, height - 1 - y)
                case 5: (y, x)
                case 6: (y, width - 1 - x)
                case 7: (height - 1 - y, width - 1 - x)
                default: (height - 1 - y, x)
                }
                let (to, at) = ((y * width + x) * 4, (row * pixels.width + column) * 4)
                for part in 0..<4 { bytes[to + part] = from[at + part] }
            }
        }
        return (width, height, Data(bytes), isWide)
    }
    /// One that an app has made, as `_pixels` has them in sRGB. The page keeps it; nil if there is none.
    public convenience init?(_width width: Int, height: Int, bytes: Data) {
        let held = nowOnMain { HostServices.now("pictures.hold", ["width": width, "height": height], content: bytes)?.picture }
        guard let held else { return nil }
        self.init(_still: held)
    }
}
private struct Sent: @unchecked Sendable { let content: [String: Any]; init(_ content: [String: Any]) { self.content = content } }

/// What is in the file of a picture.
struct PicturePixels {
    let width, height: Int
    let bytes: Data
    init?(_ file: Data) {
        var size: (width: Int32, height: Int32) = (0, 0)
        guard let pixels = file.withUnsafeBytes({ pictures_decode($0.bindMemory(to: UInt8.self).baseAddress, Int32($0.count), &size.width, &size.height) }) else { return nil }
        (width, height) = (Int(size.width), Int(size.height))
        bytes = Data(bytesNoCopy: pixels, count: width * height * 4, deallocator: .custom { content, _ in pictures_free(content.assumingMemoryBound(to: UInt8.self)) })
    }

    /// Whether its numbers are colors of Display P3, as those from the camera of a phone are. Others are taken for sRGB, as is a file that says nothing.
    static func isWide(_ file: Data) -> Bool {
        func names(_ profile: Data) -> Bool { profile.range(of: Data("Display P3".utf8)) != nil || profile.range(of: Data("Display P3".utf16.flatMap { [UInt8($0 >> 8), UInt8($0 & 255)] })) != nil }
        let file = Data(file)
        func number(_ at: Int, _ count: Int) -> Int? { at + count <= file.count ? file[at..<at + count].reduce(0) { $0 << 8 | Int($1) } : nil }
        if file.starts(with: [0xFF, 0xD8]) {
            // Segments, up to the picture itself.
            var at = 2
            while let mark = number(at, 2), mark >> 8 == 0xFF, mark != 0xFFDA, let length = number(at + 2, 2), length >= 2 {
                if mark == 0xFFE2, at + 2 + length <= file.count, names(file[(at + 4)..<(at + 2 + length)]) { return true }
                at += 2 + length
            }
            return false
        }
        guard file.starts(with: [0x89, 0x50, 0x4E, 0x47]) else { return false }
        var at = 8
        while let length = number(at, 4), let kind = number(at + 4, 4), length >= 0, length < file.count - at - 8 {
            let content = file[(at + 8)..<(at + 8 + length)]
            switch kind {
            // cICP: the numbers of the primaries come first.
            case 0x6349_4350: return content.first == 12
            // iCCP: a name, how it was made smaller, and the profile.
            case 0x6943_4350:
                guard let end = content.firstIndex(of: 0), end + 2 < content.endIndex else { return false }
                var size: Int32 = 0
                guard let profile = content[(end + 2)...].withUnsafeBytes({ pictures_inflate($0.bindMemory(to: UInt8.self).baseAddress, Int32($0.count), &size) }) else { return false }
                defer { pictures_free(profile) }
                return names(Data(bytes: profile, count: Int(size)))
            // IDAT: what comes from here on says nothing of colors.
            case 0x4944_4154: return false
            default: at += 12 + length
            }
        }
        return false
    }
}
