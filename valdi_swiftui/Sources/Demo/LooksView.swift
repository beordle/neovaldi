import SwiftUI

/// What tools/looks.mjs measures: materials and controls over plain colors, which is where their
/// numbers were read off a phone.
struct LooksView: View {
    static let isAskedFor = ProcessInfo.processInfo.arguments.contains("--looks")
    @State private var choice = 0

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                Color.clear.frame(width: 300, height: 44).glassEffect(.regular, in: Capsule()).accessibilityIdentifier("glass on black")
                Color.clear.frame(width: 300, height: 44).glassEffect(.regular, in: Capsule()).accessibilityIdentifier("glass on gray")
                    .padding(16).background(Color(red: 17 / 255, green: 18 / 255, blue: 23 / 255))
                Picker("", selection: $choice) { Text(verbatim: " ").tag(0); Text(verbatim: " ").tag(1) }
                    .pickerStyle(.segmented).frame(width: 300).accessibilityIdentifier("segments")
                Color.blue.frame(width: 300, height: 20).accessibilityIdentifier("blue")
                Divider().frame(width: 300).padding(.vertical, 8).background(Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)).accessibilityIdentifier("divider")
                Image(systemName: "plus").font(.system(size: 40, weight: .semibold)).accessibilityIdentifier("plus")
            }
            .padding(.top, 16)
        }
        .preferredColorScheme(.dark)
    }
}

/// The same in light: `--looks-light` is what looks.mjs measures one by one, and the pages `list` and `form` after it are whole
/// windows, for what lies where.
struct LightLooksView: View {
    private static let arguments = ProcessInfo.processInfo.arguments
    static let isAskedFor = arguments.contains("--looks-light")

    var body: some View {
        Group {
            switch Self.arguments.last {
            case "list": ListLooks()
            case "form": FormLooks()
            case "menu": MenuLooks()
            case "sheet": SheetLooks()
            case "slider": SliderLooks()
            case "bars": BarLooks()
            case "search": SearchLooks()
            default: PartLooks()
            }
        }
        .preferredColorScheme(.light)
    }
}
private struct PartLooks: View {
    private static let grouped = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
    private func pane(_ name: String, on ground: Color) -> some View {
        Color.clear.frame(width: 300, height: 48).glassEffect(.regular, in: Capsule()).accessibilityIdentifier(name).frame(maxWidth: .infinity).padding(.vertical, 20).background(ground)
    }
    var body: some View {
        ZStack(alignment: .top) {
            Color.white.ignoresSafeArea()
            VStack(spacing: 0) {
                pane("glass on white", on: .white)
                pane("glass on grouped", on: Self.grouped)
                pane("glass on dark", on: Color(white: 45 / 255))
                pane("glass on sand", on: Color(red: 158 / 255, green: 148 / 255, blue: 89 / 255))
                Button {} label: { Text(verbatim: " ").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).controlSize(.large).frame(width: 300).accessibilityIdentifier("prominent").padding(.vertical, 20)
                HStack(spacing: 40) {
                    Toggle("", isOn: .constant(false)).labelsHidden().accessibilityIdentifier("switch")
                    Image(systemName: "plus").font(.system(size: 40, weight: .semibold))
                }
            }
        }
    }
}
/// A plain list under a large title, with tabs and something that plays over pictures.
private struct ListLooks: View {
    private static let rows = [("播放列表", "music.note.list"), ("艺人", "person"), ("专辑", "folder"), ("歌曲", "music.note"), ("类型", "star"), ("合辑", "person.2"), ("作曲者", "heart"), ("已下载", "arrow.down.circle")]
    var body: some View {
        TabView(selection: .constant(2)) {
            Tab("主页", systemImage: "house", value: 0) { Color.clear }
            Tab("广播", systemImage: "dot.radiowaves.left.and.right", value: 1) { Color.clear }
            Tab("资料库", systemImage: "folder", value: 2) { page }
            Tab("搜索", systemImage: "magnifyingglass", value: 3) { Color.clear }
        }
        .tabViewBottomAccessory { HStack { Text("未在播放").font(.system(size: 13, weight: .medium)); Spacer(); Image(systemName: "play.fill") }.padding(.horizontal, 16) }
    }
    private var page: some View {
        NavigationStack {
            List {
                ForEach(Self.rows, id: \.0) { name, icon in NavigationLink { Text(name) } label: { Label(name, systemImage: icon) }.accessibilityIdentifier(name) }
                HStack(spacing: 12) { cover(Color(white: 0.17)); cover(Color(red: 0.17, green: 0.36, blue: 0.44)) }.listRowSeparator(.hidden)
                HStack(spacing: 12) { cover(Color(red: 0.62, green: 0.58, blue: 0.35)); cover(Color(red: 0.92, green: 0.52, blue: 0.43)) }.listRowSeparator(.hidden)
            }
            .listStyle(.plain).navigationTitle("资料库")
            .toolbar { ToolbarItemGroup(placement: .topBarTrailing) { Button("添加", systemImage: "plus") {}; Button("选择", systemImage: "checklist") {} } }
        }
    }
    private func cover(_ color: Color) -> some View { RoundedRectangle(cornerRadius: 9).fill(color).frame(height: 175) }
}
/// Cards of rows, and a field to search them at the end of the window.
private struct FormLooks: View {
    @State private var text = ""
    @State private var isOn = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { Text("一") } label: { Text("账户").frame(height: 60) }
                    NavigationLink { Text("二") } label: { Text("共享").frame(height: 32) }
                    NavigationLink { Text("三") } label: { Text("包括的服务") }.badge(1).badgeProminence(.increased).accessibilityIdentifier("counted")
                }
                Section { NavigationLink { Text("四") } label: { Text("需要检查") }.badge(1).badgeProminence(.increased).accessibilityIdentifier("single") }
                Section {
                    Toggle(isOn: $isOn) { label("飞行模式", "airplane", .orange) }.accessibilityIdentifier("switch row")
                    link("无线局域网", "wifi", .blue, "未连接")
                    link("蓝牙", "antenna.radiowaves.left.and.right", .blue, "打开")
                    link("蜂窝网络", "antenna.radiowaves.left.and.right", .green, nil)
                    link("个人热点", "link", .green, nil)
                    link("电池", "battery.100", .green, nil)
                    link("网络", "globe", .blue, "已连接")
                }
            }
            .navigationTitle("设置").searchable(text: $text, prompt: "搜索")
        }
    }
    private func label(_ name: String, _ icon: String, _ color: Color) -> some View {
        Label { Text(name) } icon: { Image(systemName: icon).font(.system(size: 15)).foregroundStyle(.white).frame(width: 28, height: 28).background(color, in: RoundedRectangle(cornerRadius: 7)) }
    }
    private func link(_ name: String, _ icon: String, _ color: Color, _ value: String?) -> some View {
        NavigationLink { Text(name) } label: { if let value { LabeledContent { Text(value) } label: { label(name, icon, color) } } else { label(name, icon, color) } }.accessibilityIdentifier(name)
    }
}
