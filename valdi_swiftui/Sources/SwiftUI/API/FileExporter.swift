import Combine
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A document that is an object. Its content is told as a snapshot, which is what is written.
@preconcurrency public protocol ReferenceFileDocument: ObservableObject, Sendable {
    associatedtype Snapshot
    typealias ReadConfiguration = FileDocumentReadConfiguration
    typealias WriteConfiguration = FileDocumentWriteConfiguration
    static var readableContentTypes: [UTType] { get }
    static var writableContentTypes: [UTType] { get }
    init(configuration: ReadConfiguration) throws
    func snapshot(contentType: UTType) throws -> Snapshot
    func fileWrapper(snapshot: Snapshot, configuration: WriteConfiguration) throws -> FileWrapper
}
extension ReferenceFileDocument { public static var writableContentTypes: [UTType] { readableContentTypes } }

/// Writes a document into the folder, and says where.
private func write(_ wrapper: FileWrapper, _ type: UTType, _ given: String?, into folder: URL) throws -> URL {
    var name = given ?? wrapper.preferredFilename ?? "Untitled"
    if !name.contains("."), let ending = type.preferredFilenameExtension { name += "." + ending }
    // A name is one part of a path.
    let file = folder.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
    try (wrapper.regularFileContents ?? Data()).write(to: file)
    return file
}
/// The first of what the app offers that the document can be written as.
private func type(_ asked: [UTType], _ writable: [UTType]) throws -> UTType {
    guard let type = asked.isEmpty ? writable.first : asked.first(where: writable.contains) ?? asked.first else { throw CocoaError(.fileWriteUnknown) }
    return type
}
private func write<D: FileDocument>(_ document: D, _ types: [UTType], _ name: String?, into folder: URL) throws -> URL {
    let type = try type(types, D.writableContentTypes)
    return try write(document.fileWrapper(configuration: FileDocumentWriteConfiguration(contentType: type, existingFile: nil)), type, name, into: folder)
}
private func write<D: ReferenceFileDocument>(_ document: D, _ types: [UTType], _ name: String?, into folder: URL) throws -> URL {
    let type = try type(types, D.writableContentTypes)
    return try write(document.fileWrapper(snapshot: document.snapshot(contentType: type), configuration: FileDocumentWriteConfiguration(contentType: type, existingFile: nil)), type, name, into: folder)
}
private func newFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

extension View {
    /// The user says where what is written goes. An app on a web page cannot open the place that they chose, so the result says where its own copy lies. A browser
    /// that does not let a page save by itself gives the files as downloads.
    nonisolated private func exporter(_ isPresented: Binding<Bool>, count: Int, _ completion: @escaping (Result<[URL], any Error>) -> Void, _ cancellation: @escaping () -> Void,
                                      write: @escaping (Int, URL) async throws -> URL) -> some View {
        ask(isPresented, count: count, completion, cancellation) { place in
            Task { @MainActor in
                do {
                    var files: [URL] = []
                    for index in 0..<count { files.append(try await write(index, newFolder())) }
                    place(.success(files))
                } catch { place(.failure(error)) }
            }
        }
    }
    nonisolated private func ask(_ isPresented: Binding<Bool>, count: Int, _ completion: @escaping (Result<[URL], any Error>) -> Void, _ cancellation: @escaping () -> Void,
                                 write: @escaping @MainActor (@escaping @MainActor (Result<[URL], any Error>) -> Void) -> Void) -> some View {
        modifier(Asking(isPresented: isPresented) { access in
            guard count > 0 else { return }
            func finish(_ result: Result<[URL], any Error>) {
                isPresented.wrappedValue = false
                completion(result)
            }
            write { written in
                guard case .success(let files) = written else { return finish(written) }
                access.place(files) { result in
                    switch result {
                    case .failure(let failure): finish(.failure(failure))
                    case .success(true): finish(written)
                    case .success(false):
                        isPresented.wrappedValue = false
                        cancellation()
                    }
                }
            }
        })
    }
    /// Documents are written at once: a browser asks where to only shortly after a touch.
    nonisolated private func documents(_ isPresented: Binding<Bool>, count: Int, _ completion: @escaping (Result<[URL], any Error>) -> Void, _ cancellation: @escaping () -> Void,
                                       write: @escaping (Int, URL) throws -> URL) -> some View {
        ask(isPresented, count: count, completion, cancellation) { place in place(Result { try (0..<count).map { try write($0, newFolder()) } }) }
    }
    nonisolated private func one(_ completion: @escaping (Result<URL, any Error>) -> Void) -> (Result<[URL], any Error>) -> Void { { completion($0.map { $0[0] }) } }

    nonisolated public func fileExporter<D: FileDocument>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil,
                                                          onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
        fileExporter(isPresented: isPresented, document: document, contentTypes: [contentType], defaultFilename: defaultFilename, onCompletion: onCompletion, onCancellation: {})
    }
    nonisolated public func fileExporter<D: ReferenceFileDocument>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil,
                                                                   onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
        fileExporter(isPresented: isPresented, document: document, contentTypes: [contentType], defaultFilename: defaultFilename, onCompletion: onCompletion, onCancellation: {})
    }
    nonisolated public func fileExporter<D: FileDocument>(isPresented: Binding<Bool>, document: D?, contentTypes: [UTType] = [], defaultFilename: String? = nil,
                                                          onCompletion: @escaping (Result<URL, any Error>) -> Void, onCancellation: @escaping () -> Void = {}) -> some View {
        documents(isPresented, count: document == nil ? 0 : 1, one(onCompletion), onCancellation) { try write(document!, contentTypes, defaultFilename, into: $1) }
    }
    nonisolated public func fileExporter<D: ReferenceFileDocument>(isPresented: Binding<Bool>, document: D?, contentTypes: [UTType] = [], defaultFilename: String? = nil,
                                                                   onCompletion: @escaping (Result<URL, any Error>) -> Void, onCancellation: @escaping () -> Void = {}) -> some View {
        documents(isPresented, count: document == nil ? 0 : 1, one(onCompletion), onCancellation) { try write(document!, contentTypes, defaultFilename, into: $1) }
    }
    nonisolated public func fileExporter<C: Collection>(isPresented: Binding<Bool>, documents: C, contentType: UTType, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View where C.Element: FileDocument {
        fileExporter(isPresented: isPresented, documents: documents, contentTypes: [contentType], onCompletion: onCompletion, onCancellation: {})
    }
    nonisolated public func fileExporter<C: Collection>(isPresented: Binding<Bool>, documents: C, contentType: UTType, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View where C.Element: ReferenceFileDocument {
        fileExporter(isPresented: isPresented, documents: documents, contentTypes: [contentType], onCompletion: onCompletion, onCancellation: {})
    }
    nonisolated public func fileExporter<C: Collection>(isPresented: Binding<Bool>, documents: C, contentTypes: [UTType] = [], onCompletion: @escaping (Result<[URL], any Error>) -> Void,
                                                        onCancellation: @escaping () -> Void = {}) -> some View where C.Element: FileDocument {
        let all = Array(documents)
        return self.documents(isPresented, count: all.count, onCompletion, onCancellation) { try write(all[$0], contentTypes, nil, into: $1) }
    }
    nonisolated public func fileExporter<C: Collection>(isPresented: Binding<Bool>, documents: C, contentTypes: [UTType] = [], onCompletion: @escaping (Result<[URL], any Error>) -> Void,
                                                        onCancellation: @escaping () -> Void = {}) -> some View where C.Element: ReferenceFileDocument {
        let all = Array(documents)
        return self.documents(isPresented, count: all.count, onCompletion, onCancellation) { try write(all[$0], contentTypes, nil, into: $1) }
    }
    nonisolated public func fileExporter<T: Transferable>(isPresented: Binding<Bool>, item: T?, contentTypes: [UTType] = [], defaultFilename: String? = nil,
                                                          onCompletion: @escaping (Result<URL, any Error>) -> Void, onCancellation: @escaping () -> Void = {}) -> some View {
        exporter(isPresented, count: item == nil ? 0 : 1, one(onCompletion), onCancellation) { _, folder in
            let file = try await item!.export(to: folder, contentType: contentTypes.isEmpty ? nil : type(contentTypes, item!.exportedContentTypes()))
            guard var name = defaultFilename else { return file }
            if !name.contains("."), !file.pathExtension.isEmpty { name += "." + file.pathExtension }
            let named = try newFolder().appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
            try FileManager.default.moveItem(at: file, to: named)
            return named
        }
    }
    nonisolated public func fileExporter<C: Collection, T: Transferable>(isPresented: Binding<Bool>, items: C, contentTypes: [UTType] = [], onCompletion: @escaping (Result<[URL], any Error>) -> Void,
                                                                         onCancellation: @escaping () -> Void = {}) -> some View where T == C.Element {
        let all = Array(items)
        return exporter(isPresented, count: all.count, onCompletion, onCancellation) { index, folder in
            try await all[index].export(to: folder, contentType: contentTypes.isEmpty ? nil : type(contentTypes, all[index].exportedContentTypes()))
        }
    }
}
