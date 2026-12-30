@_exported import SwiftUI
import AVKit
import HostServices

extension View {
    /// Shows a file over everything while there is one. The app has none again when the user leaves it.
    nonisolated public func quickLookPreview(_ item: Binding<URL?>) -> some View { modifier(PreviewModifier(selection: item) { [$0] }) }
    /// One of several, between which the user goes on.
    nonisolated public func quickLookPreview<Items: RandomAccessCollection>(_ selection: Binding<Items.Element?>, in items: Items) -> some View where Items.Element == URL {
        nonisolated(unsafe) let items = items
        return modifier(PreviewModifier(selection: selection) { items.contains($0) ? Array(items) : [$0] })
    }
}
private struct PreviewModifier: ViewModifier {
    @Binding var selection: URL?
    let items: (URL) -> [URL]
    nonisolated init(selection: Binding<URL?>, items: @escaping (URL) -> [URL]) { (_selection, self.items) = (selection, items) }
    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: Binding { selection != nil } set: { if !$0 { selection = nil } }) {
            if let chosen = selection {
                let all = items(chosen)
                PreviewScreen(files: all.map { PreviewFile(url: $0) }, index: Binding { selection.flatMap(all.firstIndex(of:)) ?? 0 } set: { selection = all[$0] }) { selection = nil }
            }
        }
    }
}

/// Something to look at.
@MainActor struct PreviewFile {
    enum Kind { case picture, video, sound, text, page, pdf, other }
    let url: URL?, title: String, kind: Kind
    init(url: URL?, title: String? = nil) {
        self.url = url
        self.title = title ?? url?.deletingPathExtension().lastPathComponent ?? ""
        kind = Self.kind(url)
    }
    static func kind(_ url: URL?) -> Kind {
        guard let url, let type = UTType(filenameExtension: url.pathExtension) else { return .other }
        if type.conforms(to: .image) { return .picture }
        if type.conforms(to: .movie) { return .video }
        if type.conforms(to: .audio) { return type.conforms(to: .midi) ? .other : .sound }
        if type.conforms(to: .html) { return .page }
        if type.conforms(to: .pdf) { return showsPDF ? .pdf : .other }
        return type.conforms(to: .text) ? .text : .other
    }
    /// Whether the browser has a viewer for them that works in a page.
    static let showsPDF: Bool = {
        struct Known: Decodable { let showsPDF: Bool }
        return (try? HostServices.now("document.known")?.read(Known.self))?.showsPDF ?? false
    }()
}

struct PreviewScreen: View {
    let files: [PreviewFile]
    @Binding var index: Int
    /// Goes up when a file is another than it was.
    var changes = 0
    let done: (() -> Void)?
    @Environment(\.locale) private var locale
    private var isChinese: Bool { locale.language.languageCode?.identifier == "zh" }

    var body: some View {
        NavigationStack {
            Group { if files.indices.contains(index) { PreviewContent(file: files[index]).id([index, changes]) } else { ContentUnavailableView(isChinese ? "没有文件" : "No File", systemImage: "doc") } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(files.indices.contains(index) ? files[index].title : "").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if let done { ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "完成" : "Done", action: done) } }
                    if files.indices.contains(index), let url = files[index].url { ToolbarItem(placement: .primaryAction) { ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel(isChinese ? "共享" : "Share") } }
                    if files.count > 1 {
                        ToolbarItemGroup(placement: .bottomBar) {
                            Button { index -= 1 } label: { Image(systemName: "chevron.left") }.disabled(index <= 0).accessibilityLabel(isChinese ? "上一个" : "Previous")
                            Spacer()
                            Text(isChinese ? "第 \(index + 1) 个，共 \(files.count) 个" : "\(index + 1) of \(files.count)").font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                            Button { index += 1 } label: { Image(systemName: "chevron.right") }.disabled(index >= files.count - 1).accessibilityLabel(isChinese ? "下一个" : "Next")
                        }
                    }
                }
        }
    }
}

private struct PreviewContent: View {
    let file: PreviewFile
    var body: some View {
        if let url = file.url, url.isFileURL, FileManager.default.fileExists(atPath: url.path) {
            switch file.kind {
            case .picture: PicturePreview(url: url, title: file.title)
            case .video, .sound: MediaPreview(url: url)
            case .text: TextPreview(url: url)
            case .page: DocumentPreview(url: url, type: "text/html", title: file.title)
            case .pdf: DocumentPreview(url: url, type: "application/pdf", title: file.title)
            case .other: FileCard(url: url)
            }
        } else { FileCard(url: file.url) }
    }
}

/// What a file is, for one that cannot be shown.
private struct FileCard: View {
    let url: URL?
    @Environment(\.locale) private var locale
    private var isChinese: Bool { locale.language.languageCode?.identifier == "zh" }
    private var size: Int? { url.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? NSNumber }?.intValue }
    var body: some View {
        ContentUnavailableView {
            Label(url?.lastPathComponent ?? (isChinese ? "没有文件" : "No File"), systemImage: "doc")
        } description: {
            Text(size.map { ByteCountFormatStyle(style: .file, locale: locale).format(Int64($0)) } ?? (isChinese ? "找不到此文件。" : "The file is not there."))
            if size != nil { Text(isChinese ? "这里不能显示这种文件。" : "This kind of file cannot be shown here.") }
        } actions: { if let url, size != nil { ShareLink(item: url) { Text(isChinese ? "共享…" : "Share…") }.buttonStyle(.bordered) } }
    }
}

private struct PicturePreview: View {
    let url: URL, title: String
    @State private var picture: UIImage?
    @State private var isRead = false
    @State private var zoom = 1.0
    @State private var offset = CGSize.zero
    @State private var before: (zoom: Double, offset: CGSize)?
    var body: some View {
        GeometryReader { place in
            Group {
                if let picture {
                    Image(uiImage: picture).resizable().scaledToFit().accessibilityLabel(title)
                        .frame(width: place.size.width, height: place.size.height).scaleEffect(zoom).offset(offset)
                } else if isRead { FileCard(url: url) } else { ProgressView() }
            }
            .frame(width: place.size.width, height: place.size.height).contentShape(Rectangle()).clipped()
            .gesture(MagnifyGesture().onChanged { change(place.size, $0.magnification, .zero) }.onEnded { _ in before = nil }
                .simultaneously(with: DragGesture().onChanged { if zoom > 1 { change(place.size, 1, $0.translation) } }.onEnded { _ in before = nil }))
            .onTapGesture(count: 2) { withAnimation(.snappy) { (zoom, offset) = (zoom > 1 ? 1 : 2.5, .zero) } }
        }
        .onAppear { (picture, isRead) = (UIImage(contentsOfFile: url.path), true) }
    }
    /// From where it was when the fingers came.
    private func change(_ size: CGSize, _ by: Double, _ move: CGSize) {
        let from = before ?? (zoom, offset)
        before = from
        if by != 1 { zoom = min(max(from.zoom * by, 1), 10) }
        // It does not leave the screen.
        let room = CGSize(width: size.width * (zoom - 1) / 2, height: size.height * (zoom - 1) / 2)
        offset = CGSize(width: min(max(from.offset.width + move.width, -room.width), room.width), height: min(max(from.offset.height + move.height, -room.height), room.height))
    }
}

private struct MediaPreview: View {
    let url: URL
    @State private var player: AVPlayer?
    var body: some View {
        VideoPlayer(player: player)
            .onAppear { player = player ?? AVPlayer(url: url) }
            .onDisappear { player?.pause() }
    }
}

private struct TextPreview: View {
    let url: URL
    @State private var text: String?
    @State private var isRead = false
    /// More is not laid out at once.
    private static let most = 200_000
    var body: some View {
        Group {
            if let text { ScrollView { Text(verbatim: text).font(.system(.footnote, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() } } else if isRead { FileCard(url: url) } else { ProgressView() }
        }
        .onAppear {
            guard let data = try? Data(contentsOf: url) else { return isRead = true }
            let whole = String(data: data, encoding: .utf8) ?? (data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) ? String(data: data, encoding: .utf16) : nil) ?? String(data: data, encoding: .isoLatin1)
            text = whole.map { $0.count > Self.most ? $0.prefix(Self.most) + "\n…" : $0 }
            isRead = true
        }
    }
}

/// A file in the browser's own viewer, which stands over the page where this is.
private struct DocumentPreview: View {
    let url: URL, type: String, title: String
    @State private var call: HostCall?
    @State private var hasFailed = false
    var body: some View {
        Group { if hasFailed { FileCard(url: url) } else { Color.white } }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { show($0) }
            .onDisappear { call = nil }
    }
    private func show(_ frame: CGRect) {
        guard frame.width > 0, frame.height > 0 else { return }
        let place = [frame.minX, frame.minY, frame.width, frame.height].map(Double.init)
        if let call { return HostServices.tell("document.move", ["document": call.number, "place": place]) }
        call = HostServices.call("document.show", ["path": url.path, "type": type, "title": title, "place": place]) { if case .failed = $0 { hasFailed = true } }
    }
}
