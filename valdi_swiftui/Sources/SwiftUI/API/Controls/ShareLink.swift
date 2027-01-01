import Foundation
import HostServices

/// What is shared is called this. The engine hands a file to the system, which shows it by its name and has no place for a picture.
public struct SharePreview<Image: Transferable, Icon: Transferable> { let title: String }
extension SharePreview where Image == Never, Icon == Never {
    public init(_ title: Text) { self.init(title: title.text) }
    public init(_ titleKey: LocalizedStringKey) { self.init(title: Text(titleKey).text) }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource) { self.init(title: Text(titleResource).text) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S) { self.init(title: String(title)) }
}
extension SharePreview where Icon == Never {
    public init(_ title: Text, image: Image) { self.init(title: title.text) }
    public init(_ titleKey: LocalizedStringKey, image: Image) { self.init(title: Text(titleKey).text) }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: Image) { self.init(title: Text(titleResource).text) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: Image) { self.init(title: String(title)) }
}
extension SharePreview where Image == Never {
    public init(_ title: Text, icon: Icon) { self.init(title: title.text) }
    public init(_ titleKey: LocalizedStringKey, icon: Icon) { self.init(title: Text(titleKey).text) }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, icon: Icon) { self.init(title: Text(titleResource).text) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, icon: Icon) { self.init(title: String(title)) }
}
extension SharePreview {
    public init(_ title: Text, image: Image, icon: Icon) { self.init(title: title.text) }
    public init(_ titleKey: LocalizedStringKey, image: Image, icon: Icon) { self.init(title: Text(titleKey).text) }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: Image, icon: Icon) { self.init(title: Text(titleResource).text) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: Image, icon: Icon) { self.init(title: String(title)) }
}

/// Opens the system's share sheet, where the browser has one: a file goes as it is, and links and texts go together with the message, called by the subject.
/// Elsewhere the user gets the file, or the texts as one document.
public struct ShareLink<Data: RandomAccessCollection, PreviewImage: Transferable, PreviewIcon: Transferable, Label: View>: View where Data.Element: Transferable {
    private nonisolated(unsafe) let items: Data
    private nonisolated(unsafe) let preview: ((Data.Element) -> SharePreview<PreviewImage, PreviewIcon>)?
    private let subject, message: Text?
    private nonisolated(unsafe) let label: Label
    @Environment(\.files) private var files

    nonisolated private init(_ items: Data, _ preview: ((Data.Element) -> SharePreview<PreviewImage, PreviewIcon>)?, _ subject: Text?, _ message: Text?, label: Label) {
        (self.items, self.preview, self.subject, self.message, self.label) = (items, preview, subject, message, label)
    }
    @MainActor @preconcurrency public var body: some View { Button(action: share) { label } }
    private func share() {
        var lines: [String] = [], links: [URL] = [], title = subject?.text
        for item in items {
            switch item {
            case let file as URL where file.isFileURL: files?.backend.handOver(file, shares: true)
            case let link as URL:
                lines.append(link.absoluteString)
                links.append(link)
                title = title ?? preview?(item).title ?? link.host
            case let text as String:
                lines.append(text)
                title = title ?? preview?(item).title
            default:
                // An item of the app's becomes the file that it says it is.
                _ = Task { [files] in
                    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try await files?.backend.handOver(item.export(to: folder, contentType: nil), shares: true)
                }
            }
        }
        if let message, !lines.isEmpty { lines.insert(message.text, at: 0) }
        guard !lines.isEmpty else { return }
        var values: [String: Any] = ["title": title ?? ""]
        // One link is given as such, so that the other app can show what it leads to.
        if links.count == 1 { values["url"] = links[0].absoluteString }
        values["text"] = lines.filter { links.count != 1 || $0 != links[0].absoluteString }.joined(separator: "\n")
        HostServices.call("files.shareText", values) { [files] in
            if case .failure = $0 { _ = try? files?.save(Foundation.Data(lines.joined(separator: "\n").utf8), Self.fileName(title) + ".txt", shares: true) }
        }
    }
    private static func fileName(_ title: String?) -> String {
        let name = (title ?? "").map { "/\\:".contains($0) ? "-" : String($0) }.joined()
        return name.isEmpty ? "text" : name
    }
}
/// The title of a share button, or the word for it, beside the symbol for sharing.
public struct DefaultShareLinkLabel: View {
    let title: Text?
    @Environment(\.locale) private var locale
    @MainActor @preconcurrency public var body: some View {
        Label { title ?? Text(verbatim: locale.identifier.hasPrefix("zh") ? "共享…" : "Share…") } icon: { Image(systemName: "square.and.arrow.up") }
    }
}

extension ShareLink where PreviewImage == Never, PreviewIcon == Never {
    nonisolated public init(item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(item: String, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data == CollectionOfOne<String> {
        self.init(CollectionOfOne(item), nil, subject, message, label: label())
    }
    nonisolated public init(item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, subject, message, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data == CollectionOfOne<URL> {
        self.init(CollectionOfOne(item), nil, subject, message, label: label())
    }
}
extension ShareLink where PreviewImage == Never, PreviewIcon == Never {
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data.Element == String {
        self.init(items, nil, subject, message, label: label())
    }
}
extension ShareLink where PreviewImage == Never, PreviewIcon == Never {
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, subject, message, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data.Element == URL {
        self.init(items, nil, subject, message, label: label())
    }
}
extension ShareLink {
    nonisolated public init<I: Transferable>(item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, subject, message, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init<I: Transferable>(_ title: Text, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, subject, message, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init<I: Transferable>(_ titleKey: LocalizedStringKey, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, subject, message, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init<I: Transferable>(_ titleResource: LocalizedStringResource, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, subject, message, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, I: Transferable>(_ title: S, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, subject, message, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init<I: Transferable>(item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>, @ViewBuilder label: () -> Label) where Data == CollectionOfOne<I> {
        self.init(CollectionOfOne(item), { _ in preview }, subject, message, label: label())
    }
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, subject, message, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, subject, message, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, subject, message, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, subject, message, label: DefaultShareLinkLabel(title: Text(titleResource)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, subject, message, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>, @ViewBuilder label: () -> Label) {
        self.init(items, preview, subject, message, label: label())
    }
}
