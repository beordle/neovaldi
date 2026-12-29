import Combine
import Foundation
@_exported import UniformTypeIdentifiers

/// Something that can be given to another place in the app, or to another app.
@preconcurrency public protocol Transferable: Sendable {
    associatedtype Representation: TransferRepresentation
    @TransferRepresentationBuilder<Self> static var transferRepresentation: Representation { get }
}

/// A form in which an item leaves, comes, or both. Of several, the first that fits is taken.
public protocol TransferRepresentation<Item>: Sendable {
    associatedtype Item: Transferable
    associatedtype Body: TransferRepresentation
    @TransferRepresentationBuilder<Item> var body: Body { get }
    var _forms: [_TransferForm<Item>] { get }
}
extension TransferRepresentation {
    public var _forms: [_TransferForm<Item>] {
        // The body is of the same item, which the protocol cannot say without closing on itself.
        body._forms.compactMap { $0 as? _TransferForm<Item> }
    }
}
extension TransferRepresentation where Body == Never { public var body: Never { fatalError("\(Self.self) has no body") } }
extension Never: Transferable { public static var transferRepresentation: Never { fatalError() } }
extension Never: TransferRepresentation {
    public typealias Item = Never
    public typealias Body = Never
}

/// To whom a form is offered.
public struct TransferRepresentationVisibility: Equatable, Sendable {
    let reach: Int
    public static let all = TransferRepresentationVisibility(reach: 3), team = TransferRepresentationVisibility(reach: 2)
    public static let group = TransferRepresentationVisibility(reach: 1), ownProcess = TransferRepresentationVisibility(reach: 0)
}

public enum _TransferredContent: Sendable {
    case data(Data), file(URL, isOriginal: Bool)
    func data() throws -> Data { switch self { case .data(let data): data; case .file(let file, _): try Data(contentsOf: file) } }
}
public struct _TransferForm<Item: Transferable>: Sendable {
    let type: UTType
    var visibility = TransferRepresentationVisibility.all
    var name: @Sendable (Item) -> String? = { _ in nil }
    var condition: @Sendable (Item) -> Bool = { _ in true }
    let export: (@Sendable (Item) async throws -> _TransferredContent)?
    let `import`: (@Sendable (_TransferredContent) async throws -> Item)?
}

/// What went wrong with an item that was to be given or taken.
public enum _TransferError: Error { case noSuchForm(UTType?) }

/// A folder of its own for a file that is on its way.
private func newFile(_ name: String) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // A name is one part of a path.
    return folder.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
}

extension Transferable {
    private static var forms: [_TransferForm<Self>] { transferRepresentation._forms.compactMap { $0 as? _TransferForm<Self> } }
    private func form(_ type: UTType?) throws -> _TransferForm<Self> {
        guard let form = Self.forms.first(where: { form in form.export != nil && form.condition(self) && type.map { form.type.conforms(to: $0) } != false }) else { throw _TransferError.noSuchForm(type) }
        return form
    }
    private static func form(importing type: UTType?) throws -> @Sendable (_TransferredContent) async throws -> Self {
        guard let take = forms.first(where: { form in form.import != nil && type.map { $0.conforms(to: form.type) } != false })?.import else { throw _TransferError.noSuchForm(type) }
        return take
    }

    public init(importing data: Data, contentType: UTType?) async throws { self = try await Self.form(importing: contentType)(.data(data)) }
    public init(importing file: URL, contentType: UTType?) async throws { self = try await Self.form(importing: contentType)(.file(file, isOriginal: true)) }
    public func exported(as contentType: UTType?) async throws -> Data { try await form(contentType).export!(self).data() }
    /// Writes the item as a file into the folder, by the name that it suggests.
    public func export(to destinationDirectory: URL, contentType: UTType?) async throws -> URL {
        let form = try form(contentType), content = try await form.export!(self)
        var name = form.name(self) ?? { if case .file(let file, _) = content { file.lastPathComponent } else { "Untitled" } }()
        if !name.contains("."), let ending = form.type.preferredFilenameExtension ?? (form.type.conforms(to: .plainText) ? "txt" : nil) { name += "." + ending }
        let file = destinationDirectory.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
        try content.data().write(to: file)
        return file
    }
    public func withExportedFile<Result>(contentType: UTType?, fileHandler: (URL) async throws -> Result) async throws -> Result {
        let folder = try newFile("").deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try await fileHandler(export(to: folder, contentType: contentType))
    }
    public var suggestedFilename: String? { Self.forms.lazy.filter { $0.export != nil && $0.condition(self) }.compactMap { $0.name(self) }.first }

    public static func exportedContentTypes(visibility: TransferRepresentationVisibility = .all) -> [UTType] {
        forms.filter { $0.export != nil && $0.visibility.reach >= visibility.reach }.map(\.type)
    }
    public static func importedContentTypes() -> [UTType] { forms.filter { $0.import != nil }.map(\.type) }
    public func exportedContentTypes(_ visibility: TransferRepresentationVisibility = .all) -> [UTType] {
        Self.forms.filter { $0.export != nil && $0.condition(self) && $0.visibility.reach >= visibility.reach }.map(\.type)
    }
    public func importedContentTypes() -> [UTType] { Self.importedContentTypes() }
}

// MARK: Forms

/// As data that the app makes and reads itself.
public struct DataRepresentation<Item: Transferable>: TransferRepresentation {
    public let _forms: [_TransferForm<Item>]
    public typealias Body = Never
    public init(contentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data, importing: @escaping @Sendable (Data) async throws -> Item) {
        _forms = [_TransferForm(type: contentType, export: { .data(try await exporting($0)) }, import: { try await importing($0.data()) })]
    }
    public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data) {
        _forms = [_TransferForm(type: exportedContentType, export: { .data(try await exporting($0)) }, import: nil)]
    }
    public init(importedContentType: UTType, importing: @escaping @Sendable (Data) async throws -> Item) {
        _forms = [_TransferForm(type: importedContentType, export: nil, import: { try await importing($0.data()) })]
    }
}

/// As what its `Codable` conformance makes of it.
@preconcurrency public struct CodableRepresentation<Item: Transferable & Codable, Encoder: TopLevelEncoder & Sendable, Decoder: TopLevelDecoder & Sendable>: TransferRepresentation
where Encoder.Output == Data, Decoder.Input == Data {
    public let _forms: [_TransferForm<Item>]
    public typealias Body = Never
    public init(for itemType: Item.Type = Item.self, contentType: UTType, encoder: Encoder, decoder: Decoder) {
        _forms = [_TransferForm(type: contentType, export: { .data(try encoder.encode($0)) }, import: { try decoder.decode(Item.self, from: $0.data()) })]
    }
    public init(for itemType: Item.Type = Item.self, contentType: UTType) where Encoder == JSONEncoder, Decoder == JSONDecoder {
        self.init(for: itemType, contentType: contentType, encoder: JSONEncoder(), decoder: JSONDecoder())
    }
}

public struct SentTransferredFile: Sendable {
    public let file: URL
    public let allowAccessingOriginalFile: Bool
    public init(_ file: URL, allowAccessingOriginalFile: Bool = false) { (self.file, self.allowAccessingOriginalFile) = (file, allowAccessingOriginalFile) }
}
public struct ReceivedTransferredFile: Sendable {
    public let file: URL
    public let isOriginalFile: Bool
}
/// As a file, for what is too large to be held.
public struct FileRepresentation<Item: Transferable>: TransferRepresentation {
    public let _forms: [_TransferForm<Item>]
    public typealias Body = Never
    private init(_ type: UTType, _ exporting: (@Sendable (Item) async throws -> SentTransferredFile)?, _ importing: (@Sendable (ReceivedTransferredFile) async throws -> Item)?) {
        _forms = [_TransferForm(type: type, export: exporting.map { exporting in {
            let sent = try await exporting($0)
            return .file(sent.file, isOriginal: sent.allowAccessingOriginalFile)
        } }, import: importing.map { importing in {
            switch $0 {
            case .file(let file, true): return try await importing(ReceivedTransferredFile(file: file, isOriginalFile: true))
            case .file(let file, false):
                // It gets one that it may keep, whatever becomes of the sender's.
                let copy = try newFile(file.lastPathComponent)
                try FileManager.default.copyItem(at: file, to: copy)
                return try await importing(ReceivedTransferredFile(file: copy, isOriginalFile: false))
            case .data(let data):
                let file = try newFile("Untitled" + (type.preferredFilenameExtension.map { "." + $0 } ?? ""))
                try data.write(to: file)
                return try await importing(ReceivedTransferredFile(file: file, isOriginalFile: false))
            }
        } })]
    }
    public init(contentType: UTType, shouldAttemptToOpenInPlace: Bool = false, exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile,
                importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) { self.init(contentType, exporting, importing) }
    public init(exportedContentType: UTType, shouldAllowToOpenInPlace: Bool = false, exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile) { self.init(exportedContentType, exporting, nil) }
    public init(importedContentType: UTType, shouldAttemptToOpenInPlace: Bool = false, importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) { self.init(importedContentType, nil, importing) }
}

/// As another item, in all of that one's forms.
public struct ProxyRepresentation<Item: Transferable, ProxyRepresentation: Transferable>: TransferRepresentation {
    public let _forms: [_TransferForm<Item>]
    public typealias Body = Never
    private init(_ exporting: (@Sendable (Item) async throws -> ProxyRepresentation)?, _ importing: (@Sendable (ProxyRepresentation) async throws -> Item)?) {
        _forms = ProxyRepresentation.transferRepresentation._forms.compactMap { $0 as? _TransferForm<ProxyRepresentation> }.compactMap { form in
            let export = exporting.flatMap { exporting in form.export.map { export in { @Sendable (item: Item) in try await export(exporting(item)) } } }
            let take = importing.flatMap { importing in form.import.map { take in { @Sendable (content: _TransferredContent) in try await importing(take(content)) } } }
            return export == nil && take == nil ? nil : _TransferForm(type: form.type, visibility: form.visibility, export: export, import: take)
        }
    }
    @_disfavoredOverload public init(exporting: @escaping @Sendable (Item) async throws -> ProxyRepresentation) { self.init(exporting, nil) }
    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation) { self.init(exporting, nil) }
    @_disfavoredOverload public init(importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) { self.init(nil, importing) }
    public init(importing: @escaping @Sendable (ProxyRepresentation) throws -> Item) { self.init(nil, importing) }
    @_disfavoredOverload public init(exporting: @escaping @Sendable (Item) async throws -> ProxyRepresentation, importing: @escaping @Sendable (ProxyRepresentation) async throws -> Item) { self.init(exporting as (@Sendable (Item) async throws -> ProxyRepresentation)?, importing) }
    public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation, importing: @escaping @Sendable (ProxyRepresentation) throws -> Item) { self.init(exporting as (@Sendable (Item) async throws -> ProxyRepresentation)?, importing) }
}

// MARK: Several, and changes

@resultBuilder public struct TransferRepresentationBuilder<Item: Transferable> {
    public static func buildExpression<Encoder, Decoder>(_ content: CodableRepresentation<Item, Encoder, Decoder>) -> CodableRepresentation<Item, Encoder, Decoder> { content }
    public static func buildExpression<R: TransferRepresentation>(_ content: R) -> R where R.Item == Item { content }
    public static func buildBlock<Content: TransferRepresentation>(_ content: Content) -> Content where Content.Item == Item { content }
    public static func buildBlock<First: TransferRepresentation, each Content: TransferRepresentation>(_ first: First, _ content: repeat each Content) -> TupleTransferRepresentation<Item, (First, repeat each Content)> where First.Item == Item {
        var forms = first._forms
        // Each is of this item, as `buildExpression` lets nothing else in.
        repeat forms += (each content)._forms.compactMap { $0 as? _TransferForm<Item> }
        return TupleTransferRepresentation(_forms: forms)
    }
}
public struct TupleTransferRepresentation<Item: Transferable, Value: Sendable>: TransferRepresentation {
    public let _forms: [_TransferForm<Item>]
    public typealias Body = Never
}
public struct _ConditionalTransferRepresentation<Base: TransferRepresentation>: TransferRepresentation {
    public let _forms: [_TransferForm<Base.Item>]
    public typealias Item = Base.Item
    public typealias Body = Never
}
extension TransferRepresentation {
    private func changed(_ change: (inout _TransferForm<Item>) -> Void) -> _ConditionalTransferRepresentation<Self> {
        _ConditionalTransferRepresentation(_forms: _forms.map { var form = $0; change(&form); return form })
    }
    public func exportingCondition(_ condition: @escaping @Sendable (Item) -> Bool) -> _ConditionalTransferRepresentation<Self> {
        changed { form in
            let outer = form.condition
            form.condition = { outer($0) && condition($0) }
        }
    }
    public func visibility(_ visibility: TransferRepresentationVisibility) -> some TransferRepresentation<Item> { changed { $0.visibility = visibility } }
    public func suggestedFileName(_ fileName: String) -> some TransferRepresentation<Item> { changed { $0.name = { _ in fileName } } }
    public func suggestedFileName(_ fileName: @escaping @Sendable (Item) -> String?) -> some TransferRepresentation<Item> { changed { $0.name = fileName } }
}

// MARK: Items of the system

extension String: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .utf8PlainText) { Data($0.utf8) } importing: { String(decoding: $0, as: UTF8.self) }
        DataRepresentation(importedContentType: .plainText) { String(decoding: $0, as: UTF8.self) }
    }
}
extension Data: Transferable {
    public static var transferRepresentation: some TransferRepresentation { DataRepresentation(contentType: .data) { $0 } importing: { $0 } }
}
extension AttributedString: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { String($0.characters) } importing: { AttributedString($0) }
    }
}
extension URL: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .data, shouldAllowToOpenInPlace: true) { SentTransferredFile($0, allowAccessingOriginalFile: true) }.exportingCondition(\.isFileURL)
        DataRepresentation(contentType: .url) { Data($0.absoluteString.utf8) } importing: { data in
            guard let url = URL(string: String(decoding: data, as: UTF8.self)) else { throw _TransferError.noSuchForm(.url) }
            return url
        }
    }
}
