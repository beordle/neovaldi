import Foundation
import Testing
@testable import SwiftUI

/// Values that are set and shown: sliders, steppers, gauges, progress, and text.
@MainActor struct InputTests {
    private final class Box<Value> {
        var value: Value
        var log: [String] = []
        init(_ value: Value) { self.value = value }
    }
    private struct Page<Value, Content: View>: View {
        let box: Box<Value>
        @ViewBuilder let content: (Binding<Value>) -> Content
        @State private var turn = 0
        var body: some View {
            let _ = turn
            content(Binding(get: { box.value }, set: { box.value = $0; turn += 1 }))
        }
    }
    private func screen<Value, V: View>(_ box: Box<Value>, _ size: CGSize = CGSize(width: 338, height: 600), @ViewBuilder _ content: @escaping (Binding<Value>) -> V) -> Screen { Screen(size) { Page(box: box, content: content) } }

    @Test func aSliderSaysWhenItIsHeld() {
        let box = Box(0.0)
        let screen = screen(box) { Slider(value: $0, in: 0...10, step: 2.5) { Text(verbatim: "Speed") } onEditingChanged: { box.log.append("\($0) \(box.value)") } }
        let slider = screen.all.first { $0.attributes["accessibilityLabel"] as? String == "Speed" }!
        func drag(_ state: Int, _ x: Double) { screen.send("onTouch", toNamed: "Speed", #"{"state":\#(state),"x":\#(x),"y":10}"#) }
        // The middle of a thumb 38 wide has 300 to go.
        drag(0, 19); drag(1, 19 + 160); drag(2, 19 + 160)
        #expect(box.value == 5 && box.log == ["true 0.0", "false 5.0"], "\(box.value) \(box.log)")
        #expect(slider.attributes["accessibilityValue"] as? String == "50%")
        #expect(screen.boxes(.tertiary).count == 5, "A mark at every step")
    }

    @Test func marksOfASlider() {
        let box = Box(0.5)
        let screen = screen(box) {
            Slider(value: $0, in: 0...1, enabledBounds: 0.25...1) { Text(verbatim: "Speed") } currentValueLabel: { Text(verbatim: "half") } ticks: {
                SliderTick(0.0) { Text(verbatim: "slow") }
                SliderTickContentForEach([0.25, 0.5], id: \.self) { SliderTick($0) }
                if box.value > 0 { SliderTick("fast", 1.0) }
            }
        }
        #expect(screen.texts == ["slow", "fast"] && screen.boxes(.tertiary).count == 4)
        let slider = screen.all.first { $0.attributes["accessibilityLabel"] as? String == "Speed" }!
        #expect(slider.attributes["accessibilityValue"] as? String == "half")
        screen.send("onTouch", toNamed: "Speed", #"{"state":0,"x":169,"y":10}"#)
        screen.send("onTouch", toNamed: "Speed", #"{"state":1,"x":19,"y":10}"#)
        #expect(box.value == 0.25, "No further than it is enabled")
    }

    @Test func aStepperStopsAtItsBounds() {
        let box = Box(2)
        let screen = screen(box) { Stepper("Copies", value: $0, in: 1...3) { box.log.append("\($0)") } }
        screen.send("onTap", toNamed: "Copies, 增加")
        #expect(box.value == 3 && box.log == ["true", "false"])
        let more = screen.all.first { $0.attributes["accessibilityLabel"] as? String == "Copies, 增加" }!
        #expect(more.attributes["accessibilityStateDisabled"] as? Bool == true)
        screen.send("onTap", toNamed: "Copies, 减少")
        #expect(box.value == 2)
        #expect(self.screen(box) { Stepper("Copies", value: $0) }.texts == ["Copies"], "Without bounds")
    }

    @Test func gaugesSayTheirValue() {
        for style in [AnyView(gauge.gaugeStyle(.accessoryCircular)), AnyView(gauge.gaugeStyle(.accessoryCircularCapacity)), AnyView(gauge.gaugeStyle(.accessoryLinear)), AnyView(gauge.gaugeStyle(.accessoryLinearCapacity)), AnyView(gauge)] {
            let one = Screen { style }.all.filter { $0.attributes["accessibilityLabel"] as? String == "Heat" }
            #expect(one.count == 1 && one[0].attributes["accessibilityValue"] as? String == "60 degrees")
        }
        #expect(Screen { gauge.gaugeStyle(.accessoryCircular) }.texts == ["60 degrees", "0", "240"])
        #expect(Screen { gauge }.texts == ["Heat", "0", "240", "60 degrees"])
    }
    private var gauge: some View { Gauge(value: 60, in: 0...240) { Text(verbatim: "Heat") } currentValueLabel: { Text(verbatim: "60 degrees") } minimumValueLabel: { Text(verbatim: "0") } maximumValueLabel: { Text(verbatim: "240") } }

    @Test func progressInAStyleOfTheAppsOwn() {
        struct Words: ProgressViewStyle { func makeBody(configuration: Configuration) -> some View { VStack { Text(verbatim: configuration.fractionCompleted.map { "\($0)" } ?? "?"); ProgressView(configuration) } } }
        #expect(Screen { ProgressView("Copy", value: 1, total: 4).progressViewStyle(Words()) }.texts == ["0.25", "Copy"])
        let files = Progress(totalUnitCount: 4)
        files.completedUnitCount = 2
        #expect(Screen { ProgressView(files).progressViewStyle(Words()) }.texts == ["0.5"])
        let now = Date()
        let screen = Screen { ProgressView(timerInterval: now.addingTimeInterval(-100)...now.addingTimeInterval(-10)) }
        #expect(screen.texts == ["0:00"])
        #expect(DefaultDateProgressLabel.text(3725) == "1:02:05" && DefaultDateProgressLabel.text(6.2e10).hasSuffix(":13:20"))
    }

    @Test func whatIsNoNumberIsNothing() {
        func values(@ViewBuilder _ view: @escaping () -> some View) -> [String] { Screen { view() }.all.compactMap { $0.attributes["accessibilityValue"] as? String } }
        #expect(values { ProgressView(value: 0.0, total: 0.0) } == ["0%"] && values { ProgressView(value: 3.0, total: 0.0) } == ["100%"])
        #expect(values { Gauge(value: Double.nan) { Text(verbatim: "Heat") } } == ["0%"])
        #expect(values { Slider(value: .constant(Double.nan)) } == ["0%"])
    }

    /// Brings the screen up to date until it is as wanted, for as long as that may take.
    private func wait(_ screen: Screen, _ isSo: () -> Bool) async { for _ in 0..<400 where !isSo() { try? await Task.sleep(nanoseconds: 10_000_000); screen.session.update() } }

    @Test func anotherProgressIsFollowedAnew() async {
        struct Words: ProgressViewStyle { func makeBody(configuration: Configuration) -> some View { Text(verbatim: "\(configuration.fractionCompleted ?? -1)") } }
        let one = Progress(totalUnitCount: 4), other = Progress(totalUnitCount: 4), box = Box(false)
        one.completedUnitCount = 4
        let files = screen(box) { isOther in VStack { ProgressView(isOther.wrappedValue ? other : one).progressViewStyle(Words()); Button("other") { isOther.wrappedValue = true } } }
        #expect(files.texts.first == "1.0")
        files.send("onTap", to: "other")
        other.completedUnitCount = 2
        await wait(files) { files.texts.first == "0.5" }
        #expect(files.texts.first == "0.5")
        // The time of the first is over.
        let now = Date(), times = Box(now.addingTimeInterval(-9)...now)
        let time = screen(times) { range in VStack { ProgressView(timerInterval: range.wrappedValue); Button("again") { range.wrappedValue = Date()...Date().addingTimeInterval(600) } } }
        #expect(time.texts.first == "0:00")
        time.send("onTap", to: "again")
        await wait(time) { time.texts.first != "10:00" }
        #expect(time.texts.first != "10:00" && time.texts.first != "0:00")
    }

    // MARK: Held

    private func touch(_ screen: Screen, _ name: String, _ state: Int, _ x: Double = 5, _ y: Double = 5) { screen.send("onTouch", toNamed: name, #"{"state":\#(state),"x":\#(x),"y":\#(y)}"#) }

    @Test func aHeldStepperStopsAtItsBound() async {
        let box = Box(2)
        let screen = screen(box) { Stepper("Copies", value: $0, in: 0...4) { box.log.append($0 ? "T" : "F") } }
        touch(screen, "Copies, 增加", 0)
        await wait(screen) { box.value == 4 }
        screen.session.update()
        #expect(box.log == ["T"], "Still held")
        touch(screen, "Copies, 增加", 2)
        #expect(box.value == 4 && box.log == ["T", "F"])
        // Nothing goes on that would bring it back.
        screen.send("onTap", toNamed: "Copies, 减少")
        try? await Task.sleep(nanoseconds: 250_000_000)
        #expect(box.value == 3)
    }

    @Test func aHeldButtonDoesWhatItIsForNow() async {
        let box = Box(2)
        let screen = screen(box) { value in Stepper("Copies", onIncrement: value.wrappedValue < 4 ? { value.wrappedValue += 1 } : nil, onDecrement: { value.wrappedValue -= 1 }) }
        touch(screen, "Copies, 增加", 0)
        await wait(screen) { box.value == 4 }
        for _ in 0..<30 { try? await Task.sleep(nanoseconds: 10_000_000); screen.session.update() }
        #expect(box.value == 4)
        touch(screen, "Copies, 增加", 2)
    }

    @Test func aSliderIsTakenByItsThumb() {
        let box = Box(0.8)
        let screen = screen(box) { Slider(value: $0) { Text(verbatim: "Speed") } onEditingChanged: { box.log.append("\($0)") } }
        for (state, x) in [(0, 19.0), (1, 100), (2, 100)] { touch(screen, "Speed", state, x) }
        #expect(box.value == 0.8 && box.log.isEmpty, "Beside it")
        for state in [0, 2] { touch(screen, "Speed", state, 270) }
        #expect(box.value == 0.8 && box.log.isEmpty, "Off its middle, and not moved")
        touch(screen, "Speed", 0, 270); touch(screen, "Speed", 1, 271, 40); touch(screen, "Speed", 2, 271, 80)
        #expect(box.value == 0.8 && box.log.isEmpty, "Scrolled past")
        touch(screen, "Speed", 0, 270); touch(screen, "Speed", 1, 120); touch(screen, "Speed", 2, 120)
        #expect(abs(box.value - 0.3) < 1e-9 && box.log == ["true", "false"])
    }

    @Test func whatGoesOutOfUseHearsTheEndOfItsTouch() {
        let box = Box(0.0)
        let screen = screen(box) { Slider(value: $0) { Text(verbatim: "Speed") } onEditingChanged: { box.log.append("\($0)") }.disabled(box.value > 0.4) }
        touch(screen, "Speed", 0, 19); touch(screen, "Speed", 1, 169); touch(screen, "Speed", 1, 300)
        #expect(box.value == 0.5 && box.log == ["true"])
        touch(screen, "Speed", 2, 300)
        #expect(box.log == ["true", "false"])
        touch(screen, "Speed", 0, 169); touch(screen, "Speed", 2, 169)
        #expect(box.log.count == 2, "A touch that begins later is none")
    }

    // MARK: Text

    private func field(_ screen: Screen) -> RecordingBackend.Node { screen.all.first { $0.name == "textfield" || $0.name == "textview" }! }
    private func type(_ screen: Screen, _ text: String) {
        screen.session.event(element: field(screen).id, name: "onChange", arguments: "[{\"text\":\"\(text)\"}]")
        screen.session.update()
    }

    @Test func whatIsTypedIsAValueAtTheEnd() {
        let box = Box(2.5)
        let screen = screen(box) { TextField("Width", value: $0, format: .number.locale(Locale(identifier: "en_US"))).keyboardType(.decimalPad).submitLabel(.done) }
        #expect(field(screen).attributes["value"] as? String == "2.5" && field(screen).attributes["contentType"] as? String == "numberDecimal" && field(screen).attributes["returnKeyText"] as? String == "done")
        type(screen, "3.")
        #expect(box.value == 2.5 && field(screen).attributes["value"] as? String == "3.")
        screen.session.event(element: field(screen).id, name: "onReturn", arguments: "[{}]")
        screen.session.update()
        #expect(box.value == 3 && field(screen).attributes["value"] as? String == "3")
        type(screen, "nothing")
        screen.session.event(element: field(screen).id, name: "onEditEnd", arguments: "[{}]")
        screen.session.update()
        #expect(box.value == 3 && field(screen).attributes["value"] as? String == "3")
    }

    /// A field writes and reads a value as a text beside it does, in the language of the environment.
    @Test func aValueIsInTheReadersLanguage() {
        let box = Box(1234.5), euros = FloatingPointFormatStyle<Double>.Currency(code: "EUR")
        let screen = screen(box) { value in
            VStack {
                TextField("Price", value: value, format: euros)
                Text(value.wrappedValue, format: euros)
                Text(value.wrappedValue, format: .number.locale(Locale(identifier: "en_US")))
                Stepper("Price", value: value, format: euros)
            }.environment(\.locale, Locale(identifier: "de_DE"))
        }
        let german = euros.locale(Locale(identifier: "de_DE"))
        #expect(german.format(1234.5).hasPrefix("1.234,50"))
        #expect(field(screen).attributes["value"] as? String == german.format(1234.5))
        #expect(screen.texts.contains(german.format(1234.5)) && screen.texts.contains("1,234.5"))
        #expect(screen.all.contains { $0.attributes["accessibilityValue"] as? String == german.format(1234.5) })
        type(screen, german.format(2000.25))
        screen.session.event(element: field(screen).id, name: "onReturn", arguments: "[{}]")
        #expect(box.value == 2000.25)
    }

    @Test func aSecretOfDigits() {
        func type(_ field: some View) -> String? { self.field(Screen { field }).attributes["contentType"] as? String }
        let secret = SecureField("PIN", text: .constant(""))
        #expect(type(secret) == "password" && type(secret.keyboardType(.numberPad)) == "passwordNumber" && type(secret.keyboardType(.emailAddress)) == "password")
    }

    @Test func anEmptyTextIsNoValue() {
        let box = Box(Optional(4))
        let screen = screen(box) { TextField("Count", value: $0, format: .number, prompt: Text(verbatim: "as many as fit")) }
        #expect(field(screen).attributes["placeholder"] as? String == "as many as fit" && field(screen).attributes["accessibilityLabel"] as? String == "Count")
        type(screen, "")
        screen.session.event(element: field(screen).id, name: "onReturn", arguments: "[{}]")
        #expect(box.value == nil)
    }

    @Test func aFieldGrowsWithItsText() {
        let box = Box("a")
        let screen = screen(box, CGSize(width: 85, height: 600)) { TextField("Note", text: $0, axis: .vertical).lineLimit(2...4) }
        #expect(field(screen).name == "textview" && field(screen).place.height == 34)
        type(screen, String(repeating: "a", count: 25))
        #expect(field(screen).place.height == 51)
        type(screen, String(repeating: "a", count: 90))
        #expect(field(screen).place.height == 68 && field(screen).attributes["numberOfLines"] as? Double == 4)
    }

    @Test func actionsFromTheFieldOutwards() {
        let box = Box("")
        func log(_ name: String) -> () -> Void { { box.log.append(name) } }
        let screen = screen(box) { text in
            VStack {
                TextField("a", text: text, onEditingChanged: { box.log.append("\($0)") }, onCommit: log("commit")).onSubmit(log("inner")).onSubmit(of: .search, log("search")).onSubmit(log("middle")).submitScope(box.value == "x").onSubmit(log("outer"))
            }
        }
        func event(_ name: String) { screen.session.event(element: field(screen).id, name: name, arguments: "[{}]"); screen.session.update() }
        event("onEditBegin"); event("onReturn")
        #expect(box.log == ["true", "commit", "inner", "middle", "outer"])
        type(screen, "x")
        box.log = []
        event("onReturn")
        #expect(box.log == ["commit", "inner", "middle"])
    }

    @Test func theSelectionGoesBothWays() {
        struct Editor: View {
            @State var text = "a🙂bc"
            @State var selection: TextSelection?
            var body: some View {
                VStack {
                    TextEditor(text: $text, selection: $selection).frame(height: 100)
                    Button("all") { selection = TextSelection(range: text.startIndex..<text.endIndex) }
                    Text(verbatim: { if case .selection(let range)? = selection?.indices { "[\(text[range])]" } else { "none" } }())
                }
            }
        }
        let screen = Screen(CGSize(width: 300, height: 400)) { Editor() }
        #expect(field(screen).place == CGRect(x: 5, y: field(screen).place.minY, width: 290, height: 84))
        screen.send("onTap", to: "all")
        #expect(field(screen).attributes["selection"] as? [Double] == [0, 5])
        screen.session.event(element: field(screen).id, name: "onSelectionChange", arguments: "[{\"text\":\"a🙂bc\",\"selectionStart\":1,\"selectionEnd\":4}]")
        screen.session.update()
        #expect(screen.texts.last == "[🙂b]")
    }

    // MARK: Others

    @Test func aPictureFromAnAddress() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        try Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAADUlEQVR4nGP4z/AfiAAN+QP9Wkb9ewAAAABJRU5ErkJggg==")!.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        func words(_ url: URL?) -> Screen {
            Screen { AsyncImage(url: url) { phase in if phase.image != nil { Text(verbatim: "picture") } else if phase.error != nil { Text(verbatim: "error") } else { Text(verbatim: "nothing") } } }
        }
        func wait(_ screen: Screen, for text: String) async { for _ in 0..<200 where screen.texts != [text] { try? await Task.sleep(nanoseconds: 5_000_000); screen.session.update() } }
        let good = words(file), bad = words(file.appendingPathExtension("no"))
        #expect(good.texts == ["nothing"] && words(nil).texts == ["nothing"])
        await wait(good, for: "picture")
        await wait(bad, for: "error")
        #expect(good.texts == ["picture"] && bad.texts == ["error"])
    }

    @Test func sharingByTitle() {
        let screen = Screen { VStack { ShareLink("Send", item: "text", preview: SharePreview("Notes")); ShareLink(item: URL(string: "https://example.com")!) } }
        #expect(screen.texts.contains("共享…"))
        screen.send("onTap", to: "Send")
        #expect(screen.backend.handedOver.map(\.name) == ["Notes.txt"] && screen.backend.handedOver.map(\.content) == ["text"])
        screen.send("onTap", to: "共享…")
        #expect(screen.backend.handedOver.last?.name == "example.com.txt" && screen.backend.handedOver.last?.content == "https://example.com")
        #expect(screen.backend.openedURLs.isEmpty && screen.backend.handedOver.allSatisfy(\.shares), "It does not leave the app")
        let both = Screen { ShareLink("Send", items: ["a", "b"], subject: Text(verbatim: "Two"), message: Text(verbatim: "Look")) }
        both.send("onTap", to: "Send")
        #expect(both.backend.handedOver.map(\.name) == ["Two.txt"] && both.backend.handedOver.map(\.content) == ["Look\na\nb"])
    }

    @Test func anItemOfTheAppIsSharedAsTheFileThatItSays() async throws {
        let screen = Screen { ShareLink("Send", item: Note(text: "hello"), preview: SharePreview("Note")) }
        screen.send("onTap", to: "Send")
        for _ in 0..<500 where screen.backend.handedOver.isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(screen.backend.handedOver.map(\.name) == ["note.txt"] && screen.backend.handedOver.map(\.content) == ["hello"] && screen.backend.handedOver.allSatisfy(\.shares))
    }

    @Test func renaming() {
        struct Named: View { @State var count = 0; var body: some View { VStack { RenameButton(); Text(verbatim: "\(count)") }.renameAction { count += 1 } } }
        let screen = Screen { Named() }
        screen.send("onTap", to: "重命名")
        #expect(screen.texts.last == "1")
        #expect(Screen { RenameButton().environment(\.locale, Locale(identifier: "en")) }.texts == ["Rename"])
    }
}
private struct Note: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation { DataRepresentation(exportedContentType: .plainText) { Data($0.text.utf8) }.suggestedFileName("note.txt") }
}
