import SwiftUI

extension Specimen {
    @MainActor static var lists: [Specimen] {
        [
            Specimen("lists-settings") { ListsSettingsPage() },
            Specimen("lists-plain-subtitles") { ListsPlacesPage() },
            Specimen("lists-inbox") { ListsInboxPage() },
            Specimen("lists-contacts") { ListsContactsPage() },
            Specimen("lists-form-controls") { ListsFormControlsPage() },
            Specimen("lists-form-choices") { ListsFormChoicesPage() },
            Specimen("lists-form-notes") { ListsFormNotesPage() },
            Specimen("lists-custom-rows") { ListsCustomRowsPage() },
            Specimen("lists-edit-mode") { ListsEditModePage() },
            Specimen("lists-checklist") { ListsChecklistPage() },
            Specimen("lists-order-detail") { ListsOrderPage() },
            Specimen("lists-disclosure") { ListsDisclosurePage() },
            Specimen("lists-searchable") { ListsSearchPage() },
            Specimen("lists-searchable-drawer") { ListsSearchDrawerPage() },
            Specimen("lists-empty") { ListsEmptyPage() },
            Specimen("lists-sidebar") { ListsSidebarPage() },
            Specimen("lists-downloads") { ListsDownloadsPage() },
        ]
    }
}

// MARK: - Shared pieces

/// A white symbol on a coloured tile, as in a settings list.
private struct ListsIconTile: View {
    let symbol: String
    let color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(color, in: RoundedRectangle(cornerRadius: 7))
    }
}

private struct ListsAvatar: View {
    let text: String
    let color: Color
    let size: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: Circle())
    }
}

// MARK: - Settings

private struct ListsSettingsPage: View {
    @State private var airplane = false

    var body: some View {
        NavigationStack {
            List {
                Section { profile }
                Section { connections }
                Section { attention }
                Section { general }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("设置")
        }
    }

    private var profile: some View {
        NavigationLink {
            Text("账户")
        } label: {
            HStack(spacing: 14) {
                ListsAvatar(text: "林", color: .indigo, size: 60).mark("avatar")
                VStack(alignment: .leading, spacing: 3) {
                    Text("林晓雨").font(.title2).mark("profile-name")
                    Text("账户、云存储、购买项目与家人共享")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .mark("profile-detail")
                }
            }
            .mark("profile")
        }
    }

    @ViewBuilder private var connections: some View {
        Toggle(isOn: $airplane) {
            ListsSettingLabel(title: "飞行模式", symbol: "airplane", color: .orange, name: "airplane")
        }
        .mark("row-airplane")
        ListsSettingLink(title: "无线局域网", symbol: "wifi", color: .blue, value: "Home-5G", name: "wifi")
        ListsSettingLink(title: "蜂窝网络", symbol: "antenna.radiowaves.left.and.right", color: .green, value: nil, name: "cellular")
        ListsSettingLink(title: "个人热点", symbol: "personalhotspot", color: .green, value: "关闭", name: "hotspot")
    }

    @ViewBuilder private var attention: some View {
        ListsSettingLink(title: "通知", symbol: "bell.badge.fill", color: .red, value: nil, name: "notifications")
        ListsSettingLink(title: "专注模式", symbol: "moon.fill", color: .indigo, value: "工作", name: "focus")
    }

    @ViewBuilder private var general: some View {
        ListsSettingLink(title: "通用", symbol: "gear", color: .gray, value: nil, name: "general")
        ListsSettingLink(title: "软件更新", symbol: "arrow.down.circle.fill", color: .gray, value: nil, name: "update")
            .badge(1)
        ListsSettingLink(title: "显示与亮度", symbol: "sun.max.fill", color: .blue, value: "自动", name: "display")
    }
}

private struct ListsSettingLabel: View {
    let title: String
    let symbol: String
    let color: Color
    let name: String

    var body: some View {
        Label {
            Text(title).mark("title-\(name)")
        } icon: {
            ListsIconTile(symbol: symbol, color: color).mark("icon-\(name)")
        }
    }
}

private struct ListsSettingLink: View {
    let title: String
    let symbol: String
    let color: Color
    let value: String?
    let name: String

    var body: some View {
        NavigationLink {
            Text(title)
        } label: {
            if let value {
                LabeledContent {
                    Text(value).mark("value-\(name)")
                } label: {
                    label
                }
            } else {
                label
            }
        }
    }

    private var label: some View {
        ListsSettingLabel(title: title, symbol: symbol, color: color, name: name)
    }
}

// MARK: - Plain list with subtitles

private struct ListsPlace: Identifiable {
    let id: Int
    let name: String
    let detail: String
    let distance: String
    let symbol: String
    let color: Color

    static let all: [ListsPlace] = [
        ListsPlace(id: 0, name: "梧桐树下咖啡", detail: "咖啡馆 · 营业至 22:00", distance: "350 米", symbol: "cup.and.saucer.fill", color: .brown),
        ListsPlace(id: 1, name: "市立图书馆", detail: "图书馆 · 周一闭馆，自习区需要提前一天在小程序里预约", distance: "800 米", symbol: "books.vertical.fill", color: .blue),
        ListsPlace(id: 2, name: "滨江绿道", detail: "公园 · 全天开放", distance: "1.2 公里", symbol: "leaf.fill", color: .green),
        ListsPlace(id: 3, name: "Blue Note Jazz Club", detail: "现场音乐 · 今晚 20:30 演出", distance: "2.6 公里", symbol: "music.note", color: .purple),
        ListsPlace(id: 4, name: "老城区自行车修理与租赁服务中心", detail: "自行车店 · 营业至 18:00", distance: "3.1 公里", symbol: "bicycle", color: .orange),
        ListsPlace(id: 5, name: "海岸影城", detail: "电影院 · 7 个影厅", distance: "4.8 公里", symbol: "film.fill", color: .red),
        ListsPlace(id: 6, name: "东站", detail: "火车站 · 地铁 1、4 号线", distance: "6 公里", symbol: "tram.fill", color: .teal),
    ]
}

private struct ListsPlacesPage: View {
    var body: some View {
        NavigationStack {
            List(ListsPlace.all) { place in
                ListsPlaceRow(place: place)
            }
            .listStyle(.plain)
            .navigationTitle("附近")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: {
                        Image(systemName: "map").mark("map-icon")
                    }
                    .accessibilityLabel("地图")
                }
            }
        }
    }
}

private struct ListsPlaceRow: View {
    let place: ListsPlace

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: place.symbol)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(place.color.gradient, in: Circle())
                .mark("avatar-\(place.id)")
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name)
                    .font(.headline)
                    .lineLimit(1)
                    .mark("name-\(place.id)")
                Text(place.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .mark("detail-\(place.id)")
            }
            Spacer(minLength: 8)
            Text(place.distance)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .mark("distance-\(place.id)")
        }
        .mark("row-\(place.id)")
    }
}

// MARK: - Inbox

private struct ListsMail: Identifiable {
    let id: Int
    let sender: String
    let time: String
    let subject: String
    let preview: String
    let unread: Bool
    let attachment: Bool

    static let all: [ListsMail] = [
        ListsMail(id: 0, sender: "陈思远", time: "09:41", subject: "周四评审会的材料", preview: "大家好，附件是修改后的方案，第三部分增加了成本对比，请在会前看一遍，有问题直接在文档里留言。", unread: true, attachment: true),
        ListsMail(id: 1, sender: "City Library", time: "08:15", subject: "Your loan is due soon", preview: "Two items on your account are due on Friday. You can renew them online or at any branch.", unread: true, attachment: false),
        ListsMail(id: 2, sender: "物业服务中心", time: "昨天", subject: "关于 6 号楼电梯年度检修的通知", preview: "检修时间为周六上午 9 点到 11 点，期间请使用东侧电梯，给您带来不便敬请谅解。", unread: false, attachment: false),
        ListsMail(id: 3, sender: "王雅", time: "昨天", subject: "照片", preview: "上周末拍的都在这里了。", unread: false, attachment: true),
        ListsMail(id: 4, sender: "航空公司客户服务部（请勿回复）", time: "星期二", subject: "行程单：上海 — 成都", preview: "您的订单已出票，请在起飞前 90 分钟到达机场办理值机与托运手续。", unread: false, attachment: true),
        ListsMail(id: 5, sender: "Marco Bianchi", time: "星期一", subject: "Re: Workshop schedule", preview: "Works for me. I will bring the samples and we can start at ten.", unread: false, attachment: false),
    ]
}

private struct ListsInboxPage: View {
    var body: some View {
        NavigationStack {
            List(ListsMail.all) { mail in
                NavigationLink {
                    Text(mail.subject)
                } label: {
                    ListsMailRow(mail: mail)
                }
                .swipeActions(edge: .trailing) {
                    Button("删除", systemImage: "trash", role: .destructive) {}
                    Button("旗标", systemImage: "flag") {}.tint(.orange)
                }
            }
            .listStyle(.plain)
            .navigationTitle("收件箱")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: { Text("编辑").mark("edit") }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {} label: { Image(systemName: "line.3.horizontal.decrease").mark("filter") }
                        .accessibilityLabel("过滤")
                }
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) {
                    Button {} label: { Image(systemName: "square.and.pencil").mark("compose") }
                        .accessibilityLabel("写邮件")
                }
            }
        }
    }
}

private struct ListsMailRow: View {
    let mail: ListsMail

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(mail.unread ? Color.blue : Color.clear)
                .frame(width: 10, height: 10)
                .padding(.top, 6)
                .mark("dot-\(mail.id)")
            VStack(alignment: .leading, spacing: 2) {
                heading
                Text(mail.subject)
                    .font(.subheadline)
                    .lineLimit(1)
                    .mark("subject-\(mail.id)")
                Text(mail.preview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .mark("preview-\(mail.id)")
            }
        }
    }

    private var heading: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(mail.sender)
                .font(.headline)
                .lineLimit(1)
                .mark("sender-\(mail.id)")
            Spacer(minLength: 4)
            if mail.attachment {
                Image(systemName: "paperclip")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(mail.time)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize()
                .mark("time-\(mail.id)")
        }
    }
}

// MARK: - Contacts

private struct ListsContactGroup: Identifiable {
    let id: String
    let names: [String]

    static let all: [ListsContactGroup] = [
        ListsContactGroup(id: "A", names: ["安静", "Alice Morgan"]),
        ListsContactGroup(id: "C", names: ["陈思远", "程一诺", "Carlos Vega"]),
        ListsContactGroup(id: "H", names: ["何文静", "黄子轩"]),
        ListsContactGroup(id: "L", names: ["李明", "林晓雨", "刘洋"]),
        ListsContactGroup(id: "W", names: ["王雅", "吴昊"]),
        ListsContactGroup(id: "Z", names: ["张伟", "周明轩", "朱丽叶"]),
    ]
}

private struct ListsContactsPage: View {
    var body: some View {
        NavigationStack {
            List {
                myCard
                ForEach(ListsContactGroup.all) { group in
                    Section {
                        ForEach(group.names.indices, id: \.self) { index in
                            text(group.names[index], in: group, name: "name-\(group.id.lowercased())-\(index)")
                        }
                    } header: {
                        text(group.id, in: group, name: "header-\(group.id.lowercased())")
                    }
                    .sectionIndexLabel(Text(group.id))
                }
            }
            .listStyle(.plain)
            .listSectionIndexVisibility(.visible)
            .navigationTitle("通讯录")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: { Image(systemName: "plus").mark("add") }
                        .accessibilityLabel("新建联系人")
                }
            }
        }
    }

    /// The later groups start below the screen, so they have no marks.
    @ViewBuilder private func text(_ text: String, in group: ListsContactGroup, name: String) -> some View {
        if ["A", "C", "H"].contains(group.id) {
            Text(text).mark(name)
        } else {
            Text(text)
        }
    }

    private var myCard: some View {
        HStack(spacing: 12) {
            ListsAvatar(text: "林", color: .indigo, size: 56).mark("my-avatar")
            VStack(alignment: .leading) {
                Text("林晓雨").font(.title3.weight(.semibold)).mark("my-name")
                Text("我的名片")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .mark("my-detail")
            }
        }
        .mark("my-card")
    }
}

// MARK: - Form with controls

private enum ListsClock {
    /// 29 May 2026, 10:00 in Shanghai.
    static let start = Date(timeIntervalSince1970: 1_780_020_000)
    static let zone = TimeZone(identifier: "Asia/Shanghai") ?? .gmt
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.timeZone = zone
        return calendar
    }
}

private struct ListsFormControlsPage: View {
    @State private var title = "季度回顾"
    @State private var place = ""
    @State private var password = "abcdef"
    @State private var date = ListsClock.start
    @State private var remind = true
    @State private var reminder = 1
    @State private var guests = 4
    @State private var volume = 0.6
    @State private var color = Color.blue
    @State private var kind = 0

    var body: some View {
        NavigationStack {
            Form {
                Section { texts }
                Section { times }
                Section { alerts }
                Section { looks }
            }
            .navigationTitle("新建日程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {} label: { Text("取消").mark("cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {} label: { Text("添加").mark("confirm") }
                }
            }
        }
        .environment(\.timeZone, ListsClock.zone)
        .environment(\.calendar, ListsClock.calendar)
    }

    @ViewBuilder private var texts: some View {
        TextField("标题", text: $title).mark("title-field")
        TextField("地点或视频通话", text: $place).mark("place-field")
        SecureField("会议密码", text: $password).mark("password-field")
    }

    @ViewBuilder private var times: some View {
        DatePicker("开始", selection: $date).mark("start-date")
        DatePicker("提交截止", selection: $date, displayedComponents: .date).mark("due-date")
    }

    @ViewBuilder private var alerts: some View {
        Toggle(isOn: $remind) {
            Text("提醒").mark("remind-title")
            Text("同时发送到手表").mark("remind-subtitle")
        }
        .mark("remind")
        Picker("提前", selection: $reminder) {
            Text("5 分钟").tag(0)
            Text("15 分钟").tag(1)
            Text("1 小时").tag(2)
        }
        .mark("reminder-picker")
        Stepper(value: $guests, in: 1...20) {
            Text("参与人数：\(guests)").mark("guests-title")
        }
        .mark("guests")
    }

    @ViewBuilder private var looks: some View {
        Picker("类型", selection: $kind) {
            Text("工作").tag(0)
            Text("个人").tag(1)
            Text("家庭").tag(2)
        }
        .pickerStyle(.segmented)
        .mark("kind-segments")
        Slider(value: $volume, in: 0...1) {
            Text("提醒音量")
        } minimumValueLabel: {
            Image(systemName: "speaker.fill").mark("volume-low")
        } maximumValueLabel: {
            Image(systemName: "speaker.wave.3.fill").mark("volume-high")
        }
        .mark("volume")
        ColorPicker("颜色", selection: $color).mark("color")
    }
}

// MARK: - Form with choices

private struct ListsFormChoicesPage: View {
    @State private var quality = 1
    @State private var format = 0
    @State private var folder = 0
    @State private var note = "拍摄于傍晚，保留原始色温，导出后发给设计组确认，再上传到共享相册。"

    var body: some View {
        NavigationStack {
            Form {
                qualityPicker
                Section("输出") { output }
                Section("备注") { remarks }
                Section { actions }
            }
            .navigationTitle("导出照片")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var qualityPicker: some View {
        Picker("画质", selection: $quality) {
            Text("高（原始大小）").mark("quality-0").tag(0)
            Text("中（适合网络分享）").mark("quality-1").tag(1)
            Text("低（节省空间）").mark("quality-2").tag(2)
        }
        .pickerStyle(.inline)
    }

    @ViewBuilder private var output: some View {
        Picker("格式", selection: $format) {
            Text("HEIF").tag(0)
            Text("JPEG").tag(1)
        }
        .pickerStyle(.menu)
        .mark("format")
        Picker("存储到", selection: $folder) {
            Text("我的文件").tag(0)
            Text("共享相册").tag(1)
        }
        .pickerStyle(.navigationLink)
        .mark("folder")
        LabeledContent("预计大小", value: "48.2 MB").mark("size")
    }

    private var remarks: some View {
        TextField("添加备注", text: $note, axis: .vertical)
            .lineLimit(2...5)
            .mark("note-field")
    }

    @ViewBuilder private var actions: some View {
        Button {} label: {
            Label {
                Text("预览").mark("preview-title")
            } icon: {
                Image(systemName: "eye").mark("preview-icon")
            }
        }
        Button {} label: {
            Text("开始导出")
                .frame(maxWidth: .infinity)
                .mark("export-title")
        }
    }
}

// MARK: - Form with long headers and footers

private struct ListsFormNotesPage: View {
    @State private var backup = true
    @State private var cellular = false
    @State private var analytics = false

    var body: some View {
        NavigationStack {
            Form {
                backupSection
                networkSection
                analyticsSection
            }
            .navigationTitle("备份")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var backupSection: some View {
        Section {
            Toggle("自动备份", isOn: $backup).mark("backup")
            Button {} label: { Text("立即备份").mark("backup-now") }
        } header: {
            Text("云端备份").mark("backup-header")
        } footer: {
            Text("设备接通电源、锁定并连接无线局域网时，会自动备份照片、账户、文稿和设置。上次成功备份：5月28日 23:14。")
                .mark("backup-footer")
        }
    }

    private var networkSection: some View {
        Section {
            Toggle("使用蜂窝数据", isOn: $cellular).mark("cellular")
            LabeledContent("本月已用", value: "1.8 GB").mark("used")
        } header: {
            Text("没有无线局域网时，也可以通过蜂窝网络备份，但可能会产生额外的流量费用")
                .mark("network-header")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("超出套餐的部分由运营商收取。").mark("network-footer-0")
                Text("Large items such as videos always wait for Wi-Fi, no matter how this switch is set.")
                    .mark("network-footer-1")
            }
        }
    }

    private var analyticsSection: some View {
        Section {
            Toggle("共享使用情况", isOn: $analytics).mark("analytics")
        } header: {
            HStack {
                Text("改进").mark("analytics-header")
                Spacer()
                Button {} label: { Text("了解更多").font(.footnote).mark("learn-more") }
            }
        } footer: {
            Label {
                Text("数据不包含你的姓名、照片或文稿内容，并且可以随时停止共享。")
            } icon: {
                Image(systemName: "lock.fill")
            }
            .mark("analytics-footer")
        }
    }
}

// MARK: - Customised rows

private struct ListsTrack: Identifiable {
    let id: Int
    let title: String
    let artist: String
    let length: String

    static let all: [ListsTrack] = [
        ListsTrack(id: 0, title: "雨后的街道", artist: "南方乐队", length: "3:42"),
        ListsTrack(id: 1, title: "Slow Train Home", artist: "Ellis & Grey", length: "4:18"),
        ListsTrack(id: 2, title: "在很远很远的地方有一座小小的灯塔", artist: "周末合唱团", length: "5:06"),
        ListsTrack(id: 3, title: "夏夜", artist: "林间", length: "2:57"),
    ]
}

private struct ListsCustomRowsPage: View {
    var body: some View {
        NavigationStack {
            List {
                cover
                actions
                ForEach(ListsTrack.all) { track in
                    ListsTrackRow(track: track, playing: track.id == 1)
                        .listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 10, trailing: 24))
                        .listRowBackground(track.id == 1 ? Color.accentColor.opacity(0.15) : Color.clear)
                        .listRowSeparatorTint(.orange)
                        .listRowSeparator(track.id == 0 ? .hidden : .visible, edges: .top)
                }
                closing
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(backdrop)
            .navigationTitle("歌单")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var backdrop: some View {
        LinearGradient(colors: [Color.orange.opacity(0.25), Color.clear], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }

    private var cover: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 4) {
                Text("周末慢慢听").font(.title.bold()).mark("cover-title")
                Text("4 首歌 · 16 分钟").font(.subheadline).mark("cover-detail")
            }
            .foregroundStyle(.white)
            .padding(16)
        }
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .mark("cover")
        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {} label: {
                Label("播放", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .mark("play")
            Button {} label: {
                Label("随机", systemImage: "shuffle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .mark("shuffle")
        }
        .controlSize(.large)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 12, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private var closing: some View {
        Text("更新于 5月29日")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .mark("closing")
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden, edges: .bottom)
    }
}

private struct ListsTrackRow: View {
    let track: ListsTrack
    let playing: Bool

    var body: some View {
        HStack(spacing: 12) {
            number
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .fontWeight(playing ? .semibold : .regular)
                    .lineLimit(1)
                    .mark("track-\(track.id)")
                Text(track.artist)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .mark("artist-\(track.id)")
            }
            Spacer()
            Text(track.length)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .mark("length-\(track.id)")
        }
        .mark("row-\(track.id)")
    }

    @ViewBuilder private var number: some View {
        if playing {
            Image(systemName: "speaker.wave.2.fill")
                .foregroundStyle(.tint)
                .frame(width: 28)
        } else {
            Text("\(track.id + 1)")
                .foregroundStyle(.secondary)
                .frame(width: 28)
        }
    }
}

// MARK: - Edit mode

private struct ListsNote: Identifiable {
    let id: Int
    let title: String
    let detail: String

    static let all: [ListsNote] = [
        ListsNote(id: 0, title: "读书笔记", detail: "昨天 · 第四章：城市与记忆"),
        ListsNote(id: 1, title: "搬家清单", detail: "星期二 · 纸箱、胶带、记号笔、旧床单，还有给邻居的感谢卡"),
        ListsNote(id: 2, title: "Recipe: tomato soup", detail: "星期一 · 6 tomatoes, basil, salt"),
        ListsNote(id: 3, title: "礼物想法", detail: "5月20日 · 无附加文本"),
        ListsNote(id: 4, title: "演讲提纲", detail: "5月18日 · 开场、三个例子、结论"),
        ListsNote(id: 5, title: "健身计划", detail: "5月12日 · 周一跑步，周三游泳"),
    ]
}

private struct ListsEditModePage: View {
    @State private var notes = ListsNote.all
    @State private var selection: Set<Int> = [1, 3]

    var body: some View {
        NavigationStack {
            List(selection: $selection) {
                ForEach(notes) { note in
                    row(note)
                }
                .onMove { notes.move(fromOffsets: $0, toOffset: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("已选择 2 项")
            .toolbar { tools }
        }
    }

    private func row(_ note: ListsNote) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(note.title).font(.headline).mark("title-\(note.id)")
            Text(note.detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .mark("detail-\(note.id)")
        }
    }

    @ToolbarContentBuilder private var tools: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {} label: { Text("全选").mark("select-all") }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {} label: { Text("完成").mark("done") }
        }
        ToolbarItem(placement: .bottomBar) {
            Button {} label: { Text("移动").mark("move") }
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button {} label: { Text("删除").mark("delete") }
        }
    }
}

// MARK: - Checklist

private struct ListsTask: Identifiable {
    let id: Int
    let title: String
    let note: String?
    let urgent: Bool
    var done: Bool

    static let all: [ListsTask] = [
        ListsTask(id: 0, title: "预订酒店", note: "两晚，含早餐", urgent: true, done: true),
        ListsTask(id: 1, title: "办理签证", note: nil, urgent: true, done: true),
        ListsTask(id: 2, title: "购买旅行保险，并把保单发给同行的每一个人", note: "对比三家后再决定", urgent: false, done: false),
        ListsTask(id: 3, title: "Pack chargers and adapters", note: nil, urgent: false, done: false),
        ListsTask(id: 4, title: "把植物托付给邻居", note: "钥匙放在信箱里", urgent: true, done: false),
        ListsTask(id: 5, title: "下载离线地图", note: nil, urgent: false, done: false),
    ]
}

private struct ListsChecklistPage: View {
    @State private var tasks = ListsTask.all

    var body: some View {
        NavigationStack {
            List {
                Section { progress }
                Section {
                    ForEach($tasks) { $task in
                        ListsTaskRow(task: $task)
                    }
                    newTask
                } header: {
                    Text("出发之前").mark("header")
                }
            }
            .navigationTitle("旅行准备")
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("已完成 2 项，共 6 项").font(.subheadline).mark("progress-title")
                Spacer()
                Text(verbatim: "33%")
                    .font(.subheadline.bold())
                    .foregroundStyle(.green)
                    .mark("progress-value")
            }
            ProgressView(value: 2, total: 6)
                .tint(.green)
                .mark("progress-bar")
        }
        .padding(.vertical, 4)
    }

    private var newTask: some View {
        Button {} label: {
            Label {
                Text("新任务").mark("new-title")
            } icon: {
                Image(systemName: "plus.circle.fill").mark("new-icon")
            }
        }
    }
}

private struct ListsTaskRow: View {
    @Binding var task: ListsTask

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button {
                task.done.toggle()
            } label: {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.done ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .mark("check-\(task.id)")
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .strikethrough(task.done)
                    .foregroundStyle(task.done ? .secondary : .primary)
                    .mark("title-\(task.id)")
                if let note = task.note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .mark("note-\(task.id)")
                }
            }
            Spacer(minLength: 0)
            if task.urgent && !task.done {
                Image(systemName: "flag.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .mark("flag-\(task.id)")
            }
        }
    }
}

// MARK: - Order detail

private struct ListsOrderPage: View {
    var body: some View {
        NavigationStack {
            List {
                Section { status }
                Section { goods } header: { Text("商品").mark("goods-header") }
                Section { sums } header: { Text("费用").mark("sums-header") }
                Section { facts } header: { Text("订单信息").mark("facts-header") }
            }
            .navigationTitle("订单详情")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var status: some View {
        HStack(spacing: 12) {
            Image(systemName: "shippingbox.fill")
                .font(.title)
                .foregroundStyle(.tint)
                .mark("status-icon")
            VStack(alignment: .leading, spacing: 2) {
                Text("运输中").font(.headline).mark("status-title")
                Text("包裹已到达杭州转运中心，预计明天 18:00 前送达")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .mark("status-detail")
            }
        }
    }

    @ViewBuilder private var goods: some View {
        ListsGoodsRow(name: "手冲咖啡壶套装（含滤杯与 100 张滤纸）", option: "雾面白 / 600 ml", price: "¥268.00", count: "×1", symbol: "mug.fill", color: .brown, index: 0)
        ListsGoodsRow(name: "埃塞俄比亚咖啡豆", option: "浅烘 / 250 g", price: "¥78.00", count: "×2", symbol: "leaf.fill", color: .green, index: 1)
    }

    @ViewBuilder private var sums: some View {
        LabeledContent("商品总额", value: "¥424.00").mark("sum-goods")
        LabeledContent("优惠券") {
            Text("−¥30.00").foregroundStyle(.red).mark("sum-coupon-value")
        }
        LabeledContent {
            Text("¥394.00").font(.title3.bold()).foregroundStyle(.primary).mark("total-value")
        } label: {
            Text("实付款").font(.headline).mark("total-title")
        }
    }

    @ViewBuilder private var facts: some View {
        LabeledContent {
            Text("浙江省杭州市西湖区文三路 90 号 3 号楼 1203 室").mark("address-value")
        } label: {
            Text("收货地址").mark("address-title")
            Text("林晓雨").mark("address-person")
        }
        LabeledContent("订单编号", value: "SO-20260528-0417").mark("fact-number")
    }
}

private struct ListsGoodsRow: View {
    let name: String
    let option: String
    let price: String
    let count: String
    let symbol: String
    let color: Color
    let index: Int

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 64, height: 64)
                .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                .mark("goods-image-\(index)")
            VStack(alignment: .leading, spacing: 4) {
                Text(name).lineLimit(2).mark("goods-name-\(index)")
                Text(option)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .mark("goods-option-\(index)")
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(price).monospacedDigit().mark("goods-price-\(index)")
                Text(count).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Disclosure groups

private struct ListsDisclosurePage: View {
    @State private var shippingOpen = true
    @State private var returnsOpen = false
    @State private var invoiceOpen = false
    @State private var kitchenOpen = true
    @State private var bedroomOpen = false

    var body: some View {
        NavigationStack {
            List {
                Section { questions } header: { Text("常见问题").mark("questions-header") }
                Section { rooms } header: { Text("设备").mark("rooms-header") }
            }
            .navigationTitle("帮助")
        }
    }

    @ViewBuilder private var questions: some View {
        DisclosureGroup(isExpanded: $shippingOpen) {
            Text("付款后 48 小时内发货，大多数城市 2 到 4 天送达。偏远地区可能需要更长时间，发货后可以在订单详情里查看进度。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .mark("shipping-answer")
        } label: {
            Text("多久可以收到商品？").mark("shipping-title")
        }
        DisclosureGroup(isExpanded: $returnsOpen) {
            Text("签收后 7 天内可以申请退货。")
        } label: {
            Text("如果商品不合适，我可以在什么时间内申请退货或者换货？").mark("returns-title")
        }
        DisclosureGroup(isExpanded: $invoiceOpen) {
            Text("在订单详情里选择“申请发票”。")
        } label: {
            Text("如何开发票？").mark("invoice-title")
        }
    }

    @ViewBuilder private var rooms: some View {
        DisclosureGroup(isExpanded: $kitchenOpen) {
            Label("主灯", systemImage: "lightbulb.fill").mark("kitchen-light")
            LabeledContent("温度", value: "24.5°").mark("kitchen-temperature")
            Label("烟雾传感器", systemImage: "sensor.fill").mark("kitchen-sensor")
        } label: {
            Label("厨房", systemImage: "fork.knife").mark("kitchen-title")
        }
        DisclosureGroup(isExpanded: $bedroomOpen) {
            Label("台灯", systemImage: "lamp.table.fill")
        } label: {
            Label("卧室", systemImage: "bed.double.fill").mark("bedroom-title")
        }
    }
}

// MARK: - Searchable lists

private struct ListsDrink: Identifiable {
    let id: Int
    let name: String
    let detail: String
    let price: String

    static let all: [ListsDrink] = [
        ListsDrink(id: 0, name: "美式咖啡", detail: "热 / 冰", price: "¥18"),
        ListsDrink(id: 1, name: "燕麦拿铁", detail: "使用燕麦奶，不含乳糖", price: "¥26"),
        ListsDrink(id: 2, name: "Cold Brew", detail: "低温萃取 12 小时", price: "¥28"),
        ListsDrink(id: 3, name: "茉莉绿茶", detail: "可续杯一次", price: "¥16"),
        ListsDrink(id: 4, name: "热巧克力", detail: "70% 可可", price: "¥24"),
        ListsDrink(id: 5, name: "柠檬气泡水", detail: "无糖", price: "¥15"),
    ]
}

private struct ListsSearchPage: View {
    @State private var query = ""

    private var shown: [ListsDrink] {
        query.isEmpty ? ListsDrink.all : ListsDrink.all.filter { $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        NavigationStack {
            List(shown) { drink in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(drink.name).mark("name-\(drink.id)")
                        Text(drink.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .mark("detail-\(drink.id)")
                    }
                    Spacer()
                    Text(drink.price)
                        .foregroundStyle(.secondary)
                        .mark("price-\(drink.id)")
                }
                .mark("row-\(drink.id)")
            }
            .navigationTitle("饮品")
            .searchable(text: $query, prompt: Text("搜索饮品"))
        }
    }
}

private struct ListsSearchDrawerPage: View {
    @State private var query = ""
    private let recent = ["城市夜景", "手写字体", "极简主义客厅"]
    private let topics = ["摄影", "建筑", "插画", "Typography"]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(recent.indices, id: \.self) { index in
                        Label {
                            Text(recent[index]).mark("recent-\(index)")
                        } icon: {
                            Image(systemName: "clock").foregroundStyle(.secondary).mark("recent-icon-\(index)")
                        }
                    }
                } header: {
                    HStack {
                        Text("最近搜索").mark("recent-header")
                        Spacer()
                        Button {} label: { Text("清除").font(.subheadline).mark("recent-clear") }
                    }
                }
                Section {
                    ForEach(topics.indices, id: \.self) { index in
                        NavigationLink {
                            Text(topics[index])
                        } label: {
                            Text(topics[index]).mark("topic-\(index)")
                        }
                    }
                } header: {
                    Text("热门主题").mark("topics-header")
                }
            }
            .listStyle(.plain)
            .navigationTitle("发现")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("图片、作者或主题"))
        }
    }
}

// MARK: - Empty state

private struct ListsEmptyPage: View {
    var body: some View {
        NavigationStack {
            List {}
                .overlay { message }
                .navigationTitle("收藏")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {} label: { Image(systemName: "plus").mark("add") }
                            .accessibilityLabel("添加")
                    }
                }
        }
    }

    private var message: some View {
        ContentUnavailableView {
            Label {
                Text("还没有收藏").mark("title")
            } icon: {
                Image(systemName: "bookmark").mark("icon")
            }
        } description: {
            Text("浏览文章时轻点书签图标，内容就会保存在这里，没有网络时也可以阅读。").mark("description")
        } actions: {
            Button {} label: { Text("浏览文章").mark("browse-title") }
                .buttonStyle(.borderedProminent)
                .mark("browse")
            Button {} label: { Text("从其他设备导入").mark("import-title") }
        }
        .mark("message")
    }
}

// MARK: - Sidebar

private struct ListsSidebarPage: View {
    @State private var foldersOpen = true
    @State private var tagsOpen = false

    var body: some View {
        NavigationStack {
            List {
                item("全部文稿", symbol: "tray.full", name: "all").badge(128)
                item("最近使用", symbol: "clock", name: "recent")
                item("已共享", symbol: "person.2", name: "shared").badge(3)
                Section("文件夹", isExpanded: $foldersOpen) {
                    item("工作", symbol: "folder", name: "work").badge(24)
                    item("家庭与旅行", symbol: "folder", name: "family").badge(9)
                    item("Reading list 2026", symbol: "folder", name: "reading")
                    item("最近删除", symbol: "trash", name: "trash")
                }
                Section("标签", isExpanded: $tagsOpen) {
                    Label("重要", systemImage: "tag")
                    Label("待整理", systemImage: "tag")
                }
            }
            .listStyle(.sidebar)
            .navigationTitle("文稿")
        }
    }

    private func item(_ title: String, symbol: String, name: String) -> some View {
        NavigationLink {
            Text(title)
        } label: {
            Label {
                Text(title).mark("title-\(name)")
            } icon: {
                Image(systemName: symbol).mark("icon-\(name)")
            }
        }
    }
}

// MARK: - Downloads

private struct ListsDownload: Identifiable {
    enum State { case running, paused, waiting, failed, done }

    let id: Int
    let name: String
    let detail: String
    let fraction: Double
    let state: State
    let symbol: String

    static let active: [ListsDownload] = [
        ListsDownload(id: 0, name: "城市延时摄影 4K.mov", detail: "1.26 GB / 1.85 GB · 剩余 2 分钟", fraction: 0.68, state: .running, symbol: "film"),
        ListsDownload(id: 1, name: "2026 年第一季度各地区销售数据汇总与分析（最终版）.xlsx", detail: "已暂停 · 4.1 MB / 12.6 MB", fraction: 0.33, state: .paused, symbol: "tablecells"),
        ListsDownload(id: 2, name: "podcast-episode-42.m4a", detail: "等待中 · 58 MB", fraction: 0, state: .waiting, symbol: "waveform"),
        ListsDownload(id: 3, name: "字体合集.zip", detail: "下载失败，请检查网络后重试", fraction: 0.9, state: .failed, symbol: "archivebox"),
    ]
    static let finished: [ListsDownload] = [
        ListsDownload(id: 4, name: "租房合同.pdf", detail: "820 KB · 昨天", fraction: 1, state: .done, symbol: "doc.text"),
        ListsDownload(id: 5, name: "封面设计.png", detail: "3.4 MB · 星期二", fraction: 1, state: .done, symbol: "photo"),
    ]
}

private struct ListsDownloadsPage: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ListsDownload.active) { ListsDownloadRow(download: $0) }
                } header: {
                    Text("进行中").mark("active-header")
                }
                Section {
                    ForEach(ListsDownload.finished) { ListsDownloadRow(download: $0) }
                } header: {
                    Text("已完成").mark("finished-header")
                }
            }
            .navigationTitle("下载")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: { Text("全部暂停").mark("pause-all") }
                }
            }
        }
    }
}

private struct ListsDownloadRow: View {
    let download: ListsDownload

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: download.symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 40, height: 40)
                .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 9))
                .mark("icon-\(download.id)")
            VStack(alignment: .leading, spacing: 4) {
                Text(download.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .mark("name-\(download.id)")
                if showsBar {
                    ProgressView(value: download.fraction)
                        .tint(download.state == .paused ? Color.gray : Color.accentColor)
                        .mark("bar-\(download.id)")
                }
                Text(download.detail)
                    .font(.caption)
                    .foregroundStyle(download.state == .failed ? Color.red : Color.secondary)
                    .mark("detail-\(download.id)")
            }
            Spacer(minLength: 0)
            if let action {
                Button {} label: { Image(systemName: action).font(.title2) }
                    .buttonStyle(.borderless)
                    .mark("action-\(download.id)")
            }
        }
    }

    private var showsBar: Bool {
        download.state == .running || download.state == .paused
    }

    private var action: String? {
        switch download.state {
        case .running: "pause.circle.fill"
        case .paused: "play.circle.fill"
        case .waiting: "xmark.circle.fill"
        case .failed: "arrow.clockwise.circle.fill"
        case .done: nil
        }
    }
}
