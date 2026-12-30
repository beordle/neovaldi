import Foundation
import Testing
@testable import SwiftUI

/// Pickers, menus, buttons and the containers of controls, each in all of its styles.
@MainActor struct StyleTests {
    private struct Holder<Value, Content: View>: View {
        @State var value: Value
        @ViewBuilder let content: (Binding<Value>) -> Content
        var body: some View { VStack { content($value); Text(verbatim: "= \(value)") } }
    }
    private func screen<Value, V: View>(_ value: Value, _ size: CGSize = CGSize(width: 390, height: 1600), @ViewBuilder _ content: @escaping (Binding<Value>) -> V) -> Screen {
        Screen(size) { Holder(value: value, content: content) }
    }
    private func category(_ screen: Screen, _ category: String) -> [RecordingBackend.Node] { screen.all.filter { $0.attributes["accessibilityCategory"] as? String == category } }

    // MARK: Pickers

    @Test func inlineChoicesAreRowsOfTheForm() {
        let screen = screen("b") { value in Form { Picker("Kind", selection: value) { ForEach(["a", "b"], id: \.self) { Text(verbatim: "row \($0)") } }.pickerStyle(.inline) } }
        #expect(screen.texts == ["Kind", "row a", "row b", "= b"])
        let rows = category(screen, "button")
        #expect(rows.map { $0.attributes["accessibilityLabel"] as? String } == ["row a", "row b"] && rows.map { $0.attributes["accessibilityStateSelected"] as? Bool } == [false, true])
        screen.send("onTap", to: "row a")
        #expect(screen.texts.last == "= a")
    }

    @Test func aWheelOfChoices() {
        let screen = screen(1) { Picker("Count", selection: $0) { ForEach(0..<9) { Text(verbatim: "\($0) pieces") } }.pickerStyle(.wheel) }
        let wheel = category(screen, "input")[0]
        #expect(wheel.attributes["accessibilityLabel"] as? String == "Count" && wheel.attributes["accessibilityValue"] as? String == "1 pieces" && wheel.place.height == 216)
        screen.session.event(element: wheel.id, name: "onScroll", arguments: #"[{"y":128}]"#)
        screen.session.event(element: wheel.id, name: "onDragEnd", arguments: #"[{"y":128,"velocityY":0}]"#)
        screen.session.update()
        #expect(screen.texts.last == "= 4")
    }

    @Test func anOptionalAndItsValueAreOneChoice() {
        let screen = screen(Optional("a")) { Picker("Kind", selection: $0) { Text(verbatim: "none").tag(String?.none); ForEach(["a", "b"], id: \.self) { Text(verbatim: "is \($0)").tag(Optional($0)) } }.pickerStyle(.segmented) }
        #expect(category(screen, "radio").map { $0.attributes["accessibilityStateSelected"] as? Bool } == [false, true, false])
        screen.send("onTap", to: "none")
        #expect(screen.texts.last == "= nil")
        screen.send("onTap", to: "is b")
        #expect(screen.texts.last == #"= Optional("b")"#)
    }

    @Test func aPickerForSeveralThings() {
        struct Several: View {
            struct Thing { var kind: Int }
            @State var things = [Thing(kind: 0), Thing(kind: 1)]
            var body: some View {
                VStack {
                    Picker("Kind", sources: $things, selection: \.kind) { ForEach(0..<2) { Text(verbatim: "kind \($0)") } }.pickerStyle(.segmented)
                    Text(verbatim: things.map { "\($0.kind)" }.joined())
                }
            }
        }
        let screen = Screen(CGSize(width: 390, height: 400)) { Several() }
        #expect(category(screen, "radio").allSatisfy { $0.attributes["accessibilityStateSelected"] as? Bool == false })
        screen.send("onTap", to: "kind 1")
        #expect(screen.texts.last == "11")
    }

    @Test func aPageOfChoicesClosesAfterOne() {
        struct Settings: View {
            @State var kind = 0
            var body: some View { NavigationStack { Form { Picker("Kind", selection: $kind) { ForEach(0..<2) { Text(verbatim: "kind \($0)") } }.pickerStyle(.navigationLink) }.navigationTitle("Settings") } }
        }
        let screen = Screen(CGSize(width: 390, height: 800)) { Settings() }
        #expect(screen.texts.filter { $0.hasPrefix("kind") } == ["kind 0"])
        screen.send("onTap", to: "Kind")
        #expect(screen.texts.contains("kind 1"))
        screen.send("onTap", to: "kind 1")
        #expect(screen.texts.filter { $0.hasPrefix("kind") } == ["kind 1"], "\(screen.texts)")
    }

    // MARK: Menus

    @Test func aMenuHoldsControls() {
        struct Tools: View {
            @State var isOn = false
            @State var size = 1
            @State var done = ""
            var body: some View {
                VStack {
                    Menu("Tools") {
                        ControlGroup { Button("Cut", systemImage: "scissors") { done += "cut " }; Button("Copy", systemImage: "doc.on.doc") {} }
                        Toggle("Grid", isOn: $isOn)
                        Picker("Size", selection: $size) { Text(verbatim: "small").tag(0); Text(verbatim: "large").tag(1) }.pickerStyle(.menu)
                        Button("Count", systemImage: "plus") { done += "+" }.menuActionDismissBehavior(.disabled)
                    }
                    Text(verbatim: "\(isOn) \(size) \(done)")
                }
            }
        }
        let screen = Screen(CGSize(width: 390, height: 800)) { Tools() }
        screen.send("onTap", to: "Tools")
        #expect(["Cut", "Copy", "Grid", "Size", "large", "Count"].allSatisfy(screen.texts.contains))
        #expect(screen.text("Cut").midY == screen.text("Copy").midY, "In one row")
        screen.send("onTap", to: "Count")
        screen.send("onTap", to: "Count")
        #expect(screen.texts.contains("false 1 ++") && screen.texts.contains("Grid"), "It stays open")
        screen.send("onTap", to: "Size")
        screen.send("onTap", to: "small")
        #expect(screen.texts.contains("false 0 ++") && !screen.texts.contains("Grid"), "Both are closed: \(screen.texts)")
        screen.send("onTap", to: "Tools")
        screen.send("onTap", to: "Grid")
        #expect(screen.texts.contains("true 0 ++") && !screen.texts.contains("Cut"))
    }

    @Test func aMenuWithAnActionOfItsOwn() {
        let screen = screen(0) { value in Menu("Add") { Button("Other") {} } primaryAction: { value.wrappedValue += 1 } }
        screen.send("onTap", to: "Add")
        #expect(screen.texts == ["Add", "= 1"])
        screen.send("onLongPress", to: "Add")
        #expect(screen.texts.contains("Other"))
    }

    // MARK: Buttons

    @Test func buttonsHaveTheSizeOfTheirKind() {
        func pane(_ size: ControlSize, _ shape: ButtonBorderShape = .automatic, _ sizing: ButtonSizing = .automatic) -> CGSize {
            Screen(CGSize(width: 300, height: 200)) { Button("Go") {}.buttonStyle(.glass).controlSize(size).buttonBorderShape(shape).buttonSizing(sizing) }.panes[0].size
        }
        // A letter of these tests is half as wide as high.
        #expect(pane(.regular) == CGSize(width: 17 + 24, height: 17 + 14))
        #expect(pane(.large) == CGSize(width: 17 + 40, height: 17 + 28))
        #expect(pane(.regular, .circle).width == pane(.regular, .circle).height)
        #expect(pane(.regular, .automatic, .flexible).width == 300)
    }

    @Test func aStyleOfTheAppsOwn() {
        struct Loud: ButtonStyle {
            @Environment(\.isEnabled) private var isEnabled
            func makeBody(configuration: Configuration) -> some View { HStack { configuration.label; Text(verbatim: isEnabled ? "!" : "off") } }
        }
        struct Twice: PrimitiveButtonStyle { func makeBody(configuration: Configuration) -> some View { Button(configuration).onLongPressGesture { configuration.trigger() } } }
        let loud = Screen { VStack { Button("a") {}; Button("b") {}.disabled(true) }.buttonStyle(Loud()) }
        #expect(loud.texts == ["a", "!", "b", "off"])
        let twice = screen(0) { value in Button("a") { value.wrappedValue += 1 }.buttonStyle(Twice()) }
        twice.send("onTap", to: "a")
        twice.send("onLongPress", to: "a")
        #expect(twice.texts == ["a", "= 2"])
    }

    @Test func aFormInAStyleOfTheAppsOwn() {
        struct Framed: FormStyle {
            @Environment(\.colorScheme) var scheme
            func makeBody(configuration: Configuration) -> some View { VStack { Text(verbatim: scheme == .dark ? "dark" : "light"); Form(configuration) } }
        }
        let rows = screen(0) { _ in Form { Section("a") { Text("b") } }.formStyle(.grouped) }, plain = screen(0) { _ in Form { Section("a") { Text("b") } } }
        #expect(rows.text("b") == plain.text("b"))
        #expect(screen(0) { _ in Form { Text("b") }.formStyle(Framed()) }.texts == ["light", "b", "= 0"])
        #expect(screen(0) { _ in Form { Text("b") }.formStyle(Framed()).formStyle(.automatic) }.texts == ["light", "b", "= 0"])
    }
    @Test func theAccentIsTheTint() {
        let screen = Screen { VStack { Color.accentColor.frame(height: 10); Color.accentColor.frame(height: 20).accentColor(.red).tint(.green).accentColor(.green); Rectangle().fill(.tint).frame(height: 30).accentColor(.orange).tint(.pink) } }
        #expect(screen.boxes(.blue).map(\.height) == [10] && screen.boxes(.red).map(\.height) == [20] && screen.boxes(.orange).map(\.height) == [30])
        // Nil is what is around the view.
        let inherited = Screen { VStack { VStack { Color.accentColor.frame(height: 10).accentColor(nil) }.accentColor(.red); VStack { Rectangle().fill(.tint).frame(height: 20).accentColor(nil) }.tint(.green) } }
        #expect(inherited.boxes(.red).map(\.height) == [10] && inherited.boxes(.green).map(\.height) == [20])
    }
    @Test func aRoleHasAName() {
        let screen = Screen { VStack { Button(role: .close) {}; Button(role: .confirm) {}; Button(role: .cancel) {} } }
        #expect(category(screen, "button").map { $0.attributes["accessibilityLabel"] as? String } == ["关闭", "完成", "取消"], "\(screen.texts)")
    }

    // MARK: Containers

    @Test func aStyleMayDrawTheControlAgain() {
        struct Framed: GroupBoxStyle { func makeBody(configuration: Configuration) -> some View { VStack { Text(verbatim: "frame"); GroupBox(configuration) } } }
        struct Marked: LabeledContentStyle { func makeBody(configuration: Configuration) -> some View { HStack { Text(verbatim: ">"); LabeledContent(configuration) } } }
        struct Shut: DisclosureGroupStyle { func makeBody(configuration: Configuration) -> some View { VStack { Button(configuration.isExpanded ? "shut" : "open") { configuration.isExpanded.toggle() }; if configuration.isExpanded { configuration.content } } } }
        let screen = Screen(CGSize(width: 390, height: 800)) {
            VStack {
                GroupBox("a") { GroupBox("b") { Text(verbatim: "c") } }.groupBoxStyle(Framed())
                LabeledContent("d", value: "e").labeledContentStyle(Marked())
                DisclosureGroup("f") { DisclosureGroup("g") { Text(verbatim: "h") } }.disclosureGroupStyle(Shut())
            }
        }
        #expect(screen.texts == ["frame", "a", "frame", "b", "c", ">", "d", "e", "open"], "\(screen.texts)")
        screen.send("onTap", to: "open")
        #expect(Array(screen.texts.suffix(2)) == ["shut", "open"])
    }

    @Test func aGroupOfControlsIsOneCapsule() {
        let screen = Screen(CGSize(width: 390, height: 100)) { ControlGroup { Button("ab") {}; Button("cd") {}; Button("ef") {} } }
        #expect(screen.boxes(.fill).contains { $0.size == CGSize(width: 3 * (17 + 24), height: 31) })
        #expect(screen.boxes(.separator).count == 2)
        let menu = Screen(CGSize(width: 390, height: 600)) { ControlGroup("More") { Button("ab") {}; Button("cd") {} }.controlGroupStyle(.menu) }
        #expect(menu.texts == ["More"])
        menu.send("onTap", to: "More")
        #expect(menu.texts.contains("cd"))
    }
}
