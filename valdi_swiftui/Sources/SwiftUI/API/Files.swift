import Foundation
import UniformTypeIdentifiers

/// The content of a file that a document is read from or written to.
public class FileWrapper {
    public let regularFileContents: Data?
    public var preferredFilename: String?
    public init(regularFileWithContents contents: Data) { regularFileContents = contents }
    public init(url: URL) throws {
        regularFileContents = try Data(contentsOf: url)
        preferredFilename = url.lastPathComponent
    }
}

public protocol FileDocument {
    typealias ReadConfiguration = FileDocumentReadConfiguration
    typealias WriteConfiguration = FileDocumentWriteConfiguration
    static var readableContentTypes: [UTType] { get }
    static var writableContentTypes: [UTType] { get }
    init(configuration: ReadConfiguration) throws
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper
}
extension FileDocument { public static var writableContentTypes: [UTType] { readableContentTypes } }
public struct FileDocumentReadConfiguration {
    public let contentType: UTType
    public let file: FileWrapper
}
public struct FileDocumentWriteConfiguration {
    public let contentType: UTType
    public let existingFile: FileWrapper?
}

/// The way from a view to the files of the user.
@MainActor struct FileAccess {
    unowned let backend: any ElementBackend

    /// Writes a file of its own, whatever else has the name, and gives it to the user.
    func save(_ content: Data, _ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A name is one part of a path.
        let file = folder.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
        try content.write(to: file)
        backend.handOver(file, shares: false)
        return file
    }
}
private enum FilesKey: EnvironmentKey { static var defaultValue: FileAccess? { nil } }
extension EnvironmentValues { var files: FileAccess? { get { self[FilesKey.self] } set { self[FilesKey.self] = newValue } } }

/// Does something once for every time that a binding becomes true.
private struct Asking: ViewModifier {
    let isPresented: Binding<Bool>
    nonisolated(unsafe) let ask: @MainActor (FileAccess) -> Void
    @Environment(\.files) private var files
    nonisolated init(isPresented: Binding<Bool>, ask: @escaping @MainActor (FileAccess) -> Void) {
        self.isPresented = isPresented
        self.ask = ask
    }
    func body(content: Content) -> some View {
        content.onChange(of: isPresented.wrappedValue, initial: true) { _, isAsked in if isAsked, let files { ask(files) } }
    }
}
extension View {
    /// The user chooses files. They are the app's to read until it is closed.
    nonisolated public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool,
                                         onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: allowedContentTypes, allowsMultipleSelection: allowsMultipleSelection, onCompletion: onCompletion, onCancellation: {})
    }
    nonisolated public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool,
                                         onCompletion: @escaping (Result<[URL], any Error>) -> Void, onCancellation: @escaping () -> Void) -> some View {
        // Any file is one of these: then no ending is asked for.
        let isAny = allowedContentTypes.contains { $0 == .data || $0 == .item || $0 == .content }
        var extensions: [String] = []
        for ending in isAny ? [] : allowedContentTypes.flatMap(\._filenameExtensions) where !extensions.contains(ending) { extensions.append(ending) }
        return modifier(Asking(isPresented: isPresented) { [extensions] files in
            files.backend.chooseFiles(extensions: extensions, allowsMultiple: allowsMultipleSelection) { chosen in
                isPresented.wrappedValue = false
                if chosen.isEmpty { onCancellation() } else { onCompletion(.success(chosen)) }
            }
        })
    }
    nonisolated public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: allowedContentTypes, allowsMultipleSelection: false) { result in onCompletion(result.map { $0[0] }) }
    }
    /// The user gets the document as a file. Where to keep it is between them and the system, so nothing says whether they did.
    nonisolated public func fileExporter<D: FileDocument>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil,
                                                          onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
        modifier(Asking(isPresented: isPresented) { files in
            guard let document else { return }
            isPresented.wrappedValue = false
            onCompletion(Result {
                let wrapper = try document.fileWrapper(configuration: FileDocumentWriteConfiguration(contentType: contentType, existingFile: nil))
                var name = defaultFilename ?? wrapper.preferredFilename ?? "Untitled"
                if !name.contains("."), let ending = contentType.preferredFilenameExtension { name += "." + ending }
                return try files.save(wrapper.regularFileContents ?? Data(), name)
            })
        })
    }
}

/// A file goes to the system's share sheet, a link is opened, a text becomes a file.
public struct ShareLink<Label: View>: View {
    let item: any Transferable
    nonisolated(unsafe) let label: Label
    @Environment(\.files) private var files
    @Environment(\.openURL) private var openURL
    nonisolated public init<I: Transferable>(item: I, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) {
        self.item = item
        self.label = label()
    }
    public var body: some View {
        Button {
            switch item {
            case let file as URL where file.isFileURL: files?.backend.handOver(file, shares: true)
            case let link as URL: openURL(link)
            case let text as String: _ = try? files?.save(Data(text.utf8), "text.txt")
            default:
                _ = Task {
                    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try await files?.backend.handOver(item.export(to: folder, contentType: nil), shares: true)
                }
            }
        } label: { label }
    }
}
extension ShareLink where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init<S: StringProtocol, I: Transferable>(_ title: S, item: I, subject: Text? = nil, message: Text? = nil) {
        self.init(item: item, subject: subject, message: message) { SwiftUI.Label(title, systemImage: "square.and.arrow.up") }
    }
}
