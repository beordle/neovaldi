import Foundation
import Testing
@testable import SwiftUI

/// What is done to an app without a finger: by a screen reader, by a voice and by the keys.
@MainActor struct AssistedUseTests {
    @MainActor final class Log { var lines: [String] = []; func callAsFunction(_ line: String) { lines.append(line) } }
    /// The elements that something is said of beside their attributes, and that.
    private func details(_ screen: Screen) -> [String] { screen.backend.details.sorted { $0.key < $1.key }.map(\.value) }
    /// The control that is called so, or else the text.
    private func element(_ screen: Screen, _ name: String) -> UInt32 {
        let all = screen.all
        return (all.first { $0.attributes["accessibilityCategory"] != nil && $0.attributes["accessibilityLabel"] as? String == name } ?? all.first { $0.attributes["accessibilityLabel"] as? String == name || $0.attributes["value"] as? String == name })!.id
    }
    @discardableResult private func press(_ screen: Screen, _ name: String, _ modifiers: EventModifiers = [], _ phase: KeyPress.Phases = .down) -> Bool {
        defer { screen.session.update() }
        return screen.session.key(name, characters: name.count == 1 ? name : "", modifiers: modifiers, phase: phase)
    }

    // MARK: Actions

    @Test func actionsAreDoneByName() {
        let log = Log()
        let screen = Screen {
            VStack {
                Text("row").accessibilityAction { log("open") }.accessibilityAction(named: "delete") { log("delete") }.accessibilityAction(named: Text("mark")) { log("mark") }
                Button("b") { log("b") }.accessibilityAction(named: "more" as String) { log("more") }
            }.accessibilityAction(.escape) { log("escape") }
        }
        let row = element(screen, "row"), button = element(screen, "b")
        #expect(screen.backend.nodes[row]!.attributes["accessibilityCategory"] as? String == "button")
        #expect(screen.backend.details[row] == #"{"actions":["delete","mark"],"activates":true}"# && screen.backend.details[button] == #"{"actions":["more"]}"#)
        #expect(screen.session.perform(.activate, on: row) && screen.session.perform(.named, on: row, index: 1) && screen.session.perform(.named, on: button) && screen.session.perform(.escape, on: button))
        // A press of the button is the engine's, and there is no such action.
        #expect(!screen.session.perform(.activate, on: button) && !screen.session.perform(.named, on: row, index: 2) && !screen.session.perform(.increment, on: row) && !screen.session.perform(.named, on: 9999))
        #expect(log.lines == ["open", "mark", "more", "escape"])
    }
    @Test func actionsOfAViewAreItsButtons() {
        struct Actions: View {
            @State var isMarked = false
            let log: Log
            var body: some View {
                Text("mail").accessibilityActions {
                    Button(isMarked ? "unmark" : "mark") { isMarked.toggle() }
                    if isMarked { Button("move", systemImage: "folder") { log("move") } }
                    Button("no") {}.disabled(true)
                }.accessibilityAction(action: { log("labeled") }) { Label("reply", systemImage: "star") }
            }
        }
        let log = Log(), screen = Screen { Actions(log: log) }, mail = element(screen, "mail")
        #expect(screen.backend.details[mail] == #"{"actions":["mark","reply"]}"# && screen.texts == ["mail"])
        #expect(screen.session.perform(.named, on: mail, index: 0))
        screen.session.update()
        #expect(screen.backend.details[mail] == #"{"actions":["unmark","move","reply"]}"#)
        #expect(screen.session.perform(.named, on: mail, index: 1) && screen.session.perform(.named, on: mail, index: 2) && log.lines == ["move", "labeled"])
    }
    @Test func whatIsOutOfUseHasNoActions() {
        let screen = Screen { Text("a").accessibilityAction {}.accessibilityAdjustableAction { _ in }.accessibilityHeading(.h3).disabled(true) }
        #expect(details(screen) == [#"{"level":3}"#])
    }
    @Test func aValueGoesUpAndDown() {
        struct Rating: View {
            @State var stars = 3
            var body: some View { HStack { ForEach(0..<stars, id: \.self) { _ in Color.red } }.accessibilityElement().accessibilityLabel("rating").accessibilityValue("\(stars)").accessibilityAdjustableAction { stars += $0 == .increment ? 1 : -1 } }
        }
        let screen = Screen { Rating() }, rating = element(screen, "rating")
        #expect(screen.backend.nodes[rating]!.attributes["accessibilityCategory"] as? String == "input" && screen.backend.details[rating] == #"{"adjusts":true}"#)
        #expect(screen.session.perform(.increment, on: rating) && screen.session.perform(.increment, on: rating) && screen.session.perform(.decrement, on: rating))
        screen.session.update()
        #expect(screen.backend.nodes[rating]!.attributes["accessibilityValue"] as? String == "4")
    }
    @Test func aSliderGoesByItsSteps() {
        struct Sliders: View {
            @State var level = 0.5
            @State var count = 2.0
            let log: Log
            var body: some View { VStack { Slider(value: $level) { Text("level") } onEditingChanged: { log("\($0)") }; Slider(value: $count, in: 0...4, step: 2) { Text("count") } } }
        }
        let log = Log(), screen = Screen { Sliders(log: log) }
        func value(_ name: String) -> String? { screen.backend.nodes[element(screen, name)]!.attributes["accessibilityValue"] as? String }
        #expect(screen.session.perform(.increment, on: element(screen, "level")) && screen.session.perform(.increment, on: element(screen, "count")) && screen.session.perform(.increment, on: element(screen, "count")))
        screen.session.update()
        #expect(value("level") == "60%" && value("count") == "100%" && log.lines == ["true", "false"])
    }

    // MARK: What is said

    @Test func moreIsSaidThanTheEngineKnows() {
        let key = AccessibilityCustomContentKey("Age")
        #expect(details(Screen { Text("t").accessibilityHeading(.h2).accessibilityInputLabels(["a", "b"]).accessibilityCustomContent(key, "3").accessibilityCustomContent(key, "4", importance: .high).accessibilityCustomContent("Color", "red") })
            == [#"{"important":[["Age","4"]],"inputLabels":["a","b"],"level":2,"notes":[["Color","red"]]}"#])
        #expect(details(Screen { Text("t").accessibilityCustomContent(key, "3").accessibilityCustomContent(key, nil as Text?) }).isEmpty)
        #expect(details(Screen { Text("t").accessibilityHeading(.unspecified).accessibilityInputLabels(["a"], isEnabled: false) }).isEmpty)
        #expect(details(Screen { Color.red.frame(width: 40, height: 20).accessibilityLabel("c").accessibilityActivationPoint(UnitPoint(x: 0.25, y: 0.5)).accessibilityRespondsToUserInteraction() }) == [#"{"point":[10,10],"responds":true}"#])
    }
    @Test func whatIsSaidIsTakenBack() {
        struct Changing: View {
            @State var isTitle = true
            var body: some View { Button("turn") { isTitle.toggle() }; if isTitle { Text("a").accessibilityHeading(.h1) } }
        }
        let screen = Screen { VStack { Changing() } }
        #expect(details(screen) == [#"{"level":1}"#])
        screen.send("onTap", to: "turn")
        #expect(details(screen).isEmpty)
    }
    @Test func anotherViewIsReadInstead() {
        struct Knob: View {
            @State var isOn = false
            var body: some View { Text("seen \(isOn ? 1 : 0)").accessibilityRepresentation { Toggle("knob", isOn: $isOn); Button("reset") { isOn = false } } }
        }
        let screen = Screen { Knob() }, knob = element(screen, "knob")
        // The engine has no control that a touch does not get to: the page is told what it is.
        #expect(screen.backend.nodes[knob]!.attributes["accessibilityCategory"] as? String == "view" && screen.backend.details[knob] == #"{"activates":true,"role":"checkbox"}"# && screen.texts.first == "seen 0")
        #expect(screen.session.perform(.activate, on: knob))
        screen.session.update()
        #expect(screen.texts.first == "seen 1" && screen.backend.nodes[knob]!.attributes["accessibilityStateSelected"] as? Bool == true)
        #expect(screen.session.perform(.activate, on: element(screen, "reset")))
        screen.session.update()
        #expect(screen.texts.first == "seen 0")
    }
    @Test func theSystemSaysWhatIsUsed() {
        struct Said: View {
            @Environment(\.accessibilityDifferentiateWithoutColor) var signs
            @Environment(\.accessibilityVoiceOverEnabled) var reader
            @Environment(\.accessibilityEnabled) var isAssisted
            @Environment(\.accessibilityPlayAnimatedImages) var plays
            var body: some View { Text(verbatim: "\(signs) \(reader) \(isAssisted) \(plays)") }
        }
        let screen = Screen { VStack { Said(); Said().environment(\.accessibilityEnabled, true) } }
        #expect(screen.texts == ["false false false true", "false false true true"])
        var wishes = HostPreferences()
        (wishes.lacksColors, wishes.isAssisted, wishes.reducesMotion) = (true, true, true)
        screen.session.setPreferences(wishes)
        screen.session.update()
        #expect(screen.texts[0] == "true true true false")
    }

    // MARK: Focus

    @Test func aReaderSaysWhereItIsAndIsSentElsewhere() {
        struct Page: View {
            @AccessibilityFocusState var isAtTop: Bool
            @AccessibilityFocusState var row: Int?
            var body: some View {
                Text("top").accessibilityFocused($isAtTop)
                ForEach(1..<3) { Text(verbatim: "row \($0)").accessibilityFocused($row, equals: $0) }
                Text(verbatim: "at \(isAtTop) \(row ?? 0)")
                Button("go") { row = 2 }
            }
        }
        let screen = Screen { VStack { Page() } }, top = element(screen, "top"), second = element(screen, "row 2")
        #expect(screen.backend.details[top] == #"{"tellsFocus":true}"#)
        screen.session.focus(on: top)
        screen.session.update()
        #expect(screen.texts.contains("at true 0"))
        screen.send("onTap", to: "go")
        #expect(screen.backend.details[second] == #"{"focused":true,"tellsFocus":true}"#)
        screen.session.focus(on: second)
        screen.session.update()
        #expect(screen.texts.contains("at false 2"))
        screen.session.focus(on: nil)
        screen.session.update()
        #expect(screen.texts.contains("at false 0") && screen.backend.details[second] == #"{"tellsFocus":true}"#)
    }

    // MARK: Keys

    @Test func theFocusedViewHearsTheKeysFirst() {
        struct Board: View {
            @FocusState var isFocused: Bool
            let log: Log
            struct Inner: View { @Environment(\.isFocused) var isFocused; var body: some View { Text(verbatim: "in \(isFocused)") } }
            var body: some View {
                Inner().focusable().focused($isFocused)
                    .onKeyPress(.upArrow) { log("up"); return .handled }
                    .onKeyPress(characters: .decimalDigits, phases: .all) { log("\($0.phase) \($0.characters)"); return .ignored }
                    .onKeyPress { log("any \($0.key.name)"); return $0.key == "3" ? .handled : .ignored }
                Text(verbatim: "focus \(isFocused)")
                Button("go") { isFocused = true }
            }
        }
        let log = Log(), screen = Screen { VStack { Board(log: log) } }
        #expect(!press(screen, "ArrowUp") && log.lines.isEmpty)
        screen.send("onTap", to: "go")
        let board = screen.backend.details.first { $0.value.contains("focused") }!
        #expect(board.value == #"{"focused":true,"hearsKeys":true,"tellsFocus":true}"# && screen.backend.nodes[board.key]!.attributes["accessibilityCategory"] as? String == "input")
        screen.session.focus(on: board.key)
        screen.session.update()
        #expect(screen.texts.prefix(2) == ["in true", "focus true"])
        #expect(press(screen, "ArrowUp") && press(screen, "3") && !press(screen, "4", [], .up) && !press(screen, "Shift", .shift) && !press(screen, "A", .shift))
        #expect(log.lines == ["up", "[down] 3", "any 3", "[up] 4", "any a"])
        screen.session.focus(on: nil)
        screen.session.update()
        #expect(screen.texts.prefix(2) == ["in false", "focus false"] && !press(screen, "ArrowUp"))
    }
    @Test func shortcutsPressControls() {
        struct Page: View {
            @State var isOn = false
            @State var isShown = false
            @State var name = ""
            let log: Log
            var body: some View {
                Button("save") { log("save") }.keyboardShortcut("s")
                Button("second") { log("second") }.keyboardShortcut("s")
                Button("plus") { log("plus") }.keyboardShortcut("+")
                Button("off") { log("off") }.keyboardShortcut("o").disabled(true)
                Button("done") { log("done") }.keyboardShortcut(.defaultAction)
                Button("none") { log("none") }.keyboardShortcut(nil).keyboardShortcut("n")
                Toggle("t", isOn: $isOn).keyboardShortcut("t", modifiers: [.command, .shift])
                TextField("name", text: $name)
                Button("sheet") { isShown = true }.sheet(isPresented: $isShown) { Button("close") { isShown = false }.keyboardShortcut(.cancelAction) }
            }
        }
        let log = Log(), screen = Screen { VStack { Page(log: log) } }
        #expect(screen.backend.details[element(screen, "save")] == #"{"shortcut":"Meta+S"}"#)
        #expect(press(screen, "s", .command) && press(screen, "+", [.command, .shift]) && press(screen, "Enter") && press(screen, "T", [.command, .shift]))
        #expect(!press(screen, "s") && !press(screen, "s", [.command, .shift]) && !press(screen, "o", .command) && !press(screen, "n", .command) && !press(screen, "s", .command, .up) && !press(screen, "s", .command, .repeat))
        #expect(log.lines == ["save", "plus", "done"] && screen.all.contains { $0.attributes["accessibilityCategory"] as? String == "checkbox" && $0.attributes["accessibilityStateSelected"] as? Bool == true })
        // Return presses the button that has the focus, and is a field's own.
        screen.session.focus(on: element(screen, "save"))
        #expect(!press(screen, "Enter"))
        screen.session.focus(on: nil)
        let field = screen.all.first { $0.name == "textfield" }!
        screen.session.event(element: field.id, name: "onEditBegin", arguments: "[{}]")
        screen.session.update()
        #expect(!press(screen, "Enter") && press(screen, "s", .command))
        screen.send("onTap", to: "sheet")
        screen.settle()
        // What is behind a sheet is out of reach.
        #expect(!press(screen, "s", .command) && press(screen, "Escape"))
        screen.settle()
        #expect(!screen.texts.contains("close") && press(screen, "s", .command))
    }
    @Test func shortcutsTurnWithTheLines() {
        let log = Log(), button = Button("next") { log("next") }.keyboardShortcut(.rightArrow)
        let screen = Screen { button.environment(\.layoutDirection, .rightToLeft) }
        #expect(!press(screen, "ArrowRight", .command) && press(screen, "ArrowLeft", .command))
        #expect(press(Screen { button }, "ArrowRight", .command) && log.lines == ["next", "next"])
    }
    @Test func anAppHasCommands() {
        struct Own: Commands {
            @FocusedValue(\.title) var title
            let log: Log
            var body: some Commands {
                CommandGroup(replacing: .newItem) { Button("new") { log("new \(title ?? "")") }.keyboardShortcut("n") }
                if title != nil { CommandMenu("Row") { Button("remove") { log("remove") }.keyboardShortcut(.delete, modifiers: []); Divider() } }
            }
        }
        struct Page: View { @State var title: String?; var body: some View { Button("select") { title = "a" }; if let title { Text(verbatim: title).focusedSceneValue(\.title, title) } } }
        let log = Log(), scene = WindowGroup { VStack { Page() } }.commands { Own(log: log); EmptyCommands() }.commands { CommandMenu("Go") { Button("up") { log("up") }.keyboardShortcut(.upArrow) } }
        let screen = Screen { scene._root() }
        #expect(press(screen, "n", .command) && !press(screen, "Backspace") && press(screen, "ArrowUp", .command))
        screen.send("onTap", to: "select")
        #expect(press(screen, "n", .command) && press(screen, "Backspace") && screen.texts == ["select", "a"])
        #expect(log.lines == ["new ", "up", "new a", "remove"])
    }

    // MARK: Pointers

    @Test func aPointerIsFollowedWhileItIsOverAView() {
        var phases: [HoverPhase] = []
        let screen = Screen(CGSize(width: 200, height: 200)) { ScrollView { Color.red.frame(width: 100, height: 40).padding(.top, 20).onContinuousHover { phases.append($0) }.onContinuousHover(coordinateSpace: .global) { if case .active(let at) = $0 { phases.append(.active(at)) } } } }
        screen.session.hover(at: CGPoint(x: 60, y: 30))
        #expect(phases.isEmpty)
        func tell(_ isOver: Bool) {
            // The engine tells the innermost.
            for node in screen.all.filter({ $0.attributes["onHoverChange"] != nil }).suffix(1) { screen.session.event(element: node.id, name: "onHoverChange", arguments: "[{\"hovered\": \(isOver)}]") }
        }
        tell(true)
        #expect(Set(phases.map { "\($0)" }) == ["\(HoverPhase.active(CGPoint(x: 10, y: 30)))", "\(HoverPhase.active(CGPoint(x: 60, y: 30)))"])
        phases = []
        screen.session.hover(at: CGPoint(x: 61, y: 35))
        #expect(phases.contains(.active(CGPoint(x: 11, y: 35))) && phases.contains(.active(CGPoint(x: 61, y: 35))) && phases.count == 2)
        phases = []
        tell(false)
        screen.session.update()
        screen.session.hover(at: CGPoint(x: 150, y: 150))
        #expect(phases == [.ended])
    }
    @Test func aPointerIsOverAViewAndWhatIsAroundIt() {
        let log = Log(), screen = Screen { VStack { Text("a").onHover { log("a \($0)") }; Text("b").onHover { log("b \($0)") } }.onHover { log("all \($0)") } }
        func tell(_ index: Int, _ isOver: Bool) {
            let hearers = screen.all.filter { $0.attributes["onHoverChange"] != nil }.map(\.id).sorted()
            screen.session.event(element: hearers[index], name: "onHoverChange", arguments: "[{\"hovered\": \(isOver)}]")
        }
        tell(1, true)
        #expect(log.lines == ["a true", "all true"])
        log.lines = []
        // From one to the other the one around both is not left.
        tell(1, false)
        tell(2, true)
        screen.session.update()
        #expect(log.lines == ["a false", "b true"])
        log.lines = []
        tell(2, false)
        screen.session.update()
        #expect(Set(log.lines) == ["b false", "all false"])
    }
    @Test func helpIsWhatAScreenReaderSaysLast() {
        let screen = Screen { Button("a") {}.help("does a").help(Text(verbatim: "does more")) }
        #expect(screen.backend.nodes[element(screen, "a")]!.attributes["accessibilityHint"] as? String == "does more")
    }
}
