@_exported import Foundation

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

    /// A name for a file of this kind. What follows a dot in it is an ending only where files of the kind have that one: "Report 1.5" has none.
    /// `ending` is for a kind that has none of its own.
    public func _filename(_ name: String, ending: String? = nil) -> String {
        guard let ending = preferredFilenameExtension ?? ending, !ending.isEmpty else { return name }
        if let dot = name.lastIndex(of: "."), dot != name.startIndex {
            let own = name[name.index(after: dot)...].lowercased()
            if own == ending.lowercased() || _filenameExtensions.contains(own) { return name }
        }
        return name + "." + ending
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
        let declared = Self.mimeTypes.first { $0.value == Self.otherMIMETypes[name] ?? name }.flatMap { UTType($0.key) }
        self = declared.flatMap { $0.conforms(to: supertype) ? $0 : nil } ?? UTType("dyn.\(supertype.identifier).\(name)", [supertype.identifier])
    }
    public var preferredMIMEType: String? { Self.mimeTypes[identifier] ?? (isDynamic ? identifier.split(separator: ".").last.map(String.init).flatMap { $0.contains("/") ? $0 : nil } : nil) }
    private static let mimeTypes = [
        "public.png": "image/png", "public.jpeg": "image/jpeg", "com.compuserve.gif": "image/gif", "public.svg-image": "image/svg+xml", "public.heic": "image/heic", "public.heif": "image/heif",
        "org.webmproject.webp": "image/webp", "public.tiff": "image/tiff", "com.microsoft.bmp": "image/bmp", "com.adobe.pdf": "application/pdf", "public.json": "application/json", "public.xml": "application/xml",
        "public.html": "text/html", "public.plain-text": "text/plain", "public.comma-separated-values-text": "text/csv", "public.zip-archive": "application/zip",
        "public.mp3": "audio/mpeg", "com.microsoft.waveform-audio": "audio/vnd.wave", "public.aiff-audio": "audio/aiff", "public.mpeg-4-audio": "audio/mp4", "public.midi-audio": "audio/midi", "com.apple.coreaudio-format": "audio/x-caf",
        "public.aac-audio": "audio/aac", "org.xiph.flac": "audio/flac", "org.xiph.ogg-audio": "audio/ogg", "org.webmproject.webm": "video/webm", "com.netscape.javascript-source": "text/javascript", "public.css": "text/css",
        "public.yaml": "application/yaml", "public.tab-separated-values-text": "text/tab-separated-values", "net.daringfireball.markdown": "text/markdown",
        "public.mpeg-4": "video/mp4", "com.apple.quicktime-movie": "video/quicktime", "com.pixar.universal-scene-description-mobile": "model/vnd.usdz+zip",
    ]

    /// What browsers call some of them too.
    private static let otherMIMETypes = ["audio/wav": "audio/vnd.wave", "audio/x-wav": "audio/vnd.wave", "audio/wave": "audio/vnd.wave", "audio/x-m4a": "audio/mp4", "audio/mp3": "audio/mpeg", "audio/x-flac": "audio/flac", "audio/x-aiff": "audio/aiff"]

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
    public static let audiovisualContent = UTType("public.audiovisual-content", ["public.data", "public.content"])
    public static let movie = UTType("public.movie", ["public.audiovisual-content"]), mpeg4Movie = UTType("public.mpeg-4", ["public.movie"], ["mp4", "mpg4"])
    public static let quickTimeMovie = UTType("com.apple.quicktime-movie", ["public.movie"], ["mov", "qt"]), audio = UTType("public.audio", ["public.audiovisual-content"])
    public static let mp3 = UTType("public.mp3", ["public.audio"], ["mp3"]), wav = UTType("com.microsoft.waveform-audio", ["public.audio"], ["wav", "wave"]), aiff = UTType("public.aiff-audio", ["public.audio"], ["aiff", "aif"])
    public static let mpeg4Audio = UTType("public.mpeg-4-audio", ["public.audio"], ["m4a", "mp4a"]), midi = UTType("public.midi-audio", ["public.audio"], ["midi", "mid"])
    private static let caf = UTType("com.apple.coreaudio-format", ["public.audio"], ["caf"]), aac = UTType("public.aac-audio", ["public.audio"], ["aac", "adts"]), flac = UTType("org.xiph.flac", ["public.audio"], ["flac"])
    private static let ogg = UTType("org.xiph.ogg-audio", ["public.audio"], ["ogg", "oga", "opus"]), webm = UTType("org.webmproject.webm", ["public.movie"], ["webm"])
    public static let sourceCode = UTType("public.source-code", ["public.plain-text"]), swiftSource = UTType("public.swift-source", ["public.source-code"], ["swift"])
    public static let javaScript = UTType("com.netscape.javascript-source", ["public.source-code"], ["js", "mjs", "javascript"]), css = UTType("public.css", ["public.text"], ["css"])
    public static let yaml = UTType("public.yaml", ["public.text"], ["yml", "yaml"]), tabSeparatedText = UTType("public.tab-separated-values-text", ["public.plain-text"], ["tsv"]), log = UTType("public.log", ["public.plain-text"], ["log"])
    private static let markdown = UTType("net.daringfireball.markdown", ["public.plain-text"], ["md", "markdown"])
    public static let url = UTType("public.url", ["public.data"]), fileURL = UTType("public.file-url", ["public.url"])
    public static let threeDContent = UTType("public.3d-content", ["public.content"])
    public static let usdz = UTType("com.pixar.universal-scene-description-mobile", ["public.data", "public.3d-content"], ["usdz"])
    private static let stl = UTType("public.standard-tesselated-geometry-format", ["public.data", "public.3d-content"], ["stl"])
    private static let obj = UTType("public.geometry-definition-format", ["public.data", "public.3d-content"], ["obj"])
    private static let known = [
        item, content, data, directory, folder, archive, zip, text, plainText, utf8PlainText, commaSeparatedText, json, xml, html, image, png, jpeg, gif, svg, heic, heif, webP, tiff, bmp, pdf,
        audiovisualContent, movie, mpeg4Movie, quickTimeMovie, webm, audio, mp3, wav, aiff, mpeg4Audio, midi, caf, aac, flac, ogg, sourceCode, swiftSource, javaScript, css, yaml, tabSeparatedText, log, markdown, url, fileURL, threeDContent, usdz, stl, obj,
    ]
}
