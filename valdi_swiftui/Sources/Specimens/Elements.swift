import SwiftUI

extension Specimen {
    /// The parts that pages are made of: texts, controls, colors, shapes and glass.
    @MainActor static var elements: [Specimen] {
        [
            Specimen("elements-text-styles") { TextStylesPage() },
            Specimen("elements-text-weights") { TextWeightsPage() },
            Specimen("elements-text-wrapping") { TextWrappingPage() },
            Specimen("elements-text-rich") { RichTextPage() },
            Specimen("elements-button-sizes") { ButtonSizesPage() },
            Specimen("elements-button-glass") { GlassButtonsPage() },
            Specimen("elements-button-shapes") { ButtonShapesPage() },
            Specimen("elements-toggles") { TogglesPage() },
            Specimen("elements-sliders") { SlidersPage() },
            Specimen("elements-progress") { ProgressPage() },
            Specimen("elements-spinners") { SpinnersPage() },
            Specimen("elements-gauges") { GaugesPage() },
            Specimen("elements-pickers") { PickersPage() },
            Specimen("elements-wheels") { WheelsPage() },
            Specimen("elements-dates") { DatesPage() },
            Specimen("elements-text-fields") { TextFieldsPage() },
            Specimen("elements-symbols") { SymbolsPage() },
            Specimen("elements-colors") { ColorsPage() },
            Specimen("elements-semantic-styles") { SemanticStylesPage() },
            Specimen("elements-materials") { MaterialsPage() },
            Specimen("elements-glass") { GlassPage() },
            Specimen("elements-glass-container") { GlassContainerPage() },
            Specimen("elements-shapes") { ShapesPage() },
            Specimen("elements-gradients") { GradientsPage() },
            Specimen("elements-effects") { EffectsPage() },
            Specimen("elements-group-boxes") { GroupBoxesPage() },
        ]
    }
}

// MARK: - Shared parts

/// A scrolling page with a large title.
private struct Page<Content: View>: View {
    let title: String
    let spacing: CGFloat
    let content: Content

    init(_ title: String, spacing: CGFloat = 20, @ViewBuilder content: () -> Content) {
        self.title = title
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                Text(title)
                    .font(.largeTitle.bold())
                    .mark("title")
                content
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A heading with what belongs to it.
private struct Block<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A value with the name of its mark and its title.
private struct Named<Value>: Identifiable {
    let id: String
    let title: String
    let value: Value

    init(_ id: String, _ title: String, _ value: Value) {
        self.id = id
        self.title = title
        self.value = value
    }
}

/// What glass and materials lie on.
private struct ColorfulBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [.orange, .pink, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(.yellow)
                .frame(width: 220, height: 220)
                .offset(x: -120, y: -220)
            Circle()
                .fill(.mint)
                .frame(width: 260, height: 260)
                .offset(x: 130, y: 60)
            Circle()
                .fill(.indigo)
                .frame(width: 180, height: 180)
                .offset(x: -110, y: 280)
        }
        .ignoresSafeArea()
    }
}

private enum FixedTime {
    static let zone = TimeZone(identifier: "Asia/Shanghai")!
    static let date = Date(timeIntervalSince1970: 1_780_000_000)
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.timeZone = zone
        calendar.firstWeekday = 2
        return calendar
    }()
}

private extension View {
    func fixedTime() -> some View {
        environment(\.calendar, FixedTime.calendar)
            .environment(\.timeZone, FixedTime.zone)
    }
}

// MARK: - Text

private struct TextStylesPage: View {
    private let styles: [Named<Font>] = [
        Named("large-title", "大标题 Large 34", .largeTitle),
        Named("title1", "标题一 Title 28", .title),
        Named("title2", "标题二 Title 22", .title2),
        Named("title3", "标题三 Title 20", .title3),
        Named("headline", "提要 Headline 17", .headline),
        Named("body", "正文 Body 17", .body),
        Named("callout", "标注 Callout 16", .callout),
        Named("subheadline", "副标题 Subheadline 15", .subheadline),
        Named("footnote", "脚注 Footnote 13", .footnote),
        Named("caption", "说明一 Caption 12", .caption),
        Named("caption2", "说明二 Caption 11", .caption2),
    ]

    var body: some View {
        Page("文本样式") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(styles) { style in
                    Text(style.title)
                        .font(style.value)
                        .mark("style-\(style.id)")
                }
            }
            Divider()
                .mark("divider")
            article
        }
    }

    private var article: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("清晨六点的西湖")
                .font(.title2.bold())
                .mark("article-title")
            Text("作者 Lin Yue · 2026 年 5 月 28 日 · 阅读 8 分钟")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .mark("article-byline")
            Text("湖面起了薄雾，第 1 班游船还没有出发。沿着苏堤走 2.8 公里，会遇见晨跑的人、遛鸟的老人，还有刚刚开门的 Café 与书店。")
                .font(.body)
                .mark("article-body")
            Text("图片与文字均由作者提供，未经许可请勿转载。")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .mark("article-note")
        }
    }
}

private struct TextWeightsPage: View {
    private let weights: [Named<Font.Weight>] = [
        Named("ultralight", "极细 Ultralight 128", .ultraLight),
        Named("thin", "纤细 Thin 128", .thin),
        Named("light", "细体 Light 128", .light),
        Named("regular", "常规 Regular 128", .regular),
        Named("medium", "中等 Medium 128", .medium),
        Named("semibold", "中粗 Semibold 128", .semibold),
        Named("bold", "粗体 Bold 128", .bold),
        Named("heavy", "特粗 Heavy 128", .heavy),
        Named("black", "黑体 Black 128", .black),
    ]
    private let designs: [Named<Font.Design>] = [
        Named("default", "默认 Default 0123", .default),
        Named("rounded", "圆体 Rounded 0123", .rounded),
        Named("serif", "衬线 Serif 0123", .serif),
        Named("monospaced", "等宽 Mono 0123", .monospaced),
    ]
    private let widths: [Named<Font.Width>] = [
        Named("compressed", "Compressed 2026", .compressed),
        Named("condensed", "Condensed 2026", .condensed),
        Named("standard", "Standard 2026", .standard),
        Named("expanded", "Expanded 2026", .expanded),
    ]

    var body: some View {
        Page("字重与字体") {
            Block("字重") {
                ForEach(weights) { weight in
                    Text(weight.title)
                        .font(.title3.weight(weight.value))
                        .mark("weight-\(weight.id)")
                }
            }
            Block("设计") {
                ForEach(designs) { design in
                    Text(design.title)
                        .font(.system(.title3, design: design.value))
                        .mark("design-\(design.id)")
                }
            }
            Block("宽度") {
                ForEach(widths) { width in
                    Text(width.title)
                        .font(.title3.weight(.semibold))
                        .fontWidth(width.value)
                        .mark("width-\(width.id)")
                }
            }
        }
    }
}

private struct TextWrappingPage: View {
    private let long = "山路在第 12 个弯道后突然开阔，云海从脚下一直铺到天边，we stopped for a while，谁也没有说话。"
    private let path = "项目资料/2026 夏季/最终版本/封面设计_终稿_v12.sketch"

    var body: some View {
        Page("换行与截断") {
            wrapping
            truncation
            alignments
            fitting
        }
    }

    private var wrapping: some View {
        Block("换行") {
            Text(long)
                .mark("wrap-default")
            Text(long)
                .lineSpacing(8)
                .mark("wrap-line-spacing")
        }
    }

    private var truncation: some View {
        Block("截断") {
            Text(long)
                .lineLimit(2)
                .mark("limit-two-lines")
            Text(path)
                .lineLimit(1)
                .truncationMode(.head)
                .mark("truncate-head")
            Text(path)
                .lineLimit(1)
                .truncationMode(.middle)
                .mark("truncate-middle")
            Text(path)
                .lineLimit(1)
                .mark("truncate-tail")
        }
    }

    private var alignments: some View {
        Block("对齐") {
            HStack(alignment: .top, spacing: 12) {
                column("居左的三行短文 Leading", .leading, "align-leading")
                column("居中的三行短文 Center", .center, "align-center")
                column("居右的三行短文 Trailing", .trailing, "align-trailing")
            }
        }
    }

    private func column(_ text: String, _ alignment: TextAlignment, _ name: String) -> some View {
        Text(text)
            .font(.callout)
            .multilineTextAlignment(alignment)
            .mark("\(name)-text")
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(.fill.tertiary, in: .rect(cornerRadius: 12))
            .mark(name)
    }

    private var fitting: some View {
        Block("适应空间") {
            Text("这一行会缩小到刚好放得下为止，最小为一半 0.5")
                .font(.title2)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .mark("scaled-line")
            Text("只有一行，但留出两行的高度")
                .lineLimit(2, reservesSpace: true)
                .padding(.horizontal, 10)
                .background(.fill.quaternary)
                .mark("reserved-lines")
            HStack {
                Text("左侧的名称很长，所以由它让出位置来")
                    .lineLimit(1)
                    .mark("priority-name")
                Spacer()
                Text("¥1,280.00")
                    .monospacedDigit()
                    .layoutPriority(1)
                    .mark("priority-price")
            }
        }
    }
}

private struct RichTextPage: View {
    var body: some View {
        Page("富文本") {
            decorations
            combined
            order
        }
    }

    private var decorations: some View {
        Block("修饰") {
            Text("下划线 Underline")
                .underline()
                .mark("underline")
            Text("虚线下划线 Dashed")
                .underline(true, pattern: .dash, color: .red)
                .mark("underline-dash")
            Text("原价 ¥399")
                .strikethrough()
                .foregroundStyle(.secondary)
                .mark("strikethrough")
            Text("斜体 Italic 与 *Markdown* **粗体** 和 `code`")
                .mark("markdown")
            Text("SPACED OUT 字距")
                .tracking(4)
                .font(.footnote)
                .mark("tracking")
            Text("uppercase section header")
                .textCase(.uppercase)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .mark("uppercase")
        }
    }

    private var combined: some View {
        Block("组合") {
            Text("点击\(Text("继续").bold())即表示你同意\(Text("服务条款").foregroundStyle(.blue))与\(Text("隐私政策").foregroundStyle(.blue))，并确认已年满 18 周岁。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .mark("terms")
            Text("点按 \(Image(systemName: "square.and.arrow.up")) 分享，或点按 \(Image(systemName: "heart.fill")) 收藏")
                .mark("inline-symbols")
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("26")
                    .font(.system(size: 64, weight: .thin))
                    .mark("temperature")
                Text("°C")
                    .font(.title2)
                    .mark("temperature-unit")
                Text("多云转晴")
                    .foregroundStyle(.secondary)
                    .padding(.leading, 8)
                    .mark("temperature-note")
            }
        }
    }

    private var order: some View {
        Block("对齐的数字") {
            VStack(spacing: 8) {
                amount("商品小计", "¥1,111.10", "subtotal")
                amount("运费", "¥8.00", "shipping")
                amount("优惠", "-¥90.00", "discount")
                Divider()
                HStack {
                    Text("合计")
                        .mark("total-title")
                    Spacer()
                    Text("¥1,029.10")
                        .monospacedDigit()
                        .mark("total-value")
                }
                .font(.headline)
            }
        }
    }

    private func amount(_ title: String, _ value: String, _ name: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .monospacedDigit()
                .mark("\(name)-value")
        }
        .mark("\(name)-row")
    }
}

// MARK: - Buttons

/// One style in all sizes of controls.
private struct SizedButtons<Style: PrimitiveButtonStyle>: View {
    let name: String
    let style: Style
    private let sizes: [Named<ControlSize>] = [
        Named("mini", "存储", .mini),
        Named("small", "存储", .small),
        Named("regular", "存储", .regular),
        Named("large", "存储", .large),
        Named("extra-large", "存储", .extraLarge),
    ]

    init(_ name: String, _ style: Style) {
        self.name = name
        self.style = style
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(sizes) { size in
                Button(size.title) {}
                    .controlSize(size.value)
                    .mark("\(name)-\(size.id)")
            }
        }
        .buttonStyle(style)
    }
}

private struct ButtonSizesPage: View {
    var body: some View {
        Page("按钮尺寸") {
            Block("自动") { SizedButtons("automatic", .automatic) }
            Block("边框") { SizedButtons("bordered", .bordered) }
            Block("突出") { SizedButtons("prominent", .borderedProminent) }
            Block("无边框") { SizedButtons("borderless", .borderless) }
            Block("朴素") { SizedButtons("plain", .plain) }
            Button {} label: {
                Text("继续")
                    .frame(maxWidth: .infinity)
                    .mark("wide-label")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .mark("wide")
        }
    }
}

private struct GlassButtonsPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SizedButtons("glass", .glass)
                SizedButtons("glass-prominent", .glassProminent)
                symbols
                tinted
                Button {} label: {
                    Label("开始导航", systemImage: "location.fill")
                        .frame(maxWidth: .infinity)
                        .mark("navigate-label")
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
                .mark("navigate")
                Button {} label: {
                    Text("稍后再说")
                        .frame(maxWidth: .infinity)
                        .mark("later-label")
                }
                .buttonStyle(.glass)
                .controlSize(.extraLarge)
                .mark("later")
            }
            .padding(20)
        }
        .background { ColorfulBackground() }
    }

    private var symbols: some View {
        HStack(spacing: 16) {
            symbol("chevron.left", "back")
            symbol("heart", "like")
            symbol("square.and.arrow.up", "share")
            symbol("ellipsis", "more")
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
    }

    private func symbol(_ image: String, _ name: String) -> some View {
        Button {} label: {
            Image(systemName: image)
                .frame(width: 24, height: 24)
        }
        .mark("circle-\(name)")
    }

    private var tinted: some View {
        HStack(spacing: 12) {
            Button("接听", systemImage: "phone.fill") {}
                .tint(.green)
                .mark("tint-green")
            Button("挂断", systemImage: "phone.down.fill") {}
                .tint(.red)
                .mark("tint-red")
            Button("静音") {}
                .disabled(true)
                .mark("disabled")
        }
        .buttonStyle(.glassProminent)
    }
}

private struct ButtonShapesPage: View {
    var body: some View {
        Page("按钮形状与角色") {
            shapes
            roles
            tints
            states
            labels
        }
    }

    private var shapes: some View {
        Block("形状") {
            HStack(spacing: 10) {
                Button("胶囊") {}
                    .buttonBorderShape(.capsule)
                    .mark("shape-capsule")
                Button("圆角") {}
                    .buttonBorderShape(.roundedRectangle)
                    .mark("shape-rounded")
                Button("4 点") {}
                    .buttonBorderShape(.roundedRectangle(radius: 4))
                    .mark("shape-radius")
                Button {} label: { Image(systemName: "plus") }
                    .buttonBorderShape(.circle)
                    .mark("shape-circle")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var roles: some View {
        Block("角色") {
            HStack(spacing: 10) {
                Button("删除", role: .destructive) {}
                    .mark("role-destructive")
                Button("取消", role: .cancel) {}
                    .mark("role-cancel")
                Button(role: .close) {}
                    .mark("role-close")
                Button(role: .confirm) {}
                    .mark("role-confirm")
            }
            .buttonStyle(.bordered)
            Button("全部删除", role: .destructive) {}
                .buttonStyle(.borderedProminent)
                .mark("role-destructive-prominent")
        }
    }

    private var tints: some View {
        Block("着色") {
            HStack(spacing: 10) {
                Button("橙色") {}
                    .tint(.orange)
                    .mark("tint-orange")
                Button("绿色") {}
                    .tint(.green)
                    .mark("tint-green")
                Button("紫色") {}
                    .tint(.purple)
                    .mark("tint-purple")
            }
            .buttonStyle(.bordered)
        }
    }

    private var states: some View {
        Block("停用") {
            HStack(spacing: 10) {
                Button("边框") {}
                    .buttonStyle(.bordered)
                    .mark("disabled-bordered")
                Button("突出") {}
                    .buttonStyle(.borderedProminent)
                    .mark("disabled-prominent")
                Button("无边框") {}
                    .buttonStyle(.borderless)
                    .mark("disabled-borderless")
            }
            .disabled(true)
        }
    }

    private var labels: some View {
        Block("图标与文字") {
            HStack(spacing: 10) {
                Button("下载", systemImage: "arrow.down.circle") {}
                    .buttonStyle(.bordered)
                    .mark("label-download")
                Button("分享", systemImage: "square.and.arrow.up") {}
                    .buttonStyle(.borderless)
                    .mark("label-share")
                Menu("更多") {
                    Button("拷贝") {}
                    Button("移动") {}
                }
                .mark("label-menu")
            }
        }
    }
}

// MARK: - Controls

private struct TogglesPage: View {
    @State private var wifi = true
    @State private var bluetooth = false
    @State private var backup = true
    @State private var lowPower = true
    @State private var hidesNames = true
    @State private var bold = true
    @State private var italic = false

    var body: some View {
        NavigationStack {
            Form {
                Section("连接") {
                    Toggle("无线局域网", isOn: $wifi)
                        .mark("wifi")
                    Toggle("蓝牙", systemImage: "dot.radiowaves.left.and.right", isOn: $bluetooth)
                        .mark("bluetooth")
                    Toggle(isOn: $backup) {
                        Text("自动备份")
                            .mark("backup-title")
                        Text("接通电源并连接 Wi-Fi 时，每晚备份照片与文稿")
                            .mark("backup-subtitle")
                    }
                    .mark("backup")
                }
                Section {
                    Toggle("低电量模式", isOn: $lowPower)
                        .tint(.orange)
                        .mark("tinted")
                    Toggle("由管理员开启", isOn: .constant(true))
                        .disabled(true)
                        .mark("disabled-on")
                    Toggle("由管理员关闭", isOn: .constant(false))
                        .disabled(true)
                        .mark("disabled-off")
                } header: {
                    Text("电池")
                } footer: {
                    Text("低电量模式会减少后台活动，充电到 80% 后自动关闭。")
                        .mark("footer")
                }
                Section("按钮样式") {
                    buttons
                }
            }
            .navigationTitle("开关")
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Toggle("粗体", systemImage: "bold", isOn: $bold)
                .mark("button-bold")
            Toggle("斜体", systemImage: "italic", isOn: $italic)
                .mark("button-italic")
            Spacer()
            Toggle("隐藏名称", isOn: $hidesNames)
                .toggleStyle(.switch)
                .labelsHidden()
                .mark("switch-only")
        }
        .toggleStyle(.button)
    }
}

private struct SlidersPage: View {
    @State private var brightness = 0.6
    @State private var size = 20.0
    @State private var speed = 1.0
    @State private var exposure = 1.0
    @State private var copies = 2
    @State private var guests = 4

    var body: some View {
        Page("滑块与步进器") {
            Block("连续") {
                Slider(value: $brightness)
                    .mark("slider-plain")
                Slider(value: $brightness, in: 0...1) {
                    Text("亮度")
                } minimumValueLabel: {
                    Image(systemName: "sun.min")
                } maximumValueLabel: {
                    Image(systemName: "sun.max")
                }
                .mark("slider-brightness")
                Slider(value: $brightness)
                    .tint(.orange)
                    .mark("slider-tinted")
                Slider(value: $brightness)
                    .disabled(true)
                    .mark("slider-disabled")
            }
            stepped
            steppers
        }
    }

    private var stepped: some View {
        Block("分档") {
            Slider(value: $size, in: 12...28, step: 4) {
                Text("字号")
            } minimumValueLabel: {
                Text("小").font(.footnote)
            } maximumValueLabel: {
                Text("大").font(.title3)
            }
            .mark("slider-stepped")
            speedSlider
            Slider(value: $exposure, in: -2...2, neutralValue: 0.0) {
                Text("曝光")
            } minimumValueLabel: {
                Text(verbatim: "-2")
            } maximumValueLabel: {
                Text(verbatim: "+2")
            } ticks: {
                SliderTick(-2.0)
                SliderTick(-1.0)
                SliderTick(0.0)
                SliderTick(1.0)
                SliderTick(2.0)
            }
            .mark("slider-neutral")
        }
    }

    private var speedSlider: some View {
        Slider(value: $speed, in: 0...3) {
            Text("速度")
        } minimumValueLabel: {
            Image(systemName: "tortoise")
        } maximumValueLabel: {
            Image(systemName: "hare")
        } ticks: {
            SliderTick(0.0)
            SliderTick(1.0)
            SliderTick(2.0)
            SliderTick(3.0)
        }
        .mark("slider-ticks")
    }

    private var steppers: some View {
        Block("步进器") {
            Stepper("份数：\(copies)", value: $copies, in: 1...10)
                .mark("stepper-copies")
            Stepper(value: $guests, in: 1...4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("入住人数")
                        .mark("guests-title")
                    Text("最多 4 位，已选 \(guests) 位")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .mark("guests-subtitle")
                }
            }
            .mark("stepper-guests")
            HStack {
                Text("只有按钮")
                Spacer()
                Stepper("数量", value: $copies)
                    .labelsHidden()
                    .mark("stepper-bare")
            }
            .mark("stepper-bare-row")
        }
    }
}

private struct ProgressPage: View {
    var body: some View {
        Page("进度") {
            Block("线性") {
                ProgressView(value: 0.35)
                    .mark("linear-plain")
                ProgressView("正在下载", value: 65.0, total: 100.0)
                    .mark("linear-titled")
                ProgressView(value: 0.8) {
                    Text("正在备份照片")
                        .mark("backup-title")
                } currentValueLabel: {
                    Text("已完成 1,024 张，共 1,280 张")
                        .mark("backup-value")
                }
                .tint(.green)
                .mark("linear-backup")
            }
            storage
            downloads
        }
    }

    private var storage: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("iPhone 储存空间")
                    .font(.headline)
                Spacer()
                Text("已用 201 GB")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .mark("storage-header")
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    Rectangle().fill(.red).frame(width: proxy.size.width * 0.4).mark("storage-apps")
                    Rectangle().fill(.orange).frame(width: proxy.size.width * 0.25).mark("storage-photos")
                    Rectangle().fill(.gray).frame(width: proxy.size.width * 0.12).mark("storage-system")
                    Rectangle().fill(.fill.secondary)
                }
            }
            .frame(height: 20)
            .clipShape(.rect(cornerRadius: 6))
            .mark("storage-bar")
        }
        .padding(16)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
        .mark("storage-card")
    }

    private var downloads: some View {
        Block("下载") {
            download(0, "离线地图 · 杭州", "148 MB / 210 MB", 0.7, .blue)
            download(1, "播客：第 42 期", "9 MB / 36 MB", 0.25, .purple)
        }
    }

    private func download(_ index: Int, _ title: String, _ detail: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 14) {
            ProgressRing(value: value, color: color)
                .frame(width: 44, height: 44)
                .mark("ring-\(index)")
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .mark("download-title-\(index)")
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .mark("download-detail-\(index)")
            }
            Spacer()
            Image(systemName: "pause.circle.fill")
                .font(.title2)
                .foregroundStyle(color)
                .mark("download-pause-\(index)")
        }
        .mark("download-row-\(index)")
    }
}

private struct ProgressRing: View {
    let value: Double
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(.fill.secondary, lineWidth: 5)
            Circle()
                .trim(from: 0, to: value)
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(2.5)
    }
}

/// The only page on which something turns.
private struct SpinnersPage: View {
    var body: some View {
        VStack(spacing: 32) {
            HStack(spacing: 32) {
                ProgressView().controlSize(.mini).mark("spinner-mini")
                ProgressView().controlSize(.small).mark("spinner-small")
                ProgressView().controlSize(.regular).mark("spinner-regular")
                ProgressView().controlSize(.large).mark("spinner-large")
            }
            HStack(spacing: 32) {
                ProgressView().tint(.blue).mark("spinner-tinted")
                ProgressView(value: 0.6).progressViewStyle(.circular).mark("circular-value")
            }
            ProgressView("正在载入…")
                .mark("spinner-titled")
            HStack(spacing: 10) {
                ProgressView()
                    .mark("inline-spinner")
                Text("正在检查更新…")
                    .foregroundStyle(.secondary)
                    .mark("inline-text")
            }
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                    .mark("card-spinner")
                Text("正在处理")
                    .font(.headline)
                    .mark("card-title")
                Text("请勿关闭此窗口")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .mark("card-note")
            }
            .padding(24)
            .background(.regularMaterial, in: .rect(cornerRadius: 20))
            .mark("card")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct GaugesPage: View {
    private let warm = Gradient(colors: [.green, .yellow, .orange, .red])

    var body: some View {
        Page("仪表") {
            Block("线性") {
                Gauge(value: 0.7) {
                    Text("电池电量")
                }
                .mark("gauge-automatic")
                Gauge(value: 64.0, in: 0.0...100.0) {
                    Text("湿度")
                } currentValueLabel: {
                    Text("64%")
                } minimumValueLabel: {
                    Text("0")
                } maximumValueLabel: {
                    Text("100")
                }
                .gaugeStyle(.linearCapacity)
                .tint(.teal)
                .mark("gauge-linear-capacity")
            }
            accessoryLinear
            circular
            card
        }
    }

    private var accessoryLinear: some View {
        Block("小型线性") {
            Gauge(value: 26.0, in: 18.0...32.0) {
                Text("气温")
            } currentValueLabel: {
                Text("26")
            } minimumValueLabel: {
                Text("18")
            } maximumValueLabel: {
                Text("32")
            }
            .gaugeStyle(.accessoryLinear)
            .tint(warm)
            .mark("gauge-accessory-linear")
            Gauge(value: 0.45) {
                Text("今日步数")
            } currentValueLabel: {
                Text("4,500 步")
            }
            .gaugeStyle(.accessoryLinearCapacity)
            .tint(.green)
            .mark("gauge-accessory-linear-capacity")
        }
    }

    private var circular: some View {
        Block("环形") {
            HStack(spacing: 24) {
                Gauge(value: 26.0, in: 18.0...32.0) {
                    Text("°C")
                } currentValueLabel: {
                    Text("26")
                } minimumValueLabel: {
                    Text("18")
                } maximumValueLabel: {
                    Text("32")
                }
                .gaugeStyle(.accessoryCircular)
                .tint(warm)
                .mark("gauge-circular-range")
                Gauge(value: 0.3) {
                    Image(systemName: "drop.fill")
                } currentValueLabel: {
                    Text("30")
                }
                .gaugeStyle(.accessoryCircular)
                .tint(.blue)
                .mark("gauge-circular")
                Gauge(value: 0.8) {
                    Text("CPU")
                } currentValueLabel: {
                    Text("80%")
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(.pink)
                .mark("gauge-circular-capacity")
            }
        }
    }

    private var card: some View {
        HStack(spacing: 16) {
            Gauge(value: 0.62) {
                Text("空气")
            } currentValueLabel: {
                Text("62")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(.yellow)
            .mark("air-gauge")
            VStack(alignment: .leading, spacing: 4) {
                Text("空气质量：良")
                    .font(.headline)
                    .mark("air-title")
                Text("敏感人群应减少长时间的户外活动。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .mark("air-detail")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 20))
        .mark("air-card")
    }
}

private struct PickersPage: View {
    @State private var range = 1
    @State private var quality = 2
    @State private var alert = 0
    @State private var language = 0
    private let ranges = ["日", "周", "月", "年"]
    private let qualities = ["标准", "高", "无损"]
    private let alerts = ["声音与横幅", "仅横幅", "关闭"]
    private let languages = ["简体中文", "English"]

    var body: some View {
        NavigationStack {
            Form {
                Section("分段") {
                    Picker("时间范围", selection: $range) {
                        options(ranges)
                    }
                    .pickerStyle(.segmented)
                    .mark("segmented")
                }
                Section("菜单与链接") {
                    Picker("音质", selection: $quality) {
                        options(qualities)
                    }
                    .mark("automatic")
                    Picker("音质", systemImage: "music.note", selection: $quality) {
                        options(qualities)
                    }
                    .pickerStyle(.menu)
                    .mark("menu")
                    Picker("语言", selection: $language) {
                        options(languages)
                    }
                    .pickerStyle(.navigationLink)
                    .mark("navigation-link")
                }
                Section {
                    Picker("提醒方式", selection: $alert) {
                        ForEach(alerts.indices, id: \.self) { index in
                            Text(alerts[index])
                                .mark("inline-\(index)")
                                .tag(index)
                        }
                    }
                    .pickerStyle(.inline)
                } footer: {
                    Text("专注模式打开时，只有重要的提醒会出声。")
                        .mark("footer")
                }
            }
            .navigationTitle("选择器")
        }
    }

    private func options(_ titles: [String]) -> some View {
        ForEach(titles.indices, id: \.self) { index in
            Text(titles[index]).tag(index)
        }
    }
}

private struct WheelsPage: View {
    @State private var hours = 1
    @State private var minutes = 30
    @State private var date = FixedTime.date

    var body: some View {
        VStack(spacing: 16) {
            Text("计时器")
                .font(.headline)
                .mark("title")
            HStack(spacing: 0) {
                Picker("小时", selection: $hours) {
                    ForEach(0..<24, id: \.self) { Text("\($0) 小时").tag($0) }
                }
                .mark("wheel-hours")
                Picker("分钟", selection: $minutes) {
                    ForEach(0..<60, id: \.self) { Text("\($0) 分钟").tag($0) }
                }
                .mark("wheel-minutes")
            }
            .pickerStyle(.wheel)
            .mark("wheels")
            HStack {
                roundButton("取消", .gray, "cancel")
                Spacer()
                roundButton("开始", .green, "start")
            }
            Divider()
                .mark("divider")
            DatePicker("提醒时间", selection: $date)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .fixedTime()
                .mark("wheel-date")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    private func roundButton(_ title: String, _ color: Color, _ name: String) -> some View {
        Button {} label: {
            Text(title)
                .foregroundStyle(color)
                .frame(width: 80, height: 80)
                .background(color.opacity(0.2), in: .circle)
        }
        .buttonStyle(.plain)
        .mark(name)
    }
}

private struct DatesPage: View {
    @State private var start = FixedTime.date
    @State private var day = FixedTime.date

    var body: some View {
        Page("日期", spacing: 16) {
            VStack(spacing: 12) {
                DatePicker("开始", selection: $start)
                    .mark("compact-both")
                Divider()
                DatePicker("生日", selection: $start, displayedComponents: .date)
                    .mark("compact-date")
                Divider()
                DatePicker("闹钟", selection: $start, displayedComponents: .hourAndMinute)
                    .mark("compact-time")
            }
            .datePickerStyle(.compact)
            .padding(16)
            .background(.background.secondary, in: .rect(cornerRadius: 20))
            .mark("compact-card")
            DatePicker("选择日期", selection: $day, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .mark("graphical")
            HStack {
                Text("已选择")
                    .foregroundStyle(.secondary)
                    .mark("chosen-title")
                Spacer()
                Text("2026 年 5 月 29 日")
                    .mark("chosen-value")
            }
        }
        .fixedTime()
    }
}

private struct TextFieldsPage: View {
    @State private var empty = ""
    @State private var name = "林月"
    @State private var password = "12345678"
    @State private var note = "周末去西湖边野餐，记得带上防潮垫、水果和相机。如果下雨就改去美术馆。"
    @State private var letter = "亲爱的 Emma：\n\n谢谢你寄来的明信片，我已经把它贴在书桌前。\n\n祝好，\n林月"

    var body: some View {
        Page("输入框") {
            Block("朴素") {
                TextField("姓名", text: $name)
                    .mark("plain-filled")
                TextField("姓名", text: $empty)
                    .mark("plain-empty")
                Divider()
            }
            bordered
            search
            Block("文本编辑器") {
                TextEditor(text: $letter)
                    .frame(height: 150)
                    .padding(8)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(.separator)
                    }
                    .mark("editor")
            }
        }
    }

    private var bordered: some View {
        Block("圆角边框") {
            TextField("邮箱", text: $empty, prompt: Text(verbatim: "name@example.com"))
                .mark("bordered-prompt")
            SecureField("密码", text: $password)
                .mark("bordered-secure")
            SecureField("请再次输入密码", text: $empty)
                .mark("bordered-secure-empty")
            TextField("备注", text: $note, axis: .vertical)
                .lineLimit(3)
                .mark("bordered-multiline")
            TextField("评论", text: $empty, axis: .vertical)
                .lineLimit(2, reservesSpace: true)
                .mark("bordered-reserved")
            TextField("不可编辑", text: $name)
                .disabled(true)
                .mark("bordered-disabled")
        }
        .textFieldStyle(.roundedBorder)
    }

    private var search: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .mark("search-icon")
            TextField("搜索地点、公交站或地铁站", text: $empty)
                .mark("search-field")
            Image(systemName: "mic.fill")
                .foregroundStyle(.secondary)
                .mark("search-mic")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(.fill.tertiary, in: .capsule)
        .mark("search-bar")
    }
}

// MARK: - Symbols and colors

private struct SymbolsPage: View {
    private let weights: [Named<Font.Weight>] = [
        Named("ultralight", "", .ultraLight), Named("light", "", .light), Named("regular", "", .regular),
        Named("medium", "", .medium), Named("semibold", "", .semibold), Named("bold", "", .bold), Named("black", "", .black),
    ]
    private let common = ["house.fill", "person.crop.circle", "gearshape", "bell.badge", "calendar", "envelope", "map", "trash", "folder", "star.fill", "camera", "lock"]

    var body: some View {
        Page("符号与标签") {
            Block("常用") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 16) {
                    ForEach(common.indices, id: \.self) { index in
                        Image(systemName: common[index])
                            .font(.title2)
                            .mark("common-\(index)")
                    }
                }
            }
            scales
            Block("字重") {
                HStack(spacing: 22) {
                    ForEach(weights) { weight in
                        Image(systemName: "heart")
                            .font(.title2.weight(weight.value))
                            .mark("weight-\(weight.id)")
                    }
                }
            }
            rendering
            labels
        }
    }

    private var scales: some View {
        Block("缩放") {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Label("小", systemImage: "cloud.sun").imageScale(.small).mark("scale-small")
                Label("中", systemImage: "cloud.sun").imageScale(.medium).mark("scale-medium")
                Label("大", systemImage: "cloud.sun").imageScale(.large).mark("scale-large")
            }
        }
    }

    private var rendering: some View {
        Block("渲染模式") {
            HStack(spacing: 24) {
                Image(systemName: "person.3.sequence.fill")
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(.blue)
                    .mark("mode-monochrome")
                Image(systemName: "person.3.sequence.fill")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.blue)
                    .mark("mode-hierarchical")
                Image(systemName: "person.3.sequence.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.red, .green, .blue)
                    .mark("mode-palette")
                Image(systemName: "cloud.sun.rain.fill")
                    .symbolRenderingMode(.multicolor)
                    .mark("mode-multicolor")
            }
            .font(.title)
            HStack(spacing: 24) {
                Image(systemName: "bell").symbolVariant(.fill).mark("variant-fill")
                Image(systemName: "bell").symbolVariant(.slash).mark("variant-slash")
                Image(systemName: "bell").symbolVariant(.circle).mark("variant-circle")
                Image(systemName: "bell").symbolVariant(.circle.fill).mark("variant-circle-fill")
                Image(systemName: "wifi", variableValue: 0.4).mark("variable-wifi")
                Image(systemName: "speaker.wave.3.fill", variableValue: 0.6).mark("variable-speaker")
            }
            .font(.title2)
        }
    }

    private var labels: some View {
        Block("标签") {
            Label("图标与文字", systemImage: "tray.full")
                .labelStyle(.titleAndIcon)
                .mark("label-both")
            Label("只有文字", systemImage: "tray.full")
                .labelStyle(.titleOnly)
                .mark("label-title")
            Label("只有图标", systemImage: "tray.full")
                .labelStyle(.iconOnly)
                .mark("label-icon")
            Label {
                VStack(alignment: .leading) {
                    Text("已验证的账户")
                    Text("自 2019 年起").font(.footnote).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(.blue)
            }
            .mark("label-custom")
        }
    }
}

private struct ColorsPage: View {
    private let colors: [Named<Color>] = [
        Named("red", "红色", .red), Named("orange", "橙色", .orange), Named("yellow", "黄色", .yellow), Named("green", "绿色", .green),
        Named("mint", "薄荷", .mint), Named("teal", "蓝绿", .teal), Named("cyan", "青色", .cyan), Named("blue", "蓝色", .blue),
        Named("indigo", "靛蓝", .indigo), Named("purple", "紫色", .purple), Named("pink", "粉色", .pink), Named("brown", "棕色", .brown),
        Named("gray", "灰色", .gray), Named("black", "黑色", .black), Named("white", "白色", .white), Named("accent", "强调", .accentColor),
    ]
    private let few: [Named<Color>] = [
        Named("red", "红", .red), Named("orange", "橙", .orange), Named("green", "绿", .green), Named("blue", "蓝", .blue), Named("purple", "紫", .purple),
    ]

    var body: some View {
        Page("系统颜色") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                ForEach(colors) { color in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(color.value)
                            .stroke(.separator, lineWidth: 0.5)
                            .frame(height: 56)
                            .mark("swatch-\(color.id)")
                        Text(color.title)
                            .font(.caption)
                            .mark("name-\(color.id)")
                    }
                }
            }
            Block("渐变") {
                strip { AnyShapeStyle($0.gradient) }
            }
            Block("不透明度 20%") {
                strip { AnyShapeStyle($0.opacity(0.2)) }
            }
            Block("混合") {
                mixes
            }
        }
    }

    private func strip(_ style: @escaping (Color) -> AnyShapeStyle) -> some View {
        HStack(spacing: 10) {
            ForEach(few) { color in
                Circle()
                    .fill(style(color.value))
                    .overlay {
                        Text(color.title).font(.headline)
                    }
                    .frame(height: 52)
            }
        }
    }

    private var mixes: some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { step in
                Rectangle()
                    .fill(Color.blue.mix(with: .orange, by: Double(step) * 0.25))
                    .frame(height: 44)
                    .mark("mix-\(step)")
            }
        }
        .clipShape(.rect(cornerRadius: 12))
    }
}

private struct SemanticStylesPage: View {
    var body: some View {
        Page("语义样式") {
            Block("前景层级") {
                Text("主要 Primary").foregroundStyle(.primary).mark("text-primary")
                Text("次要 Secondary").foregroundStyle(.secondary).mark("text-secondary")
                Text("第三 Tertiary").foregroundStyle(.tertiary).mark("text-tertiary")
                Text("第四 Quaternary").foregroundStyle(.quaternary).mark("text-quaternary")
                HStack(spacing: 20) {
                    Text("占位").foregroundStyle(.placeholder).mark("text-placeholder")
                    Text("链接").foregroundStyle(.link).mark("text-link")
                    Text("强调").foregroundStyle(.tint).mark("text-tint")
                }
            }
            Block("继承颜色的层级") {
                HStack(spacing: 16) {
                    Text("主要").foregroundStyle(.primary)
                    Text("次要").foregroundStyle(.secondary)
                    Text("第三").foregroundStyle(.tertiary)
                    Text("第四").foregroundStyle(.quaternary)
                }
                .font(.headline)
                .foregroundStyle(.indigo)
                .mark("levels-of-indigo")
            }
            fills
            backgrounds
        }
    }

    private var fills: some View {
        Block("填充") {
            HStack(spacing: 10) {
                tile("主要", AnyShapeStyle(.fill), "fill-primary")
                tile("次要", AnyShapeStyle(.fill.secondary), "fill-secondary")
                tile("第三", AnyShapeStyle(.fill.tertiary), "fill-tertiary")
                tile("第四", AnyShapeStyle(.fill.quaternary), "fill-quaternary")
            }
            Rectangle()
                .fill(.separator)
                .frame(height: 1)
                .mark("separator")
        }
    }

    private var backgrounds: some View {
        Block("背景") {
            HStack(spacing: 10) {
                tile("主要", AnyShapeStyle(.background), "background-primary")
                tile("次要", AnyShapeStyle(.background.secondary), "background-secondary")
                tile("第三", AnyShapeStyle(.background.tertiary), "background-tertiary")
            }
        }
    }

    private func tile(_ title: String, _ style: AnyShapeStyle, _ name: String) -> some View {
        Text(title)
            .font(.footnote)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(style, in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.separator)
            }
            .mark(name)
    }
}

// MARK: - Materials and glass

private struct MaterialsPage: View {
    private let materials: [Named<Material>] = [
        Named("ultra-thin", "超薄 Ultra Thin", .ultraThin),
        Named("thin", "薄 Thin", .thin),
        Named("regular", "常规 Regular", .regular),
        Named("thick", "厚 Thick", .thick),
        Named("ultra-thick", "超厚 Ultra Thick", .ultraThick),
        Named("bar", "工具栏 Bar", .bar),
    ]

    var body: some View {
        VStack(spacing: 14) {
            ForEach(materials) { material in
                HStack(spacing: 14) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.title2)
                        .mark("icon-\(material.id)")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(material.title)
                            .font(.headline)
                            .mark("title-\(material.id)")
                        Text("次要文字会透出背景的颜色")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .mark("detail-\(material.id)")
                    }
                    Spacer()
                    Text("26°")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                }
                .padding(16)
                .background(material.value, in: .rect(cornerRadius: 20))
                .mark("card-\(material.id)")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { ColorfulBackground() }
    }
}

private struct GlassPage: View {
    var body: some View {
        VStack(spacing: 22) {
            Text("默认的玻璃")
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .glassEffect()
                .mark("default")
            capsules
            circles
            card(.regular, "常规玻璃", "regular-card")
            card(.clear, "透明玻璃", "clear-card")
            card(.regular.tint(.blue), "着色玻璃", "tinted-card")
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { ColorfulBackground() }
    }

    private var capsules: some View {
        HStack(spacing: 16) {
            capsule("常规", .regular, "capsule-regular")
            capsule("透明", .clear, "capsule-clear")
            capsule("着色", .regular.tint(.orange), "capsule-tinted")
            capsule("互动", .regular.interactive(), "capsule-interactive")
        }
    }

    private func capsule(_ title: String, _ glass: Glass, _ name: String) -> some View {
        Text(title)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 16)
            .frame(height: 44)
            .glassEffect(glass, in: .capsule)
            .mark(name)
    }

    private var circles: some View {
        HStack(spacing: 24) {
            circle("play.fill", .regular, "circle-regular")
            circle("pause.fill", .clear, "circle-clear")
            circle("heart.fill", .regular.tint(.pink), "circle-tinted")
            circle("plus", .regular.tint(.green).interactive(), "circle-interactive")
        }
    }

    private func circle(_ image: String, _ glass: Glass, _ name: String) -> some View {
        Image(systemName: image)
            .font(.title2)
            .frame(width: 60, height: 60)
            .glassEffect(glass, in: .circle)
            .mark(name)
    }

    private func card(_ glass: Glass, _ title: String, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
                .mark("\(name)-title")
            Text("玻璃会折射它后面的颜色，并让文字保持清晰可读。")
                .font(.subheadline)
                .mark("\(name)-detail")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(glass, in: .rect(cornerRadius: 24))
        .mark(name)
    }
}

private struct GlassContainerPage: View {
    @Namespace private var space

    var body: some View {
        VStack(spacing: 36) {
            apart
            melting
            united
            Spacer()
            player
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { ColorfulBackground() }
    }

    private func tool(_ image: String, _ name: String) -> some View {
        Image(systemName: image)
            .font(.title3)
            .frame(width: 56, height: 56)
            .mark(name)
    }

    private var apart: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 24) {
                tool("pencil", "apart-0").glassEffect(.regular, in: .circle)
                tool("eraser", "apart-1").glassEffect(.regular, in: .circle)
                tool("scissors", "apart-2").glassEffect(.regular, in: .circle)
            }
        }
        .mark("apart")
    }

    /// The gap is smaller than the container's spacing, so the shapes flow together.
    private var melting: some View {
        GlassEffectContainer(spacing: 40) {
            HStack(spacing: 8) {
                tool("sun.max", "melting-0").glassEffect(.regular, in: .circle)
                tool("cloud", "melting-1").glassEffect(.regular, in: .circle)
                tool("moon", "melting-2").glassEffect(.regular, in: .circle)
            }
        }
        .mark("melting")
    }

    private var united: some View {
        GlassEffectContainer(spacing: 16) {
            HStack(spacing: 16) {
                tool("bold", "united-0").glassEffect().glassEffectUnion(id: "format", namespace: space)
                tool("italic", "united-1").glassEffect().glassEffectUnion(id: "format", namespace: space)
                tool("link", "united-2").glassEffect().glassEffectUnion(id: "insert", namespace: space)
                tool("photo", "united-3").glassEffect().glassEffectUnion(id: "insert", namespace: space)
            }
        }
        .mark("united")
    }

    private var player: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [.cyan, .indigo], startPoint: .top, endPoint: .bottom))
                        .frame(width: 40, height: 40)
                        .mark("player-cover")
                    VStack(alignment: .leading, spacing: 1) {
                        Text("夜航西飞")
                            .font(.subheadline.weight(.semibold))
                            .mark("player-title")
                        Text("第 3 章 · 剩余 12:40")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .mark("player-detail")
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "pause.fill")
                        .font(.title3)
                        .mark("player-pause")
                }
                .padding(.horizontal, 16)
                .frame(height: 60)
                .glassEffect(.regular, in: .capsule)
                .mark("player-bar")
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .frame(width: 60, height: 60)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .mark("player-list")
            }
        }
    }
}

// MARK: - Drawing

/// A tile of a gallery with its title below.
private struct Tile<Content: View>: View {
    let name: String
    let title: String
    let height: CGFloat
    let content: Content

    init(_ name: String, _ title: String, height: CGFloat = 80, @ViewBuilder content: () -> Content) {
        self.name = name
        self.title = title
        self.height = height
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 8) {
            content
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .mark(name)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .mark("\(name)-title")
        }
    }
}

private struct Gallery<Content: View>: View {
    let columns: Int
    let content: Content

    init(columns: Int = 3, @ViewBuilder content: () -> Content) {
        self.columns = columns
        self.content = content()
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: columns), spacing: 18) {
            content
        }
    }
}

private struct Star: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        var path = Path()
        for index in 0..<10 {
            let radius = index.isMultiple(of: 2) ? outer : outer * 0.45
            let angle = Double(index) * Double.pi / 5 - Double.pi / 2
            let point = CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y + radius * CGFloat(sin(angle)))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

private struct Wave: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.midY),
            control1: CGPoint(x: rect.minX + rect.width * 0.35, y: rect.minY - rect.height * 0.4),
            control2: CGPoint(x: rect.minX + rect.width * 0.65, y: rect.maxY + rect.height * 0.4)
        )
        return path
    }
}

private struct ShapesPage: View {
    var body: some View {
        Page("形状") {
            Gallery {
                filled
                stroked
                special
            }
        }
    }

    @ViewBuilder private var filled: some View {
        Tile("rounded", "圆角矩形") { RoundedRectangle(cornerRadius: 20).fill(.blue) }
        Tile("circle", "圆形") { Circle().fill(.orange) }
        Tile("capsule", "胶囊") { Capsule().fill(.green).padding(.vertical, 16) }
        Tile("ellipse", "椭圆") { Ellipse().fill(.purple) }
        Tile("uneven", "不等圆角") {
            UnevenRoundedRectangle(topLeadingRadius: 32, bottomLeadingRadius: 8, bottomTrailingRadius: 32, topTrailingRadius: 8)
                .fill(.teal)
        }
        Tile("star", "星形") { Star().fill(.yellow) }
    }

    @ViewBuilder private var stroked: some View {
        Tile("stroke-border", "内描边 8") { Circle().strokeBorder(.pink, lineWidth: 8) }
        Tile("stroke", "描边 2") { RoundedRectangle(cornerRadius: 20).stroke(.blue, lineWidth: 2) }
        Tile("dashes", "虚线") {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(.gray, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
        }
        Tile("dots", "圆点") {
            Capsule()
                .strokeBorder(.indigo, style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [0, 10]))
                .padding(.vertical, 12)
        }
        Tile("fill-and-stroke", "填充加描边") {
            RoundedRectangle(cornerRadius: 20)
                .fill(.mint.opacity(0.3))
                .stroke(.mint, lineWidth: 3)
        }
        Tile("star-stroke", "圆角连接") {
            Star().stroke(.red, style: StrokeStyle(lineWidth: 5, lineJoin: .round))
        }
    }

    @ViewBuilder private var special: some View {
        Tile("trim", "修剪 70%") {
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(.green, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(5)
        }
        Tile("half", "半圆") {
            Circle()
                .trim(from: 0.5, to: 1)
                .fill(.orange)
        }
        Tile("wave", "曲线") {
            Wave().stroke(.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
    }
}

private struct GradientsPage: View {
    private let rainbow: [Color] = [.red, .orange, .yellow, .green, .blue, .purple, .red]

    var body: some View {
        Page("渐变") {
            hero
            Gallery {
                first
                second
            }
            Text("渐变文字 Gradient 2026")
                .font(.title.bold())
                .foregroundStyle(.linearGradient(colors: [.blue, .purple, .pink], startPoint: .leading, endPoint: .trailing))
                .mark("gradient-text")
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer()
            Text("日落大道")
                .font(.title2.bold())
                .mark("hero-title")
            Text("24 首歌曲 · 1 小时 32 分钟")
                .font(.subheadline)
                .opacity(0.85)
                .mark("hero-detail")
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 170)
        .background {
            LinearGradient(colors: [.orange, .pink, .indigo], startPoint: .topTrailing, endPoint: .bottomLeading)
        }
        .clipShape(.rect(cornerRadius: 24))
        .mark("hero")
    }

    @ViewBuilder private var first: some View {
        Tile("linear", "线性") {
            LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom)
                .clipShape(.rect(cornerRadius: 16))
        }
        Tile("stops", "色标") {
            LinearGradient(
                stops: [Gradient.Stop(color: .green, location: 0), Gradient.Stop(color: .green, location: 0.5), Gradient.Stop(color: .yellow, location: 0.5), Gradient.Stop(color: .red, location: 1)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .clipShape(.rect(cornerRadius: 16))
        }
        Tile("radial", "径向") {
            RadialGradient(colors: [.yellow, .orange, .red], center: .center, startRadius: 0, endRadius: 56)
                .clipShape(.rect(cornerRadius: 16))
        }
    }

    @ViewBuilder private var second: some View {
        Tile("angular", "角度") {
            Circle().fill(AngularGradient(colors: rainbow, center: .center, angle: .zero))
        }
        Tile("elliptical", "椭圆") {
            EllipticalGradient(colors: [.white, .purple])
                .clipShape(.rect(cornerRadius: 16))
        }
        Tile("standard", "系统") {
            RoundedRectangle(cornerRadius: 16).fill(.blue.gradient)
        }
        Tile("mesh", "网格") {
            MeshGradient(width: 2, height: 2, points: [[0, 0], [1, 0], [0, 1], [1, 1]], colors: [.pink, .yellow, .indigo, .mint])
                .clipShape(.rect(cornerRadius: 16))
        }
        Tile("fade", "淡出") {
            LinearGradient(colors: [.blue, .blue.opacity(0)], startPoint: .top, endPoint: .bottom)
                .clipShape(.rect(cornerRadius: 16))
        }
        Tile("ring", "圆环") {
            Circle().strokeBorder(AngularGradient(colors: rainbow, center: .center, angle: .zero), lineWidth: 12)
        }
    }
}

/// A small picture for effects to work on.
private struct Landscape: View {
    var body: some View {
        // The hills are wider than a tile, so they must not take part in its layout.
        LinearGradient(colors: [.cyan, .yellow], startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .bottom) { scenery }
            .clipped()
    }

    private var scenery: some View {
        ZStack(alignment: .bottom) {
            Circle()
                .fill(.orange)
                .frame(width: 34, height: 34)
                .offset(x: 16, y: -28)
            Ellipse()
                .fill(.green)
                .frame(width: 150, height: 60)
                .offset(x: -24, y: 30)
        }
    }
}

private struct EffectsPage: View {
    var body: some View {
        Page("阴影与效果") {
            Gallery {
                shadows
                filters
                blends
                clips
            }
        }
    }

    @ViewBuilder private var shadows: some View {
        Tile("shadow", "阴影", height: 72) {
            RoundedRectangle(cornerRadius: 16).fill(.white).shadow(radius: 6)
        }
        Tile("shadow-offset", "彩色阴影", height: 72) {
            RoundedRectangle(cornerRadius: 16).fill(.blue).shadow(color: .blue.opacity(0.5), radius: 8, x: 0, y: 6)
        }
        Tile("shadow-inner", "内阴影", height: 72) {
            RoundedRectangle(cornerRadius: 16).fill(.orange.shadow(.inner(radius: 6, y: 3)))
        }
    }

    @ViewBuilder private var filters: some View {
        Tile("blur", "模糊", height: 72) { Landscape().blur(radius: 5) }
        Tile("blur-opaque", "不透明模糊", height: 72) { Landscape().blur(radius: 5, opaque: true).clipShape(.rect(cornerRadius: 16)) }
        Tile("opacity", "不透明度", height: 72) { Landscape().opacity(0.4) }
        Tile("grayscale", "灰度", height: 72) { Landscape().grayscale(1) }
        Tile("saturation", "饱和度", height: 72) { Landscape().saturation(2) }
        Tile("hue", "色相", height: 72) { Landscape().hueRotation(.degrees(90)) }
    }

    @ViewBuilder private var blends: some View {
        Tile("multiply", "正片叠底", height: 72) { circles(.multiply) }
        Tile("screen", "滤色", height: 72) { circles(.screen) }
        Tile("overlay", "叠加", height: 72) { circles(.overlay) }
    }

    private func circles(_ mode: BlendMode) -> some View {
        ZStack {
            Rectangle().fill(.gray)
            Circle().fill(.red).frame(width: 48, height: 48).offset(x: -14)
            Circle().fill(.blue).frame(width: 48, height: 48).offset(x: 14).blendMode(mode)
        }
        .compositingGroup()
        .clipShape(.rect(cornerRadius: 16))
    }

    @ViewBuilder private var clips: some View {
        Tile("clip-circle", "圆形裁剪", height: 72) { Landscape().aspectRatio(1, contentMode: .fit).clipShape(.circle) }
        Tile("mask-symbol", "符号蒙版", height: 72) {
            Landscape().mask {
                Image(systemName: "heart.fill").font(.system(size: 64))
            }
        }
        Tile("mask-fade", "渐隐蒙版", height: 72) {
            Landscape().mask {
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
            }
        }
    }
}

// MARK: - Groups

private struct GroupBoxesPage: View {
    @State private var agreed = true

    var body: some View {
        Page("分组") {
            GroupBox("用户协议") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("请在继续之前阅读以下内容。使用本服务即表示你同意我们按照说明处理订单与配送信息。")
                        .font(.subheadline)
                        .mark("agreement-text")
                    Toggle("我已阅读并同意", isOn: $agreed)
                        .mark("agreement-toggle")
                }
            }
            .mark("agreement-box")
            heartRate
            controls
            dividers
        }
    }

    private var heartRate: some View {
        GroupBox {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("72")
                    .font(.system(.title, design: .rounded).bold())
                    .mark("heart-value")
                Text("次/分")
                    .foregroundStyle(.secondary)
                    .mark("heart-unit")
                Spacer()
                Text("9:41")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .mark("heart-time")
            }
        } label: {
            Label("心率", systemImage: "heart.fill")
                .foregroundStyle(.red)
                .mark("heart-label")
        }
        .mark("heart-box")
    }

    private var controls: some View {
        Block("控件组") {
            ControlGroup {
                Button("剪切", systemImage: "scissors") {}
                Button("拷贝", systemImage: "doc.on.doc") {}
                Button("粘贴", systemImage: "doc.on.clipboard") {}
            }
            .mark("control-group")
            ControlGroup {
                Button("撤销", systemImage: "arrow.uturn.backward") {}
                Button("重做", systemImage: "arrow.uturn.forward") {}
            }
            .controlGroupStyle(.navigation)
            .mark("control-group-navigation")
        }
    }

    private var dividers: some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                figure("128", "帖子", "posts")
                Divider().mark("divider-vertical-0")
                figure("3.6 万", "关注者", "followers")
                Divider().mark("divider-vertical-1")
                figure("256", "正在关注", "following")
            }
            .frame(height: 48)
            .mark("figures")
            Divider()
                .mark("divider-horizontal")
            HStack {
                Rectangle().fill(.separator).frame(height: 1)
                Text("或")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .mark("or-text")
                Rectangle().fill(.separator).frame(height: 1)
            }
            .mark("or-row")
        }
    }

    private func figure(_ value: String, _ title: String, _ name: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .mark("figure-\(name)")
    }
}
