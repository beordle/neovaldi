import SwiftUI

extension Specimen {
    @MainActor static var navigation: [Specimen] {
        [
            Specimen("navigation-large-title") { LargeTitlePage() },
            Specimen("navigation-inline-title") { InlineTitlePage() },
            Specimen("navigation-subtitle") { SubtitlePage() },
            Specimen("navigation-detail", settling: 1.0) { PushedDetailPage() },
            Specimen("navigation-toolbar-groups") { ToolbarGroupsPage() },
            Specimen("navigation-bottom-bar") { BottomBarPage() },
            Specimen("navigation-tabs-three") { ThreeTabsPage() },
            Specimen("navigation-tabs-five") { FiveTabsPage() },
            Specimen("navigation-tabs-search") { SearchTabPage() },
            Specimen("navigation-tabs-accessory", settling: 1.0) { AccessoryTabsPage() },
            Specimen("navigation-page-dots") { PageDotsPage() },
            Specimen("navigation-sheet-medium", settling: 1.5) { MediumSheetPage() },
            Specimen("navigation-sheet-large", settling: 1.5) { LargeSheetPage() },
            Specimen("navigation-sheet-height", settling: 1.5) { HeightSheetPage() },
            Specimen("navigation-alert-two", settling: 1.5) { TwoButtonAlertPage() },
            Specimen("navigation-alert-three", settling: 1.5) { ThreeButtonAlertPage() },
            Specimen("navigation-alert-field", settling: 1.5) { TextFieldAlertPage() },
            Specimen("navigation-confirmation", settling: 1.5) { ConfirmationPage() },
            Specimen("navigation-popover", settling: 1.5) { PopoverPage() },
            Specimen("navigation-cover", settling: 1.5) { CoverPage() },
        ]
    }
}

// MARK: - Shared pieces

/// A white symbol on a coloured tile, as in a settings list.
private struct SymbolTile: View {
    let symbol: String
    let color: Color
    var side: CGFloat = 30

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: side * 0.24, style: .continuous))
    }
}

private struct SymbolEntry: Identifiable {
    let id: Int
    let title: String
    let detail: String
    let symbol: String
    let color: Color
}

/// Tile, two lines of text and a trailing note.
private struct EntryRow: View {
    let entry: SymbolEntry
    var note: String?

    var body: some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: entry.symbol, color: entry.color, side: 40)
                .mark("tile-\(entry.id)")
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.headline)
                    .lineLimit(1)
                    .mark("title-\(entry.id)")
                Text(entry.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .mark("detail-\(entry.id)")
            }
            Spacer(minLength: 8)
            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .mark("note-\(entry.id)")
            }
        }
    }
}

// MARK: - Large title

private struct LargeTitlePage: View {
    @State private var airplane = false

    var body: some View {
        NavigationStack {
            List {
                accountSection
                networkSection
                generalSection
            }
            .navigationTitle("设置")
        }
    }

    private var accountSection: some View {
        Section {
            NavigationLink {
                Text("个人信息")
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.blue.gradient)
                        .mark("avatar")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("林小满")
                            .font(.title3)
                            .fontWeight(.semibold)
                            .mark("account-name")
                        Text("个人信息、付款方式与订阅")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .mark("account-detail")
                    }
                }
                .mark("account-row")
            }
        }
    }

    private var networkSection: some View {
        Section {
            Toggle(isOn: $airplane) {
                rowLabel("飞行模式", symbol: "airplane", color: .orange, name: "airplane")
            }
            .mark("airplane-row")
            linkRow("无线局域网", value: "Home-5G", symbol: "wifi", color: .blue, name: "wifi")
            linkRow("蜂窝网络", value: "", symbol: "antenna.radiowaves.left.and.right", color: .green, name: "cellular")
        } header: {
            Text("网络").mark("network-header")
        } footer: {
            Text("打开飞行模式后，蜂窝网络会关闭，已连接的无线局域网与蓝牙设备可以继续使用。")
                .mark("network-footer")
        }
    }

    private var generalSection: some View {
        Section {
            linkRow("通知", value: "", symbol: "bell.fill", color: .red, name: "notifications")
            linkRow("专注模式", value: "关闭", symbol: "moon.fill", color: .indigo, name: "focus")
            linkRow("通用", value: "", symbol: "gear", color: .gray, name: "general")
            linkRow("隐私与安全性", value: "", symbol: "hand.raised.fill", color: .blue, name: "privacy")
        }
    }

    private func rowLabel(_ title: String, symbol: String, color: Color, name: String) -> some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: symbol, color: color)
                .mark("\(name)-icon")
            Text(title)
                .mark("\(name)-title")
        }
    }

    private func linkRow(_ title: String, value: String, symbol: String, color: Color, name: String) -> some View {
        NavigationLink {
            Text(title)
        } label: {
            HStack {
                rowLabel(title, symbol: symbol, color: color, name: name)
                Spacer()
                if !value.isEmpty {
                    Text(value)
                        .foregroundStyle(.secondary)
                        .mark("\(name)-value")
                }
            }
        }
    }
}

// MARK: - Inline title

private struct InlineTitlePage: View {
    private let entries: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "清晨的第一杯手冲咖啡", detail: "水温 92°C，粉水比 1:15，三段注水", symbol: "cup.and.saucer.fill", color: .brown),
        SymbolEntry(id: 1, title: "阳台上的小花园", detail: "五种不需要太多阳光也能长得很好的植物", symbol: "leaf.fill", color: .green),
        SymbolEntry(id: 2, title: "周末骑行路线", detail: "沿江 28 公里，全程几乎没有红绿灯", symbol: "bicycle", color: .orange),
        SymbolEntry(id: 3, title: "Reading List", detail: "Ten short books for a long weekend", symbol: "book.fill", color: .indigo),
        SymbolEntry(id: 4, title: "雨天适合听的专辑", detail: "一共 12 首，时长 46 分钟", symbol: "headphones", color: .pink),
    ]

    var body: some View {
        NavigationStack {
            List(entries) { entry in
                NavigationLink {
                    Text(entry.title)
                } label: {
                    EntryRow(entry: entry)
                        .mark("row-\(entry.id)")
                }
            }
            .listStyle(.plain)
            .navigationTitle("我的收藏")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: {
                        Text("编辑").mark("edit-label")
                    }
                }
            }
        }
    }
}

// MARK: - Title with subtitle

private struct MailEntry: Identifiable {
    let id: Int
    let sender: String
    let subject: String
    let preview: String
    let time: String
    let unread: Bool
}

private struct SubtitlePage: View {
    private let mails: [MailEntry] = [
        MailEntry(id: 0, sender: "陈以宁", subject: "下周的行程安排", preview: "酒店已经订好了，离会场步行大约十分钟。附件里是完整的时间表，你看看有没有冲突。", time: "09:41", unread: true),
        MailEntry(id: 1, sender: "Design Weekly", subject: "Issue 128: Quiet interfaces", preview: "This week we look at how spacing alone can explain the structure of a page.", time: "08:15", unread: true),
        MailEntry(id: 2, sender: "物业服务中心", subject: "电梯保养通知", preview: "3 号楼东侧电梯将于周四上午保养，期间请使用西侧电梯，给您带来不便敬请谅解。", time: "昨天", unread: false),
        MailEntry(id: 3, sender: "周牧", subject: "照片选好了", preview: "一共挑了 24 张，放在共享相簿里了。", time: "星期一", unread: false),
    ]

    var body: some View {
        NavigationStack {
            List(mails) { mail in
                MailRow(mail: mail)
                    .mark("row-\(mail.id)")
            }
            .listStyle(.plain)
            .navigationTitle("收件箱")
            .navigationSubtitle("2 封未读邮件")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: {
                        Label("写邮件", systemImage: "square.and.pencil").mark("compose-label")
                    }
                }
            }
        }
    }
}

private struct MailRow: View {
    let mail: MailEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(mail.unread ? Color.blue : Color.clear)
                .frame(width: 10, height: 10)
                .mark("dot-\(mail.id)")
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(mail.sender)
                        .font(.headline)
                        .mark("sender-\(mail.id)")
                    Spacer()
                    Text(mail.time)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .mark("time-\(mail.id)")
                }
                Text(mail.subject)
                    .font(.subheadline)
                    .mark("subject-\(mail.id)")
                Text(mail.preview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .mark("preview-\(mail.id)")
            }
        }
    }
}

// MARK: - Pushed detail

private struct PushedDetailPage: View {
    @State private var path: [String] = ["云栖竹径"]

    var body: some View {
        NavigationStack(path: $path) {
            List {
                NavigationLink("云栖竹径", value: "云栖竹径")
                NavigationLink("九溪烟树", value: "九溪烟树")
            }
            .navigationTitle("徒步路线")
            .navigationDestination(for: String.self) { name in
                TrailDetail(name: name)
            }
        }
    }
}

private struct TrailDetail: View {
    let name: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                hero
                heading
                facts
                Text("步道两旁是高大的毛竹，夏天也很凉快。前半段是平缓的石板路，过了洗心亭之后台阶变多，建议穿防滑的鞋子，并带上足够的水。")
                    .font(.body)
                    .mark("description")
                Button {} label: {
                    Text("开始导航")
                        .frame(maxWidth: .infinity)
                        .mark("start-label")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .mark("start-button")
            }
            .padding()
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {} label: {
                    Label("分享", systemImage: "square.and.arrow.up").mark("share-label")
                }
            }
        }
    }

    private var hero: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(LinearGradient(colors: [.mint, .green], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(height: 220)
            .overlay {
                Image(systemName: "mountain.2.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.white.opacity(0.9))
                    .mark("hero-symbol")
            }
            .mark("hero")
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name)
                .font(.title)
                .fontWeight(.bold)
                .mark("name")
            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .foregroundStyle(.yellow)
                    .mark("star")
                Text("4.8")
                    .fontWeight(.medium)
                    .mark("rating")
                Text("(1,286 条评价)")
                    .foregroundStyle(.secondary)
                    .mark("reviews")
            }
            .font(.subheadline)
        }
    }

    private var facts: some View {
        HStack(spacing: 12) {
            TrailFact(symbol: "figure.walk", value: "5.6 公里", title: "距离", name: "distance")
            TrailFact(symbol: "clock", value: "2 小时", title: "用时", name: "duration")
            TrailFact(symbol: "arrow.up.right", value: "320 米", title: "爬升", name: "climb")
        }
    }
}

private struct TrailFact: View {
    let symbol: String
    let value: String
    let title: String
    let name: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.green)
            Text(value)
                .font(.headline)
                .mark("\(name)-value")
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .mark("\(name)-card")
    }
}

// MARK: - Toolbar groups

private struct ToolbarGroupsPage: View {
    private let items = ["护照和身份证复印件", "充电器与转换插头", "一件薄外套，晚上海边风比较大，气温会降到 16 度左右", "防晒霜", "Kindle"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("出发前要带的东西")
                        .font(.title2)
                        .fontWeight(.bold)
                        .mark("heading")
                    Text("6 月 8 日 星期一 · 共 5 项")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .mark("summary")
                    checklist
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
        }
    }

    private var checklist: some View {
        ForEach(items.indices, id: \.self) { index in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: index < 2 ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(index < 2 ? Color.accentColor : Color.secondary)
                    .mark("check-\(index)")
                Text(items[index])
                    .foregroundStyle(index < 2 ? .secondary : .primary)
                    .mark("item-\(index)")
            }
        }
    }

    @ToolbarContentBuilder private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {} label: {
                Label("边栏", systemImage: "sidebar.left").mark("sidebar-label")
            }
        }
        ToolbarItem(placement: .principal) {
            VStack(spacing: 0) {
                Text("旅行清单")
                    .font(.headline)
                    .mark("principal-title")
                Text("已同步")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .mark("principal-status")
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {} label: {
                Label("撤销", systemImage: "arrow.uturn.backward").mark("undo-label")
            }
            Button {} label: {
                Label("分享", systemImage: "square.and.arrow.up").mark("share-label")
            }
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            Button {} label: {
                Label("更多", systemImage: "ellipsis").mark("more-label")
            }
        }
    }
}

// MARK: - Bottom bar

private struct BottomBarPage: View {
    private let colors: [Color] = [.orange, .pink, .purple, .blue, .cyan, .teal, .green, .mint, .yellow, .red, .indigo, .brown]
    private let symbols = ["sun.max.fill", "heart.fill", "sparkles", "drop.fill", "cloud.fill", "fish.fill", "leaf.fill", "tree.fill", "star.fill", "flame.fill", "moon.stars.fill", "pawprint.fill"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(colors.indices, id: \.self) { index in
                        photo(index)
                    }
                }
            }
            .navigationTitle("海边的夏天")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
        }
    }

    private func photo(_ index: Int) -> some View {
        Rectangle()
            .fill(colors[index].gradient)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(systemName: symbols[index])
                    .font(.title)
                    .foregroundStyle(.white)
            }
            .mark("photo-\(index)")
    }

    @ToolbarContentBuilder private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {} label: {
                Text("选择").mark("select-label")
            }
        }
        ToolbarItem(placement: .bottomBar) {
            Button {} label: {
                Label("分享", systemImage: "square.and.arrow.up").mark("share-label")
            }
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItemGroup(placement: .bottomBar) {
            Button {} label: {
                Label("喜欢", systemImage: "heart").mark("like-label")
            }
            Button {} label: {
                Label("信息", systemImage: "info.circle").mark("info-label")
            }
            Button {} label: {
                Label("调整", systemImage: "slider.horizontal.3").mark("adjust-label")
            }
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button {} label: {
                Label("删除", systemImage: "trash").mark("delete-label")
            }
        }
    }
}

// MARK: - Three tabs

private struct ThreeTabsPage: View {
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            Tab("今天", systemImage: "sun.max.fill", value: 0) {
                TodayHabits()
            }
            Tab("统计", systemImage: "chart.bar.fill", value: 1) {
                Text("统计")
            }
            Tab("我的", systemImage: "person.fill", value: 2) {
                Text("我的")
            }
        }
    }
}

private struct TodayHabits: View {
    private let habits: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "喝水", detail: "6 / 8 杯", symbol: "drop.fill", color: .cyan),
        SymbolEntry(id: 1, title: "散步", detail: "4,820 / 8,000 步", symbol: "figure.walk", color: .green),
        SymbolEntry(id: 2, title: "阅读", detail: "已连续坚持 21 天", symbol: "book.fill", color: .orange),
    ]
    private let progress: [Double] = [0.75, 0.6, 1]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    summary
                    ForEach(habits) { habit in
                        card(habit)
                    }
                }
                .padding(.horizontal)
            }
            .navigationTitle("今天")
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("就快完成了")
                .font(.title2)
                .fontWeight(.bold)
                .mark("summary-title")
            Text("再走 3,180 步，喝 2 杯水，今天的目标就全部达成。")
                .font(.subheadline)
                .mark("summary-text")
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(LinearGradient(colors: [.blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .mark("summary-card")
    }

    private func card(_ habit: SymbolEntry) -> some View {
        VStack(spacing: 12) {
            EntryRow(entry: habit)
            ProgressView(value: progress[habit.id])
                .tint(habit.color)
                .mark("progress-\(habit.id)")
        }
        .padding(16)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .mark("card-\(habit.id)")
    }
}

// MARK: - Five tabs

private struct FiveTabsPage: View {
    @State private var selection = 3

    var body: some View {
        TabView(selection: $selection) {
            Tab("首页", systemImage: "house.fill", value: 0) {
                Text("首页")
            }
            Tab("分类", systemImage: "square.grid.2x2.fill", value: 1) {
                Text("分类")
            }
            Tab("购物车", systemImage: "cart.fill", value: 2) {
                Text("购物车")
            }
            .badge(3)
            Tab("消息", systemImage: "message.fill", value: 3) {
                MessageList()
            }
            .badge("99+")
            Tab("我的", systemImage: "person.fill", value: 4) {
                Text("我的")
            }
        }
        .tint(.orange)
    }
}

private struct MessageList: View {
    private let entries: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "订单助手", detail: "您的包裹已到达驿站，请凭取件码 8-2-3016 领取", symbol: "shippingbox.fill", color: .orange),
        SymbolEntry(id: 1, title: "木头家居旗舰店", detail: "亲，餐桌的安装视频已经发给您了", symbol: "chair.lounge.fill", color: .brown),
        SymbolEntry(id: 2, title: "优惠活动", detail: "满 300 减 40，今晚 24 点结束", symbol: "tag.fill", color: .red),
        SymbolEntry(id: 3, title: "Customer Service", detail: "Your refund has been approved.", symbol: "headphones", color: .blue),
    ]
    private let times = ["10:24", "09:50", "昨天", "6/5"]

    var body: some View {
        NavigationStack {
            List(entries) { entry in
                EntryRow(entry: entry, note: times[entry.id])
                    .mark("row-\(entry.id)")
            }
            .listStyle(.plain)
            .navigationTitle("消息")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Search tab

private struct SearchTabPage: View {
    @State private var selection = 0
    @State private var query = ""

    var body: some View {
        TabView(selection: $selection) {
            Tab("精选", systemImage: "star.fill", value: 0) {
                FeaturedRecipes()
            }
            Tab("菜谱", systemImage: "fork.knife", value: 1) {
                Text("菜谱")
            }
            Tab("收藏", systemImage: "bookmark.fill", value: 2) {
                Text("收藏")
            }
            Tab(value: 3, role: .search) {
                NavigationStack {
                    Text("搜索菜谱")
                        .navigationTitle("搜索")
                }
                .searchable(text: $query)
            }
        }
    }
}

private struct FeaturedRecipes: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    RecipeCard(title: "番茄牛腩", detail: "炖煮 90 分钟 · 4 人份", symbol: "frying.pan.fill", color: .red, name: "stew")
                    RecipeCard(title: "柠檬薄荷苏打", detail: "5 分钟就能做好的夏日饮料，不需要任何特别的工具", symbol: "wineglass.fill", color: .mint, name: "soda")
                }
                .padding(.horizontal)
            }
            .navigationTitle("精选")
        }
    }
}

private struct RecipeCard: View {
    let title: String
    let detail: String
    let symbol: String
    let color: Color
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(color.gradient)
                .frame(height: 180)
                .overlay {
                    Image(systemName: symbol)
                        .font(.system(size: 60))
                        .foregroundStyle(.white)
                        .mark("\(name)-symbol")
                }
                .mark("\(name)-image")
            HStack {
                Text(title)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .mark("\(name)-title")
                Spacer()
                Image(systemName: "bookmark")
                    .foregroundStyle(.tint)
                    .mark("\(name)-bookmark")
            }
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .mark("\(name)-detail")
        }
        .mark("\(name)-card")
    }
}

// MARK: - Tab bar with accessory

private struct AccessoryTabsPage: View {
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            Tab("现在就听", systemImage: "play.circle.fill", value: 0) {
                AlbumGrid()
            }
            Tab("广播", systemImage: "dot.radiowaves.left.and.right", value: 1) {
                Text("广播")
            }
            Tab("资料库", systemImage: "music.note.list", value: 2) {
                Text("资料库")
            }
        }
        .tint(.pink)
        .tabViewBottomAccessory {
            NowPlayingBar()
        }
    }
}

private struct NowPlayingBar: View {
    var body: some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: "music.note", color: .purple)
                .mark("playing-cover")
            Text("夏夜的风")
                .font(.subheadline)
                .fontWeight(.medium)
                .lineLimit(1)
                .mark("playing-title")
            Spacer()
            Button {} label: {
                Image(systemName: "play.fill").mark("play-symbol")
            }
            Button {} label: {
                Image(systemName: "forward.fill").mark("next-symbol")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .mark("playing-bar")
    }
}

private struct AlbumGrid: View {
    private let albums: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "海岸线", detail: "南风乐队", symbol: "water.waves", color: .blue),
        SymbolEntry(id: 1, title: "Night Drive", detail: "The Lanterns", symbol: "car.fill", color: .indigo),
        SymbolEntry(id: 2, title: "很久很久以前的那个下午", detail: "许知遥", symbol: "sun.haze.fill", color: .orange),
        SymbolEntry(id: 3, title: "雨声练习曲", detail: "钢琴独奏", symbol: "cloud.rain.fill", color: .teal),
    ]
    private let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(albums) { album in
                        cell(album)
                    }
                }
                .padding(.horizontal)
            }
            .navigationTitle("现在就听")
        }
    }

    private func cell(_ album: SymbolEntry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(album.color.gradient)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Image(systemName: album.symbol)
                        .font(.largeTitle)
                        .foregroundStyle(.white)
                }
                .mark("cover-\(album.id)")
                .padding(.bottom, 4)
            Text(album.title)
                .font(.subheadline)
                .lineLimit(1)
                .mark("album-\(album.id)")
            Text(album.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .mark("artist-\(album.id)")
        }
    }
}

// MARK: - Pages with dots

private struct PageDotsPage: View {
    @State private var selection = 0

    private let steps: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "记录每一次出发", detail: "自动保存路线、里程和沿途的照片，回家以后也能重新走一遍。", symbol: "map.fill", color: .blue),
        SymbolEntry(id: 1, title: "和朋友一起", detail: "邀请朋友加入行程，每个人都能补充自己的发现。", symbol: "person.2.fill", color: .orange),
        SymbolEntry(id: 2, title: "没有网络也能用", detail: "提前下载地图，在山里也不会迷路。", symbol: "arrow.down.circle.fill", color: .green),
    ]

    var body: some View {
        VStack(spacing: 16) {
            TabView(selection: $selection) {
                ForEach(steps) { step in
                    WelcomeStep(step: step).tag(step.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .mark("pager")
            buttons
        }
        .padding(.bottom, 12)
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Button {} label: {
                Text("继续")
                    .frame(maxWidth: .infinity)
                    .mark("continue-label")
            }
            .buttonStyle(.borderedProminent)
            .mark("continue-button")
            Button {} label: {
                Text("跳过介绍").mark("skip-label")
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
    }
}

private struct WelcomeStep: View {
    let step: SymbolEntry

    // Only the page in sight has marks: whether its neighbours are laid out is up to the system.
    var body: some View {
        if step.id == 0 {
            VStack(spacing: 20) {
                picture.mark("picture")
                title.mark("title")
                detail.mark("detail")
            }
            .padding(.horizontal, 32)
        } else {
            VStack(spacing: 20) {
                picture
                title
                detail
            }
            .padding(.horizontal, 32)
        }
    }

    private var picture: some View {
        Circle()
            .fill(step.color.gradient)
            .frame(width: 180, height: 180)
            .overlay {
                Image(systemName: step.symbol)
                    .font(.system(size: 72))
                    .foregroundStyle(.white)
            }
    }

    private var title: some View {
        Text(step.title)
            .font(.title)
            .fontWeight(.bold)
    }

    private var detail: some View {
        Text(step.detail)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
}

// MARK: - Medium sheet

private struct MediumSheetPage: View {
    @State private var showsFilter = false

    private let entries: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "湖畔民宿", detail: "¥ 420 / 晚 · 4.9 分", symbol: "house.fill", color: .teal),
        SymbolEntry(id: 1, title: "老城青年旅舍", detail: "¥ 88 / 晚 · 4.6 分", symbol: "bed.double.fill", color: .orange),
        SymbolEntry(id: 2, title: "Hillside Hotel", detail: "¥ 760 / 晚 · 4.7 分", symbol: "building.2.fill", color: .indigo),
    ]

    var body: some View {
        NavigationStack {
            List(entries) { entry in
                EntryRow(entry: entry)
                    .mark("row-\(entry.id)")
            }
            .navigationTitle("住宿")
        }
        .onAppear { showsFilter = true }
        .sheet(isPresented: $showsFilter) {
            FilterSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }
}

private struct FilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var order = 0
    @State private var breakfast = true
    @State private var price = 500.0

    var body: some View {
        NavigationStack {
            Form {
                Picker("排序", selection: $order) {
                    Text("推荐").tag(0)
                    Text("价格").tag(1)
                    Text("评分").tag(2)
                }
                .pickerStyle(.segmented)
                .mark("order-picker")
                Section {
                    Toggle("含早餐", isOn: $breakfast)
                        .mark("breakfast-row")
                    priceRow
                } footer: {
                    Text("价格为每晚均价，已包含税费。").mark("price-footer")
                }
            }
            .navigationTitle("筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
        }
    }

    private var priceRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("最高价格").mark("price-title")
                Spacer()
                Text("¥ 500")
                    .foregroundStyle(.secondary)
                    .mark("price-value")
            }
            Slider(value: $price, in: 0...1000)
                .mark("price-slider")
        }
    }

    @ToolbarContentBuilder private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .cancel) {
                dismiss()
            } label: {
                Text("取消").mark("cancel-label")
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(role: .confirm) {
                dismiss()
            } label: {
                Text("完成").mark("done-label")
            }
        }
    }
}

// MARK: - Large sheet

private struct LargeSheetPage: View {
    @State private var showsEditor = false

    var body: some View {
        NavigationStack {
            List {
                Text("团队周会")
                Text("牙医预约")
            }
            .navigationTitle("日程")
        }
        .onAppear { showsEditor = true }
        .sheet(isPresented: $showsEditor) {
            EventEditor()
        }
    }
}

private struct EventEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = "和设计团队吃午饭"
    @State private var place = ""
    @State private var allDay = false
    @State private var notes = "记得提前订位，靠窗的桌子比较安静。"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("标题", text: $title)
                        .mark("title-field")
                    TextField("地点或视频通话", text: $place)
                        .mark("place-field")
                }
                timeSection
                notesSection
                Section {
                    Button(role: .destructive) {} label: {
                        Text("删除日程")
                            .frame(maxWidth: .infinity)
                            .mark("delete-label")
                    }
                }
            }
            .navigationTitle("编辑日程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
        }
    }

    private var timeSection: some View {
        Section {
            Toggle("全天", isOn: $allDay)
                .mark("all-day-row")
            LabeledContent("开始", value: "6月8日 12:00")
                .mark("start-row")
            LabeledContent("结束", value: "6月8日 13:30")
                .mark("end-row")
            LabeledContent("重复", value: "永不")
                .mark("repeat-row")
        }
    }

    private var notesSection: some View {
        Section {
            TextField("备注", text: $notes, axis: .vertical)
                .lineLimit(3, reservesSpace: true)
                .mark("notes-field")
        } header: {
            Text("备注").mark("notes-header")
        }
    }

    // The two buttons have the look that the system gives to their roles.
    @ToolbarContentBuilder private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(role: .confirm) { dismiss() }
        }
    }
}

// MARK: - Sheet of a fixed height

private struct HeightSheetPage: View {
    @State private var showsPayment = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("拿铁 大杯", value: "¥ 32.00").mark("latte-row")
                    LabeledContent("可颂", value: "¥ 18.00").mark("croissant-row")
                }
                Section {
                    LabeledContent("合计", value: "¥ 50.00")
                        .fontWeight(.semibold)
                        .mark("total-row")
                }
            }
            .navigationTitle("确认订单")
        }
        .onAppear { showsPayment = true }
        .sheet(isPresented: $showsPayment) {
            PaymentSheet()
                .presentationDetents([.height(320)])
        }
    }
}

private struct PaymentSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "creditcard.fill")
                .font(.system(size: 40))
                .foregroundStyle(.tint)
                .mark("card-symbol")
            VStack(spacing: 4) {
                Text("¥ 50.00")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .mark("amount")
                Text("街角咖啡 · 尾号 6408 的储蓄卡")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .mark("account")
            }
            VStack(spacing: 10) {
                payButton
                Button {
                    dismiss()
                } label: {
                    Text("更换付款方式").mark("change-label")
                }
                .mark("change-button")
            }
        }
        .padding(24)
        .mark("sheet-content")
    }

    private var payButton: some View {
        Button {
            dismiss()
        } label: {
            Text("确认付款")
                .frame(maxWidth: .infinity)
                .mark("pay-label")
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .mark("pay-button")
    }
}

// MARK: - Alerts

private struct TwoButtonAlertPage: View {
    @State private var showsAlert = false

    private let devices: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "客厅音箱", detail: "已连接", symbol: "hifispeaker.fill", color: .gray),
        SymbolEntry(id: 1, title: "卧室台灯", detail: "亮度 40%", symbol: "lamp.table.fill", color: .yellow),
        SymbolEntry(id: 2, title: "Front Door", detail: "已上锁", symbol: "lock.fill", color: .green),
    ]

    var body: some View {
        NavigationStack {
            List(devices) { device in
                EntryRow(entry: device)
                    .mark("row-\(device.id)")
            }
            .navigationTitle("我的设备")
        }
        .onAppear { showsAlert = true }
        .alert("移除“客厅音箱”？", isPresented: $showsAlert) {
            Button("取消", role: .cancel) {}
            Button("移除", role: .destructive) {}
        } message: {
            Text("移除后，相关的自动化场景也会停止运行。你可以随时重新添加这个设备。")
        }
    }
}

private struct ThreeButtonAlertPage: View {
    @State private var showsAlert = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("给十年后的自己")
                        .font(.title2)
                        .fontWeight(.bold)
                        .mark("heading")
                    Text("你好。写这封信的时候窗外正在下雨，桌上的茶还是热的。")
                        .mark("paragraph-0")
                    Text("不知道你现在住在哪座城市，是不是还保留着每天散步的习惯。如果忘记了，就从今天晚上重新开始吧。")
                        .mark("paragraph-1")
                    Text("共 72 字")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .mark("word-count")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("草稿")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {} label: {
                        Label("关闭", systemImage: "xmark").mark("close-label")
                    }
                }
            }
        }
        .onAppear { showsAlert = true }
        .alert("要保存草稿吗？", isPresented: $showsAlert) {
            Button("保存草稿") {}
            Button("不保存", role: .destructive) {}
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text("如果不保存，刚才的修改将会丢失。")
        }
    }
}

private struct TextFieldAlertPage: View {
    @State private var showsAlert = false
    @State private var name = ""

    private let folders: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "工作", detail: "42 个文件", symbol: "folder.fill", color: .blue),
        SymbolEntry(id: 1, title: "家庭照片", detail: "1,204 个文件", symbol: "folder.fill", color: .blue),
        SymbolEntry(id: 2, title: "Receipts 2026", detail: "17 个文件", symbol: "folder.fill", color: .blue),
    ]

    var body: some View {
        NavigationStack {
            List(folders) { folder in
                EntryRow(entry: folder)
                    .mark("row-\(folder.id)")
            }
            .navigationTitle("文件")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: {
                        Label("新建文件夹", systemImage: "folder.badge.plus").mark("new-folder-label")
                    }
                }
            }
        }
        .onAppear { showsAlert = true }
        .alert("新建文件夹", isPresented: $showsAlert) {
            TextField("文件夹名称", text: $name)
            Button("取消", role: .cancel) {}
            Button("创建") {}
        } message: {
            Text("请输入新文件夹的名称。")
        }
    }
}

// MARK: - Confirmation dialog

private struct ConfirmationPage: View {
    @State private var showsDialog = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .top, endPoint: .bottom))
                    .frame(height: 380)
                    .overlay {
                        Image(systemName: "sunset.fill")
                            .font(.system(size: 88))
                            .foregroundStyle(.white)
                            .mark("photo-symbol")
                    }
                    .mark("photo")
                VStack(spacing: 4) {
                    Text("傍晚的码头")
                        .font(.headline)
                        .mark("photo-title")
                    Text("4032 × 3024 · 3.6 MB")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .mark("photo-detail")
                }
                deleteButton
                Spacer()
            }
            .padding()
            .navigationTitle("照片")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { showsDialog = true }
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            showsDialog = true
        } label: {
            Label("删除照片", systemImage: "trash").mark("delete-label")
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .mark("delete-button")
        .confirmationDialog("删除这张照片？", isPresented: $showsDialog, titleVisibility: .visible) {
            Button("从相簿中移除") {}
            Button("删除照片", role: .destructive) {}
            Button("取消", role: .cancel) {}
        } message: {
            Text("照片会在“最近删除”中保留 30 天。")
        }
    }
}

// MARK: - Popover

private struct PopoverPage: View {
    @State private var showsTip = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                scoreCard
                Text("昨晚睡得不错。入睡用了 12 分钟，中途醒来 1 次，深睡时间比上周的平均值多了 18 分钟。")
                    .foregroundStyle(.secondary)
                    .mark("summary")
                Spacer()
            }
            .padding()
            .navigationTitle("睡眠")
        }
        .onAppear { showsTip = true }
    }

    private var scoreCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("睡眠评分")
                    .font(.headline)
                    .mark("score-title")
                Spacer()
                infoButton
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("86")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundStyle(.indigo)
                    .mark("score")
                Text("/ 100")
                    .foregroundStyle(.secondary)
                    .mark("score-limit")
            }
        }
        .padding(20)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .mark("score-card")
    }

    private var infoButton: some View {
        Button {
            showsTip = true
        } label: {
            Image(systemName: "info.circle")
                .font(.title3)
                .mark("info-symbol")
        }
        .popover(isPresented: $showsTip) {
            ScoreTip()
                .presentationCompactAdaptation(.popover)
        }
    }
}

private struct ScoreTip: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("评分是怎么算的？")
                .font(.headline)
                .mark("tip-title")
            Text("由睡眠时长、规律程度和中途醒来的次数共同决定。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .mark("tip-text")
            tipRow("时长", points: "50 分", name: "length")
            tipRow("规律", points: "30 分", name: "rhythm")
            tipRow("中断", points: "20 分", name: "breaks")
        }
        .frame(width: 240, alignment: .leading)
        .padding()
        .mark("tip-content")
    }

    private func tipRow(_ title: String, points: String, name: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(points).foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .mark("tip-\(name)")
    }
}

// MARK: - Full screen cover

private struct CoverPage: View {
    @State private var showsOffer = false

    var body: some View {
        NavigationStack {
            Text("首页")
                .navigationTitle("首页")
        }
        .onAppear { showsOffer = true }
        .fullScreenCover(isPresented: $showsOffer) {
            MembershipOffer()
        }
    }
}

private struct MembershipOffer: View {
    @Environment(\.dismiss) private var dismiss

    private let benefits: [SymbolEntry] = [
        SymbolEntry(id: 0, title: "无限云端备份", detail: "照片与视频保持原始画质", symbol: "icloud.fill", color: .blue),
        SymbolEntry(id: 1, title: "全家共享", detail: "最多 6 位成员一起使用", symbol: "person.3.fill", color: .green),
        SymbolEntry(id: 2, title: "Priority Support", detail: "工作日 2 小时内回复", symbol: "bubble.left.fill", color: .orange),
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                heading
                VStack(spacing: 18) {
                    ForEach(benefits) { benefit in
                        EntryRow(entry: benefit)
                            .mark("benefit-\(benefit.id)")
                    }
                }
                Spacer()
                footer
            }
            .padding(24)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }

    private var heading: some View {
        VStack(spacing: 12) {
            Image(systemName: "crown.fill")
                .font(.system(size: 56))
                .foregroundStyle(.yellow.gradient)
                .mark("crown")
            Text("升级到专业版")
                .font(.largeTitle)
                .fontWeight(.bold)
                .mark("heading")
            Text("解锁全部功能，前 14 天免费体验")
                .foregroundStyle(.secondary)
                .mark("subheading")
        }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Text("开始免费试用")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .mark("trial-label")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .mark("trial-button")
            Text("试用结束后每年 ¥ 128，可随时在账户设置中取消订阅。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .mark("terms")
        }
    }
}
