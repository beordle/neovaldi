import Foundation
import Testing
@testable import CoreGraphics
import AVKit
import PhotosUI
import QuickLook
@testable import SwiftUI

/// Whatever the state went through, the screen is the one that a new session makes of the same state.
/// Any change, whichever it is, that the runtime fails to bring to the engine shows here.
@MainActor struct RebuildTests {
    @Observable final class Model {
        struct Row: Identifiable, Equatable { let id: Int; var name: String; var isOn = false; var level = 0.5 }
        var rows: [Row] = [Row(id: 1, name: "one"), Row(id: 2, name: "two")]
        var title = "title"; var choice = 0; var spacing: CGFloat = 8
        var isWide = false; var isForm = false; var isEnabled = true; var showsSheet = false; var showsAlert = false; var isOpen = false
        var last = 2
        var tab = 0; var search = ""; var page: Int?; var isPlain = false; var showsCover = false; var hidesBar = false
        var isMirrored = false; var isLarge = false
        var look = 0
        var looked: URL?
        let player = AVPlayer()
        let named = Named()
        /// None of them is there.
        static let files = (0..<3).map { URL(fileURLWithPath: "/nothing/\($0).txt") }
    }
    final class Named: ObservableObject { @Published var name = "" }
    /// What the rest of the window says, and an object that both are given.
    struct Said: View {
        @FocusedValue(\.title) var title
        @EnvironmentObject var named: Named
        var body: some View { Text(verbatim: "\(title ?? "none") \(named.name)").labelStyle(.titleAndIcon) }
    }
    struct RowView: View {
        @Binding var row: Model.Row
        /// One as wide as the name is long, which takes its size or the room.
        private static func picture(as name: String) -> Image {
            let picture = Image(decorative: CGImage(width: name.count, height: 5, []), scale: 1)
            return name.count % 2 == 0 ? picture : picture.resizable()
        }
        var body: some View {
            HStack {
                if row.isOn { (row.level < 0.3 ? Self.picture(as: row.name) : Image(systemName: "star")).contentTransition(row.level < 0.5 ? .symbolEffect(.replace.byLayer) : row.level < 0.8 ? .opacity : .identity).symbolVariant(row.level > 0.5 ? .fill : .none).foregroundStyle(.tint).saturation(row.level < 0.7 ? 1 : row.level).mask { if row.name.count % 3 == 0 { Circle() } else { Color.black } } }
                Text(verbatim: row.name).strikethrough(row.isOn).fontDesign(row.level > 0.5 ? .monospaced : nil)
                    .draggable(row.name).dropDestination(for: String.self) { _, _ in }.focusedSceneValue(\.title, row.name)
                (Text("**\(row.name)** [link](a:\(row.id))") + Text(verbatim: "!").foregroundColor(row.isOn ? .red : nil).accessibilityLabel(row.isOn ? "on" : "off")).lineLimit(row.level > 0.5 ? 1 : nil)
                    .accessibilityHint(Text(verbatim: row.name), isEnabled: row.isOn).accessibilityAddTraits(row.level > 0.5 ? .isHeader : []).accessibilityHidden(row.level < 0.2)
                Spacer()
                Toggle("", isOn: $row.isOn).frame(width: 60).accessibilityIdentifier("on \(row.id)").accessibilityValue(row.name)
                if row.level > 0.5 { ProgressView(value: row.level).frame(width: 40) }
            }.padding(row.isOn ? 4 : 2).accessibilityElement(children: .contain).accessibilityIdentifier("row \(row.id)")
        }
    }
    /// The text of a control's label, made in a body.
    struct OwnLabel: View { let model: Model; var body: some View { Text(verbatim: "own \(model.choice)"); if model.isOpen { Text(verbatim: model.title) } } }
    /// What a screen reader, a voice and the keys get at.
    struct Assisted: View {
        @Bindable var model: Model
        @AccessibilityFocusState private var isRead: Bool
        @FocusState private var hearsKeys: Bool
        private var level: AccessibilityHeadingLevel { model.look == 0 ? .h2 : .unspecified }
        var body: some View {
            Text(verbatim: "acts").accessibilityActions { ForEach(model.rows) { Button($0.name) {} } }.accessibilityHeading(level).accessibilityCustomContent("rows", "\(model.rows.count)", importance: model.isWide ? .high : .default)
                .accessibilityInputLabels(model.isOpen ? ["act", model.title] : []).accessibilityFocused($isRead)
            HStack { Text(verbatim: "\(model.choice)"); if model.isWide { Text(verbatim: "wide") } }.accessibilityElement(children: model.isOpen ? .combine : .ignore).accessibilityLabel("steps").accessibilityAdjustableAction { _ in }
            Color.red.frame(width: 8, height: 8).accessibilityChartDescriptor(AssistedUseTests.Described(counts: model.rows.map(\.level), asked: .init()))
            Text(verbatim: "seen").accessibilityRepresentation { Toggle(model.title, isOn: $model.isOpen); if model.isWide { Button("wide") {}.disabled(model.look == 1) } }
            Text(verbatim: "keys").focusable(model.look != 1).focused($hearsKeys).onKeyPress(.space) { .handled }.onContinuousHover { _ in }.accessibilityRespondsToUserInteraction(model.isOpen).accessibilityActivationPoint(model.isWide ? .top : .center)
            Button("save") {}.keyboardShortcut(model.isOpen ? KeyboardShortcut("s") : nil).help(model.title).focused($hearsKeys)
            HStack { Text(verbatim: model.title); Button("more") {}; if model.isWide { Button("less") {} } }.accessibilityAction {}.focusable(model.isOpen)
            Section { AssistedPlaces(model: model) }
        }
    }
    /// What takes a reader from one place to another, and says how it is read and moved.
    struct AssistedPlaces: View {
        @Bindable var model: Model
        @Namespace private var space
        private var code: Text { Text(verbatim: "\(model.choice)").speechSpellsOutCharacters(model.isOpen).speechAdjustedPitch(model.isWide ? 0.5 : 0) }
        var body: some View {
            VStack {
                ForEach(model.rows) { row in Text(verbatim: row.name).accessibilityRotorEntry(id: row.id, in: space).accessibilityLinkedGroup(id: model.look, in: space) }
            }.accessibilityRotor("rows") {
                ForEach(model.rows) { row in if row.level > 0.3 || model.isOpen { AccessibilityRotorEntry(row.name, row.id, in: space) } }
                if model.isWide { AccessibilityRotorEntry(model.title, id: 0) }
            }.accessibilityRotor(.headings, entries: model.isOpen ? model.rows : [], entryLabel: \.name)
            Text(verbatim: "label").accessibilityLabeledPair(role: .label, id: "a", in: space).accessibilityRotor("words", textRanges: ["label".range(of: model.isWide ? "la" : "bel")!])
            Text("code \(code)").speechAlwaysIncludesPunctuation(model.look == 1).accessibilityLabeledPair(role: .content, id: model.isOpen ? "a" : "b", in: space).accessibilityTextContentType(model.look == 0 ? .plain : .sourceCode)
            Color.red.frame(width: 9, height: 9).accessibilityLabel("map").accessibilityZoomAction { _ in }.accessibilityScrollAction { _ in }.accessibilityScrollStatus("\(model.choice)", isEnabled: model.isOpen)
                .accessibilityDirectTouch(model.isWide).contentShape(model.look == 0 ? .accessibility : .dragPreview, Circle()).accessibilityIgnoresInvertColors(model.isOpen)
            Button("save") {}.accessibilityLabel { label in if model.isOpen { Text(verbatim: model.title) }; label }.accessibilityShowsLargeContentViewer().dynamicTypeSize(model.isWide ? .accessibility1 : .large)
            Text(verbatim: "card").draggable("card").accessibilityDragPoint(.top, description: "\(model.title)", isEnabled: model.isOpen)
            Text(verbatim: "pile").dropDestination(for: String.self) { _, _ in true }.accessibilityActions(category: model.isWide ? .edit : .default) { Button("cut") {} }
        }
    }
    /// Every control, in looks that change.
    struct Controls: View {
        @Bindable var model: Model
        private struct Boxed: GroupBoxStyle { func makeBody(configuration: Configuration) -> some View { VStack { configuration.label; GroupBox(configuration) } } }
        @ViewBuilder private var picker: some View {
            let picker = Picker("choice", selection: $model.choice) { ForEach(0..<3) { Text(verbatim: "choice \($0)") }; if model.isOpen { Text(verbatim: "other").tag(3) } }
            switch model.look { case 0: picker.pickerStyle(.inline); case 1: picker.pickerStyle(.wheel); case 2: picker.pickerStyle(.navigationLink); default: picker.pickerStyle(.menu) }
        }
        @ViewBuilder private var gauge: some View {
            let gauge = Gauge(value: Double(model.choice), in: 0...3) { Text(verbatim: "of 3") } currentValueLabel: { Text(verbatim: "\(model.choice)") }.tint(Gradient(colors: [.green, .red]))
            switch model.look { case 0: gauge.gaugeStyle(.accessoryCircular); case 1: gauge.gaugeStyle(.accessoryCircularCapacity); case 2: gauge.gaugeStyle(.accessoryLinear); default: gauge }
        }
        var body: some View {
            picker
            gauge
            Section { Assisted(model: model) }.accentColor(model.isWide ? .red : nil)
            Section(model.title) {
                DatePicker("due", selection: .constant(Date(timeIntervalSince1970: Double(model.choice) * 100_000))).environment(\.timeZone, TimeZone(identifier: "UTC")!)
                Stepper("of \(model.choice)", value: $model.choice, in: 0...3)
                Slider(value: .constant(Double(model.choice)), in: 0...3, step: 1) { Text(verbatim: "choice") } minimumValueLabel: { Text(verbatim: "0") } maximumValueLabel: { Text(verbatim: model.title) }
                ControlGroup { Button("a") {}; if model.isOpen { Button("b") {} }; Button("c") {} }.controlSize(model.isWide ? .large : .regular)
                GroupBox(model.title) { Text(verbatim: "in a box"); if model.isOpen { GroupBox { Text(verbatim: "in two") } } }.groupBoxStyle(Boxed())
                Slider(value: .constant(0.5)) { OwnLabel(model: model) }
                Toggle(isOn: $model.isOpen) { OwnLabel(model: model) }
                TextField("lines", text: $model.title, axis: .vertical).lineLimit(1...(model.look + 1)).textFieldStyle(.bordered)
                TextEditor(text: $model.title).frame(height: 80)
                Button("press", systemImage: "star") {}.buttonStyle(.glassProminent).buttonBorderShape(model.look == 0 ? .circle : .capsule).buttonSizing(model.isWide ? .flexible : .fitted)
                Menu(model.title) { Button("d") {} }.menuIndicator(model.isOpen ? .visible : .automatic)
            }
        }
    }
    /// A line that has a point for each number, and no data that is animated: what moves it is its path.
    struct Line: Shape {
        let levels: [Double]
        func path(in rect: CGRect) -> Path {
            Path { path in
                for (index, level) in levels.enumerated() {
                    let point = CGPoint(x: CGFloat(index) * 4, y: rect.height * level)
                    if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
        }
    }
    /// Views that come, go and move, and are at rest again.
    struct MovingView: View {
        @Bindable var model: Model
        @Namespace private var space
        @GestureState private var way = CGSize.zero
        private var level: Double { model.rows.first?.level ?? 0 }
        var body: some View {
            HStack {
                if model.isWide { Color.red.matchedGeometryEffect(id: 1, in: space).frame(width: 9, height: 9).transition(.scale(scale: 0.5, anchor: .top).combined(with: .slide)) } else {
                    RoundedRectangle(cornerRadius: model.spacing).trim(to: level).stroke(.red, lineWidth: 1 + level).matchedGeometryEffect(id: 1, in: space).frame(width: 19, height: 5)
                }
                Text(verbatim: "\(model.rows.count)\(model.choice)").contentTransition(.numericText()).rotationEffect(.degrees(level * 90), anchor: .bottomTrailing)
                    .animation(.linear(duration: 0.3).delay(0.1), value: level)
                Text(verbatim: model.title).contentTransition(.opacity).geometryGroup().phaseAnimator([1.0, 0.5], trigger: model.choice) { $0.opacity($1) }
                if model.isOpen { Text(verbatim: "open").transition(.asymmetric(insertion: .push(from: .top), removal: .offset(x: 20)).animation(.bouncy)) }
                if model.isOpen != model.isWide { Image(systemName: "plus.circle").transition(.symbolEffect(.drawOn.byLayer)); Text(verbatim: "blur").transition(.blurReplace(.upUp)) }
                Line(levels: model.rows.map(\.level)).fill(.red).frame(width: 12, height: 5).accessibilityIdentifier("line")
                Capsule().frame(width: 8, height: 4).keyframeAnimator(initialValue: 1.0, trigger: model.isOpen) { $0.scaleEffect($1) } keyframes: { _ in CubicKeyframe(2, duration: 0.2); SpringKeyframe(1, duration: 0.3) }
            }
            .overlay(alignment: .top) { if model.isOpen { Text(verbatim: "toast").transition(.move(edge: .top)) } }
            .background { Group { if model.isWide { Color.blue } }.transition(.opacity) }
            .animation(model.isPlain ? .easeIn.repeatCount(3) : nil) { $0.opacity(model.isEnabled ? 1 : 0.5) }
            .offset(way).contentShape(Rectangle().inset(by: model.isWide ? -5 : 0)).padding(model.isOpen ? 3 : 0)
            .gesture(LongPressGesture().sequenced(before: DragGesture()).updating($way) { _, _, _ in }, including: model.isForm ? .all : .subviews)
        }
    }
    /// What a window has around its content.
    struct Window: View {
        @Bindable var model: Model
        var body: some View {
            TabView(selection: $model.tab) {
                // Both are made at once: a new session has not been on the other tab before.
                Root(model: model).tabItem { Label("one", systemImage: "house") }.tag(0)
                NavigationStack {
                    List {
                        ForEach(model.rows.filter { model.search.isEmpty || $0.name.contains(model.search) }) { row in
                            Text(verbatim: row.name).lineLimit(1).minimumScaleFactor(row.isOn ? 0.5 : 1).truncationMode(.middle)
                                .swipeActions { if row.isOn { Button("delete", role: .destructive) {} } }.listRowInsets(row.level > 0.5 ? EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4) : nil)
                        }
                        ProgressView("busy", value: 0.5).progressViewStyle(.circular)
                        Toggle("on", isOn: $model.isOpen).toggleStyle(.button)
                        TextField("name", text: $model.title).textFieldStyle(.roundedBorder)
                        Controls(model: model)
                    }
                    .listStyle(.plain).searchable(text: $model.search, prompt: "find")
                    .navigationTitle(model.title).toolbar(model.hidesBar ? .hidden : .visible, for: .navigationBar)
                    .toolbar { ToolbarItem(placement: .bottomBar) { if model.isOpen { Button("low", systemImage: "tray") {}.badge(model.choice) }; if model.isWide { Button("lower", systemImage: "star") {} } }
                        ToolbarItem(placement: .principal) { if model.look == 1 { Picker("shown", selection: $model.choice) { ForEach(0..<3) { Text(verbatim: "\($0)") } }.pickerStyle(.segmented) } }
                     }
                    .navigationDestination(item: $model.page) { page in
                        ScrollView {
                            Text(verbatim: "page \(page)").padding().background(.ultraThinMaterial, in: Capsule())
                            // The bar asks these what they say of it: a row that goes, and what is in one that stays.
                            LazyVStack { ForEach(model.rows) { row in if row.isOn { HStack { Text(verbatim: row.name) }.navigationTitle(row.name) } else { VStack { Text(verbatim: row.name) } } } }
                        }
                            .background(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)).toolbar(page == 1 ? .hidden : .visible, for: .tabBar)
                    }
                }
                .tabItem { Label("two", systemImage: "gear") }.tag(1)
            }
            .fullScreenCover(isPresented: $model.showsCover) { Circle().stroke(.red, style: StrokeStyle(lineWidth: 2, dash: [CGFloat(4 + model.rows.count), 3])) }
        }
    }
    /// Pictures in every way to show them.
    struct Pictures: View {
        let model: Model
        var body: some View {
            let level = CGFloat(model.rows.last?.level ?? 0), picture = UIImage(cgImage: CGImage(width: 20 + model.rows.count, height: 9, []))
            let image = Image(uiImage: model.isPlain ? picture.withRenderingMode(.alwaysTemplate) : picture).interpolation(model.isLarge ? .none : .high).antialiased(model.isOpen)
            HStack {
                image.resizable(capInsets: model.isWide ? EdgeInsets(top: 2, leading: 4, bottom: 3, trailing: level * 4) : EdgeInsets(), resizingMode: model.isOpen ? .tile : .stretch)
                    .frame(width: 40 + level * 10, height: 20)
                image.renderingMode(model.isOpen ? .original : nil).foregroundStyle(model.isWide ? AnyShapeStyle(.red) : AnyShapeStyle(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)))
                Image(CGImage(width: 8, height: 4, []), scale: 1, orientation: model.isWide ? .right : .upMirrored, label: Text(verbatim: model.title))
                    .resizable(capInsets: model.isPlain ? EdgeInsets(top: 1, leading: 1, bottom: 1, trailing: 1) : EdgeInsets(), resizingMode: model.isLarge ? .tile : .stretch).frame(width: 12, height: 16)
                Label("own", image: "none of this name \(model.choice)")
            }
        }
    }
    /// A view of UIKit with layers that come, go, move and change what they show.
    struct Layered: UIViewRepresentable {
        let model: Model
        func makeUIView(context: Context) -> UIView { UIView() }
        func updateUIView(_ view: UIView, context: Context) {
            view.layer.contents = model.isOpen ? CGImage(width: 9, height: 6, []) : nil
            view.layer.contentsGravity = model.isWide ? .resizeAspectFill : .resizeAspect
            view.layer.masksToBounds = model.isPlain
            view.layer.sublayers?.forEach { $0.removeFromSuperlayer() }
            for (index, row) in model.rows.enumerated() {
                let layer = CALayer()
                layer.frame = CGRect(x: CGFloat(index) * 9, y: 0, width: 8, height: 8 + CGFloat(row.level) * 8)
                layer.backgroundColor = row.isOn ? UIColor.red.cgColor : nil
                (layer.opacity, layer.isHidden, layer.cornerRadius) = (Float(row.level), row.level < 0.2, model.spacing / 4)
                view.layer.addSublayer(layer)
            }
        }
    }
    /// Labels, pictures and glass of UIKit, in a stack and between constraints.
    struct Arranged: UIViewRepresentable {
        let model: Model
        func makeUIView(context: Context) -> UIVisualEffectView {
            let view = UIVisualEffectView(effect: nil), stack = UIStackView()
            stack.translatesAutoresizingMaskIntoConstraints = false
            view.contentView.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: view.contentView.topAnchor, constant: 2), stack.leadingAnchor.constraint(equalTo: view.contentView.leadingAnchor, constant: 4),
                stack.trailingAnchor.constraint(lessThanOrEqualTo: view.contentView.trailingAnchor),
            ])
            return view
        }
        func updateUIView(_ view: UIVisualEffectView, context: Context) {
            let container = UIGlassContainerEffect()
            container.spacing = model.spacing
            view.effect = model.isPlain ? nil : model.isOpen ? container : UIBlurEffect(style: model.isWide ? .systemThickMaterialDark : .regular)
            let stack = view.contentView.subviews[0] as! UIStackView
            stack.axis = model.isLarge ? .vertical : .horizontal
            stack.spacing = model.spacing
            stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for row in model.rows {
                let glass = UIGlassEffect(style: row.isOn ? .clear : .regular), pane = UIVisualEffectView(effect: glass), label = UILabel(), picture = UIImageView(image: UIImage(systemName: row.isOn ? "star" : "plus"))
                (label.text, label.numberOfLines, label.textAlignment) = (row.name, model.isWide ? 0 : 1, row.isOn ? .right : .natural)
                label.font = .systemFont(ofSize: 10 + CGFloat(row.level) * 10)
                label.accessibilityTraits = row.isOn ? .header : .staticText
                (picture.contentMode, picture.preferredSymbolConfiguration, picture.tintColor) = (row.level < 0.5 ? .scaleAspectFit : .top, .init(pointSize: 10 + CGFloat(row.level) * 9), row.isOn ? .red : nil)
                pane.frame = CGRect(x: 0, y: 0, width: 30, height: 30)
                pane.cornerConfiguration = .corners(radius: .fixed(Double(row.level) * 9))
                for (index, inner) in [label, picture].enumerated() { inner.frame = CGRect(x: 0, y: CGFloat(index) * 15, width: 30, height: 15); pane.contentView.addSubview(inner) }
                NSLayoutConstraint.activate([pane.widthAnchor.constraint(equalToConstant: 30), pane.heightAnchor.constraint(equalToConstant: 30)])
                stack.addArrangedSubview(pane)
            }
        }
    }
    /// What is painted, cut and moved, and glass that flows together.
    struct Drawn: View {
        let model: Model
        var body: some View {
            let rows = model.rows, last = CGFloat(rows.last?.level ?? 0)
            VStack {
                GlassEffectContainer(spacing: model.spacing) {
                    HStack(spacing: 6) { ForEach(rows) { Text(verbatim: "g\($0.id)").glassEffect($0.isOn ? .clear : .regular, in: .rect(cornerRadius: 4)).scaleEffect($0.level < 0.2 ? 0.5 : 1) } }
                }
                Canvas { context, size in
                    context.clip(to: model.isWide ? Path(CGRect(origin: .zero, size: size)) : Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: size.width, y: 0)); $0.addLine(to: CGPoint(x: 0, y: size.height)) })
                    if model.isOpen { context.addFilter(.shadow(radius: 2)); context.addFilter(.blur(radius: 1)) }
                    for (index, row) in rows.enumerated() {
                        context.translateBy(x: 10, y: 0)
                        if row.isOn { context.rotate(by: .degrees(5)) }
                        context.draw(Text(verbatim: row.name), at: CGPoint(x: 0, y: 5))
                        if let symbol = context.resolveSymbol(id: index % 2) { context.draw(symbol, at: .zero) }
                        context.drawLayer { $0.opacity = row.level; $0.fill(Path(CGRect(x: 0, y: 0, width: 5, height: 5)), with: .linearGradient(Gradient(colors: [.red, .blue]), startPoint: .zero, endPoint: CGPoint(x: 3, y: 5))) }
                    }
                } symbols: { Circle().frame(width: 4, height: 4).tag(0); Text(verbatim: "s").tag(1) }.frame(height: 20)
                Text(verbatim: model.title).foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: UnitPoint(x: 1, y: last))).redacted(reason: model.isOpen ? .placeholder : [])
                Image(systemName: model.isPlain ? "star.slash" : "plus.circle").contentTransition(.symbolEffect).symbolEffect(.scale.up.byLayer, isActive: model.isOpen).symbolVariant(model.isWide ? .rectangle : .none).environment(\.contentTransitionAddsDrawingGroup, model.isLarge)
                Image(systemName: "star.circle.fill").foregroundStyle(.red, .blue).symbolRenderingMode(model.isWide ? .hierarchical : nil)
                Color.red.frame(height: 10).clipShape(model.isWide ? AnyShape(Capsule()) : AnyShape(Capsule().rotation(.degrees(10)))).saturation(last).rotation3DEffect(.degrees(last * 200), axis: (1, 1, 0))
                    .mask { if model.isOpen { Rectangle().padding(2) } else { Circle() } }.blendMode(model.isOpen ? .multiply : .normal).blur(radius: last, opaque: model.isOpen)
                Circle().fill(.blue.shadow(.inner(radius: last))).stroke(.red.secondary, lineWidth: 1 + last).frame(width: 20, height: 20).border(.green, width: last)
                Label { Text(verbatim: model.title).foregroundStyle(.red.shadow(.drop(radius: 1)).shadow(.inner(radius: 1 + last))) } icon: { Image(systemName: model.isWide ? "star" : "plus") }
                    .shadow(radius: 1 + last, y: model.spacing).shadow(color: .blue, radius: 2).clipShape(Circle())
                Text(verbatim: model.title).padding(2).background(.red).backgroundExtensionEffect(isEnabled: model.isWide)
            }
        }
    }
    struct Root: View {
        @Bindable var model: Model
        @ViewBuilder private var rows: some View {
            Drawn(model: model)
            Pictures(model: model)
            Layered(model: model).frame(width: 60, height: 20)
            Arranged(model: model).frame(height: 90)
            Mapped(model: model)
            PhotosPicker(selection: .constant([]), maxSelectionCount: model.choice + 1, matching: model.isWide ? .images : .videos) { Label(model.title, systemImage: model.isOpen ? "photo" : "camera") }
            PasteButton(payloadType: String.self) { _ in }.sensoryFeedback(.selection, trigger: model.choice).fileMover(isPresented: .constant(false), files: model.isOpen ? Model.files : []) { _ in }.disabled(model.isOpen)
            VideoPlayer(player: model.isWide ? model.player : nil) { if model.isOpen { Text(verbatim: model.title) } }.frame(height: model.isOpen ? 200 : 100)
            ForEach($model.rows) { RowView(row: $0) }
            DisclosureGroup("more", isExpanded: $model.isOpen) { Text(verbatim: "inside \(model.title)"); Slider(value: .constant(0.3)) }
            Picker("choice", selection: $model.choice) { ForEach(0..<3) { Text(verbatim: "choice \($0)") } }
            Picker("choice", selection: $model.choice) { ForEach(0..<3) { Text(verbatim: "choice \($0)") } }.pickerStyle(.segmented)
        }
        var body: some View {
            Group {
                if model.isForm { Form { Section(model.title) { rows; MovingView(model: model) }; Text(verbatim: "loose") } } else {
                    VStack(alignment: .leading, spacing: model.spacing) { Text(verbatim: model.title).font(model.isWide ? .title : .body).lineLimit(model.isOpen ? 1 : 2).truncationMode(.middle); MovingView(model: model); rows; ArrangedRows(model: model) }
                        .frame(maxWidth: model.isWide ? .infinity : nil).background(model.isWide ? Color.red : .blue, in: .rect(cornerRadius: 9))
                }
            }
            .overlay(alignment: .bottomTrailing) { Said().textCase(model.isWide ? .uppercase : nil).accessibilityChildren { if model.isOpen { Text(verbatim: model.title) } } }
            .environmentObject(model.named).multilineTextAlignment(model.isWide ? .trailing : .leading)
            .disabled(!model.isEnabled).environment(\.layoutDirection, model.isMirrored ? .rightToLeft : .leftToRight).dynamicTypeSize(model.isLarge ? .xxLarge : .large)
            .sheet(isPresented: $model.showsSheet) { Form { ForEach(model.rows) { LabeledContent($0.name, value: "\($0.id)") } }.presentationDetents([.medium, .large]) }
            .quickLookPreview($model.looked, in: Model.files.prefix(1 + model.choice))
            .alert(model.title, isPresented: $model.showsAlert) { Button("go", role: .destructive) {} }
        }
    }

    static func change(_ model: Model, _ random: inout some RandomNumberGenerator) {
        let index = model.rows.indices.randomElement(using: &random)
        // A wheel stays where it is when none of its rows is the choice any more, and a new one begins at the top.
        defer { if model.look == 1, !model.isOpen, model.choice == 3 { model.choice = 0 } }
        switch Int.random(in: 0..<30, using: &random) {
        case 0: model.last += 1; model.rows.insert(Model.Row(id: model.last, name: "new \(model.last)"), at: Int.random(in: 0...model.rows.count, using: &random))
        case 1: if let index { model.rows.remove(at: index) }
        case 2: model.rows.shuffle(using: &random)
        case 3: if let index { model.rows[index].isOn.toggle() }
        case 4: if let index { model.rows[index].name += "x" }
        case 5: if let index { model.rows[index].level = Double.random(in: 0...1, using: &random) }
        case 6: model.title = ["", "a", "a longer title that takes two lines in a window of this width"].randomElement(using: &random)!
        case 7: model.choice = Int.random(in: 0..<4, using: &random)
        case 8: model.spacing = CGFloat(Int.random(in: 0...20, using: &random))
        case 9: model.isWide.toggle()
        case 10: model.isForm.toggle()
        case 11: model.isEnabled.toggle()
        // One at a time: of two, the later is on top, and a new session cannot know which that was.
        case 12: model.showsSheet.toggle(); (model.showsAlert, model.showsCover, model.looked) = (false, false, nil)
        case 13: model.showsAlert.toggle(); (model.showsSheet, model.showsCover, model.looked) = (false, false, nil)
        case 15: model.tab = 1 - model.tab
        case 16: model.search = ["", "one", "x"].randomElement(using: &random)!
        case 17: model.page = [nil, 1, 2].randomElement(using: &random)!
        case 18: model.hidesBar.toggle()
        case 19: model.showsCover.toggle(); (model.showsSheet, model.showsAlert, model.looked) = (false, false, nil)
        case 20, 21: model.tab = 1
        case 22: model.isMirrored.toggle()
        case 23: model.isLarge.toggle()
        case 29: model.looked = model.looked == nil ? Model.files.randomElement(using: &random) : nil; (model.showsSheet, model.showsAlert, model.showsCover) = (false, false, false)
        case 28: model.named.name += "n"
        case 14: model.isOpen.toggle()
        case 24, 25: model.look = Int.random(in: 0..<4, using: &random); model.tab = 1
        case 27: model.isPlain.toggle()
        default: model.rows.reverse(); model.isOpen.toggle()
        }
    }

    /// Everything about an element but its number, that of its picture, and whether a scroll view went to its place or began there.
    static func describe(_ node: RecordingBackend.Node, _ depth: Int = 0, _ order: [UInt32: Int]? = nil) -> [String] {
        // Another element is told by which one it is.
        let order = order ?? Dictionary(uniqueKeysWithValues: node.all.enumerated().map { ($1.id, $0) })
        let details = (node.details ?? "").replacing(#/("element":|"labels":\[)(\d+)/#) { "\($0.1)\(UInt32($0.2).flatMap { order[$0] } ?? -1)" }
        let attributes = node.attributes.filter { $0.key != "contentOffsetAnimated" }.sorted { $0.key < $1.key }.map { key, value in
            // A place that is asked for once more differs by a hundredth, or the engine would not hear of it.
            key == "externalTextureId" ? key : key == "contentOffsetY" ? "\(key)=\(node.number(key).rounded())" : "\(key)=\(value)"
        }.joined(separator: " ")
        return ["\(String(repeating: " ", count: depth))\(node.name) \(attributes) \(details)"] + node.children.flatMap { describe($0, depth + 1, order) }
    }

    /// Tests of an App find each thing by its identifier, once, with the value and the state that it has now.
    static func whatATestMisses(_ screen: Screen, _ model: Model) -> String? {
        func named(_ id: String) -> [RecordingBackend.Node] { screen.all.filter { $0.attributes["accessibilityId"] as? String == id } }
        for row in model.rows {
            let toggles = named("on \(row.id)")
            // A tab that is away has nothing on the screen, and a form only what is near it.
            if toggles.isEmpty, model.tab == 1 || model.isForm { continue }
            guard toggles.count == 1, named("row \(row.id)").count == 1 else { return "\(toggles.count) toggles and \(named("row \(row.id)").count) rows of \(row.id)" }
            let toggle = toggles[0].attributes
            guard toggle["accessibilityCategory"] as? String == "checkbox", toggle["accessibilityValue"] as? String == row.name,
                  toggle["accessibilityStateSelected"] as? Bool == row.isOn, (toggle["accessibilityStateDisabled"] as? Bool ?? false) != model.isEnabled else { return "row \(row.id) says \(toggle)" }
        }
        return nil
    }

    /// What is on its way is that of what there is now: between lines of so many points there is none of another number.
    static func whatIsOld(_ screen: Screen, _ model: Model) -> String? {
        // A tab that is away, and a row of a form that is not near, are as they were left.
        guard model.tab == 0, !model.isForm, !model.rows.isEmpty else { return nil }
        let lines = screen.all.filter { $0.attributes["accessibilityId"] as? String == "line" }.flatMap(\.all).compactMap { $0.attributes["path"] as? [Double] }
        // With another beside it that is on its way out.
        guard lines.count == 1, lines[0].count != 3 + 3 * model.rows.count else { return nil }
        return "a line of \((lines[0].count - 3) / 3) points for \(model.rows.count) rows"
    }

    /// `REBUILD_SEEDS=1000` for a long run.
    static let seeds = 1...(ProcessInfo.processInfo.environment["REBUILD_SEEDS"].flatMap(UInt64.init) ?? 8)
    @Test(arguments: seeds) func anyChangesGiveWhatANewSessionGives(_ seed: UInt64) {
        var random = SplitMix(state: seed)
        let model = Model()
        func open() -> Screen {
            let screen = Screen(CGSize(width: 390, height: 844)) { Window(model: model) }
            screen.session.resize(CGSize(width: 390, height: 844), safeArea: EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0))
            screen.session.update()
            return screen
        }
        let screen = open()
        var held = HeldViews()
        for step in 1...40 {
            let tab = model.tab
            for _ in 0..<Int.random(in: 1...3, using: &random) {
                if Bool.random(using: &random) { withAnimation { Self.change(model, &random) } } else { Self.change(model, &random) }
            }
            // What a tab has presented stays when another one is chosen, and a new session only presents it with its tab. Closed and
            // shown again before anyone looks, it was there all along.
            if model.tab != tab, model.tab == 1 { (model.showsSheet, model.showsAlert, model.looked) = (false, false, nil) }
            if Int.random(in: 0..<10, using: &random) == 0 {
                let dark = Bool.random(using: &random)
                screen.session.setColorScheme(dark ? .dark : .light)
                screen.session.update()
                screen.session.setColorScheme(.light)
            }
            screen.session.update()
            // Often the next change comes while things are still on their way.
            screen.clock.isWatched = true
            if step < 40, Bool.random(using: &random) {
                screen.pass(Double.random(in: 0...0.4, using: &random))
                if let problem = Self.whatIsOld(screen, model) { Issue.record("Step \(step): \(problem)"); return }
                continue
            }
            screen.clock.isWatched = false
            // As the engine does, tell a view that went somewhere that it is there: a wheel turns its rows by it.
            for scroll in screen.all where scroll.attributes["contentOffsetAnimated"] as? Bool == true && scroll.attributes["onScroll"] != nil {
                screen.session.event(element: scroll.id, name: "onScroll", arguments: "[{\"x\":0,\"y\":\(scroll.number("contentOffsetY").rounded())}]")
            }
            screen.session.update()
            if let problem = Self.whatATestMisses(screen, model) { Issue.record("Step \(step): \(problem)"); return }
            screen.settle()
            var new: Screen? = open()
            let there = Self.describe(screen.backend.root!), wanted = Self.describe(new!.backend.root!)
            if let problem = held.problem(screen) ?? HeldViews.problem(closing: &new) { Issue.record("Step \(step): \(problem)"); return }
            if there != wanted {
                let line = zip(there, wanted).first { $0 != $1 }
                Issue.record("Step \(step): \(there.count) and \(wanted.count) elements, first other: \(line.map { "\($0.0)\n\($0.1)" } ?? "at the end")")
                return
            }
        }
    }
}
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
