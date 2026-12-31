import Foundation

#if !canImport(Darwin)
/// What an object can be written as when it is given away.
public protocol NSItemProviderWriting: NSObjectProtocol {
    static var writableTypeIdentifiersForItemProvider: [String] { get }
    /// Those of this object, where it has others than all of its class.
    var writableTypeIdentifiersForItemProvider: [String] { get }
    func loadData(withTypeIdentifier typeIdentifier: String, forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?
}
extension NSItemProviderWriting { public var writableTypeIdentifiersForItemProvider: [String] { Self.writableTypeIdentifiersForItemProvider } }
/// What can be made of something that was given.
public protocol NSItemProviderReading: NSObjectProtocol {
    static var readableTypeIdentifiersForItemProvider: [String] { get }
    static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self
}
extension NSString: NSItemProviderWriting, NSItemProviderReading {
    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.utf8PlainText.identifier] }
    public static var readableTypeIdentifiersForItemProvider: [String] { [UTType.utf8PlainText.identifier, UTType.plainText.identifier] }
    public func loadData(withTypeIdentifier typeIdentifier: String, forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
        completionHandler(Data((self as String).utf8), nil)
        return nil
    }
    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self { Self(string: String(decoding: data, as: UTF8.self)) }
}
extension NSURL: NSItemProviderWriting, NSItemProviderReading {
    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.url.identifier] }
    public var writableTypeIdentifiersForItemProvider: [String] { (isFileURL ? [UTType.fileURL.identifier] : []) + Self.writableTypeIdentifiersForItemProvider }
    public static var readableTypeIdentifiersForItemProvider: [String] { [UTType.fileURL.identifier, UTType.url.identifier] }
    public func loadData(withTypeIdentifier typeIdentifier: String, forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
        completionHandler(Data(absoluteString.utf8), nil)
        return nil
    }
    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self {
        guard let url = NSURL(string: String(decoding: data, as: UTF8.self)) as? Self else { throw _TransferError.noSuchForm(UTType(typeIdentifier)) }
        return url
    }
}

public enum NSItemProviderRepresentationVisibility: Int, Sendable { case all, team, group, ownProcess }

/// Something on its way from one place to another, in all the forms that it can be had in.
open class NSItemProvider: NSObject, @unchecked Sendable {
    private var forms: [Form] = []
    private struct Form: Sendable {
        let type: UTType
        let load: @Sendable () async throws -> Data
        /// For what is in a file: one for whoever asks, who takes it away with the folder that it is in.
        var file: (@Sendable () async throws -> URL)?
        init(_ type: UTType, _ load: @escaping @Sendable () async throws -> Data) { (self.type, self.load) = (type, load) }
    }
    /// What it is, for whoever is in the same app and wants just that.
    public private(set) var _item: Any?
    open var suggestedName: String?

    public override init() { super.init() }
    public convenience init(object: any NSItemProviderWriting) {
        self.init()
        registerObject(object, visibility: .all)
    }
    /// The very item, for whoever asks for that type.
    public init(item: (any NSSecureCoding)?, typeIdentifier: String?) {
        super.init()
        guard let item, let typeIdentifier else { return }
        let type = Self.type(typeIdentifier), given = Given(item: item)
        self.given = (type, given)
        _item = item
        forms.append(Form(type) {
            if let data = given.item as? NSData { return Data(referencing: data) }
            guard let object = given.item as? any NSItemProviderWriting else { throw _TransferError.noSuchForm(type) }
            return try await Self.data(of: object, type)
        })
    }
    private struct Given: @unchecked Sendable { let item: any NSSecureCoding }
    private var given: (type: UTType, item: Given)?
    /// An app may have types of its own that nobody declared.
    private static func type(_ identifier: String) -> UTType { UTType(importedAs: identifier) }
    private static func data(_ type: UTType, _ start: (@escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?) async throws -> Data {
        try await withCheckedThrowingContinuation { answer in
            _ = start { data, error in if let data { answer.resume(returning: data) } else { answer.resume(throwing: error ?? _TransferError.noSuchForm(type)) } }
        }
    }
    private static func data(of object: any NSItemProviderWriting, _ type: UTType) async throws -> Data {
        try await data(type) { object.loadData(withTypeIdentifier: type.identifier, forItemProviderCompletionHandler: $0) }
    }
    private struct Written: @unchecked Sendable { let object: any NSItemProviderWriting }
    /// A form that is there already stays.
    open func registerObject(_ object: any NSItemProviderWriting, visibility: NSItemProviderRepresentationVisibility) {
        if _item == nil { _item = object }
        let written = Written(object: object)
        for type in object.writableTypeIdentifiersForItemProvider.map(Self.type) where !registeredContentTypes.contains(type) {
            forms.append(Form(type) { try await Self.data(of: written.object, type) })
        }
    }
    public convenience init?(contentsOf fileURL: URL!) {
        guard let file = fileURL, file.isFileURL else { return nil }
        self.init()
        suggestedName = file.lastPathComponent
        forms.append(Form(UTType(filenameExtension: file.pathExtension) ?? .data) { try Data(contentsOf: file) })
    }
    public func register<T: Transferable>(_ transferable: @autoclosure @escaping @Sendable () -> T) {
        let item = transferable()
        if _item == nil { _item = item }
        suggestedName = suggestedName ?? item.suggestedFilename
        for type in item.exportedContentTypes() { forms.append(Form(type) { try await item.exported(as: type) }) }
    }
    open func registerDataRepresentation(forTypeIdentifier typeIdentifier: String, visibility: NSItemProviderRepresentationVisibility,
                                         loadHandler: @escaping @Sendable (@escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress?) {
        registerDataRepresentation(for: Self.type(typeIdentifier), visibility: visibility) { answer in
            let answer = Answer(give: answer)
            return loadHandler { answer.give($0, $1) }
        }
    }
    private struct Answer: @unchecked Sendable { let give: (Data?, (any Error)?) -> Void }
    public func registerDataRepresentation(for contentType: UTType, visibility: NSItemProviderRepresentationVisibility = .all,
                                           loadHandler: @escaping @Sendable (@escaping (Data?, (any Error)?) -> Void) -> Progress?) {
        guard !registeredContentTypes.contains(contentType) else { return }
        forms.append(Form(contentType) { try await Self.data(contentType) { loadHandler($0) } })
    }

    /// What is there as a file, which `load` writes for each who asks, in a folder of its own.
    public func _registerFile(for contentType: UTType, load: @escaping @Sendable () async throws -> URL) {
        guard !registeredContentTypes.contains(contentType) else { return }
        var form = Form(contentType) {
            let file = try await load()
            defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            return try Data(contentsOf: file)
        }
        form.file = load
        forms.append(form)
    }

    open var registeredTypeIdentifiers: [String] { forms.map(\.type.identifier) }
    public var registeredContentTypes: [UTType] { forms.map(\.type) }
    public func registeredContentTypes(conformingTo contentType: UTType) -> [UTType] { registeredContentTypes.filter { $0.conforms(to: contentType) } }
    open func hasItemConformingToTypeIdentifier(_ typeIdentifier: String) -> Bool { _conforms(to: Self.type(typeIdentifier)) }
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
        loadDataRepresentation(for: Self.type(typeIdentifier), completionHandler: completionHandler)
    }
    @discardableResult public func loadDataRepresentation(for contentType: UTType, completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress {
        run({ [self] in try await _data(contentType) }) { completionHandler(try? $0.get(), $0.error) }
    }
    /// The file is there until `completionHandler` returns.
    @discardableResult open func loadFileRepresentation(forTypeIdentifier typeIdentifier: String, completionHandler: @escaping @Sendable (URL?, (any Error)?) -> Void) -> Progress {
        loadFileRepresentation(for: Self.type(typeIdentifier)) { url, _, error in completionHandler(url, error) }
    }
    /// No file is anywhere where it could be opened in place.
    @discardableResult public func loadFileRepresentation(for contentType: UTType, openInPlace: Bool = false, completionHandler: @escaping @Sendable (URL?, Bool, (any Error)?) -> Void) -> Progress {
        run({ [self] in
            guard let form = forms.first(where: { $0.type.conforms(to: contentType) }) else { throw _TransferError.noSuchForm(contentType) }
            if let file = form.file { return try await file() }
            let name = suggestedName ?? "Untitled", ending = form.type.preferredFilenameExtension.map { "." + $0 } ?? ""
            let file = try newFile(name.contains(".") ? name : name + ending)
            try await form.load().write(to: file)
            return file
        }) { result in
            completionHandler(try? result.get(), false, result.error)
            if let file = try? result.get() { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        }
    }
    public typealias CompletionHandler = @Sendable ((any NSSecureCoding)?, (any Error)?) -> Void
    /// The item that was given as this type, or else the data of it.
    open func loadItem(forTypeIdentifier typeIdentifier: String, options: [AnyHashable: Any]? = nil, completionHandler: CompletionHandler? = nil) {
        run({ [self] in try await item(Self.type(typeIdentifier)) }) { completionHandler?(try? $0.get().item, $0.error) }
    }
    open func loadItem(forTypeIdentifier typeIdentifier: String, options: [AnyHashable: Any]? = nil) async throws -> any NSSecureCoding { try await item(Self.type(typeIdentifier)).item }
    private func item(_ type: UTType) async throws -> Given {
        if let given, given.type.conforms(to: type) { return given.item }
        return Given(item: NSData(data: try await _data(type)))
    }
    @discardableResult public func loadTransferable<T: Transferable>(type transferableType: T.Type, completionHandler: @escaping @Sendable (Result<T, any Error>) -> Void) -> Progress {
        run({ [self] in try await _load(transferableType) }, completionHandler)
    }
    open func canLoadObject(ofClass aClass: any NSItemProviderReading.Type) -> Bool { aClass.readableTypeIdentifiersForItemProvider.contains(where: hasItemConformingToTypeIdentifier) }
    /// The same for the types of Swift that stand for a class: `String`, `URL`.
    public func canLoadObject<T: _ObjectiveCBridgeable>(ofClass: T.Type) -> Bool where T._ObjectiveCType: NSItemProviderReading { canLoadObject(ofClass: T._ObjectiveCType.self) }
    @discardableResult public func loadObject<T: _ObjectiveCBridgeable>(ofClass: T.Type, completionHandler: @escaping @Sendable (T?, (any Error)?) -> Void) -> Progress where T._ObjectiveCType: NSItemProviderReading {
        loadObject(ofClass: T._ObjectiveCType.self) { object, error in completionHandler((object as? T._ObjectiveCType).map { T._unconditionallyBridgeFromObjectiveC($0) }, error) }
    }
    @discardableResult open func loadObject(ofClass aClass: any NSItemProviderReading.Type, completionHandler: @escaping @Sendable ((any NSItemProviderReading)?, (any Error)?) -> Void) -> Progress {
        let identifier = aClass.readableTypeIdentifiersForItemProvider.first(where: hasItemConformingToTypeIdentifier)
        nonisolated(unsafe) let aClass = aClass
        return run({ [self] in
            guard let identifier else { throw _TransferError.noSuchForm(nil) }
            return try Loaded(object: aClass.object(withItemProviderData: await _data(Self.type(identifier)), typeIdentifier: identifier))
        }) { completionHandler(try? $0.get().object, $0.error) }
    }
    private struct Loaded: @unchecked Sendable { let object: any NSItemProviderReading }
    @discardableResult private func run<T: Sendable>(_ load: @escaping @Sendable () async throws -> T, _ tell: @escaping @Sendable (Result<T, any Error>) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        let task = Task {
            let result: Result<T, any Error>
            do { result = .success(try await load()) } catch { result = .failure(error) }
            progress.completedUnitCount = 1
            tell(result)
        }
        progress.cancellationHandler = { task.cancel() }
        return progress
    }
}
extension Result { fileprivate var error: Failure? { if case .failure(let error) = self { error } else { nil } } }
#endif

#if os(WASI)
/// How far something has come. Foundation has none on a web page.
open class Progress: @unchecked Sendable {
    open var totalUnitCount: Int64
    open var completedUnitCount: Int64 = 0
    open var fractionCompleted: Double { totalUnitCount > 0 ? Double(completedUnitCount) / Double(totalUnitCount) : 0 }
    open var isFinished: Bool { totalUnitCount > 0 && completedUnitCount >= totalUnitCount }
    open private(set) var isCancelled = false
    /// Called when somebody wants it to stop.
    open var cancellationHandler: (@Sendable () -> Void)?
    open func cancel() {
        guard !isCancelled else { return }
        isCancelled = true
        cancellationHandler?()
    }
    public init(totalUnitCount unitCount: Int64) { totalUnitCount = unitCount }
}
#endif
