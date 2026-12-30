import Foundation

/// A kind of file or data: what it is called, which other kinds it is one of, and how its files end.
public struct UTType: Hashable, Sendable {
    public let identifier: String
    private let parents: [String]
    private let extensions: [String]

    public var preferredFilenameExtension: String? { extensions.first }
    /// Whether this names a kind that nobody declared, made up from how a file ends.
    public var isDynamic: Bool { identifier.hasPrefix("dyn.") }
    /// All of the endings that its files, or those of a kind of it, have.
    public var _filenameExtensions: [String] {
        var all = extensions
        for type in Self.known where type.identifier != identifier && type.conforms(to: self) { all += type.extensions.filter { !all.contains($0) } }
        return all
    }

    private init(_ identifier: String, _ parents: [String], _ extensions: [String] = []) {
        self.identifier = identifier
        self.parents = parents
        self.extensions = extensions
    }
    public init?(_ identifier: String) {
        guard let known = Self.known.first(where: { $0.identifier == identifier.lowercased() }) else { return nil }
        self = known
    }
    /// The declared kind whose files end so and which is one of `supertype`; else one made up for it.
    public init?(filenameExtension: String, conformingTo supertype: UTType = .data) {
        let ending = filenameExtension.lowercased()
        guard !ending.isEmpty else { return nil }
        self = Self.known.first { $0.extensions.contains(ending) && $0.conforms(to: supertype) } ?? UTType("dyn.\(supertype.identifier).\(ending)", [supertype.identifier], [ending])
    }
    /// The declared kind that the web calls so and which is one of `supertype`; else one made up for it.
    public init?(mimeType: String, conformingTo supertype: UTType = .data) {
        let name = mimeType.lowercased().split(separator: ";").first.map { $0.filter { $0 != " " } } ?? ""
        guard name.contains("/") else { return nil }
        let declared = Self.mimeTypes.first { $0.value == name }.flatMap { UTType($0.key) }
        self = declared.flatMap { $0.conforms(to: supertype) ? $0 : nil } ?? UTType("dyn.\(supertype.identifier).\(name)", [supertype.identifier])
    }
    public var preferredMIMEType: String? { Self.mimeTypes[identifier] ?? (isDynamic ? identifier.split(separator: ".").last.map(String.init).flatMap { $0.contains("/") ? $0 : nil } : nil) }
    private static let mimeTypes = [
        "public.png": "image/png", "public.jpeg": "image/jpeg", "com.compuserve.gif": "image/gif", "public.svg-image": "image/svg+xml", "public.heic": "image/heic", "public.heif": "image/heif",
        "org.webmproject.webp": "image/webp", "public.tiff": "image/tiff", "com.microsoft.bmp": "image/bmp", "com.adobe.pdf": "application/pdf", "public.json": "application/json", "public.xml": "application/xml",
        "public.html": "text/html", "public.plain-text": "text/plain", "public.comma-separated-values-text": "text/csv", "public.zip-archive": "application/zip",
        "public.mpeg-4": "video/mp4", "com.apple.quicktime-movie": "video/quicktime", "com.pixar.universal-scene-description-mobile": "model/vnd.usdz+zip",
    ]

    /// A kind that the app declares.
    public init(exportedAs identifier: String, conformingTo parentType: UTType? = nil) { self = UTType(identifier) ?? UTType(identifier, [(parentType ?? .data).identifier]) }
    /// A kind that another app declares.
    public init(importedAs identifier: String, conformingTo parentType: UTType? = nil) { self.init(exportedAs: identifier, conformingTo: parentType) }

    public func conforms(to type: UTType) -> Bool {
        identifier == type.identifier || parents.contains { parent in parent == type.identifier || Self.known.first { $0.identifier == parent }?.conforms(to: type) == true }
    }
    public static func == (a: UTType, b: UTType) -> Bool { a.identifier == b.identifier }
    public func hash(into hasher: inout Hasher) { hasher.combine(identifier) }

    public static let item = UTType("public.item", []), content = UTType("public.content", [])
    public static let data = UTType("public.data", ["public.item"]), directory = UTType("public.directory", ["public.item"]), folder = UTType("public.folder", ["public.directory"])
    public static let archive = UTType("public.archive", ["public.data"]), zip = UTType("public.zip-archive", ["public.archive"], ["zip"])
    public static let text = UTType("public.text", ["public.data", "public.content"]), plainText = UTType("public.plain-text", ["public.text"], ["txt", "text"])
    public static let utf8PlainText = UTType("public.utf8-plain-text", ["public.plain-text"]), commaSeparatedText = UTType("public.comma-separated-values-text", ["public.plain-text"], ["csv"])
    public static let json = UTType("public.json", ["public.text"], ["json"]), xml = UTType("public.xml", ["public.text"], ["xml"]), html = UTType("public.html", ["public.text"], ["html", "htm"])
    public static let image = UTType("public.image", ["public.data", "public.content"]), png = UTType("public.png", ["public.image"], ["png"])
    public static let jpeg = UTType("public.jpeg", ["public.image"], ["jpeg", "jpg", "jpe"]), gif = UTType("com.compuserve.gif", ["public.image"], ["gif"])
    public static let svg = UTType("public.svg-image", ["public.image"], ["svg"]), heic = UTType("public.heic", ["public.image"], ["heic"])
    public static let heif = UTType("public.heif", ["public.image"], ["heif"]), webP = UTType("org.webmproject.webp", ["public.image"], ["webp"])
    public static let tiff = UTType("public.tiff", ["public.image"], ["tiff", "tif"]), bmp = UTType("com.microsoft.bmp", ["public.image"], ["bmp", "dib"])
    public static let pdf = UTType("com.adobe.pdf", ["public.data", "public.content"], ["pdf"])
    public static let movie = UTType("public.movie", ["public.data", "public.content"]), mpeg4Movie = UTType("public.mpeg-4", ["public.movie"], ["mp4", "mpg4"])
    public static let quickTimeMovie = UTType("com.apple.quicktime-movie", ["public.movie"], ["mov", "qt"]), audio = UTType("public.audio", ["public.data", "public.content"])
    public static let url = UTType("public.url", ["public.data"]), fileURL = UTType("public.file-url", ["public.url"])
    public static let threeDContent = UTType("public.3d-content", ["public.content"])
    public static let usdz = UTType("com.pixar.universal-scene-description-mobile", ["public.data", "public.3d-content"], ["usdz"])
    private static let stl = UTType("public.standard-tesselated-geometry-format", ["public.data", "public.3d-content"], ["stl"])
    private static let obj = UTType("public.geometry-definition-format", ["public.data", "public.3d-content"], ["obj"])
    private static let known = [
        item, content, data, directory, folder, archive, zip, text, plainText, utf8PlainText, commaSeparatedText, json, xml, html, image, png, jpeg, gif, svg, heic, heif, webP, tiff, bmp, pdf,
        movie, mpeg4Movie, quickTimeMovie, audio, url, fileURL, threeDContent, usdz, stl, obj,
    ]
}
