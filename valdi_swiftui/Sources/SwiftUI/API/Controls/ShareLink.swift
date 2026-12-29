import Foundation

/// What is shared looks like this where it is chosen whom to give it to. The systems that the engine hands files to
/// show a file by its name, so a text that is shared is called by the title.
public struct SharePreview<Image: Transferable, Icon: Transferable> {
    let title: String
    let image: Image?
    let icon: Icon?
    private init(_ title: Text, _ image: Image?, _ icon: Icon?) { (self.title, self.image, self.icon) = (title.text, image, icon) }
}
extension SharePreview {
    public init(_ title: Text, image: Image, icon: Icon) { self.init(title, image, icon) }
    public init(_ titleKey: LocalizedStringKey, image: Image, icon: Icon) { self.init(Text(titleKey), image, icon) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: Image, icon: Icon) { self.init(Text(title), image, icon) }
}
extension SharePreview where Icon == Never {
    public init(_ title: Text, image: Image) { self.init(title, image, nil) }
    public init(_ titleKey: LocalizedStringKey, image: Image) { self.init(Text(titleKey), image, nil) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: Image) { self.init(Text(title), image, nil) }
}
extension SharePreview where Image == Never {
    public init(_ title: Text, icon: Icon) { self.init(title, nil, icon) }
    public init(_ titleKey: LocalizedStringKey, icon: Icon) { self.init(Text(titleKey), nil, icon) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, icon: Icon) { self.init(Text(title), nil, icon) }
}
extension SharePreview where Image == Never, Icon == Never {
    public init(_ title: Text) { self.init(title, nil, nil) }
    public init(_ titleKey: LocalizedStringKey) { self.init(Text(titleKey), nil, nil) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S) { self.init(Text(title), nil, nil) }
}
extension Never: Transferable { public var _shared: _SharedItem { fatalError() } }

/// A file goes to the system's share sheet, a link is opened, a text becomes a file.
public struct ShareLink<Data: RandomAccessCollection, PreviewImage: Transferable, PreviewIcon: Transferable, Label: View>: View where Data.Element: Transferable {
    private nonisolated(unsafe) let items: Data
    private nonisolated(unsafe) let preview: ((Data.Element) -> SharePreview<PreviewImage, PreviewIcon>)?
    private nonisolated(unsafe) let label: Label
    @Environment(\.files) private var files
    @Environment(\.openURL) private var openURL

    nonisolated private init(_ items: Data, _ preview: ((Data.Element) -> SharePreview<PreviewImage, PreviewIcon>)?, label: Label) { (self.items, self.preview, self.label) = (items, preview, label) }
    @MainActor @preconcurrency public var body: some View {
        Button {
            for item in items {
                switch item._shared {
                case .file(let file): files?.backend.handOver(file, shares: true)
                case .link(let link): openURL(link)
                case .text(let text): _ = try? files?.save(Foundation.Data(text.utf8), Self.fileName(preview?(item).title) + ".txt")
                }
            }
        } label: { label }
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
        self.init(CollectionOfOne(item), nil, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(item: String, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data == CollectionOfOne<String> {
        self.init(CollectionOfOne(item), nil, label: label())
    }
    nonisolated public init(item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), nil, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data == CollectionOfOne<URL> {
        self.init(CollectionOfOne(item), nil, label: label())
    }
}
extension ShareLink where PreviewImage == Never, PreviewIcon == Never {
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == String, Label == DefaultShareLinkLabel {
        self.init(items, nil, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data.Element == String {
        self.init(items, nil, label: label())
    }
}
extension ShareLink where PreviewImage == Never, PreviewIcon == Never {
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil) where Data.Element == URL, Label == DefaultShareLinkLabel {
        self.init(items, nil, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where Data.Element == URL {
        self.init(items, nil, label: label())
    }
}
extension ShareLink {
    nonisolated public init<I: Transferable>(item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init<I: Transferable>(_ title: Text, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init<I: Transferable>(_ titleKey: LocalizedStringKey, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, I: Transferable>(_ title: S, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>) where Data == CollectionOfOne<I>, Label == DefaultShareLinkLabel {
        self.init(CollectionOfOne(item), { _ in preview }, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init<I: Transferable>(item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PreviewImage, PreviewIcon>, @ViewBuilder label: () -> Label) where Data == CollectionOfOne<I> {
        self.init(CollectionOfOne(item), { _ in preview }, label: label())
    }
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, label: DefaultShareLinkLabel(title: nil))
    }
    nonisolated public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, label: DefaultShareLinkLabel(title: title))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>) where Label == DefaultShareLinkLabel {
        self.init(items, preview, label: DefaultShareLinkLabel(title: Text(title)))
    }
    nonisolated public init(items: Data, subject: Text? = nil, message: Text? = nil, preview: @escaping (Data.Element) -> SharePreview<PreviewImage, PreviewIcon>, @ViewBuilder label: () -> Label) {
        self.init(items, preview, label: label())
    }
}
