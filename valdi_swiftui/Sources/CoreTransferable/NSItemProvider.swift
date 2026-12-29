import Foundation

#if !canImport(Darwin)
/// What an object can be written as when it is given away.
public protocol NSItemProviderWriting: AnyObject {
    static var writableTypeIdentifiersForItemProvider: [String] { get }
    var _content: Data { get }
}
/// What can be made of something that was given.
public protocol NSItemProviderReading: AnyObject {
    static var readableTypeIdentifiersForItemProvider: [String] { get }
    static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self
}
extension NSString: NSItemProviderWriting, NSItemProviderReading {
    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.utf8PlainText.identifier] }
    public static var readableTypeIdentifiersForItemProvider: [String] { [UTType.utf8PlainText.identifier, UTType.plainText.identifier] }
    public var _content: Data { Data((self as String).utf8) }
    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self {
        let text = String(decoding: data, as: UTF8.self)
        return Self(string: text)
    }
}
extension NSURL: NSItemProviderWriting {
    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.url.identifier] }
    public var _content: Data { Data(absoluteString.utf8) }
}

public enum NSItemProviderRepresentationVisibility: Int, Sendable { case all, team, group, ownProcess }

/// Something on its way from one place to another, in all the forms that it can be had in.
open class NSItemProvider: NSObject, @unchecked Sendable {
    private var forms: [(type: UTType, load: @Sendable () async throws -> Data)] = []
    /// What it is, for whoever is in the same app and wants just that.
    public private(set) var _item: Any?
    open var suggestedName: String?

    public override init() { super.init() }
    public convenience init(object: any NSItemProviderWriting) {
        self.init()
        let data = object._content
        _item = object
        for identifier in Swift.type(of: object).writableTypeIdentifiersForItemProvider { if let type = UTType(identifier) { forms.append((type, { data })) } }
    }
    public convenience init?(contentsOf fileURL: URL!) {
        guard let file = fileURL, file.isFileURL else { return nil }
        self.init()
        suggestedName = file.lastPathComponent
        forms.append((UTType(filenameExtension: file.pathExtension) ?? .data, { try Data(contentsOf: file) }))
    }
    public func register<T: Transferable>(_ transferable: @autoclosure @escaping @Sendable () -> T) {
        let item = transferable()
        if _item == nil { _item = item }
        suggestedName = suggestedName ?? item.suggestedFilename
        for type in item.exportedContentTypes() { forms.append((type, { try await item.exported(as: type) })) }
    }
    open func registerDataRepresentation(forTypeIdentifier typeIdentifier: String, visibility: NSItemProviderRepresentationVisibility,
                                         loadHandler: @escaping @Sendable (@escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?) {
        guard let type = UTType(typeIdentifier) else { return }
        forms.append((type, {
            try await withCheckedThrowingContinuation { answer in
                _ = loadHandler { data, error in if let data { answer.resume(returning: data) } else { answer.resume(throwing: error ?? _TransferError.noSuchForm(type)) } }
            }
        }))
    }

    open var registeredTypeIdentifiers: [String] { forms.map(\.type.identifier) }
    public var registeredContentTypes: [UTType] { forms.map(\.type) }
    open func hasItemConformingToTypeIdentifier(_ typeIdentifier: String) -> Bool { UTType(typeIdentifier).map(_conforms) ?? false }
    public func _conforms(to type: UTType) -> Bool { forms.contains { $0.type.conforms(to: type) } }

    public func _data(_ type: UTType) async throws -> Data {
        guard let form = forms.first(where: { $0.type.conforms(to: type) }) else { throw _TransferError.noSuchForm(type) }
        return try await form.load()
    }
    /// The thing itself within the app, else made of the first form that it is made from.
    public func _load<T: Transferable>(_ type: T.Type) async throws -> T {
        if let item = _item as? T { return item }
        for form in forms where type.importedContentTypes().contains(where: { form.type.conforms(to: $0) }) { return try await T(importing: form.load(), contentType: form.type) }
        throw _TransferError.noSuchForm(nil)
    }
    public func _canLoad<T: Transferable>(_ type: T.Type) -> Bool {
        _item is T || forms.contains { form in type.importedContentTypes().contains { form.type.conforms(to: $0) } }
    }

    @discardableResult open func loadDataRepresentation(forTypeIdentifier typeIdentifier: String, completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress {
        run({ [self] in try await _data(UTType(typeIdentifier) ?? UTType(exportedAs: typeIdentifier)) }) { completionHandler(try? $0.get(), $0.error) }
    }
    @discardableResult public func loadTransferable<T: Transferable>(type transferableType: T.Type, completionHandler: @escaping @Sendable (Result<T, any Error>) -> Void) -> Progress {
        run({ [self] in try await _load(transferableType) }, completionHandler)
    }
    open func canLoadObject(ofClass aClass: any NSItemProviderReading.Type) -> Bool { aClass.readableTypeIdentifiersForItemProvider.contains(where: hasItemConformingToTypeIdentifier) }
    @discardableResult open func loadObject(ofClass aClass: any NSItemProviderReading.Type, completionHandler: @escaping @Sendable ((any NSItemProviderReading)?, (any Error)?) -> Void) -> Progress {
        let identifier = aClass.readableTypeIdentifiersForItemProvider.first(where: hasItemConformingToTypeIdentifier)
        return run({ [self] in
            guard let identifier, let type = UTType(identifier) else { throw _TransferError.noSuchForm(nil) }
            return try Loaded(object: aClass.object(withItemProviderData: await _data(type), typeIdentifier: identifier))
        }) { completionHandler(try? $0.get().object, $0.error) }
    }
    private struct Loaded: @unchecked Sendable { let object: any NSItemProviderReading }
    private func run<T: Sendable>(_ load: @escaping @Sendable () async throws -> T, _ tell: @escaping @Sendable (Result<T, any Error>) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        Task {
            let result: Result<T, any Error>
            do { result = .success(try await load()) } catch { result = .failure(error) }
            progress.completedUnitCount = 1
            tell(result)
        }
        return progress
    }
}
extension Result { fileprivate var error: Failure? { if case .failure(let error) = self { error } else { nil } } }
#endif
