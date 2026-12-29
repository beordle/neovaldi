import SwiftUI

extension Specimen {
    @MainActor static var layouts: [Specimen] {
        [
            Specimen("layouts-store") { StorePage() },
            Specimen("layouts-profile") { ProfilePage() },
            Specimen("layouts-chat") { ChatPage() },
            Specimen("layouts-player") { PlayerPage() },
            Specimen("layouts-weather") { WeatherPage() },
            Specimen("layouts-dashboard") { DashboardPage() },
            Specimen("layouts-photos") { PhotosPage() },
            Specimen("layouts-article") { ArticlePage() },
            Specimen("layouts-login") { LoginPage() },
            Specimen("layouts-onboarding") { OnboardingPage() },
            Specimen("layouts-pricing") { PricingPage() },
            Specimen("layouts-timeline") { TimelinePage() },
            Specimen("layouts-calendar") { CalendarPage() },
            Specimen("layouts-carousels") { CarouselsPage() },
            Specimen("layouts-grid-table") { GridTablePage() },
            Specimen("layouts-map") { MapPage() },
            Specimen("layouts-kanban") { KanbanPage() },
            Specimen("layouts-receipt") { ReceiptPage() },
            Specimen("layouts-stacks") { StacksPage() },
            Specimen("layouts-sizes") { SizesPage() },
        ]
    }
}

// MARK: - Shared

/// Stands in for a photograph.
private struct Picture: View {
    let symbol: String
    let colors: [Color]
    var size: CGFloat = 28

    var body: some View {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size))
                    .foregroundStyle(.white.opacity(0.9))
            }
    }
}

private struct Avatar: View {
    let letter: String
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        Circle()
            .fill(color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Text(letter)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }
}

// MARK: - Store

private struct Goods {
    let name: String
    let detail: String
    let price: String
    let oldPrice: String?
    let rating: String
    let symbol: String
    let colors: [Color]
}

private struct StorePage: View {
    private let goods: [Goods] = [
        Goods(name: "无线降噪耳机", detail: "主动降噪，续航 30 小时，支持快速充电", price: "¥1,299", oldPrice: "¥1,599", rating: "4.8", symbol: "headphones", colors: [.indigo, .purple]),
        Goods(name: "便携式机械键盘 75% 配列（青轴，白色背光）", detail: "热插拔轴体", price: "¥459", oldPrice: nil, rating: "4.6", symbol: "keyboard", colors: [.gray, .blue]),
        Goods(name: "智能手表", detail: "全天候心率监测，50 米防水，附赠一条可替换的运动表带", price: "¥2,199", oldPrice: "¥2,499", rating: "4.9", symbol: "applewatch", colors: [.orange, .pink]),
        Goods(name: "Desk Lamp", detail: "三档色温", price: "¥189", oldPrice: nil, rating: "4.3", symbol: "lamp.desk.fill", colors: [.yellow, .orange]),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(goods.indices, id: \.self) { index in
                        GoodsCard(goods: goods[index], index: index)
                    }
                }
                .padding(.horizontal)
            }
            .navigationTitle("数码精选")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: {
                        Image(systemName: "cart").mark("cart")
                    }
                }
            }
        }
    }
}

private struct GoodsCard: View {
    let goods: Goods
    let index: Int

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Picture(symbol: goods.symbol, colors: goods.colors, size: 36)
                .frame(width: 96, height: 96)
                .clipShape(.rect(cornerRadius: 12))
                .mark("picture-\(index)")
            VStack(alignment: .leading, spacing: 4) {
                Text(goods.name)
                    .font(.headline)
                    .lineLimit(2)
                    .mark("name-\(index)")
                Text(goods.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .mark("detail-\(index)")
                Label(goods.rating, systemImage: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .mark("rating-\(index)")
                priceRow
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .mark("card-\(index)")
    }

    private var priceRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(goods.price)
                .font(.title3.bold())
                .foregroundStyle(.red)
                .mark("price-\(index)")
            if let oldPrice = goods.oldPrice {
                Text(oldPrice)
                    .font(.caption)
                    .strikethrough()
                    .foregroundStyle(.secondary)
                    .mark("old-price-\(index)")
            }
            Spacer()
            Button("加入") {}
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .mark("add-\(index)")
        }
    }
}

// MARK: - Profile

private struct ProfilePage: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ProfileHeader()
                    ProfileStats()
                    ProfileActions()
                    ProfileAbout()
                }
                .padding(.bottom)
            }
            .navigationTitle("个人主页")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct ProfileHeader: View {
    var body: some View {
        VStack(spacing: 8) {
            LinearGradient(colors: [.teal, .blue], startPoint: .leading, endPoint: .trailing)
                .frame(height: 140)
                .mark("cover")
                .overlay(alignment: .bottom) {
                    Avatar(letter: "林", color: .orange, size: 96)
                        .padding(4)
                        .background(.background, in: .circle)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.title2)
                                .foregroundStyle(.white, .blue)
                                .mark("badge")
                        }
                        .mark("avatar")
                        .offset(y: 52)
                }
                .padding(.bottom, 52)
            Text("林小满")
                .font(.title2.bold())
                .mark("name")
            Text("产品设计师 · 上海")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .mark("role")
            Text("喜欢徒步、胶片摄影和一切有温度的小物件。正在学习用代码把想法变成真正能用的东西。")
                .font(.callout)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .mark("bio")
        }
    }
}

private struct ProfileStats: View {
    private let stats = [("128", "作品"), ("3.6 万", "粉丝"), ("512", "关注")]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(stats.indices, id: \.self) { index in
                if index > 0 {
                    Divider().mark("divider-\(index)")
                }
                VStack(spacing: 2) {
                    Text(stats[index].0)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .mark("stat-value-\(index)")
                    Text(stats[index].1)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .mark("stat-label-\(index)")
                }
                .frame(maxWidth: .infinity)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 12)
        .background(.background.secondary, in: .rect(cornerRadius: 14))
        .mark("stats")
        .padding(.horizontal)
    }
}

private struct ProfileActions: View {
    var body: some View {
        HStack(spacing: 12) {
            Button {} label: {
                Text("关注").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .mark("follow")
            Button {} label: {
                Label("私信", systemImage: "message").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .mark("message")
        }
        .controlSize(.large)
        .padding(.horizontal)
    }
}

private struct ProfileAbout: View {
    private let lines = [("briefcase", "就职于某互联网公司"), ("graduationcap", "毕业于同济大学设计创意学院"), ("calendar", "2019 年 3 月加入")]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("关于").font(.headline).mark("about-title")
            ForEach(lines.indices, id: \.self) { index in
                Label(lines[index].1, systemImage: lines[index].0)
                    .font(.subheadline)
                    .mark("about-\(index)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }
}

// MARK: - Chat

private struct Message {
    let text: String
    let isMine: Bool
}

private struct ChatPage: View {
    @State private var draft = ""

    private let messages = [
        Message(text: "周末去爬山吗？", isMine: false),
        Message(text: "好啊！几点出发？", isMine: true),
        Message(text: "早上七点在地铁站 B 口集合，记得带够水和防晒，山上没有小卖部。", isMine: false),
        Message(text: "OK", isMine: true),
        Message(text: "我顺便带上相机，听说山顶这几天能看到云海，运气好的话还能拍到日出。", isMine: true),
        Message(text: "没问题", isMine: false),
        Message(text: "See you on Saturday!", isMine: false),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    Text("昨天 21:36")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                        .mark("time")
                    ForEach(messages.indices, id: \.self) { index in
                        MessageRow(message: messages[index], index: index)
                    }
                }
                .padding(.horizontal, 12)
            }
            .navigationTitle("陈默")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            Button {} label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title)
                    .symbolRenderingMode(.hierarchical)
            }
            .mark("attach")
            TextField("输入消息", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.fill.tertiary, in: .rect(cornerRadius: 18))
                .mark("field")
            Button {} label: {
                Image(systemName: "arrow.up.circle.fill").font(.title)
            }
            .disabled(draft.isEmpty)
            .mark("send")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
        .mark("composer")
    }
}

private struct MessageRow: View {
    let message: Message
    let index: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.isMine {
                Spacer(minLength: 60)
            } else {
                Avatar(letter: "陈", color: .green, size: 30)
                    .mark("avatar-\(index)")
            }
            Text(message.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .foregroundStyle(message.isMine ? Color.white : Color.primary)
                .background(message.isMine ? Color.blue : Color.gray.opacity(0.2), in: bubble)
                .mark("bubble-\(index)")
            if !message.isMine {
                Spacer(minLength: 60)
            }
        }
    }

    private var bubble: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 18,
            bottomLeadingRadius: message.isMine ? 18 : 4,
            bottomTrailingRadius: message.isMine ? 4 : 18,
            topTrailingRadius: 18
        )
    }
}

// MARK: - Music player

private struct PlayerPage: View {
    @State private var progress = 0.35
    @State private var volume = 0.6

    var body: some View {
        VStack(spacing: 24) {
            header
            Picture(symbol: "music.note", colors: [.pink, .purple, .indigo], size: 110)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 20))
                .shadow(color: .black.opacity(0.25), radius: 20, y: 10)
                .mark("cover")
            titleRow
            scrubber
            transport
            volumeRow
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .padding(.top, 8)
    }

    private var header: some View {
        HStack {
            Image(systemName: "chevron.down").mark("close")
            Spacer()
            VStack(spacing: 2) {
                Text("正在播放").font(.caption).foregroundStyle(.secondary).mark("playing-from")
                Text("深夜电台").font(.subheadline.weight(.semibold)).mark("playlist")
            }
            Spacer()
            Image(systemName: "list.bullet").mark("queue")
        }
    }

    private var titleRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("月光落在旧码头（2024 重新录制版 / Live）")
                    .font(.title3.bold())
                    .lineLimit(1)
                    .mark("song")
                Text("海岸线乐队")
                    .foregroundStyle(.secondary)
                    .mark("artist")
            }
            Spacer(minLength: 16)
            Image(systemName: "heart.fill")
                .font(.title2)
                .foregroundStyle(.pink)
                .mark("heart")
        }
    }

    private var scrubber: some View {
        VStack(spacing: 4) {
            Slider(value: $progress).mark("scrubber")
            HStack {
                Text("1:24").mark("elapsed")
                Spacer()
                Text("-2:36").mark("remaining")
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
    }

    private var transport: some View {
        HStack {
            Image(systemName: "shuffle").font(.title3).foregroundStyle(.tint).mark("shuffle")
            Spacer()
            Image(systemName: "backward.fill").font(.title).mark("previous")
            Spacer()
            Image(systemName: "pause.circle.fill").font(.system(size: 68)).mark("pause")
            Spacer()
            Image(systemName: "forward.fill").font(.title).mark("next")
            Spacer()
            Image(systemName: "repeat").font(.title3).foregroundStyle(.secondary).mark("repeat")
        }
    }

    private var volumeRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill").mark("quiet")
            ProgressView(value: volume).mark("volume")
            Image(systemName: "speaker.wave.3.fill").mark("loud")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

// MARK: - Weather

private struct WeatherPage: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                WeatherNow()
                WeatherHours()
                WeatherDays()
            }
            .padding(.horizontal)
            .padding(.top, 24)
        }
        .foregroundStyle(.white)
        .background {
            LinearGradient(colors: [Color(red: 0.16, green: 0.42, blue: 0.78), Color(red: 0.40, green: 0.66, blue: 0.90)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }
}

private struct WeatherNow: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("杭州市").font(.largeTitle).mark("city")
            Text("26°").font(.system(size: 88, weight: .thin)).mark("temperature")
            Text("多云转晴").font(.title3.weight(.medium)).mark("condition")
            HStack(spacing: 12) {
                Text("最高 29°").mark("high")
                Text("最低 19°").mark("low")
            }
            .font(.headline)
        }
    }
}

private struct WeatherHours: View {
    private let hours = [("现在", "cloud.sun.fill", "26°"), ("15时", "cloud.fill", "27°"), ("16时", "sun.max.fill", "29°"), ("17时", "sun.max.fill", "28°"), ("18时", "sunset.fill", "25°"), ("19时", "moon.stars.fill", "23°"), ("20时", "cloud.rain.fill", "21°"), ("21时", "cloud.fill", "20°")]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("每小时预报", systemImage: "clock")
                .font(.caption.weight(.semibold))
                .opacity(0.7)
                .mark("hours-title")
            Divider().overlay(.white.opacity(0.4))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(hours.indices, id: \.self) { index in
                        hour(index)
                    }
                }
            }
        }
        .padding(14)
        .background(.white.opacity(0.18), in: .rect(cornerRadius: 16))
        .mark("hours")
    }

    private func hour(_ index: Int) -> some View {
        VStack(spacing: 8) {
            Text(hours[index].0).font(.caption.weight(.medium))
            Image(systemName: hours[index].1)
                .symbolRenderingMode(.multicolor)
                .font(.title3)
                .frame(height: 28)
            Text(hours[index].2).font(.callout.weight(.semibold))
        }
        .mark("hour-\(index)")
    }
}

private struct WeatherDay {
    let name: String
    let symbol: String
    let low: Int
    let high: Int
}

private struct WeatherDays: View {
    private let days = [
        WeatherDay(name: "今天", symbol: "cloud.sun.fill", low: 19, high: 29),
        WeatherDay(name: "周三", symbol: "sun.max.fill", low: 20, high: 31),
        WeatherDay(name: "周四", symbol: "cloud.rain.fill", low: 17, high: 22),
        WeatherDay(name: "周五", symbol: "cloud.bolt.rain.fill", low: 16, high: 21),
        WeatherDay(name: "周六", symbol: "cloud.fill", low: 18, high: 25),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("5 日天气预报", systemImage: "calendar")
                .font(.caption.weight(.semibold))
                .opacity(0.7)
                .mark("days-title")
            ForEach(days.indices, id: \.self) { index in
                Divider().overlay(.white.opacity(0.4))
                WeatherDayRow(day: days[index], index: index)
            }
        }
        .padding(14)
        .background(.white.opacity(0.18), in: .rect(cornerRadius: 16))
        .mark("days")
    }
}

private struct WeatherDayRow: View {
    let day: WeatherDay
    let index: Int

    var body: some View {
        HStack(spacing: 12) {
            Text(day.name)
                .frame(width: 48, alignment: .leading)
            Image(systemName: day.symbol)
                .symbolRenderingMode(.multicolor)
                .frame(width: 32)
            Text(verbatim: "\(day.low)°").opacity(0.7).frame(width: 36, alignment: .trailing)
            range.mark("range-\(index)")
            Text(verbatim: "\(day.high)°").frame(width: 36, alignment: .trailing)
        }
        .font(.body.weight(.medium))
        .mark("day-\(index)")
    }

    // The week lies between 16 and 31 degrees.
    private var range: some View {
        GeometryReader { proxy in
            let degree = proxy.size.width / 15
            Capsule().fill(.black.opacity(0.15))
            Capsule()
                .fill(LinearGradient(colors: [.mint, .yellow, .orange], startPoint: .leading, endPoint: .trailing))
                .frame(width: degree * CGFloat(day.high - day.low))
                .offset(x: degree * CGFloat(day.low - 16))
        }
        .frame(height: 5)
    }
}

// MARK: - Dashboard

private struct Metric {
    let title: String
    let value: String
    let change: String
    let isUp: Bool
    let symbol: String
    let color: Color
}

private struct DashboardPage: View {
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private let metrics = [
        Metric(title: "今日营收", value: "¥ 48,260", change: "12.5%", isUp: true, symbol: "yensign.circle.fill", color: .green),
        Metric(title: "订单数", value: "1,024", change: "3.1%", isUp: true, symbol: "bag.fill", color: .blue),
        Metric(title: "新增用户", value: "386", change: "5.8%", isUp: false, symbol: "person.2.fill", color: .purple),
        Metric(title: "平均响应时间", value: "142 ms", change: "0.4%", isUp: false, symbol: "timer", color: .orange),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(metrics.indices, id: \.self) { index in
                            MetricCard(metric: metrics[index], index: index)
                        }
                    }
                    WeekChart()
                    GoalCard()
                }
                .padding(.horizontal)
            }
            .navigationTitle("经营概览")
        }
    }
}

private struct MetricCard: View {
    let metric: Metric
    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: metric.symbol)
                    .font(.title3)
                    .foregroundStyle(metric.color)
                    .mark("metric-icon-\(index)")
                Spacer()
                Label(metric.change, systemImage: metric.isUp ? "arrow.up.right" : "arrow.down.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(metric.isUp ? Color.green : Color.red)
                    .mark("metric-change-\(index)")
            }
            Text(metric.value)
                .font(.title2.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .mark("metric-value-\(index)")
            Text(metric.title)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .mark("metric-title-\(index)")
        }
        .padding(14)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .mark("metric-\(index)")
    }
}

private struct WeekChart: View {
    private let heights: [CGFloat] = [46, 72, 58, 90, 64, 110, 84]
    private let names = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("本周趋势").font(.headline).mark("chart-title")
                Spacer()
                Text("单位：千元").font(.caption).foregroundStyle(.secondary).mark("chart-unit")
            }
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(heights.indices, id: \.self) { index in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(index == 5 ? Color.blue : Color.blue.opacity(0.35))
                            .frame(height: heights[index])
                            .mark("bar-\(index)")
                        Text(names[index]).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .mark("chart")
    }
}

private struct GoalCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("月度目标").font(.headline).mark("goal-title")
                Spacer()
                Text(verbatim: "72%").font(.headline).foregroundStyle(.tint).mark("goal-value")
            }
            ProgressView(value: 0.72).mark("goal-bar")
            Text("还差 ¥ 312,000，按目前的速度预计可以提前两天完成。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .mark("goal-note")
        }
        .padding(14)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .mark("goal")
    }
}

// MARK: - Photo grid

private struct PhotosPage: View {
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)
    private let symbols = ["mountain.2.fill", "leaf.fill", "sun.max.fill", "camera.fill", "pawprint.fill", "car.fill", "airplane", "cup.and.saucer.fill", "bicycle", "moon.fill", "flame.fill", "drop.fill"]
    private let colors: [[Color]] = [[.blue, .teal], [.green, .mint], [.orange, .yellow], [.gray, .black], [.brown, .orange]]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 2, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(0..<7, id: \.self) { cell($0) }
                    } header: {
                        header("今天", count: "7 张", name: "today")
                    }
                    Section {
                        ForEach(7..<12, id: \.self) { cell($0) }
                    } header: {
                        header("五一假期 · 莫干山", count: "5 张", name: "holiday")
                    }
                }
            }
            .navigationTitle("图库")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func header(_ title: String, count: String, name: String) -> some View {
        HStack {
            Text(title).font(.headline).mark("title-\(name)")
            Spacer()
            Text(count).font(.subheadline).foregroundStyle(.secondary).mark("count-\(name)")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.background)
        .mark("header-\(name)")
    }

    private func cell(_ index: Int) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { Picture(symbol: symbols[index], colors: colors[index % colors.count], size: 34) }
            .overlay(alignment: .bottomTrailing) {
                if index % 5 == 2 {
                    Text("0:4\(index)")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(4)
                        .mark("duration-\(index)")
                }
            }
            .overlay(alignment: .topTrailing) {
                if index == 1 {
                    Image(systemName: "heart.fill").font(.caption).foregroundStyle(.white).padding(6).mark("favorite")
                }
            }
            .clipped()
            .mark("photo-\(index)")
    }
}

// MARK: - Article

private struct ArticlePage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picture(symbol: "building.columns.fill", colors: [.brown, .orange], size: 72)
                    .frame(height: 220)
                    .mark("hero")
                VStack(alignment: .leading, spacing: 18) {
                    ArticleHead()
                    ArticleBody()
                }
                .padding(.horizontal, 20)
            }
        }
        .ignoresSafeArea(edges: .top)
    }
}

private struct ArticleHead: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("城市观察")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.orange, in: .capsule)
                .mark("category")
            Text("老城墙下的第三十年：一条街如何重新学会慢下来")
                .font(.title.bold())
                .fixedSize(horizontal: false, vertical: true)
                .mark("title")
            HStack(spacing: 10) {
                Avatar(letter: "周", color: .teal, size: 36).mark("author-avatar")
                VStack(alignment: .leading, spacing: 1) {
                    Text("周砚").font(.subheadline.weight(.medium)).mark("author")
                    Text("2026 年 5 月 28 日 · 阅读约 6 分钟").font(.caption).foregroundStyle(.secondary).mark("date")
                }
            }
        }
    }
}

private struct ArticleBody: View {
    var body: some View {
        Text("清晨六点，修鞋摊的老刘照例把\(Text("第一盏灯").bold())点亮。三十年前他来到这里时，街上只有两家铺子；如今咖啡馆和独立书店挨着排开，他的摊位却一步也没有挪过。")
            .lineSpacing(6)
            .mark("paragraph-0")
        quote
        figure
        Text("The street has changed its shops many times, but never its pace. 住在这里的人说，走快了反而会错过什么。")
            .lineSpacing(6)
            .mark("paragraph-1")
    }

    private var quote: some View {
        HStack(spacing: 14) {
            Capsule()
                .fill(.orange)
                .frame(width: 4)
                .mark("quote-bar")
            VStack(alignment: .leading, spacing: 6) {
                Text("“鞋子修好了，人还会回来坐一坐。”")
                    .font(.system(.title3, design: .serif))
                    .italic()
                    .mark("quote")
                Text("—— 老刘，修鞋匠").font(.footnote).foregroundStyle(.secondary).mark("quote-by")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var figure: some View {
        VStack(spacing: 6) {
            Picture(symbol: "lightbulb.fill", colors: [.indigo, .black], size: 48)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .mark("figure")
            Text("图：黄昏时分的老街")
                .font(.caption)
                .foregroundStyle(.secondary)
                .mark("caption")
        }
    }
}

// MARK: - Login

private struct LoginPage: View {
    @State private var account = "xiaoman"
    @State private var password = ""
    @State private var remembers = true

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            logo
            fields
            Button {} label: {
                Text("登录").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .mark("sign-in")
            separator
            others
            Spacer()
            Spacer()
            footer
        }
        .padding(.horizontal, 24)
        .ignoresSafeArea(.keyboard)
    }

    private var logo: some View {
        VStack(spacing: 12) {
            Image(systemName: "paperplane.fill")
                .font(.system(size: 40))
                .foregroundStyle(.white)
                .frame(width: 84, height: 84)
                .background(.blue.gradient, in: .rect(cornerRadius: 20))
                .mark("logo")
            Text("欢迎回来").font(.title.bold()).mark("title")
            Text("登录后即可同步你的所有设备").foregroundStyle(.secondary).mark("subtitle")
        }
    }

    private var fields: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "person").foregroundStyle(.secondary).frame(width: 22)
                TextField("手机号或用户名", text: $account)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .mark("account")
            }
            .padding(14)
            .background(.fill.tertiary, in: .rect(cornerRadius: 12))
            .mark("account-box")
            HStack(spacing: 10) {
                Image(systemName: "lock").foregroundStyle(.secondary).frame(width: 22)
                SecureField("密码", text: $password).mark("password")
                Image(systemName: "eye.slash").foregroundStyle(.secondary).mark("reveal")
            }
            .padding(14)
            .background(.fill.tertiary, in: .rect(cornerRadius: 12))
            .mark("password-box")
            Toggle("记住我", isOn: $remembers)
                .font(.subheadline)
                .mark("remember")
        }
    }

    private var separator: some View {
        HStack(spacing: 12) {
            VStack { Divider() }.mark("line-left")
            Text("或").font(.footnote).foregroundStyle(.secondary).mark("or")
            VStack { Divider() }.mark("line-right")
        }
    }

    private var others: some View {
        HStack(spacing: 16) {
            Button("短信验证码") {}.mark("sms")
            Button("扫码登录", systemImage: "qrcode") {}.mark("scan")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Text("还没有账号？").foregroundStyle(.secondary).mark("no-account")
            Button("立即注册") {}.mark("sign-up")
        }
        .font(.footnote)
        .padding(.bottom, 8)
    }
}

// MARK: - Onboarding

private struct OnboardingPage: View {
    private let symbols = ["wand.and.stars", "icloud.fill", "lock.shield.fill", "person.2.fill"]
    private let colors: [Color] = [.purple, .blue, .green, .orange]
    private let titles = ["智能整理", "随处可用", "隐私优先", "多人协作"]
    private let details = [
        "自动识别内容并归类，你只管记录，剩下的交给我们。",
        "手机、平板与电脑之间实时同步。",
        "所有数据端到端加密，除了你，没有任何人能够读取其中的内容。",
        "邀请家人或同事一起编辑，每一次修改都有迹可循。",
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 36) {
                Text("欢迎使用\n灵感笔记")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .mark("title")
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(titles.indices, id: \.self) { index in
                        feature(index)
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 56)
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
    }

    private func feature(_ index: Int) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: symbols[index])
                .font(.largeTitle)
                .foregroundStyle(colors[index])
                .frame(width: 50)
                .mark("feature-icon-\(index)")
            VStack(alignment: .leading, spacing: 2) {
                Text(titles[index]).font(.headline).mark("feature-title-\(index)")
                Text(details[index])
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .mark("feature-detail-\(index)")
            }
        }
        .mark("feature-\(index)")
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            Text("继续即表示你同意我们的服务条款与隐私政策")
                .font(.caption)
                .foregroundStyle(.secondary)
                .mark("terms")
            Button {} label: {
                Text("继续").fontWeight(.semibold).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            .mark("continue")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.bar)
        .mark("bottom-bar")
    }
}

// MARK: - Pricing

private struct Plan {
    let name: String
    let price: String
    let period: String
    let note: String
    let badge: String?
}

private struct PricingPage: View {
    @State private var selection = 1

    private let plans = [
        Plan(name: "月度会员", price: "¥18", period: "/月", note: "随时可以取消", badge: nil),
        Plan(name: "年度会员", price: "¥128", period: "/年", note: "平均每月约 ¥10.7，含 7 天免费试用", badge: "省 40%"),
        Plan(name: "终身买断", price: "¥398", period: "", note: "一次付费，永久使用，包含今后所有的大版本更新", badge: nil),
    ]
    private let benefits = ["无限云端空间", "全部主题与图标", "优先客服支持"]

    var body: some View {
        VStack(spacing: 24) {
            head
            VStack(alignment: .leading, spacing: 10) {
                ForEach(benefits.indices, id: \.self) { index in
                    Label {
                        Text(benefits[index])
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    .mark("benefit-\(index)")
                }
            }
            VStack(spacing: 14) {
                ForEach(plans.indices, id: \.self) { index in
                    Button { selection = index } label: {
                        PlanRow(plan: plans[index], index: index, isSelected: selection == index)
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
            Button {} label: {
                Text("免费试用 7 天").bold().frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .mark("subscribe")
            Button("恢复购买") {}
                .font(.footnote)
                .mark("restore")
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
    }

    private var head: some View {
        VStack(spacing: 8) {
            Image(systemName: "crown.fill")
                .font(.system(size: 44))
                .foregroundStyle(.yellow.gradient)
                .mark("crown")
            Text("升级到专业版").font(.title.bold()).mark("title")
            Text("解锁全部功能，支持独立开发").foregroundStyle(.secondary).mark("subtitle")
        }
    }
}

private struct PlanRow: View {
    let plan: Plan
    let index: Int
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                .font(.title3)
                .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                .mark("plan-check-\(index)")
            VStack(alignment: .leading, spacing: 3) {
                Text(plan.name).font(.headline).mark("plan-name-\(index)")
                Text(plan.note).font(.caption).foregroundStyle(.secondary).mark("plan-note-\(index)")
            }
            Spacer(minLength: 8)
            HStack(alignment: .lastTextBaseline, spacing: 1) {
                Text(plan.price).font(.title2.bold())
                Text(plan.period).font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize()
            .mark("plan-price-\(index)")
        }
        .padding(16)
        .contentShape(.rect)
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(isSelected ? Color.blue : Color.gray.opacity(0.35), lineWidth: isSelected ? 2 : 1)
        }
        .overlay(alignment: .topTrailing) { ribbon }
        .mark("plan-\(index)")
    }

    @ViewBuilder private var ribbon: some View {
        if let text = plan.badge {
            Text(text)
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.red, in: .capsule)
                .mark("plan-badge-\(index)")
                .alignmentGuide(.top) { $0[VerticalAlignment.center] }
                .padding(.trailing, 14)
        }
    }
}

// MARK: - Timeline

private struct Stop {
    let time: String
    let title: String
    let detail: String
    let symbol: String
    let isDone: Bool
}

private struct TimelinePage: View {
    private let stops = [
        Stop(time: "14:20", title: "已签收", detail: "快件已由本人签收，感谢使用。如有疑问请联系派送员。", symbol: "checkmark", isDone: true),
        Stop(time: "09:05", title: "派送中", detail: "派送员王师傅正在为您派件，请保持电话畅通。", symbol: "bicycle", isDone: false),
        Stop(time: "06:48", title: "到达网点", detail: "上海浦东张江营业点", symbol: "building.2.fill", isDone: false),
        Stop(time: "昨天", title: "运输中", detail: "快件已从杭州转运中心发出，下一站是上海转运中心，预计次日清晨到达。", symbol: "truck.box.fill", isDone: false),
        Stop(time: "周二", title: "已揽收", detail: "商家已发货", symbol: "shippingbox.fill", isDone: false),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(stops.indices, id: \.self) { index in
                        TimelineRow(stop: stops[index], index: index, isLast: index == stops.count - 1)
                    }
                }
                .padding()
            }
            .navigationTitle("物流详情")
        }
    }
}

private struct TimelineRow: View {
    let stop: Stop
    let index: Int
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(stop.time)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
                .padding(.top, 8)
                .mark("time-\(index)")
            VStack(spacing: 0) {
                Image(systemName: stop.symbol)
                    .font(.footnote.bold())
                    .foregroundStyle(stop.isDone ? Color.white : Color.secondary)
                    .frame(width: 32, height: 32)
                    .background(stop.isDone ? Color.green : Color.gray.opacity(0.2), in: .circle)
                    .mark("dot-\(index)")
                if !isLast {
                    Rectangle()
                        .fill(.gray.opacity(0.3))
                        .frame(width: 2)
                        .mark("line-\(index)")
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(stop.title).font(.headline).mark("title-\(index)")
                Text(stop.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .mark("detail-\(index)")
            }
            .padding(.top, 5)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .mark("row-\(index)")
    }
}

// MARK: - Calendar

private struct CalendarPage: View {
    @State private var selected = 9

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
    private let busy: Set<Int> = [3, 9, 12, 18, 25, 26]

    var body: some View {
        VStack(spacing: 16) {
            head
            LazyVGrid(columns: columns, spacing: 6) {
                // Negative, as an id must not occur twice in one lazy grid.
                ForEach(-7..<0, id: \.self) { index in
                    Text(weekdays[index + 7])
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .mark("weekday-\(index + 7)")
                }
                // June 2026 begins on a Monday.
                ForEach(0..<31, id: \.self) { index in
                    if index == 0 {
                        Color.clear
                    } else {
                        day(index)
                    }
                }
            }
            Divider().mark("divider")
            CalendarEvents()
            Spacer(minLength: 0)
        }
        .padding()
    }

    private var head: some View {
        HStack(spacing: 20) {
            Text("2026年6月").font(.title2.bold()).mark("month")
            Spacer()
            Button {} label: { Image(systemName: "chevron.left") }.mark("previous")
            Button {} label: { Image(systemName: "chevron.right") }.mark("next")
        }
    }

    private func day(_ number: Int) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(number)")
                .font(.body.weight(number == selected ? .bold : .regular))
                .foregroundStyle(number == selected ? Color.white : Color.primary)
                .frame(width: 36, height: 36)
                .background(number == selected ? Color.red : Color.clear, in: .circle)
            Circle()
                .fill(busy.contains(number) ? Color.gray : Color.clear)
                .frame(width: 5, height: 5)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .onTapGesture { selected = number }
        .mark("day-\(number)")
    }
}

private struct CalendarEvents: View {
    private let date = Date(timeIntervalSince1970: 1_781_000_000)
    private let events: [(String, String, String, Color)] = [
        ("10:00", "产品评审会", "3 号会议室", .blue),
        ("14:30", "和设计团队讨论新版首页的信息层级与动效方案", "线上", .purple),
        ("19:00", "瑜伽课", "静安店", .green),
    ]

    private var format: Date.FormatStyle {
        var calendar = Calendar(identifier: .gregorian)
        let zone = TimeZone(identifier: "Asia/Shanghai")!
        calendar.timeZone = zone
        return Date.FormatStyle(date: .complete, time: .omitted, locale: Locale(identifier: "zh_CN"), calendar: calendar, timeZone: zone)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(date.formatted(format))
                .font(.headline)
                .mark("date")
            ForEach(events.indices, id: \.self) { index in
                event(index)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func event(_ index: Int) -> some View {
        HStack(spacing: 10) {
            Text(events[index].0)
                .font(.subheadline)
                .monospacedDigit()
                .mark("event-time-\(index)")
            RoundedRectangle(cornerRadius: 2)
                .fill(events[index].3)
                .frame(width: 4, height: 36)
                .mark("event-bar-\(index)")
            VStack(alignment: .leading, spacing: 2) {
                Text(events[index].1).lineLimit(1).mark("event-title-\(index)")
                Text(events[index].2).font(.caption).foregroundStyle(.secondary).mark("event-place-\(index)")
            }
        }
    }
}

// MARK: - Carousels

private struct CarouselsPage: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    FeaturedCarousel()
                    AlbumCarousel()
                    PeopleCarousel()
                }
            }
            .navigationTitle("发现")
        }
    }
}

private struct CarouselHeader: View {
    let title: String
    let name: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title2.bold()).mark("\(name)-title")
            Spacer()
            Button("查看全部") {}.font(.subheadline).mark("\(name)-all")
        }
        .padding(.horizontal)
    }
}

private struct FeaturedCarousel: View {
    private let titles = ["城市漫步指南", "夏日露营清单", "一个人的厨房"]
    private let details = ["十二条适合周末的步行路线，从老弄堂走到江边", "装备、营地与天气", "二十分钟搞定晚餐"]
    private let symbols = ["figure.walk", "tent.fill", "fork.knife"]
    private let colors: [[Color]] = [[.blue, .cyan], [.green, .teal], [.orange, .red]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(titles.indices, id: \.self) { index in
                    card(index)
                        .containerRelativeFrame(.horizontal)
                        .mark("featured-\(index)")
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, 24, for: .scrollContent)
    }

    private func card(_ index: Int) -> some View {
        Picture(symbol: symbols[index], colors: colors[index], size: 64)
            .frame(height: 200)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titles[index]).font(.headline).mark("featured-title-\(index)")
                    Text(details[index]).font(.caption).lineLimit(1).mark("featured-detail-\(index)")
                }
                .foregroundStyle(.white)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.35))
            }
            .clipShape(.rect(cornerRadius: 18))
    }
}

private struct AlbumCarousel: View {
    private let names = ["雨后", "远山与近水", "Blue Hour", "旅途中的第一百个清晨", "回声"]
    private let artists = ["苏禾", "北岸", "Evening Club", "青木", "拾光"]
    private let colors: [Color] = [.purple, .green, .blue, .orange, .pink]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CarouselHeader(title: "最新专辑", name: "albums")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(names.indices, id: \.self) { index in
                        album(index)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func album(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            RoundedRectangle(cornerRadius: 10)
                .fill(colors[index].gradient)
                .frame(width: 140, height: 140)
                .overlay { Image(systemName: "opticaldisc").font(.largeTitle).foregroundStyle(.white) }
                .mark("album-cover-\(index)")
            Text(names[index]).font(.subheadline.weight(.medium)).lineLimit(1).mark("album-name-\(index)")
            Text(artists[index]).font(.caption).foregroundStyle(.secondary).mark("album-artist-\(index)")
        }
        .frame(width: 140)
    }
}

private struct PeopleCarousel: View {
    private let names = ["周砚", "陈默", "林小满", "Alexander", "苏禾", "王一"]
    private let colors: [Color] = [.teal, .green, .orange, .indigo, .pink, .brown]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CarouselHeader(title: "推荐创作者", name: "people")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(names.indices, id: \.self) { index in
                        VStack(spacing: 6) {
                            Avatar(letter: String(names[index].prefix(1)), color: colors[index], size: 64)
                                .mark("person-\(index)")
                            Text(names[index])
                                .font(.caption)
                                .lineLimit(1)
                                .mark("person-name-\(index)")
                        }
                        .frame(width: 64)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

// MARK: - Grid table

private struct GridTablePage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("第三季度报告").font(.largeTitle.bold()).mark("title")
                SalesTable()
                FormTable()
            }
            .padding()
        }
    }
}

private struct SalesTable: View {
    private let regions = ["华东", "华南", "西北及内蒙古"]
    private let amounts = ["1,280", "964", "75"]
    private let shares = ["55%", "42%", "3%"]
    private let progress = [0.82, 0.6, 0.15]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
            GridRow {
                Text("地区").mark("head-region")
                Text("进度").mark("head-progress")
                Text("金额（万）").gridColumnAlignment(.trailing)
                Text("占比").gridColumnAlignment(.trailing)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            Divider().mark("head-line")
            ForEach(regions.indices, id: \.self) { index in
                GridRow {
                    Text(regions[index]).mark("region-\(index)")
                    ProgressView(value: progress[index]).mark("progress-\(index)")
                    Text(amounts[index]).monospacedDigit().mark("amount-\(index)")
                    Text(shares[index]).monospacedDigit().foregroundStyle(.secondary).mark("share-\(index)")
                }
            }
            Divider().mark("total-line")
            GridRow {
                Text("合计").mark("total-title").gridCellColumns(2)
                Text("2,319").mark("total-amount")
                Text(verbatim: "100%").mark("total-share")
            }
            .font(.body.bold())
        }
        .padding()
        .background(.background.secondary, in: .rect(cornerRadius: 14))
        .mark("sales")
    }
}

private struct FormTable: View {
    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 14) {
            GridRow {
                Text("负责人").foregroundStyle(.secondary).mark("owner-label").gridColumnAlignment(.trailing)
                Text("林小满").mark("owner")
            }
            GridRow {
                Text("状态").foregroundStyle(.secondary).mark("state-label")
                Label("审核中", systemImage: "hourglass").foregroundStyle(.orange).mark("state")
            }
            GridRow {
                Text("说明").foregroundStyle(.secondary).mark("note-label")
                Text("西北地区因物流调整，部分订单顺延到下一季度结算，实际需求与去年同期基本持平。").mark("note")
            }
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                Button("下载明细") {}.buttonStyle(.bordered).mark("download")
            }
            GridRow {
                Text("数据截至 9 月 30 日，未经审计")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .mark("footnote")
                    .gridCellColumns(2)
                    .gridCellAnchor(.center)
            }
        }
        .mark("form")
    }
}

// MARK: - Map

private struct MapPage: View {
    @State private var query = ""

    var body: some View {
        ZStack {
            MapPicture().ignoresSafeArea()
            MapPin().offset(x: 30, y: -60)
            VStack(spacing: 12) {
                searchBar
                categories
                Spacer()
                HStack(alignment: .bottom) {
                    scale
                    Spacer()
                    controls
                }
                placeCard
            }
            .padding(.horizontal)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).mark("search-icon")
            TextField("搜索地点、公交、地铁", text: $query).mark("search-field")
            Image(systemName: "mic.fill").foregroundStyle(.secondary).mark("search-mic")
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .glassEffect(.regular, in: .capsule)
        .mark("search")
    }

    private var categories: some View {
        HStack(spacing: 8) {
            category("美食", symbol: "fork.knife", index: 0)
            category("咖啡", symbol: "cup.and.saucer.fill", index: 1)
            category("停车场", symbol: "parkingsign", index: 2)
            Spacer(minLength: 0)
        }
    }

    private func category(_ title: String, symbol: String, index: Int) -> some View {
        Label(title, systemImage: symbol)
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            .mark("category-\(index)")
    }

    private var scale: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("200 米").font(.caption2).mark("scale-label")
            Rectangle().frame(width: 60, height: 2).mark("scale-line")
        }
    }

    private var controls: some View {
        VStack(spacing: 0) {
            Image(systemName: "map").frame(width: 46, height: 46).mark("control-map")
            Divider().frame(width: 46).mark("control-line")
            Image(systemName: "location.fill").frame(width: 46, height: 46).mark("control-location")
        }
        .foregroundStyle(.blue)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        .mark("controls")
    }

    private var placeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("滨江森林公园（南门）").font(.title3.bold()).mark("place-name")
            Text("公园 · 距您 1.2 公里 · 21:00 关闭")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .mark("place-detail")
            HStack(spacing: 10) {
                Button {} label: {
                    Label("路线", systemImage: "arrow.triangle.turn.up.right.diamond.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .mark("route")
                Button {} label: {
                    Label("电话", systemImage: "phone.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .mark("call")
            }
        }
        .padding(16)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
        .mark("place-card")
    }
}

private struct MapPin: View {
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: 38))
                .foregroundStyle(.white, .red)
                .mark("pin")
            Text("滨江森林公园").font(.caption.bold()).mark("pin-label")
        }
    }
}

private struct MapPicture: View {
    var body: some View {
        ZStack {
            Color.green.opacity(0.12)
            MapRiver().fill(.cyan.opacity(0.35))
            MapRoads().stroke(.gray.opacity(0.35), lineWidth: 10)
            MapRoads().stroke(.background, lineWidth: 7)
        }
    }
}

private struct MapRiver: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.height * 0.55))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.height * 0.35),
            control1: CGPoint(x: rect.width * 0.4, y: rect.height * 0.7),
            control2: CGPoint(x: rect.width * 0.6, y: rect.height * 0.25)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.height * 0.48))
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.height * 0.68),
            control1: CGPoint(x: rect.width * 0.6, y: rect.height * 0.4),
            control2: CGPoint(x: rect.width * 0.4, y: rect.height * 0.8)
        )
        path.closeSubpath()
        return path
    }
}

private struct MapRoads: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for part: CGFloat in [0.18, 0.5, 0.82] {
            path.move(to: CGPoint(x: rect.width * part, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.width * (part - 0.1), y: rect.maxY))
        }
        for part: CGFloat in [0.12, 0.3, 0.76, 0.92] {
            path.move(to: CGPoint(x: rect.minX, y: rect.height * part))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.height * (part - 0.04)))
        }
        return path
    }
}

// MARK: - Kanban

private struct Card {
    let title: String
    let tag: String
    let color: Color
    let person: String
    let comments: String
}

private struct KanbanPage: View {
    private let titles = ["待处理", "进行中", "已完成"]
    private let columns: [[Card]] = [
        [
            Card(title: "整理用户访谈记录", tag: "调研", color: .purple, person: "周", comments: "3"),
            Card(title: "首页在窄屏下标题与按钮重叠，需要重新确定换行规则", tag: "缺陷", color: .red, person: "陈", comments: "12"),
            Card(title: "更新隐私说明", tag: "文案", color: .blue, person: "苏", comments: "0"),
        ],
        [
            Card(title: "深色模式适配", tag: "设计", color: .orange, person: "林", comments: "5"),
            Card(title: "Refactor image cache", tag: "开发", color: .green, person: "A", comments: "8"),
        ],
        [
            Card(title: "接入推送服务", tag: "开发", color: .green, person: "王", comments: "1"),
        ],
    ]

    var body: some View {
        NavigationStack {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(columns.indices, id: \.self) { index in
                        KanbanColumn(title: titles[index], cards: columns[index], index: index)
                    }
                }
                .padding(.horizontal)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("迭代 24")
        }
    }
}

private struct KanbanColumn: View {
    let title: String
    let cards: [Card]
    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline).mark("column-title-\(index)")
                Text(verbatim: "\(cards.count)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(.fill.secondary, in: .capsule)
                    .mark("column-count-\(index)")
                Spacer()
                Image(systemName: "plus").foregroundStyle(.tint).mark("column-add-\(index)")
            }
            ForEach(cards.indices, id: \.self) { row in
                KanbanCard(card: cards[row], name: "\(index)-\(row)")
            }
        }
        .padding(12)
        .frame(width: 280)
        .background(.fill.quaternary, in: .rect(cornerRadius: 16))
        .mark("column-\(index)")
    }
}

private struct KanbanCard: View {
    let card: Card
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(card.tag)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(card.color)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(card.color.opacity(0.15), in: .rect(cornerRadius: 5))
                .mark("tag-\(name)")
            Text(card.title).font(.subheadline).mark("title-\(name)")
            HStack {
                Label(card.comments, systemImage: "bubble.left")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .mark("comments-\(name)")
                Spacer()
                Avatar(letter: card.person, color: card.color, size: 24).mark("person-\(name)")
            }
        }
        .padding(12)
        .background(.background, in: .rect(cornerRadius: 10))
        .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
        .mark("card-\(name)")
    }
}

// MARK: - Receipt

private struct ReceiptPage: View {
    private let items = [("手冲咖啡（埃塞俄比亚，中浅烘焙，去冰）", "× 2", "¥76.00"), ("海盐可颂", "× 1", "¥18.00"), ("燕麦奶", "× 1", "¥5.00")]

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            VStack(spacing: 16) {
                head
                DashedLine().stroke(.secondary, style: StrokeStyle(lineWidth: 1, dash: [5, 4])).frame(height: 1).mark("cut")
                VStack(spacing: 10) {
                    ForEach(items.indices, id: \.self) { item($0) }
                }
                Divider().mark("line")
                VStack(spacing: 6) {
                    LabeledContent("小计", value: "¥99.00").mark("subtotal")
                    LabeledContent("会员优惠", value: "-¥9.90").foregroundStyle(.red).mark("discount")
                }
                .font(.subheadline)
                total
            }
            .padding(20)
            .background(.background.secondary, in: .rect(cornerRadius: 20))
            .mark("receipt")
            Button("完成") {}
                .buttonStyle(.bordered)
                .controlSize(.large)
                .mark("done")
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private var head: some View {
        VStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(.green)
                .mark("check")
            Text("支付成功").font(.title2.bold()).mark("title")
            Text("订单号 20260528-0042")
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)
                .mark("number")
        }
    }

    private func item(_ index: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(items[index].0).mark("item-name-\(index)")
            Text(items[index].1).font(.caption).foregroundStyle(.secondary).fixedSize().mark("item-count-\(index)")
            Spacer(minLength: 12)
            Text(items[index].2).monospacedDigit().fixedSize().mark("item-price-\(index)")
        }
    }

    private var total: some View {
        HStack(alignment: .lastTextBaseline) {
            Text("实付").font(.headline).mark("total-label")
            Spacer()
            Text("¥").font(.headline).mark("total-currency")
            Text("89.10").font(.system(size: 34, weight: .bold, design: .rounded)).mark("total")
        }
    }
}

private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

// MARK: - Stacks

private struct StacksPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                StackRows()
                StackColumns()
                StackSpacers()
                StackLayers()
                StackPriorities()
            }
            .padding()
        }
    }
}

private struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.caption).foregroundStyle(.secondary) }
}

private struct StackRows: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Caption("横向对齐").mark("rows-caption")
            HStack(spacing: 10) {
                row(.top, name: "top")
                row(.center, name: "center")
                row(.bottom, name: "bottom")
            }
            HStack(spacing: 10) {
                row(.firstTextBaseline, name: "first")
                row(.lastTextBaseline, name: "last")
            }
        }
    }

    private func row(_ alignment: VerticalAlignment, name: String) -> some View {
        HStack(alignment: alignment, spacing: 6) {
            Text("大").font(.largeTitle).mark("row-\(name)-large")
            Text("两行\n文字").font(.caption).mark("row-\(name)-small")
            RoundedRectangle(cornerRadius: 3).fill(.blue).frame(width: 14, height: 14).mark("row-\(name)-box")
        }
        .padding(6)
        .background(.fill.tertiary)
        .mark("row-\(name)")
    }
}

private struct StackColumns: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Caption("纵向对齐与默认间距").mark("columns-caption")
            HStack(alignment: .top, spacing: 10) {
                column(.leading, name: "leading")
                column(.center, name: "center")
                column(.trailing, name: "trailing")
            }
        }
    }

    private func column(_ alignment: HorizontalAlignment, name: String) -> some View {
        VStack(alignment: alignment) {
            Text("标题").font(.headline).mark("column-\(name)-title")
            Text("较长的说明文字").font(.caption).mark("column-\(name)-detail")
            Capsule().fill(.orange).frame(width: 40, height: 8).mark("column-\(name)-bar")
        }
        .padding(8)
        .background(.fill.tertiary)
        .mark("column-\(name)")
    }
}

private struct StackSpacers: View {
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("左").mark("spacer-left")
                Spacer()
                Text("右").mark("spacer-right")
            }
            HStack(spacing: 0) {
                Text("一").mark("spacer-one")
                Spacer()
                Text("二").mark("spacer-two")
                Spacer()
                Spacer()
                Text("三").mark("spacer-three")
            }
            HStack {
                Image(systemName: "wifi").mark("spacer-icon")
                Text("无线局域网").mark("spacer-title")
                Spacer(minLength: 40)
                Text("家里的网络名称特别特别特别长").foregroundStyle(.secondary).lineLimit(1).mark("spacer-value")
            }
        }
        .padding(10)
        .background(.fill.tertiary, in: .rect(cornerRadius: 10))
        .mark("spacers")
    }
}

private struct StackLayers: View {
    var body: some View {
        HStack(spacing: 10) {
            layer(.topLeading, name: "top-leading")
            layer(.center, name: "center")
            layer(.bottomTrailing, name: "bottom-trailing")
            ZStack(alignment: .bottom) {
                Color.teal.opacity(0.3)
                Text("居下").font(.caption).padding(4).mark("layer-text")
            }
            .frame(height: 70)
            .mark("layer-color")
        }
    }

    private func layer(_ alignment: Alignment, name: String) -> some View {
        ZStack(alignment: alignment) {
            RoundedRectangle(cornerRadius: 8).fill(.fill.tertiary).frame(width: 70, height: 70).mark("layer-\(name)-back")
            Circle().fill(.pink).frame(width: 24, height: 24).mark("layer-\(name)-dot")
        }
    }
}

private struct StackPriorities: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Caption("布局优先级").mark("priority-caption")
            HStack {
                Text("这一段文字没有优先级，先被截断").lineLimit(1).mark("priority-low")
                Text("这一段优先显示完整内容").lineLimit(1).mark("priority-high").layoutPriority(1)
            }
            HStack {
                Text("平分空间的第一段比较长的文字内容").lineLimit(1).mark("equal-first")
                Text("平分空间的第二段比较长的文字内容").lineLimit(1).mark("equal-second")
            }
            HStack(spacing: 8) {
                Color.blue.frame(height: 20).mark("flexible-first")
                Color.green.frame(minWidth: 180).frame(height: 20).mark("flexible-minimum")
                Color.orange.frame(maxWidth: 30).frame(height: 20).mark("flexible-maximum")
            }
        }
        .font(.subheadline)
    }
}

// MARK: - Sizes

private struct SizesPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SizeRatios()
                SizeOverlays()
                SizeFrames()
                SizeFitting()
                SizeTexts()
            }
            .padding()
        }
    }
}

private struct SizeRatios: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Rectangle().fill(.fill.tertiary)
                RoundedRectangle(cornerRadius: 6).fill(.blue.gradient)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .mark("ratio-fit")
            }
            .frame(width: 100, height: 80)
            .mark("ratio-fit-box")
            Rectangle().fill(.orange.gradient)
                .aspectRatio(16 / 9, contentMode: .fill)
                .mark("ratio-fill")
                .frame(width: 100, height: 80)
                .clipped()
                .mark("ratio-fill-box")
            Image(systemName: "photo")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.secondary)
                .mark("ratio-symbol")
                .frame(width: 60, height: 80)
            Circle().stroke(.green, lineWidth: 4)
                .mark("ratio-circle")
                .frame(maxWidth: .infinity)
                .frame(height: 80)
        }
    }
}

private struct SizeOverlays: View {
    var body: some View {
        HStack(spacing: 24) {
            Image(systemName: "bell.fill")
                .font(.title)
                .mark("bell")
                .overlay(alignment: .topTrailing) {
                    Text("9")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(.red, in: .circle)
                        .mark("bell-badge")
                        .offset(x: 8, y: -8)
                }
            Text("下划线")
                .mark("underlined")
                .padding(.bottom, 4)
                .background(alignment: .bottom) {
                    Rectangle().fill(.blue).frame(height: 2).mark("underline")
                }
            Text("四边不同")
                .mark("padded-text")
                .padding(EdgeInsets(top: 4, leading: 20, bottom: 12, trailing: 8))
                .background(.yellow.opacity(0.3))
                .mark("padded-box")
            Text("默认")
                .padding()
                .background(.mint.opacity(0.3))
                .mark("padded-default")
        }
    }
}

private struct SizeFrames: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("靠右")
                .mark("frame-trailing-text")
                .frame(maxWidth: .infinity, alignment: .trailing)
                .background(.fill.tertiary)
                .mark("frame-trailing")
            HStack(spacing: 8) {
                Text("宽 90 的文字会换行").font(.footnote).frame(width: 90).background(.fill.tertiary).mark("frame-wrap")
                Text("固定大小不会换行").font(.footnote).fixedSize().mark("frame-fixed-text").frame(width: 60, alignment: .leading).background(.fill.tertiary).mark("frame-fixed")
                Spacer()
            }
            HStack(spacing: 8) {
                Text("短").frame(minWidth: 60, minHeight: 32).background(.fill.tertiary).mark("frame-minimum")
                Text("等高").frame(maxHeight: .infinity).background(.fill.tertiary).mark("frame-equal-short")
                Text("三行\n文字\n内容").background(.fill.tertiary).mark("frame-equal-tall")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct SizeFitting: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            choices("wide").frame(maxWidth: .infinity, alignment: .leading).mark("fits-wide")
            choices("narrow").frame(width: 110, alignment: .leading).mark("fits-narrow")
        }
    }

    // Side by side where there is room, else one above the other.
    private func choices(_ name: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Button("取消") {}.buttonStyle(.bordered)
                Button("保存更改") {}.buttonStyle(.borderedProminent)
            }
            .fixedSize()
            VStack(alignment: .leading) {
                Button("保存更改") {}.buttonStyle(.borderedProminent)
                Button("取消") {}.buttonStyle(.bordered)
            }
            .fixedSize()
        }
        .mark("fitted-\(name)")
    }
}

private struct SizeTexts: View {
    private let long = "山重水复疑无路，柳暗花明又一村。箫鼓追随春社近，衣冠简朴古风存。从今若许闲乘月，拄杖无时夜叩门。"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(long).lineLimit(1).mark("text-one-line")
            Text(long).lineLimit(2).mark("text-two-lines")
            Text("Documents/2026/报告/final-version-reviewed-and-signed.pdf")
                .lineLimit(1)
                .truncationMode(.middle)
                .mark("text-middle")
            Text(long).lineLimit(1).truncationMode(.head).mark("text-head")
            Text("预留两行的位置").lineLimit(2, reservesSpace: true).background(.fill.tertiary).mark("text-reserved")
            Text("这一行会缩小字号直到能够放进一行之内为止")
                .font(.title3)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: 280, alignment: .leading)
                .mark("text-scaled")
            Text(long)
                .font(.footnote)
                .multilineTextAlignment(.trailing)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .mark("text-trailing")
        }
    }
}
