import Foundation
import Testing
@testable import SwiftUI

@MainActor final class Log { var lines: [String] = [] }

private struct Counter: View {
    let name: String
    @State private var count = 0
    var body: some View { Button("\(name) \(count)") { count += 1 } }
}

@Observable @MainActor private final class Model { var name = "one"; var other = 0 }

@MainActor struct StateTests {
    @Test func aTapChangesOnlyWhatShowsIt() {
        let screen = Screen { VStack { Counter(name: "a"); Counter(name: "b") } }
        screen.send("onTap", to: "a 0")
        #expect(screen.texts == ["a 1", "b 0"])
        #expect(screen.backend.created == 0 && screen.backend.destroyed == 0)
    }

    @Test func oneValueAtTwoPlacesHasTwoStates() {
        let one = Counter(name: "x")
        let screen = Screen { HStack { one; one.padding() } }
        screen.send("onTap", to: "x 0")
        #expect(screen.texts == ["x 1", "x 0"])
    }

    @Test func stateGoesWithTheElementOfAList() {
        struct List: View {
            @State var names = ["a", "b", "c"]
            var body: some View { VStack { Button("turn") { names = ["c", "a"] }; ForEach(names, id: \.self) { Counter(name: $0) } } }
        }
        let screen = Screen { List() }
        screen.send("onTap", to: "c 0")
        screen.send("onTap", to: "turn")
        #expect(screen.texts == ["turn", "c 1", "a 0"])
        #expect(screen.backend.created == 0)
        // In the order of the list on the screen as well.
        #expect(screen.text("c 1").minY < screen.text("a 0").minY)
    }

    /// A view builder's kind of several views, made by hand.
    @Test func aTupleOfViewsIsThoseViews() {
        struct Either: View {
            @Binding var isFirst: Bool
            var body: some View {
                HStack { TupleView<(Text?, Color?)>(isFirst ? (Text("a"), nil) : (nil, Color.red)) }
                TupleView((Text("b"), VStack { Text("c") }))
                TupleView(Text("d"))
            }
        }
        var isFirst = true
        let screen = Screen { VStack { Either(isFirst: Binding(get: { isFirst }, set: { isFirst = $0 })); Button("turn") { isFirst.toggle() } } }
        #expect(screen.texts == ["a", "b", "c", "d", "turn"] && screen.boxes(.red).isEmpty)
        let other = Screen { VStack { Either(isFirst: .constant(false)) } }
        #expect(other.texts == ["b", "c", "d"] && other.boxes(.red).count == 1)
    }
    @Test func aBranchBeginsAnew() {
        struct Switcher: View {
            @State var isFirst = true
            var body: some View { VStack { Button("switch") { isFirst.toggle() }; if isFirst { Counter(name: "yes") } else { Counter(name: "no") } } }
        }
        let screen = Screen { Switcher() }
        screen.send("onTap", to: "yes 0")
        screen.send("onTap", to: "switch")
        #expect(screen.texts == ["switch", "no 0"])
        screen.send("onTap", to: "switch")
        #expect(screen.texts == ["switch", "yes 0"])
    }

    @Test func bindingsWriteThrough() {
        struct Parent: View {
            @State var isOn = false
            var body: some View { VStack { Toggle("t", isOn: $isOn); Text(verbatim: isOn ? "on" : "off") } }
        }
        let screen = Screen { Parent() }
        let toggle = screen.all.first { $0.attributes["onTap"] != nil }!
        screen.session.event(element: toggle.id, name: "onTap", arguments: "[{}]")
        screen.session.update()
        #expect(screen.texts.contains("on"))
        #expect(screen.backend.animated.contains("view.left"), "The knob moves over")
        #expect(screen.backend.created == 0)
    }

    @Test func observableObjectsAreFollowedByProperty() {
        let model = Model(), log = Log()
        struct Reader: View {
            let model: Model, log: Log
            var body: some View { let _ = log.lines.append("body"); Text(model.name) }
        }
        let screen = Screen { Reader(model: model, log: log) }
        model.other = 5
        screen.session.update()
        #expect(log.lines.count == 1)
        model.name = "two"
        screen.session.update()
        #expect(screen.texts == ["two"])
    }

    @Test func environmentReachesDownAndChanges() {
        struct Probe: View { @Environment(\.isEnabled) var isEnabled; var body: some View { Text(verbatim: isEnabled ? "enabled" : "disabled") } }
        struct Parent: View {
            @State var isOff = false
            var body: some View { VStack { Button("flip") { isOff.toggle() }; Probe().disabled(isOff) } }
        }
        let screen = Screen { Parent() }
        #expect(screen.texts.contains("enabled"))
        screen.send("onTap", to: "flip")
        #expect(screen.texts.contains("disabled"))
    }

    @Test func aDisabledButtonHearsNothing() {
        let screen = Screen { Counter(name: "a").disabled(true) }
        #expect(!screen.all.contains { $0.attributes["onTap"] != nil })
        // Nor does what lies behind it.
        #expect(screen.all.contains { $0.attributes["onTouch"] != nil })
    }

    @Test func appearChangeAndDisappearInOrder() {
        let log = Log()
        struct Child: View {
            let log: Log; let value: Int
            var body: some View {
                Text(verbatim: "child").onAppear { log.lines.append("appear") }.onDisappear { log.lines.append("disappear") }
                    .onChange(of: value) { old, new in log.lines.append("\(old)>\(new)") }
            }
        }
        struct Parent: View {
            let log: Log
            @State var value = 1
            var body: some View { VStack { Button("next") { value += 1 }; if value < 3 { Child(log: log, value: value) } } }
        }
        let screen = Screen { Parent(log: log) }
        screen.send("onTap", to: "next")
        screen.send("onTap", to: "next")
        #expect(log.lines == ["appear", "1>2", "disappear"])
    }

    @Test func modifiersOfTheAppHaveState() {
        struct Tapped: ViewModifier {
            @State var taps = 0
            func body(content: Content) -> some View { VStack { content; Button("taps \(taps)") { taps += 1 } } }
        }
        let screen = Screen { Text(verbatim: "content").modifier(Tapped()) }
        screen.send("onTap", to: "taps 0")
        #expect(screen.texts == ["content", "taps 1"])
    }

    @Test func atRestNothingIsSent() {
        let screen = Screen { Counter(name: "a") }
        let batches = screen.backend.batches
        screen.session.update()
        screen.session.resize(CGSize(width: 200, height: 400))
        screen.session.update()
        #expect(screen.backend.batches == batches)
    }

    @Test func aTextFieldAndItsTextAgree() {
        struct Form: View { @State var name = ""; var body: some View { VStack { TextField("name", text: $name); Text(verbatim: "hello \(name)") } } }
        let screen = Screen { Form() }
        let field = screen.all.first { $0.name == "textfield" }!
        screen.session.event(element: field.id, name: "onChange", arguments: #"[{"text":"凯"}]"#)
        screen.session.update()
        #expect(screen.texts == ["凯", "hello 凯"])
    }

    @Test func aSliderFollowsTheFinger() {
        struct Sliding: View { @State var value = 0.0; var body: some View { VStack { Slider(value: $value, in: 0...10, step: 1); Text(verbatim: "\(Int(value))") } } }
        let screen = Screen { Sliding() }
        let track = screen.all.first { $0.attributes["onTouch"] != nil }!
        for (x, state) in [(19, 0), (100, 1)] { screen.session.event(element: track.id, name: "onTouch", arguments: #"[{"x":\#(x),"y":5,"state":\#(state)}]"#); screen.session.update() }
        screen.session.update()
        #expect(screen.texts == ["5"])
    }
}
