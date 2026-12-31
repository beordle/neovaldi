import NeoValdiHost
import Specimens
import SwiftUI
import UIKit

@main struct DemoApp: App {
    init() {
        if ProcessInfo.processInfo.arguments.contains("list") { print("specimens " + Specimen.all.map(\.id).joined(separator: " ")) }
    }
    var body: some Scene {
        WindowGroup {
            if LooksView.isAskedFor { LooksView() } else if LightLooksView.isAskedFor { LightLooksView() } else if let gallery = Gallery.asked { gallery.page } else if let specimen = Specimen.asked {
                SpecimenView(specimen) { print("places \($0)") }
            } else { DemoTabs() }
        }
        .commands { AssistedCommands() }
    }
}

struct DemoTabs: View {
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            Tab("队列", systemImage: "square.stack.3d.up", value: 0) { DemoView() }
            Tab("文件", systemImage: "folder", value: 1) { FilesView() }
            Tab("模型", systemImage: "cube", value: 2) { PlateView() }
        }
    }
}

@Observable final class PrintQueue {
    struct Job: Identifiable { let id: Int; var name: String; var isDone = false }
    var jobs = [Job(id: 1, name: "齿轮盒"), Job(id: 2, name: "手机支架")]
    private var last = 2
    func add(_ name: String) {
        last += 1
        jobs.append(Job(id: last, name: name))
    }
    func remove(_ id: Int) { jobs.removeAll { $0.id == id } }
}

struct DemoView: View {
    @State private var queue = PrintQueue()
    @State private var name = ""
    @State private var layer = 40.0
    @State private var showsPreview = true
    @State private var material = "PLA"
    @State private var quality = 1
    @State private var isAskingToClear = false
    @State private var showsAbout = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("新任务的名字", text: $name).onSubmit(add)
                        Button("添加", systemImage: "plus", action: add).disabled(name.isEmpty)
                    }
                    ForEach($queue.jobs) { $job in JobRow(job: $job) { withAnimation { queue.remove(job.id) } } }
                } header: { Text("任务") } footer: { Text("共 \(queue.jobs.count) 个，完成 \(queue.jobs.filter(\.isDone).count) 个") }

                Section("设置") {
                    Picker("材料", selection: $material) { ForEach(["PLA", "PETG", "ABS", "TPU"], id: \.self) { Text($0) } }
                    Picker("质量", selection: $quality) { Text("快").tag(0); Text("标准").tag(1); Text("精细").tag(2) }.pickerStyle(.segmented)
                }

                Section("预览") {
                    Toggle("显示层预览", isOn: $showsPreview.animation())
                    if showsPreview { LayerPreview(layer: $layer) }
                }
            }
            .navigationTitle("打印队列").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("清空", role: .destructive) { isAskingToClear = true }.disabled(queue.jobs.isEmpty) }
                ToolbarItem(placement: .primaryAction) { Button { showsAbout = true } label: { Image(systemName: "info.circle") }.accessibilityIdentifier("about") }
            }
            .alert("清空队列？", isPresented: $isAskingToClear) {
                Button("清空", role: .destructive) { withAnimation { queue.jobs = [] } }
                Button("取消", role: .cancel) {}
            } message: { Text("\(queue.jobs.count) 个任务会被删除。") }
            .sheet(isPresented: $showsAbout) { AboutSheet() }
        }
    }

    private func add() {
        guard !name.isEmpty else { return }
        withAnimation { queue.add(name) }
        name = ""
    }
}

struct AboutSheet: View {
    /// A file of a picture: two pixels in a color that nothing else here has.
    private static let swatch = UIImage(data: Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAADUlEQVR4nGP4z/AfiAAN+QP9Wkb9ewAAAABJRU5ErkJggg==")!)!.cgImage!
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                LabeledContent("界面", value: "SwiftUI")
                LabeledContent("画面", value: "NeoValdi")
                LabeledContent("图片") { Image(decorative: Self.swatch, scale: 1).resizable().frame(width: 60, height: 30) }
            }
            .navigationTitle("关于").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct JobRow: View {
    @Binding var job: PrintQueue.Job
    let remove: () -> Void
    @State private var copies = 1
    var body: some View {
        HStack(spacing: 12) {
            Circle().stroke(job.isDone ? Color.green : .gray, lineWidth: 2).frame(width: 22, height: 22)
                .overlay { if job.isDone { Circle().fill(.green).padding(5) } }
                .onTapGesture { job.isDone.toggle() }
            Text(job.name).strikethrough(job.isDone).foregroundStyle(job.isDone ? .secondary : .primary)
            Spacer()
            Button("×\(copies)") { copies += 1 }.buttonStyle(.bordered).controlSize(.small)
            Button(role: .destructive, action: remove) { Image(systemName: "trash") }.accessibilityIdentifier("remove \(job.name)")
        }
    }
}

struct LayerPreview: View {
    @Binding var layer: Double
    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.85))
                    LinearGradient(colors: [.orange, .pink], startPoint: .bottom, endPoint: .top)
                        .frame(width: proxy.size.width * 0.5, height: proxy.size.height * 0.8 * layer / 100)
                }
            }
            .frame(height: 140)
            HStack { Text("第 \(Int(layer)) 层").font(.footnote); Slider(value: $layer, in: 0...100, step: 1) { Text("层") } }
        }
    }
}
