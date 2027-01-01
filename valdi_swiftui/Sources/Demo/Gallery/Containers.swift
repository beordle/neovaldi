import SwiftUI

/// Navigation, lists, scrolling, tabs, search, tables and all that is presented, a page for each.
struct ContainersGallery: View {
    enum Page: String, CaseIterable, Identifiable {
        case navigation = "导航", columns = "分栏", list = "列表", styles = "列表样式", tree = "层级列表", index = "索引", scrolling = "滚动", sheets = "面板"
        case dialogs = "对话框与菜单", inspector = "检查器", toolbar = "工具栏", tabs = "标签栏", sidebar = "标签的边栏", manyTabs = "很多标签", tools = "自己排列的工具栏", zoom = "放大", pages = "翻页", search = "搜索", table = "表格"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .navigation: "arrow.right"; case .columns: "sidebar.trailing"; case .list: "list.bullet"; case .styles: "paintpalette"; case .tree: "folder"; case .index: "text.alignleft"
            case .scrolling: "arrow.up.arrow.down"; case .sheets: "square.stack.3d.up"; case .dialogs: "bubble.left"; case .inspector: "info"; case .toolbar: "slider.horizontal.3"
            case .tabs: "square.grid.2x2"; case .sidebar: "sidebar.left"; case .manyTabs: "ellipsis"; case .tools: "pencil"; case .zoom: "arrow.up.left.and.arrow.down.right"; case .pages: "doc.on.doc"; case .search: "magnifyingglass"; case .table: "square.grid.3x3"
            }
        }
    }
    @State private var shown: Page?
    var body: some View {
        NavigationStack {
            List(Page.allCases) { page in
                // These have a stack or a bar of their own, so they fill the window.
                if [.columns, .inspector, .tabs, .sidebar, .manyTabs, .tools, .zoom, .search].contains(page) { Button { shown = page } label: { Label(page.rawValue, systemImage: page.symbol) }.buttonStyle(.plain) } else {
                    NavigationLink(value: page) { Label(page.rawValue, systemImage: page.symbol) }
                }
            }
            .navigationTitle("容器").navigationSubtitle("\(Page.allCases.count) 页").navigationDestination(for: Page.self) { content($0).navigationTitle($0.rawValue) }
        }
        .fullScreenCover(item: $shown) { page in content(page) }
    }
    @ViewBuilder private func content(_ page: Page) -> some View {
        switch page {
        case .navigation: NavigationPage(depth: 1)
        case .columns: ColumnsPage()
        case .list: ListPage()
        case .styles: StylesPage()
        case .tree: TreePage()
        case .index: IndexPage()
        case .scrolling: ScrollingPage()
        case .sheets: SheetsPage()
        case .dialogs: DialogsPage()
        case .inspector: InspectorPage()
        case .toolbar: ToolbarPage()
        case .tabs: TabsPage()
        case .sidebar: SidebarPage()
        case .manyTabs: ManyTabsPage()
        case .tools: ToolsPage()
        case .zoom: ZoomPage()
        case .pages: PagesPage()
        case .search: SearchPage()
        case .table: TablePage()
        }
    }
}

private struct CloseButton: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("关闭", systemImage: "xmark") { dismiss() } }
}

// MARK: Navigation

private struct NavigationPage: View {
    let depth: Int
    @State private var name = "可以改名的标题"
    @State private var isOpen = false
    @State private var hidesBack = false
    var body: some View {
        List {
            Section("链接") {
                NavigationLink("再深一层") { NavigationPage(depth: depth + 1) }
                NavigationLink { Text("一页自己的内容").toolbar(.hidden, for: .navigationBar) } label: { Label("没有导航栏的一页", systemImage: "eye") }
                Button("由状态打开") { isOpen = true }
            }
            Section("标题") {
                NavigationLink("行内标题") { Color.clear.navigationTitle($name).navigationBarTitleDisplayMode(.inline).toolbarTitleMenu { RenameLikeButton(name: $name) } }
                NavigationLink("行内大标题") { ScrollView { Text("标题在按钮旁边") }.navigationTitle("大标题").toolbarTitleDisplayMode(.inlineLarge) }
                Toggle("隐藏返回按钮", isOn: $hidesBack)
            }
            Section { Text("从左边缘向右划，回到上一页。").font(.footnote).foregroundStyle(.secondary) }
        }
        .navigationSubtitle("第 \(depth) 层").navigationBarBackButtonHidden(hidesBack)
        .navigationDestination(isPresented: $isOpen) { ContentUnavailableView("由状态打开的一页", systemImage: "cube", description: Text("它的状态变回 false 时关闭。")) }
    }
}
private struct RenameLikeButton: View {
    @Binding var name: String
    var body: some View { Button("换一个标题", systemImage: "arrow.clockwise") { name = name == "标题" ? "可以改名的标题" : "标题" } }
}
private struct ColumnsPage: View {
    @State private var chosen: String? = "收件箱"
    @State private var columns = NavigationSplitViewVisibility.automatic
    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(["收件箱", "已发送", "归档"], id: \.self, selection: $chosen) { Label($0, systemImage: $0 == "归档" ? "archivebox" : "envelope") }
                .navigationTitle("邮箱").toolbar { ToolbarItem(placement: .topBarTrailing) { CloseButton() } }
        } detail: { Text(chosen ?? "没有选择").navigationTitle(chosen ?? "") }
    }
}

// MARK: Lists

private struct Job: Identifiable, Hashable { let id: Int; var name: String; var minutes: Int; var parts: [Job]? = nil }
private let jobs = [
    Job(id: 1, name: "齿轮盒", minutes: 95, parts: [Job(id: 11, name: "大齿轮", minutes: 60), Job(id: 12, name: "小齿轮", minutes: 35)]),
    Job(id: 2, name: "手机支架", minutes: 42), Job(id: 3, name: "花瓶", minutes: 180), Job(id: 4, name: "书签", minutes: 8),
]

private struct ListPage: View {
    @State private var items = jobs
    @State private var chosen: Set<Int> = []
    @State private var refreshed = 0
    var body: some View {
        List(selection: $chosen) {
            Section {
                ForEach($items, editActions: .all) { item in
                    Label(item.wrappedValue.name, systemImage: "cube").badge(item.wrappedValue.minutes)
                        .swipeActions(edge: .leading) { Button("收藏", systemImage: "star") {}.tint(.orange) }
                        .deleteDisabled(item.wrappedValue.id == 1)
                }
            } header: { Text("可删除、排序、多选") } footer: { Text("左右滑动一行，或点“编辑”。下拉刷新，已刷新 \(refreshed) 次。") }
            Section("行的样子") {
                Text("没有分隔线").listRowSeparator(.hidden)
                Text("红色分隔线").listRowSeparatorTint(.red)
                Text("自己的背景").listRowBackground(Color.yellow.opacity(0.3))
                Text("更深的缩进").listRowInsets(EdgeInsets(top: 8, leading: 48, bottom: 8, trailing: 16))
                Label("图标的颜色", systemImage: "drop").listItemTint(.green)
                Text("强调的角标").badge("新").badgeProminence(.increased)
            }.headerProminence(.increased)
        }
        .toolbar { EditButton() }
        .refreshable { refreshed += 1 }
        .contextMenu(forSelectionType: Int.self) { rows in Button("复制 \(rows.count) 项", systemImage: "doc.on.doc") {} }
    }
}
private struct StylesPage: View {
    @State private var style = 0
    var body: some View {
        VStack(spacing: 0) {
            Picker("样式", selection: $style) { ForEach(Array(["圆角", "分组", "普通", "内缩", "边栏"].enumerated()), id: \.offset) { Text($0.element).tag($0.offset) } }.pickerStyle(.segmented).padding()
            switch style {
            case 0: rows.listStyle(.insetGrouped)
            case 1: rows.listStyle(.grouped)
            case 2: rows.listStyle(.plain)
            case 3: rows.listStyle(.inset)
            default: rows.listStyle(.sidebar)
            }
        }
    }
    @State private var isOpen = true
    private var rows: some View {
        List {
            Section("可折叠（边栏）", isExpanded: $isOpen) { ForEach(jobs) { Text($0.name) } }
            Section("第二组") { ForEach(jobs) { Text("\($0.minutes) 分钟") } }
        }.listSectionSpacing(.compact)
    }
}
private struct TreePage: View {
    var body: some View { List(jobs, children: \.parts) { Label($0.name, systemImage: $0.parts == nil ? "cube" : "folder") } }
}
private struct IndexPage: View {
    private let words = ["A": ["ABS", "ASA"], "H": ["HIPS"], "N": ["Nylon"], "P": ["PA", "PC", "PETG", "PLA", "PVA"], "T": ["TPE", "TPU"]]
    var body: some View {
        List(words.keys.sorted(), id: \.self) { letter in
            Section(letter) { ForEach(words[letter]!, id: \.self) { Text($0).padding(.vertical, 16) } }.sectionIndexLabel(letter)
        }
    }
}

// MARK: Scrolling

private struct ScrollingPage: View {
    @State private var position = ScrollPosition(edge: .top)
    @State private var card: Int? = 0
    @State private var offset = 0
    @State private var phase = ScrollPhase.idle
    @State private var flashes = 0
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("视图对齐").font(.headline)
                ScrollView(.horizontal) { HStack(spacing: 12) { ForEach(0..<8) { card($0, 260) } }.scrollTargetLayout() }
                    .scrollTargetBehavior(.viewAligned).scrollPosition(id: $card).scrollIndicators(.hidden).scrollClipDisabled()
                Text("停在第 \((card ?? 0) + 1) 张").font(.footnote).foregroundStyle(.secondary)
                Text("一次一页").font(.headline)
                ScrollView(.horizontal) { HStack(spacing: 0) { ForEach(0..<4) { card($0, 340) } } }.scrollTargetBehavior(.paging).frame(width: 340)
                Text("停用").font(.headline)
                ScrollView(.horizontal) { HStack { ForEach(0..<8) { card($0, 120) } } }.scrollDisabled(true)
                ForEach(0..<12) { Text("第 \($0 + 1) 行").frame(maxWidth: .infinity, minHeight: 44).background(.quaternary, in: .rect(cornerRadius: 12)).id($0) }
            }.padding()
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Int.self) { Int($0.contentOffset.y) } action: { offset = $1 }
        .onScrollPhaseChange { phase = $1 }
        .navigationSubtitle("\(offset) \(phase.isScrolling ? "在动" : "静止")")
        .scrollIndicatorsFlash(onAppear: true).scrollIndicatorsFlash(trigger: flashes)
        .toolbar {
            Button("闪一下", systemImage: "sparkles") { flashes += 1 }
            Button("到顶", systemImage: "arrow.up") { withAnimation { position.scrollTo(edge: .top) } }
            Button("到底", systemImage: "arrow.down") { withAnimation { position.scrollTo(edge: .bottom) } }
        }
    }
    private func card(_ index: Int, _ width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 20).fill([Color.blue, .green, .orange, .purple][index % 4]).frame(width: width, height: 120).overlay { Text("\(index + 1)").font(.title).foregroundStyle(.white) }
    }
}

// MARK: Presentation

private struct SheetsPage: View {
    enum Kind: String, CaseIterable, Identifiable {
        case plain = "整页", detents = "三种高度", fraction = "高度与比例", open = "背后仍可操作", ground = "自己的背景与圆角", stays = "不能划走", asks = "关闭前询问", fitted = "随内容大小（宽窗口）"
        var id: Self { self }
    }
    @State private var kind: Kind?
    @State private var detent = PresentationDetent.medium
    @State private var isCovered = false
    @State private var count = 0
    var body: some View {
        List {
            Section("面板") { ForEach(Kind.allCases) { kind in Button(kind.rawValue) { self.kind = kind } } }
            Section("全屏") { Button("盖住整个窗口") { isCovered = true } }
            Section { Stepper("背后的计数 \(count)", value: $count, in: 0...99) }
        }
        .fullScreenCover(isPresented: $isCovered) { NavigationStack { ContentUnavailableView("全屏", systemImage: "viewfinder").toolbar { ToolbarItem(placement: .cancellationAction) { CloseButton() } } } }
        .sheet(item: $kind) { kind in
            let page = NavigationStack {
                List { Text(kind.rawValue); ForEach(jobs) { Text($0.name) } }.navigationTitle("面板").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { CloseButton() }; ToolbarItem(placement: .confirmationAction) { Button("完成", systemImage: "checkmark") { self.kind = nil } } }
            }
            switch kind {
            case .plain: page
            case .detents: page.presentationDetents([.height(180), .medium, .large], selection: $detent)
            case .fraction: page.presentationDetents([.fraction(0.3), .height(500)]).presentationDragIndicator(.hidden)
            case .open: page.presentationDetents([.medium]).presentationBackgroundInteraction(.enabled)
            case .ground: Text("渐变").frame(maxWidth: .infinity, maxHeight: .infinity).presentationDetents([.medium]).presentationCornerRadius(12).presentationBackground(LinearGradient(colors: [.orange, .pink], startPoint: .top, endPoint: .bottom))
            case .stays: page.interactiveDismissDisabled()
            case .asks: page.dismissalConfirmationDialog("放弃更改？", shouldPresent: true) { Button("放弃", role: .destructive) {} } message: { Text("所做的更改不会保存。") }
            case .fitted: Text("只有这么大").padding(40).presentationSizing(.fitted)
            }
        }
    }
}
private struct DialogsPage: View {
    @State private var asks = false
    @State private var warns = false
    @State private var names = false
    @State private var popover = false
    @State private var pane = false
    @State private var name = ""
    @State private var said = "还没有选择"
    var body: some View {
        List {
            Section(said) {
                Button("从这里出来的确认") { asks = true }
                    .confirmationDialog("删除这个文件？", isPresented: $asks, titleVisibility: .visible) { Button("删除", role: .destructive) { said = "删除了" }; Button("移到归档") { said = "归档了" }; Button("取消", role: .cancel) { said = "取消了" } } message: { Text("删除后不能恢复。") }
                Button("提醒") { warns = true }.alert("打印已暂停", isPresented: $warns) { Button("继续") { said = "继续了" }; Button("取消", role: .cancel) {} } message: { Text("耗材用完了。") }
                Button("带输入框的提醒") { names = true }.alert("新的名称", isPresented: $names) { TextField("名称", text: $name); Button("好") { said = "叫做 \(name)" }; Button("取消", role: .cancel) {} }
            }
            Section("气泡") {
                Button("窄窗口里也是气泡") { popover = true }.popover(isPresented: $popover) { Text("从按钮旁出来的一块玻璃").padding().presentationCompactAdaptation(.popover) }
                Button("窄窗口里是面板") { pane = true }.popover(isPresented: $pane) { Text("宽窗口里在按钮旁边").presentationDetents([.medium]) }
            }
            Section("菜单") {
                Menu("点开的菜单") { Button("复制", systemImage: "doc.on.doc") { said = "复制了" }; Menu("更多") { Button("分享", systemImage: "square.and.arrow.up") { said = "分享了" } }; Divider(); Button("删除", systemImage: "trash", role: .destructive) { said = "删除了" } }
                Text("长按打开").contextMenu { Button("收藏", systemImage: "star") { said = "收藏了" } }
                Text("长按，带预览").contextMenu { Button("打开", systemImage: "eye") { said = "打开了" } } preview: { LinearGradient(colors: [.teal, .indigo], startPoint: .top, endPoint: .bottom).frame(width: 240, height: 180) }
            }
        }
    }
}
private struct InspectorPage: View {
    @State private var shows = true
    var body: some View {
        NavigationStack {
            Color.clear.navigationTitle("检查器").toolbar { ToolbarItem(placement: .topBarLeading) { CloseButton() }; ToolbarItem { Button("信息", systemImage: "info") { shows.toggle() } } }
        }
        .inspector(isPresented: $shows) { Form { LabeledContent("名称", value: "齿轮盒"); LabeledContent("时长", value: "95 分钟") }.inspectorColumnWidth(300).presentationDetents([.medium, .large]) }
    }
}

// MARK: Bars

private struct ToolbarPage: View {
    @State private var text = ""
    @State private var isTinted = false
    var body: some View {
        List {
            Toggle("着色的导航栏", isOn: $isTinted)
            TextField("键盘上方有工具栏", text: $text)
            ForEach(0..<20) { Text("第 \($0 + 1) 行") }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(isTinted ? Color.indigo : .clear, for: .navigationBar).toolbarBackground(isTinted ? .visible : .automatic, for: .navigationBar).toolbarColorScheme(isTinted ? .dark : nil, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) { VStack(spacing: 0) { Text("中间").font(.headline); Text("两行").font(.caption).foregroundStyle(.secondary) } }
            ToolbarItemGroup(placement: .topBarTrailing) { Button("收藏", systemImage: "star") {}; Button("分享", systemImage: "square.and.arrow.up") {} }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .confirmationAction) { Button("完成", systemImage: "checkmark") {} }
            ToolbarItem(placement: .bottomBar) { Button("归档", systemImage: "archivebox") {} }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .status) { Text("20 行").font(.footnote) }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItemGroup(placement: .bottomBar) { Button("撤销", systemImage: "arrow.uturn.backward") {}; Button("重做", systemImage: "arrow.uturn.forward") {} }
            ToolbarItem(placement: .keyboard) { Button("清除") { text = "" } }
        }
    }
}
private struct TabsPage: View {
    @State private var tab = 0
    @State private var text = ""
    var body: some View {
        TabView(selection: $tab) {
            Tab("首页", systemImage: "house", value: 0) { NavigationStack { List(0..<30) { Text("第 \($0 + 1) 行") }.navigationTitle("首页").toolbar { CloseButton() } } }
            Tab("消息", systemImage: "bubble.left", value: 1) { Text("向上滚动时标签栏变小") }.badge(3)
            Tab("收藏", systemImage: "star", value: 2) { Text("收藏") }.badge("新")
            Tab(value: 3, role: .search) { NavigationStack { List(jobs.filter { text.isEmpty || $0.name.contains(text) }) { Text($0.name) }.navigationTitle("搜索") }.searchable(text: $text) }
        }
        .tabBarMinimizeBehavior(.onScrollDown).tabViewBottomAccessory { HStack { Image(systemName: "printer"); Text("齿轮盒，还有 35 分钟"); Spacer(); Button("暂停", systemImage: "pause") {}.labelStyle(.iconOnly) }.padding(.horizontal) }
        .tabViewSearchActivation(.searchTabSelection)
    }
}
/// Every card grows into its page, sheet or cover, and takes it back.
private struct ZoomPage: View {
    @Namespace private var space
    @State private var path: [Int] = []
    @State private var sheet = false
    @State private var cover = false
    private func color(_ id: Int) -> Color { Color(hue: Double(id) / 12, saturation: 0.6, brightness: 0.9) }
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 16) {
                    ForEach(0..<12) { id in
                        NavigationLink(value: id) {
                            RoundedRectangle(cornerRadius: 20).fill(color(id).gradient).frame(height: 120).overlay { Text("卡片 \(id + 1)").font(.headline).foregroundStyle(.white) }
                        }
                        .buttonStyle(.plain).matchedTransitionSource(id: id, in: space) { $0.clipShape(RoundedRectangle(cornerRadius: 20)) }
                    }
                }
                .padding()
            }
            .navigationTitle("放大")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton() }
                ToolbarItem(placement: .primaryAction) { Button("面板", systemImage: "plus") { sheet = true } }.matchedTransitionSource(id: "sheet", in: space)
                ToolbarItem(placement: .primaryAction) { Button("全屏", systemImage: "star") { cover = true } }.matchedTransitionSource(id: "cover", in: space)
            }
            .navigationDestination(for: Int.self) { id in
                VStack {
                    Rectangle().fill(color(id).gradient).frame(height: 300)
                    Text("向右或向下拖，它跟着手指回到卡片里。").padding()
                    // The page goes back into the card that it shows by then.
                    if id < 11 { Button("下一张") { path = [id + 1] }.buttonStyle(.glass) }
                    Spacer()
                }
                .navigationTitle("卡片 \(id + 1)").navigationBarTitleDisplayMode(.inline).navigationTransition(.zoom(sourceID: id, in: space))
            }
            .sheet(isPresented: $sheet) { Text("从按钮里出来").presentationDetents([.medium]).navigationTransition(.zoom(sourceID: "sheet", in: space)) }
            .fullScreenCover(isPresented: $cover) { Button("关闭全屏") { cover = false }.buttonStyle(.glassProminent).navigationTransition(.zoom(sourceID: "cover", in: space)) }
        }
    }
}
/// In a wide window the user takes these out, adds others and puts them in order, from the menu at the end of the bar.
private struct ToolsPage: View {
    @State private var log: [String] = []
    private func button(_ name: String, _ symbol: String) -> some View { Button(name, systemImage: symbol) { log.append(name) } }
    var body: some View {
        NavigationStack {
            List { ForEach(Array(log.enumerated()), id: \.offset) { Text($1) } }.overlay { if log.isEmpty { ContentUnavailableView("按上面的工具", systemImage: "pencil") } }
                .navigationTitle("图纸").navigationBarTitleDisplayMode(.inline).toolbarRole(.editor)
                .toolbar(id: "gallery.tools") {
                    ToolbarItem(id: "pen", placement: .secondaryAction) { button("画笔", "pencil") }.customizationBehavior(.reorderable)
                    ToolbarItem(id: "cut", placement: .secondaryAction) { button("剪裁", "scissors") }
                    ToolbarItem(id: "copy", placement: .secondaryAction) { button("拷贝", "doc.on.doc") }.defaultCustomization(options: .alwaysAvailable)
                    ToolbarItem(id: "star", placement: .secondaryAction) { button("收藏", "star") }.defaultCustomization(.hidden)
                    ToolbarItem(id: "lock", placement: .secondaryAction) { button("锁定", "lock") }.defaultCustomization(.hidden)
                    ToolbarItem(id: "share", placement: .primaryAction) { button("分享", "square.and.arrow.up") }
                }
                .toolbarOverflowMenu { button("归档", "archivebox") }
                .toolbar { ToolbarItem(placement: .cancellationAction) { CloseButton() } }
        }
    }
}
/// In a wide window the tabs stand in a sidebar too, where the user puts them in order.
/// More tabs than there is room for: a bar at the bottom has the others in a list, and one at the top scrolls.
private struct ManyTabsPage: View {
    private static let places = [("Overview", "house"), ("Collections", "square.grid.2x2"), ("Photographs", "photo"), ("Recently Added", "clock"), ("Documents", "doc"), ("Favorites", "star"), ("Messages", "bubble.left"), ("Downloads", "arrow.down.circle"), ("Notebooks", "book"), ("Statistics", "chart.bar"), ("Settings", "gearshape")]
    @State private var tab = "Overview"
    var body: some View {
        TabView(selection: $tab) {
            ForEach(Self.places, id: \.0) { name, symbol in
                Tab(name, systemImage: symbol, value: name) {
                    NavigationStack {
                        List(1..<4) { NavigationLink("\(name) \($0)", value: $0) }
                            .navigationTitle(name).navigationDestination(for: Int.self) { Text("\(name) \($0)").font(.title).navigationTitle("\($0)") }.toolbar { CloseButton() }
                    }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
private struct SidebarPage: View {
    @State private var tab = "首页"
    @AppStorage("gallery.tabs") private var customization: TabViewCustomization
    private func page(_ name: String) -> some View {
        NavigationStack { List(0..<30) { Text("\(name)的第 \($0 + 1) 行") }.navigationTitle(name).toolbar { CloseButton() } }
    }
    var body: some View {
        TabView(selection: $tab) {
            Tab("首页", systemImage: "house", value: "首页") { page("首页") }.customizationBehavior(.disabled, for: .sidebar, .tabBar)
            Tab("消息", systemImage: "bubble.left", value: "消息") { page("消息") }.badge(3).customizationID("messages")
            Tab(value: "搜索", role: .search) { page("搜索") }
            TabSection("材料") {
                ForEach(["PLA", "PETG", "TPU"], id: \.self) { name in Tab(name, systemImage: "shippingbox", value: name) { page(name) }.customizationID(name).contextMenu { Button("加一卷", systemImage: "plus") {} } }
            }
            .customizationID("materials").defaultVisibility(.hidden, for: .tabBar).sectionActions { Button("加一种材料", systemImage: "plus") {} }
            TabSection("记录") {
                Tab("完成的", systemImage: "checkmark.circle", value: "完成的") { page("完成的") }.customizationID("done")
                Tab("失败的", systemImage: "exclamationmark.triangle", value: "失败的") { page("失败的") }.customizationID("failed")
            }
            .customizationID("history").tabPlacement(.sidebarOnly)
        }
        .tabViewStyle(.sidebarAdaptable).tabViewCustomization($customization).defaultAdaptableTabBarPlacement(.sidebar)
        .tabViewSidebarHeader { Text("打印工坊").font(.title2.bold()) }.tabViewSidebarFooter { Text("一共 8 页").font(.footnote).foregroundStyle(.secondary) }
        .tabViewSidebarBottomBar { Label("齿轮盒，还有 35 分钟", systemImage: "printer").font(.footnote).padding(12) }
    }
}
private struct PagesPage: View {
    @State private var page = 0
    var body: some View {
        TabView(selection: $page) { ForEach(0..<4) { index in Text("第 \(index + 1) 页").font(.largeTitle).frame(maxWidth: .infinity, maxHeight: .infinity).background([Color.teal, .indigo, .orange, .pink][index].opacity(0.3)).tag(index) } }
            .tabViewStyle(.page).indexViewStyle(.page(backgroundDisplayMode: .always))
            .toolbar { Button("下一页", systemImage: "chevron.right") { withAnimation { page = (page + 1) % 4 } } }
    }
}

// MARK: Search and tables

private struct SearchPage: View {
    struct Token: Identifiable, Hashable { let id: String }
    @State private var text = ""
    @State private var tokens: [Token] = []
    @State private var scope = 0
    private var found: [Job] { jobs.filter { (text.isEmpty || $0.name.contains(text)) && (scope == 0 || $0.minutes < 60) && (tokens.isEmpty || $0.minutes >= 60) } }
    var body: some View {
        NavigationStack {
            Results(jobs: found, text: text).navigationTitle("搜索").toolbar { CloseButton() }
                .searchable(text: $text, tokens: $tokens, suggestedTokens: .constant(tokens.isEmpty && text.isEmpty ? [Token(id: "一小时以上")] : []), prompt: "名称") { Text($0.id) }
                .searchScopes($scope) { Text("全部").tag(0); Text("短的").tag(1) }
        }
    }
    private struct Results: View {
        let jobs: [Job]
        let text: String
        @Environment(\.isSearching) private var isSearching
        var body: some View {
            if jobs.isEmpty { ContentUnavailableView.search(text: text) } else { List { Section(isSearching ? "结果" : "全部") { ForEach(jobs) { Text($0.name).badge("\($0.minutes) 分钟") } } } }
        }
    }
}
private struct TablePage: View {
    @State private var order = [KeyPathComparator(\Job.minutes)]
    @State private var chosen: Int?
    var body: some View {
        Table(jobs.sorted(using: order), selection: $chosen, sortOrder: $order) {
            TableColumn("名称", value: \.name)
            TableColumn("分钟", value: \.minutes) { Text("\($0.minutes)") }.width(120).alignment(.numeric)
            TableColumn("零件") { Text($0.parts?.map(\.name).joined(separator: "、") ?? "无") }
        }.navigationSubtitle("窄窗口只有第一列")
    }
}
