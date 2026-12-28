import NeoValdiHost
import SwiftUI

@main struct DemoApp: App {
    var body: some Scene { WindowGroup { DemoView() } }
}

@Observable final class PrintQueue {
    struct Job: Identifiable { let id: Int; var name: String; var isDone = false }
    var jobs = [Job(id: 1, name: "齿轮盒"), Job(id: 2, name: "手机支架")]
    private var last = 2
    func add(_ name: String) {
        last += 1
        jobs.append(Job(id: last, name: name))
    }
}

struct DemoView: View {
    @State private var queue = PrintQueue()
    @State private var name = ""
    @State private var layer = 40.0
    @State private var showsDetails = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    Text("打印队列").font(.largeTitle).bold()
                    Spacer()
                    Text("\(queue.jobs.count) 个").foregroundStyle(.secondary)
                }
                HStack {
                    TextField("新任务的名字", text: $name).onSubmit(add).padding(10).background(.gray.opacity(0.15), in: .rect(cornerRadius: 10))
                    Button("添加", action: add).buttonStyle(.borderedProminent).disabled(name.isEmpty)
                }
                VStack(spacing: 0) {
                    ForEach($queue.jobs) { $job in
                        JobRow(job: $job) { withAnimation { queue.jobs.removeAll { $0.id == job.id } } }
                        if job.id != queue.jobs.last?.id { Divider() }
                    }
                }
                .background(.gray.opacity(0.1), in: .rect(cornerRadius: 14))

                VStack(spacing: 12) {
                    Toggle("显示层预览", isOn: $showsDetails.animation())
                    if showsDetails { LayerPreview(layer: $layer) }
                }
                .padding().background(.gray.opacity(0.1), in: .rect(cornerRadius: 14))
            }
            .padding(20)
        }
    }

    private func add() {
        guard !name.isEmpty else { return }
        queue.add(name)
        name = ""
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
            Button("×\(copies)") { copies += 1 }.buttonStyle(.bordered)
            Button("删除", role: .destructive, action: remove)
        }
        .padding(12)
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
            HStack { Text("第 \(Int(layer)) 层").font(.footnote); Slider(value: $layer, in: 0...100, step: 1) }
        }
    }
}
