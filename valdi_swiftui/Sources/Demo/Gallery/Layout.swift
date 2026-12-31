import SwiftUI

/// Everything that arranges views, one page for each kind.
struct LayoutGallery: View {
    private enum Page: String, CaseIterable {
        case layouts = "自定义布局", grid = "网格", fitting = "合适的那个"
        case pinned = "一万行和固定标题", across = "横向", bars = "安全区里的栏"
        case anchors = "锚点", places = "位置", environment = "方向和字号", parts = "拆开内容"
    }
    @State private var shown: Page?
    private func section(_ title: String, _ pages: [Page]) -> some View {
        Section(title) { ForEach(pages, id: \.self) { page in Button(page.rawValue) { shown = page } } }
    }
    var body: some View {
        NavigationStack {
            List {
                section("布局", [.layouts, .grid, .fitting])
                section("滚动", [.pinned, .across, .bars])
                section("几何", [.anchors, .places])
                section("环境", [.environment, .parts])
            }
            .navigationTitle("布局")
            .navigationDestination(item: $shown) { page in
                switch page {
                case .layouts: LayoutsPage()
                case .grid: GridPage()
                case .fitting: FittingPage()
                case .pinned: PinnedPage()
                case .across: AcrossPage()
                case .bars: BarsPage()
                case .anchors: AnchorsPage()
                case .places: PlacesPage()
                case .environment: EnvironmentPage()
                case .parts: PartsPage()
                }
            }
        }
    }
}

private struct Tile: View {
    let number: Int
    var side: CGFloat = 44
    static let colors: [Color] = [.red, .orange, .yellow, .green, .teal, .blue, .indigo, .purple]
    var body: some View {
        Text("\(number)").font(.headline).foregroundStyle(.white)
            .frame(minWidth: side, minHeight: side)
            .background(Self.colors[number % Self.colors.count], in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Views in a line that breaks where it is full.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, places: [CGPoint]) {
        var places: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { (x, y, line) = (0, y + line + spacing, 0) }
            places.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + line), places)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { arrange(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for (subview, place) in zip(subviews, arrange(bounds.width, subviews).places) {
            subview.place(at: CGPoint(x: bounds.minX + place.x, y: bounds.minY + place.y), proposal: .unspecified)
        }
    }
}

/// Views around a middle.
private struct CircleLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let side = min(proposal.width ?? 220, proposal.height ?? 220, 220)
        return CGSize(width: side, height: side)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for (index, subview) in subviews.enumerated() {
            let angle = Double(index) / Double(subviews.count) * 2 * .pi - .pi / 2, radius = bounds.width / 2 - 26
            subview.place(at: CGPoint(x: bounds.midX + radius * cos(angle), y: bounds.midY + radius * sin(angle)), anchor: .center, proposal: .unspecified)
        }
    }
}

private struct LayoutsPage: View {
    @State private var kind = 0
    private var layout: AnyLayout {
        switch kind {
        case 0: AnyLayout(FlowLayout())
        case 1: AnyLayout(CircleLayout())
        case 2: AnyLayout(HStackLayout(spacing: 4))
        default: AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        }
    }
    var body: some View {
        VStack(spacing: 24) {
            Picker("布局", selection: $kind.animation()) { Text("换行").tag(0); Text("圆").tag(1); Text("横").tag(2); Text("竖").tag(3) }.pickerStyle(.segmented)
            layout { ForEach(1..<8) { Tile(number: $0) } }
            Spacer()
        }
        .padding()
        .navigationTitle("自定义布局")
    }
}

private struct GridPage: View {
    var body: some View {
        ScrollView {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow { Text("材料"); Text("克").gridColumnAlignment(.trailing); Text("余量") }.font(.headline)
                Divider().gridCellUnsizedAxes(.horizontal)
                row("PLA", 128, 0.8)
                row("PETG", 1024, 0.35)
                row("TPU", 9, 0.1)
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow { Text("合计"); Text("1161"); Text("三种").foregroundStyle(.secondary) }
                GridRow { Text("跨两列").padding(8).frame(maxWidth: .infinity).background(.quaternary, in: Capsule()).gridCellColumns(2); Tile(number: 5).gridCellAnchor(.trailing) }
            }
            .padding()
        }
        .navigationTitle("网格")
    }
    private func row(_ name: String, _ weight: Int, _ rest: Double) -> some View {
        GridRow { Text(name); Text("\(weight)").monospacedDigit(); ProgressView(value: rest) }
    }
}

private struct FittingPage: View {
    @State private var width = 300.0
    var body: some View {
        VStack(spacing: 24) {
            ViewThatFits(in: .horizontal) {
                HStack { Tile(number: 1); Text("宽的时候图标和一整句说明在一行"); Tile(number: 2) }
                HStack { Tile(number: 1); Text("窄一些") }
                Tile(number: 1)
            }
            .lineLimit(1)
            .frame(width: width).padding(.vertical).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            Slider(value: $width, in: 40...340)
            Spacer()
        }
        .padding()
        .navigationTitle("合适的那个")
    }
}

private struct PinnedRow: View {
    let number: Int
    var body: some View { Text("第 \(number) 行").padding(.horizontal).frame(height: 44) }
}

private struct PinnedPage: View {
    private struct Group: Identifiable { let number: Int; var id: String { "组 \(number)" } }
    private let sections = (0..<100).map { Group(number: $0) }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(sections) { section in
                        Section {
                            ForEach(0..<100) { row in PinnedRow(number: section.number * 100 + row + 1) }
                        } header: {
                            Text("第 \(section.number + 1) 组").font(.headline).padding(.horizontal).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                                .background(.regularMaterial)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { Button("到第 50 组") { withAnimation { proxy.scrollTo("组 49", anchor: .top) } }.buttonStyle(.borderedProminent).padding(.bottom, 8) }
        }
        .navigationTitle("一万行")
    }
}

private struct AcrossPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("每屏两张半").font(.headline).padding(.horizontal)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(1..<40) { number in 
                            RoundedRectangle(cornerRadius: 16).fill(Tile.colors[number % Tile.colors.count]).containerRelativeFrame(.horizontal, count: 5, span: 2, spacing: 12)
                        }
                    }
                }
                .contentMargins(.horizontal, 16, for: .scrollContent).frame(height: 100)
                Text("三行").font(.headline).padding(.horizontal)
                ScrollView(.horizontal) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(44), spacing: 8), count: 3), spacing: 8) { ForEach(1..<500) { Tile(number: $0) } }
                }
                .safeAreaPadding(.horizontal, 16).frame(height: 152)
            }
        }
        .navigationTitle("横向")
    }
}

private struct BarsPage: View {
    var body: some View {
        ScrollView { LazyVStack(spacing: 8) { ForEach(0..<200) { Tile(number: $0, side: 60).frame(maxWidth: .infinity) } } }
            .safeAreaBar(edge: .top) { Text("内容在栏后面模糊").font(.subheadline).padding(8) }
            .safeAreaBar(edge: .bottom) { HStack { Button("取消") {}; Spacer(); Button("完成") {}.buttonStyle(.borderedProminent) }.padding(.horizontal) }
            .navigationTitle("安全区里的栏")
    }
}

private struct TabBounds: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

private struct AnchorsPage: View {
    @State private var chosen = 0
    private let names = ["全部", "正在打印", "完成"]
    var body: some View {
        VStack {
            HStack(spacing: 20) {
                ForEach(names.indices, id: \.self) { index in
                    Button(names[index]) { withAnimation { chosen = index } }.anchorPreference(key: TabBounds.self, value: .bounds) { [index: $0] }
                }
            }
            .padding(.vertical, 8)
            .overlayPreferenceValue(TabBounds.self, alignment: .topLeading) { bounds in
                GeometryReader { proxy in
                    if let anchor = bounds[chosen] {
                        let place = proxy[anchor]
                        Capsule().fill(.tint).frame(width: place.width, height: 3).offset(x: place.minX, y: place.maxY + 4)
                    }
                }
            }
            Spacer()
        }
        .padding()
        .navigationTitle("锚点")
    }
}

private struct PlacesPage: View {
    @State private var top: CGFloat = 0
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                GeometryReader { proxy in
                    let pulled: CGFloat = max(0, proxy.frame(in: .scrollView).minY)
                    Tile(number: 3).frame(maxWidth: .infinity).scaleEffect(1 + pulled / 300)
                }.frame(height: 60)
                ForEach(0..<30) { Tile(number: $0).frame(maxWidth: .infinity) }
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("page")).minY.rounded() } action: { top = $0 }
        }
        .coordinateSpace(.named("page"))
        .safeAreaInset(edge: .bottom) { Text("内容的顶端在 \(Int(top))").monospacedDigit().padding(8).glassEffect().padding(.bottom, 8) }
        .navigationTitle("位置")
    }
}

private struct EnvironmentPage: View {
    @State private var isRightToLeft = false
    @State private var size = 3.0
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    var body: some View {
        Form {
            Section {
                Toggle("从右到左", isOn: $isRightToLeft)
                Slider(value: $size, in: 0...11, step: 1) { Text("字号") }
            }
            Section("样子") {
                Sample()
                    .environment(\.layoutDirection, isRightToLeft ? .rightToLeft : .leftToRight)
                    .dynamicTypeSize(DynamicTypeSize.allCases[Int(size)])
            }
            Section("大小类别") {
                LabeledContent("宽", value: width == .compact ? "紧凑" : "常规")
                LabeledContent("高", value: height == .compact ? "紧凑" : "常规")
            }
        }
        .navigationTitle("方向和字号")
    }
    private struct Sample: View {
        @ScaledMetric(relativeTo: .headline) private var side = 28
        var body: some View {
            HStack {
                Image(systemName: "chevron.right").flipsForRightToLeftLayoutDirection(true)
                Color.blue.frame(width: side, height: side).clipShape(Circle())
                VStack(alignment: .leading) { Text("标题").font(.headline); Text("说明").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Text("结尾")
            }
        }
    }
}

private struct IsPinned: ContainerValueKey { static let defaultValue = false }
extension ContainerValues { fileprivate var isPinned: Bool { get { self[IsPinned.self] } set { self[IsPinned.self] = newValue } } }

/// A container of one's own, which has a card for each view that it is given.
private struct CardColumn<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(sections: content) { section in
                    section.header.font(.headline)
                    ForEach(section.content) { view in
                        view.padding().frame(maxWidth: .infinity, alignment: .leading)
                            .background(view.containerValues.isPinned ? Color.yellow.opacity(0.3) : Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .scenePadding()
        }
    }
}

private struct PartsPage: View {
    var body: some View {
        CardColumn {
            Section("今天") { Text("置顶的一张").containerValue(\.isPinned, true); ForEach(1..<4) { Text("第 \($0) 张") } }
            Section("昨天") { Label("图标也行", systemImage: "star"); Text("最后一张") }
        }
        .navigationTitle("拆开内容")
    }
}
