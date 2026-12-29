import SwiftUI

/// Every control in every one of its styles.
struct ControlsGallery: View {
    private enum Page: String, CaseIterable { case dates, pickers, gauges, buttons, menus, groups, values, text, others }
    @State private var page: Page?
    var body: some View {
        NavigationStack {
            List {
                ForEach(Page.allCases, id: \.self) { page in
                    Button { withAnimation(.snappy) { self.page = page } } label: { HStack { Text(verbatim: page.rawValue.capitalized); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) } }.buttonStyle(.plain)
                }
            }
            .navigationTitle("Controls").navigationDestination(item: $page) { page in
                switch page {
                case .dates: DatesPage()
                case .pickers: PickersPage()
                case .gauges: GaugesPage()
                case .buttons: ButtonsPage()
                case .menus: MenusPage()
                case .groups: GroupsPage()
                case .values: ValuesPage()
                case .text: TextPage()
                case .others: OthersPage()
                }
            }
        }
    }
}

private struct DatesPage: View {
    @State private var date = Date()
    @State private var days: Set<DateComponents> = []
    var body: some View {
        Form {
            Section("Compact") {
                DatePicker("Due", selection: $date)
                DatePicker("Day", selection: $date, in: Date()..., displayedComponents: .date)
                DatePicker("Time", selection: $date, displayedComponents: .hourAndMinute)
                DatePicker("Off", selection: $date).disabled(true)
            }
            Section("Graphical") { DatePicker("Due", selection: $date).datePickerStyle(.graphical) }
            Section("Wheel") { DatePicker("Due", selection: $date).datePickerStyle(.wheel).labelsHidden() }
            Section("Wheel, a day") { DatePicker("Due", selection: $date, displayedComponents: .date).datePickerStyle(.wheel).labelsHidden() }
            Section("Several days") { MultiDatePicker("Days", selection: $days) }
        }.navigationTitle("Dates")
    }
}

private enum Flavor: String, CaseIterable, Identifiable {
    case vanilla, chocolate, mint
    var id: Self { self }
    var symbol: String { switch self { case .vanilla: "star"; case .chocolate: "heart"; case .mint: "bolt" } }
}
private struct PickersPage: View {
    @State private var flavor = Flavor.mint
    @State private var optional: Flavor?
    private var choices: some View { ForEach(Flavor.allCases) { Text(verbatim: $0.rawValue.capitalized) } }
    var body: some View {
        Form {
            Section { Picker("Menu", selection: $flavor) { choices }; Picker("Page", selection: $flavor) { choices }.pickerStyle(.navigationLink) }
            Section("Segmented") {
                Picker("Flavor", selection: $flavor) { choices }.pickerStyle(.segmented)
                Picker("Flavor", selection: $flavor) { ForEach(Flavor.allCases) { Image(systemName: $0.symbol).tag($0) } }.pickerStyle(.segmented).controlSize(.large)
            }
            Picker("Inline", selection: $flavor) { choices }.pickerStyle(.inline)
            Section("Wheel") { Picker("Flavor", selection: $flavor) { choices }.pickerStyle(.wheel) }
            Section("May be none") { Picker("Flavor", selection: $optional) { Text("None").tag(Flavor?.none); ForEach(Flavor.allCases) { Text(verbatim: $0.rawValue).tag(Optional($0)) } } }
            Picker("Off", selection: $flavor) { choices }.disabled(true)
        }.navigationTitle("Pickers")
    }
}

private struct GaugesPage: View {
    @State private var value = 0.4
    private var gauge: some View {
        Gauge(value: value, in: 0...1) { Text(verbatim: "Heat") } currentValueLabel: { Text(verbatim: "\(Int(value * 100))") } minimumValueLabel: { Text(verbatim: "0") } maximumValueLabel: { Text(verbatim: "100") }
    }
    var body: some View {
        Form {
            Slider(value: $value) { Text("Value") }
            Section("Gauges") {
                gauge
                HStack(spacing: 24) {
                    gauge.gaugeStyle(.accessoryCircular)
                    gauge.gaugeStyle(.accessoryCircular).tint(Gradient(colors: [.green, .yellow, .orange, .red]))
                    gauge.gaugeStyle(.accessoryCircularCapacity).tint(.orange)
                }
                gauge.gaugeStyle(.accessoryLinear).tint(Gradient(colors: [.blue, .purple, .pink]))
                gauge.gaugeStyle(.accessoryLinearCapacity).tint(.green)
            }
            Section("Progress") {
                ProgressView("Copying", value: value)
                ProgressView(value: value) { Text("Copying") } currentValueLabel: { Text(verbatim: "\(Int(value * 100)) %") }.tint(.pink)
                HStack(spacing: 32) { ProgressView(); ProgressView("Loading"); ProgressView(value: value).progressViewStyle(.circular); ProgressView().controlSize(.large).tint(.orange) }
                ProgressView(timerInterval: Date()...Date().addingTimeInterval(60)) { Text("One minute") }
            }
        }.navigationTitle("Gauges and progress")
    }
}

private struct ButtonsPage: View {
    @State private var count = 0
    private func row<S: PrimitiveButtonStyle>(_ name: String, _ style: S) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: name).font(.caption).foregroundStyle(.secondary)
            HStack { Button("Plain") {}; Button("Delete", role: .destructive) {}; Button("Star", systemImage: "star") {}; Button("Off") {}.disabled(true) }.buttonStyle(style)
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                row("automatic", .automatic)
                row("bordered", .bordered)
                row("borderedProminent", .borderedProminent)
                row("glass", .glass)
                row("glassProminent", .glassProminent)
                HStack { ForEach(ControlSize.allCases, id: \.self) { Button("Go") {}.controlSize($0) } }.buttonStyle(.borderedProminent)
                HStack {
                    Button("Rounded") {}.buttonBorderShape(.roundedRectangle)
                    Button("Radius") {}.buttonBorderShape(.roundedRectangle(radius: 4))
                    Button("Star", systemImage: "star") {}.buttonBorderShape(.circle)
                    Button(role: .close) {}.buttonBorderShape(.circle)
                }.buttonStyle(.bordered)
                Button("As wide as there is room") {}.buttonStyle(.glassProminent).controlSize(.large).buttonSizing(.flexible)
                Button("Held it counts: \(count)") { count += 1 }.buttonStyle(.glass).buttonRepeatBehavior(.enabled)
            }.padding()
        }
        .background(LinearGradient(colors: [.mint.opacity(0.4), .purple.opacity(0.4)], startPoint: .top, endPoint: .bottom))
        .navigationTitle("Buttons").toolbar { ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) {} } }
    }
}

private struct MenusPage: View {
    @State private var isOn = true
    @State private var flavor = Flavor.mint
    @State private var count = 0
    private var symbols: some View { ForEach(Flavor.allCases) { Image(systemName: $0.symbol).tag($0) } }
    var body: some View {
        VStack(spacing: 32) {
            Menu("Everything") {
                ControlGroup { Button("Cut", systemImage: "trash") {}; Button("Copy", systemImage: "doc.on.doc") {}; Button("Share", systemImage: "square.and.arrow.up") {} }
                Section("Choices") {
                    Toggle("Grid", isOn: $isOn)
                    Picker("Flavor", selection: $flavor) { ForEach(Flavor.allCases) { Label($0.rawValue.capitalized, systemImage: $0.symbol) } }.pickerStyle(.menu)
                    Picker("Symbols", selection: $flavor) { symbols }.pickerStyle(.palette)
                }
                Menu("More", systemImage: "ellipsis") { Button("One") {}; Button("Two") {} }
                Button("Count \(count)", systemImage: "plus") { count += 1 }.menuActionDismissBehavior(.disabled)
                Button { } label: { Text("Two lines"); Text("The second says more"); Image(systemName: "info") }
                Button("Delete", systemImage: "trash", role: .destructive) {}
            }.buttonStyle(.glass)
            Menu("A tap adds, a long touch asks") { Button("Add two") { count += 2 } } primaryAction: { count += 1 }.buttonStyle(.borderedProminent)
            Menu("With an arrow") { Button("One") {} }.menuIndicator(.visible).buttonStyle(.bordered)
            Text(verbatim: "\(count)").contextMenu { Button("Reset") { count = 0 } }
        }.navigationTitle("Menus")
    }
}

private struct GroupsPage: View {
    @State private var isOpen = true
    @State private var isOn = true
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                GroupBox("A box") { Text("What belongs together").frame(maxWidth: .infinity, alignment: .leading); GroupBox { Text("A box in a box") } }
                GroupBox { Toggle("Agreed", isOn: $isOn) } label: { Label("With a symbol", systemImage: "heart") }
                ControlGroup { Button("Back", systemImage: "chevron.left") {}; Button("Star", systemImage: "star") {}; Button("On", systemImage: "chevron.right") {} }.labelStyle(.iconOnly)
                ControlGroup("As a menu", systemImage: "ellipsis") { Button("One") {}; Button("Two") {} }.controlGroupStyle(.menu)
                DisclosureGroup("Opens", isExpanded: $isOpen) { LabeledContent("Name", value: "Value"); DisclosureGroup("Further") { Text("The end") } }
                LabeledContent { Text("Value") } label: { Text("Name"); Text("And what it is") }
            }.padding()
        }.navigationTitle("Groups")
    }
}

private struct ValuesPage: View {
    @State private var value = 0.5
    @State private var steps = 4.0
    @State private var count = 2
    @State private var isOn = true
    @State private var color = Color.orange
    var body: some View {
        Form {
            Section("Sliders") {
                Slider(value: $value)
                Slider(value: $steps, in: 0...10, step: 1) { Text("Steps") } minimumValueLabel: { Image(systemName: "minus") } maximumValueLabel: { Image(systemName: "plus") }
                Slider(value: $value, in: 0...1, neutralValue: 0.5) { Text("Balance") } currentValueLabel: { Text(verbatim: "\(value)") } ticks: {
                    SliderTick("left", 0.0); SliderTick(0.5); SliderTick("right", 1.0)
                }.tint(.green)
                Slider(value: $value).sliderThumbVisibility(.hidden)
                Slider(value: $value).disabled(true)
            }
            Section("Steppers") { Stepper("Copies: \(count)", value: $count, in: 0...5); Stepper("Off", value: $count).disabled(true) }
            Section("Switches") {
                Toggle("On", isOn: $isOn)
                Toggle(isOn: $isOn) { Text("With more"); Text("What it does") }.tint(.purple)
                Toggle("Off", isOn: $isOn).disabled(true)
                Toggle("As a button", systemImage: "star", isOn: $isOn).toggleStyle(.button)
            }
            ColorPicker("Color", selection: $color)
        }.navigationTitle("Values")
    }
}

private struct TextPage: View {
    @State private var text = ""
    @State private var note = "Grows with\nwhat is typed"
    @State private var number: Double? = 2.5
    @State private var page = "A page of text"
    var body: some View {
        Form {
            Section("Fields") {
                TextField("Name", text: $text).submitLabel(.next)
                TextField("Address", text: $text, prompt: Text("name@example.com")).keyboardType(.emailAddress).textContentType(.emailAddress).autocorrectionDisabled()
                TextField("Number", value: $number, format: .number).keyboardType(.decimalPad)
                SecureField("Password", text: $text)
                TextField("Note", text: $note, axis: .vertical).lineLimit(1...4)
            }
            Section("Borders") {
                TextField("Name", text: $text).textFieldStyle(.roundedBorder)
                TextField("Name", text: $text).textFieldStyle(.bordered)
                TextField("Name", text: $text).textFieldStyle(.bordered).textInputBorderShape(.capsule)
            }
            Section("Editor") { TextEditor(text: $page).frame(height: 120) }
        }.navigationTitle("Text")
    }
}

private struct OthersPage: View {
    @State private var name = "A name"
    @FocusState private var isRenaming: Bool
    var body: some View {
        Form {
            Link("A page", destination: URL(string: "https://example.com")!)
            ShareLink(item: "A text", preview: SharePreview("Notes"))
            Section { TextField("Name", text: $name).focused($isRenaming); RenameButton() }.renameAction($isRenaming)
            AsyncImage(url: URL(string: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAADUlEQVR4nGP4z/AfiAAN+QP9Wkb9ewAAAABJRU5ErkJggg==")) { $0.resizable().frame(width: 80, height: 40) } placeholder: { ProgressView() }
        }.navigationTitle("Others")
    }
}
