import SwiftUI

// Whole windows in light colors, one after `--looks-light` each. What is written in them stands for nothing.

/// A page with a way back, whose menu lies over its large title.
struct MenuLooks: View {
    var body: some View {
        NavigationStack(path: .constant([1])) {
            Color.white.navigationDestination(for: Int.self) { _ in
                // No card lies where the shadow is measured.
                List { Section("近期") { Text("笔记").listRowBackground(Color.clear) } }
                    .navigationTitle("Notebook 全部").navigationSubtitle("12 本")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Menu("更多", systemImage: "ellipsis") {
                                Button("网格视图", systemImage: "square.grid.2x2") {}
                                Divider()
                                Button("选择本子", systemImage: "checkmark.circle") {}
                                Button("查看附件", systemImage: "paperclip") {}
                            }
                        }
                    }
            }
        }
    }
}
/// A sheet that fills the window, with a choice in its bar and gray buttons in its rows.
struct SheetLooks: View {
    @State private var kind = 0
    var body: some View {
        Color.white.ignoresSafeArea().sheet(isPresented: .constant(true)) {
            NavigationStack {
                List {
                    Section("待办") {
                        ForEach(0..<4) { index in
                            VStack(alignment: .leading, spacing: 6) {
                                Text("每周整理").font(.headline)
                                Text("书架").font(.subheadline).foregroundStyle(.secondary)
                                HStack(spacing: 12) { ForEach(["接受", "也许", "拒绝"], id: \.self) { Button($0) {}.accessibilityIdentifier("\($0) \(index)") } }
                                    .buttonStyle(.bordered).controlSize(.small).buttonSizing(.flexible)
                            }
                        }
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("关闭", systemImage: "xmark") {} }
                    ToolbarItem(placement: .principal) { Picker("种类", selection: $kind) { Text("新任务").tag(0); Text("已完成").tag(1) }.pickerStyle(.segmented) }
                }
            }
        }
    }
}
/// Settings with a slider, a switch that is on, and what is said below the cards.
struct SliderLooks: View {
    @State private var value = 0.62
    @State private var isOn = true
    @State private var isOff = false
    var body: some View {
        NavigationStack(path: .constant([1])) {
            Color.white.navigationDestination(for: Int.self) { _ in
                List {
                    Section {
                        Slider(value: $value) { Text("光线") } minimumValueLabel: { Image(systemName: "sun.min") } maximumValueLabel: { Image(systemName: "sun.max") }
                        Toggle("自动调节", isOn: $isOn).accessibilityIdentifier("on")
                    } header: { Text("亮度").accessibilityIdentifier("header") } footer: { Text("按照房间里的光线调整屏幕的亮度，让文字在明亮和昏暗的地方都看得清楚。").accessibilityIdentifier("footer") }
                    Section { NavigationLink { Text("夜间") } label: { LabeledContent("夜间", value: "日落到日出") }.accessibilityIdentifier("single") }
                    Section {
                        NavigationLink { Text("锁定") } label: { LabeledContent("自动锁定", value: "30 秒") }
                        Toggle("抬起唤醒", isOn: $isOff)
                    }
                    Section { Button("更多内容") {} } footer: { Text("只有一行。") }
                }
                .navigationTitle("屏幕与亮度").navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
/// Days one after the other: their headers stay below the bar, and at the end of the window there are three groups of buttons.
struct BarLooks: View {
    @State private var place = ScrollPosition(y: 108)
    var body: some View {
        NavigationStack(path: .constant([1])) {
            Color.white.navigationDestination(for: Int.self) { _ in
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(1..<20) { day in
                            Section {
                                ForEach(0..<2) { _ in
                                    VStack(alignment: .leading) { Text("散步").font(.headline); Text("公园").foregroundStyle(.secondary) }
                                        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading).padding(.horizontal, 16)
                                }
                            } header: {
                                HStack { Text("第 \(day) 天").fontWeight(.semibold); Spacer() }.padding(.horizontal, 16).frame(height: 36)
                            }
                        }
                    }
                }
                .scrollPosition($place)
                .navigationTitle("十二月").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("清单", systemImage: "list.bullet") {} }
                    ToolbarItem(placement: .bottomBar) { Button("今天", systemImage: "clock") {}.accessibilityIdentifier("today") }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("日历", systemImage: "calendar") {}.accessibilityIdentifier("calendar")
                        Button("收件箱", systemImage: "tray") {}.badge(11).accessibilityIdentifier("inbox")
                        Button("搜索", systemImage: "magnifyingglass") {}.accessibilityIdentifier("find")
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) { Button("添加", systemImage: "plus") {}.accessibilityIdentifier("add") }
                }
            }
        }
    }
}
/// A search field with a button beside it, over rows.
struct SearchLooks: View {
    @State private var text = ""
    var body: some View {
        NavigationStack {
            List(0..<30, id: \.self) { Text("第 \($0) 本") }
                .navigationTitle("本子").searchable(text: $text, prompt: "搜索")
                .toolbar {
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) { Button("新建", systemImage: "square.and.pencil") {}.accessibilityIdentifier("new") }
                }
        }
    }
}
