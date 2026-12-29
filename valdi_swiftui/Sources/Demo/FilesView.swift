import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Files of the user: they hand some in, look at one, and get a list of them back.
struct FilesView: View {
    struct Entry: Identifiable, Hashable { let id: Int; let name: String; let size: Int }
    @State private var entries = [Entry(id: 1, name: "底座.stl", size: 1204), Entry(id: 2, name: "外壳.3mf", size: 88000)]
    @State private var shown: Entry?
    @State private var search = ""
    @State private var isImporting = false
    @State private var isExporting = false
    @State private var color = Color.orange

    private var found: [Entry] { entries.filter { search.isEmpty || $0.name.contains(search) } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(found) { entry in
                        Button { shown = entry } label: { LabeledContent(entry.name, value: "\(entry.size) 字节").contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        let gone = offsets.map { found[$0].id }
                        entries.removeAll { gone.contains($0.id) }
                    }
                } footer: { Text("向左滑一行可以删除，点一行看详情。") }
                Section { ColorPicker("标记颜色", selection: $color, supportsOpacity: false) }
            }
            .searchable(text: $search, prompt: "搜索文件")
            .navigationTitle("文件").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("导出清单") { isExporting = true } }
                ToolbarItem(placement: .primaryAction) { Button("导入") { isImporting = true } }
            }
            .navigationDestination(item: $shown) { FileDetail(entry: $0, color: color) }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [UTType(filenameExtension: "stl")!, .plainText], allowsMultipleSelection: true) { result in
            for file in (try? result.get()) ?? [] { add(file) }
        }
        .fileExporter(isPresented: $isExporting, document: ListDocument(text: entries.map(\.name).joined(separator: "\n")), contentType: .plainText, defaultFilename: "files") { _ in }
        .onOpenURL(perform: add)
    }
    private func add(_ file: URL) {
        guard let content = try? Data(contentsOf: file) else { return }
        withAnimation { entries.append(Entry(id: (entries.map(\.id).max() ?? 0) + 1, name: file.lastPathComponent, size: content.count)) }
    }
}

private struct FileDetail: View {
    let entry: FilesView.Entry
    let color: Color
    @State private var turn = 0.0
    var body: some View {
        VStack(spacing: 20) {
            Canvas { context, size in
                let box = CGRect(origin: .zero, size: size).insetBy(dx: 20, dy: 20)
                context.stroke(Path(roundedRect: box, cornerRadius: 24), with: .color(.gray), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                context.fill(Path(ellipseIn: box.insetBy(dx: 30, dy: 30)), with: .color(color))
            }
            .frame(width: 220, height: 220).rotationEffect(.degrees(turn))
            Text(entry.name).font(.title2.weight(.semibold)).lineLimit(1).truncationMode(.middle)
            Text("\(entry.size) 字节").foregroundStyle(.secondary)
            Button("转一下") { withAnimation(.bouncy) { turn += 45 } }.buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [color.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
        .navigationTitle(entry.name).navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }
}

private struct ListDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    let text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
}
