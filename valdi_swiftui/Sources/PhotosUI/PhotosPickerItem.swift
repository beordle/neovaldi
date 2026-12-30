import HostServices
import SwiftUI

/// Stands for a photo or a video that the user picked, until the app loads it.
public struct PhotosPickerItem: Equatable, Hashable, Sendable {
    /// Which encoding of an item comes, where there are several.
    public struct EncodingDisambiguationPolicy: Hashable, Sendable {
        let isCompatible: Bool
        private let name: String
        public static let automatic = Self(isCompatible: false, name: "automatic"), current = Self(isCompatible: false, name: "current")
        /// The one that the most apps read: a JPEG of what is not one of the common kinds, if the browser can read it.
        public static let compatible = Self(isCompatible: true, name: "compatible")
    }

    private let photo: GivenPhoto?
    /// Tells a photo from others, and is the same when the user picks it again. Nil if the picker was made without a photo library.
    public let itemIdentifier: String?
    /// An item that has nothing in it yet.
    public init(itemIdentifier: String) { (photo, self.itemIdentifier) = (nil, itemIdentifier) }
    init(_ photo: GivenPhoto, knowsLibrary: Bool) { (self.photo, itemIdentifier) = (photo, knowsLibrary ? photo.identifier : nil) }

    /// The one that is the best comes first.
    public var supportedContentTypes: [UTType] { photo?.supportedContentTypes ?? [] }

    public static func == (a: Self, b: Self) -> Bool { a.itemIdentifier == b.itemIdentifier && (a.itemIdentifier != nil || a.photo?.id == b.photo?.id) }
    public func hash(into hasher: inout Hasher) { if let itemIdentifier { hasher.combine(itemIdentifier) } else { hasher.combine(photo?.id) } }

    /// Nil if it has no form that the type is made of.
    public func loadTransferable<T: Transferable>(type: T.Type) async throws -> sending T? { try await load(type) { _ in } }
    @discardableResult @preconcurrency public func loadTransferable<T: Transferable>(type: T.Type, completionHandler: @escaping @Sendable (Result<T?, any Error>) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 100)
        let task = Task {
            let result: Result<T?, any Error>
            do { result = .success(try await load(type) { progress.completedUnitCount = Int64($0 * 99) }) } catch { result = .failure(error) }
            progress.completedUnitCount = 100
            completionHandler(result)
        }
        progress.cancellationHandler = { task.cancel() }
        return progress
    }
    private func load<T: Transferable>(_ type: T.Type, _ progress: @escaping @MainActor @Sendable (Double) -> Void) async throws -> T? {
        let wanted = T.importedContentTypes()
        guard let photo, let form = photo.supportedContentTypes.first(where: { form in wanted.contains { form.conforms(to: $0) } }) else { return nil }
        let file = try await photo.load(form, progress: progress)
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        return try await T(_importingForNow: file, contentType: form)
    }
}
