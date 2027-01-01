import CoreTransferable
import HostServices
import SwiftUI

/// What the user can do with what an app shares.
@MainActor struct ActivityScreen: View {
    unowned let controller: UIActivityViewController
    @Environment(\.locale) private var locale
    @State private var isBusy = false
    @State private var shown: UIViewController?

    static func make(_ controller: UIActivityViewController) -> UIViewController { UIHostingController(rootView: ActivityScreen(controller: controller)) }
    private func word(_ english: String, _ chinese: String) -> String { locale.language.languageCode?.identifier == "zh" ? chinese : english }
    /// What is there for an activity; for none, what stands for it until one is chosen.
    private func items(_ type: UIActivity.ActivityType?) -> [Any] {
        controller._items.compactMap { item in
            guard let source = item as? any UIActivityItemSource else { return item }
            return type == nil ? source.activityViewControllerPlaceholderItem(controller) : source.activityViewController(controller, itemForActivityType: type)
        }
    }
    private func allows(_ type: UIActivity.ActivityType) -> Bool { controller.excludedActivityTypes?.contains(type) != true }

    var body: some View {
        let items = items(nil), parts = Parts(items)
        List {
            Section { Summary(parts: parts) }
            Section {
                if !parts.isEmpty {
                    row(word("Share…", "共享…"), "square.and.arrow.up") { share(.init("share")) }
                    if allows(.copyToPasteboard), parts.canBeCopied { row(word("Copy", "拷贝"), "doc.on.doc") { copy() } }
                    if allows(.saveToCameraRoll), !parts.pictures.isEmpty { row(word("Save Image", "存储图像"), "square.and.arrow.down") { keepPictures() } }
                    row(word("Save to Files", "存储到“文件”"), "folder") { save() }
                }
                ForEach(controller._activities.indices, id: \.self) { index in
                    let activity = controller._activities[index]
                    if activity.activityType.map(allows) ?? true, activity.canPerform(withActivityItems: items) {
                        Button { perform(activity) } label: { Label { Text(activity.activityTitle ?? "") } icon: { if let image = activity.activityImage { Image(uiImage: image).renderingMode(.template) } } }
                    }
                }
            }
        }
        .foregroundStyle(.primary).disabled(isBusy).frame(minWidth: 320, idealWidth: 360, minHeight: 300, idealHeight: 420)
        .sheet(isPresented: Binding { shown != nil } set: { if !$0 { shown = nil } }) { if let shown { Shown(controller: shown) } }
    }
    private func row(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View { Button(action: action) { Label(title, systemImage: symbol) } }

    /// What an app's own activity shows.
    private struct Shown: UIViewControllerRepresentable {
        let controller: UIViewController
        func makeUIViewController(context: Context) -> UIViewController { controller }
        func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
    }
    private func perform(_ activity: UIActivity) {
        activity.prepare(withActivityItems: items(activity.activityType))
        activity._finish = { [weak controller] done in
            shown = nil
            controller?._done(activity.activityType, done)
        }
        if let screen = activity.activityViewController { shown = screen } else { activity.perform() }
    }

    private func copy() {
        let parts = Parts(items(.copyToPasteboard))
        if let text = parts.lines { UIPasteboard.general.string = text } else { UIPasteboard.general.images = parts.pictures }
        controller._done(.copyToPasteboard, true)
    }
    private func keepPictures() {
        Parts(items(.saveToCameraRoll)).pictures.forEach { UIImageWriteToSavedPhotosAlbum($0, nil, nil, nil) }
        controller._done(.saveToCameraRoll, true)
    }
    private func save() { give(items(._save), ._save) { file in try await HostServices.ask("files.handOver", ["path": file.path, "shares": false]).read(Bool.self) } }
    private func share(_ type: UIActivity.ActivityType) {
        let items = items(type), parts = Parts(items)
        guard parts.hasFiles || parts.lines == nil else {
            var values: [String: Any] = ["title": subject(type) ?? parts.links.first?.host ?? ""]
            if parts.links.count == 1 { values["url"] = parts.links[0].absoluteString }
            values["text"] = (parts.texts + (parts.links.count == 1 ? [] : parts.links.map(\.absoluteString))).joined(separator: "\n")
            isBusy = true
            // Nothing may wait here: a browser shares only while it still counts what it does as the user's.
            return HostServices.call("files.shareText", values) { result in
                isBusy = false
                switch result {
                case .success(let answer): if (try? answer.read(Bool.self)) != false { controller._done(type, true) }
                case .failure: save()
                }
            }
        }
        give(items, type) { file in try await HostServices.ask("files.handOver", ["path": file.path, "shares": true]).read(Bool.self) }
    }
    private func subject(_ type: UIActivity.ActivityType) -> String? {
        controller._items.lazy.compactMap { ($0 as? any UIActivityItemSource)?.activityViewController(controller, subjectForActivityType: type) }.first { !$0.isEmpty }
    }
    /// Gives each as a file, and the texts as one.
    private func give(_ items: [Any], _ type: UIActivity.ActivityType, _ hand: @escaping (URL) async throws -> Bool) {
        let title = subject(type)
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                var isGiven = false
                for file in try await Parts(items).files(title) where try await hand(file) { isGiven = true }
                if isGiven { controller._done(type, true) }
            } catch { controller._done(type, false, error) }
        }
    }

    /// What is shared, by what can be done with it.
    struct Parts {
        var texts: [String] = [], links: [URL] = [], pictures: [UIImage] = [], ownFiles: [URL] = [], contents: [Data] = [], others: [any Transferable] = []
        init(_ items: [Any]) {
            for item in items {
                switch item {
                case let text as String: texts.append(text)
                case let text as NSAttributedString: texts.append(text.string)
                case let url as URL: if url.isFileURL { ownFiles.append(url) } else { links.append(url) }
                case let picture as UIImage: pictures.append(picture)
                case let data as Data: contents.append(data)
                case let other as any Transferable: others.append(other)
                default: break
                }
            }
        }
        var hasFiles: Bool { !pictures.isEmpty || !ownFiles.isEmpty || !contents.isEmpty || !others.isEmpty }
        var lines: String? { texts.isEmpty && links.isEmpty ? nil : (texts + links.map(\.absoluteString)).joined(separator: "\n") }
        var isEmpty: Bool { !hasFiles && lines == nil }
        var canBeCopied: Bool { lines != nil || !pictures.isEmpty }
        func files(_ title: String?) async throws -> [URL] {
            var all = ownFiles
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            func write(_ data: Data, _ name: String) throws {
                let file = folder.appendingPathComponent(name)
                try data.write(to: file)
                all.append(file)
            }
            func name(_ kind: String, _ index: Int, _ count: Int, _ ending: String) -> String {
                (title.map { String($0.map { "/\\:".contains($0) ? "-" : $0 }) } ?? kind) + (count > 1 ? " \(index + 1)" : "") + "." + ending
            }
            if let lines { try write(Data(lines.utf8), name("Text", 0, 1, "txt")) }
            for (index, picture) in pictures.enumerated() { if let data = picture.pngData() { try write(data, name("Image", index, pictures.count, "png")) } }
            for (index, data) in contents.enumerated() { try write(data, name("File", index, contents.count, Self.ending(data))) }
            for other in others { try await all.append(other.export(to: folder, contentType: nil)) }
            return all
        }
        private static func ending(_ data: Data) -> String {
            for (start, ending) in [([0x89, 0x50, 0x4E, 0x47], "png"), ([0xFF, 0xD8, 0xFF], "jpg"), ([0x25, 0x50, 0x44, 0x46], "pdf")] as [([UInt8], String)] where data.starts(with: start) { return ending }
            return "data"
        }
    }
    private struct Summary: View {
        let parts: Parts
        var body: some View {
            HStack(spacing: 12) {
                if let picture = parts.pictures.first { Image(uiImage: picture).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8)) } else {
                    Image(systemName: !parts.links.isEmpty ? "link" : !parts.texts.isEmpty ? "text.alignleft" : "doc").font(.title2).foregroundStyle(.secondary).frame(width: 44, height: 44)
                }
                VStack(alignment: .leading) {
                    if let text = parts.texts.first ?? parts.links.first.map({ $0.host ?? $0.absoluteString }) ?? parts.ownFiles.first?.lastPathComponent { Text(text).font(.headline).lineLimit(2) }
                    if !parts.texts.isEmpty, let link = parts.links.first { Text(link.host ?? link.absoluteString).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
        }
    }
}
