import Foundation
import Testing
@testable import SwiftUI

@MainActor struct ControlTests {
    @Test(arguments: [
        ("plus", "plus", false, nil, false), ("trash", "trash", false, nil, false), ("star.fill", "star", true, nil, false),
        ("checkmark.circle.fill", "check", true, SymbolDrawing.Plate.circle, false), ("wifi.slash", "wifi", false, nil, true),
        ("record.circle", "record", false, nil, false), ("exclamationmark.triangle.fill", "warning", true, nil, false),
    ])
    func namesOfSymbols(_ name: String, _ icon: String, _ filled: Bool, _ plate: SymbolDrawing.Plate?, _ slashed: Bool) {
        #expect(SymbolDrawing(systemName: name) == SymbolDrawing(icon: icon, isFilled: filled, plate: plate, isSlashed: slashed))
    }
    @Test func unknownSymbolsAreNone() {
        #expect(SymbolDrawing(systemName: "no.such.symbol") == nil)
        #expect(SymbolDrawing(systemName: "") == nil)
    }
    @Test func outlinesFillTheirPlace() {
        #expect(SymbolDrawing.path("M12 5 L12 19 O 12 12 4 Z", in: CGRect(x: 0, y: 0, width: 48, height: 24)).segments == [
            .element(.move(to: CGPoint(x: 24, y: 5))), .element(.line(to: CGPoint(x: 24, y: 19))),
            .roundedRect(CGRect(x: 20, y: 8, width: 8, height: 8), CGSize(width: 4, height: 4), .circular), .element(.closeSubpath),
        ])
        for (name, outline) in iconOutlines { #expect(!SymbolDrawing.path(outline, in: CGRect(x: 0, y: 0, width: 24, height: 24)).isEmpty, "\(name)") }
    }

    @Test func theMarkOnAFilledSymbolIsSeen() {
        // A triangle with an exclamation mark, a lock with its shackle outside, four squares, a house of lines.
        let warning = SymbolDrawing.parts(iconOutlines["warning"]!)
        #expect(warning.filled.hasSuffix("Z ") && warning.lines.isEmpty && warning.onTop.hasPrefix("M12 9.8"))
        let lock = SymbolDrawing.parts(iconOutlines["lock"]!)
        #expect(lock.filled.hasPrefix("R") && lock.lines.hasPrefix("M") && lock.onTop.isEmpty)
        #expect(SymbolDrawing.parts(iconOutlines["grid"]!).filled.filter { $0 == "R" }.count == 4)
        #expect(SymbolDrawing.parts(iconOutlines["house"]!) == .init(filled: iconOutlines["house"]!))
    }
    @Test func everySymbolHasADrawing() {
        for (name, icon) in SymbolDrawing.icons { #expect(iconOutlines[icon] != nil, "\(name)") }
        #expect(SymbolDrawing(systemName: "folder.badge.gearshape")?.icon == "folder")
        #expect(SymbolDrawing(systemName: "lock.trianglebadge.exclamationmark.fill")?.icon == "lock")
        #expect(SymbolDrawing(systemName: "nothing.of.the.kind") == nil)
    }

    @Test func rowsOfAFormShareACard() {
        let screen = Screen {
            Form {
                Section("header") { Text(verbatim: "one"); Text(verbatim: "two") }
                Text(verbatim: "loose")
            }.font(.system(size: 10))
        }
        let cards = screen.boxes(.card)
        #expect(cards.map(\.height) == [88, 44])
        #expect(cards.allSatisfy { $0.minX == 16 && $0.width == 168 })
        #expect(cards[0].contains(screen.text("two")) && cards[1].contains(screen.text("loose")))
        #expect(screen.text("header").maxY <= cards[0].minY)
        #expect(screen.boxes(.separator).count == 1)
    }

    @Test func aGroupOpensWithinItsCard() {
        let screen = Screen { Form { DisclosureGroup("more") { Text(verbatim: "inside") }; Text(verbatim: "after") } }
        #expect(screen.boxes(.card)[0].height == 88)
        screen.send("onTap", to: "more")
        #expect(screen.texts == ["more", "inside", "after"])
        #expect(screen.boxes(.card)[0].height == 132)
        #expect(screen.backend.destroyed == 0)
    }

    @Test func aSectionElsewhereIsItsContent() {
        let screen = Screen { VStack { Section("header") { Text(verbatim: "one") } } }
        #expect(screen.texts == ["header", "one"])
        #expect(screen.boxes(.card).isEmpty)
    }

    @Test func segmentsChooseByTag() {
        struct Choice: View {
            @State var kind = "a"
            var body: some View {
                VStack {
                    Picker("kind", selection: $kind) { ForEach(["a", "b"], id: \.self) { Text(verbatim: "first \($0)") }; Text(verbatim: "third").tag("c") }.pickerStyle(.segmented)
                    Text(verbatim: "chosen \(kind)")
                }
            }
        }
        let screen = Screen(CGSize(width: 300, height: 400)) { Choice() }
        screen.send("onTap", to: "third")
        #expect(screen.texts.last == "chosen c")
        #expect(screen.boxes(.thumb)[0].minX == 202)
        screen.send("onTap", to: "first b")
        #expect(screen.texts.last == "chosen b")
        let radios = screen.all.filter { $0.attributes["accessibilityCategory"] as? String == "radio" }
        #expect(radios.map { $0.attributes["accessibilityStateSelected"] as? Bool } == [false, true, false])
    }

    @Test func controlsSayWhatTheyAre() {
        func names<V: View>(@ViewBuilder _ view: @escaping () -> V) -> [String] {
            Screen { view() }.all.filter { $0.attributes["accessibilityCategory"] != nil || $0.name == "textfield" }
                .map { $0.attributes["accessibilityLabel"] as? String ?? "?" }
        }
        #expect(names { Button("Save", systemImage: "plus") {} } == ["Save"])
        // One that shows only a symbol is called what the symbol stands for, in the user's language.
        func icon(_ name: String, _ locale: String) -> [String] { names { Button {} label: { Image(systemName: name) }.environment(\.locale, Locale(identifier: locale)) } }
        #expect(icon("ellipsis.circle", "en_US") == ["More"] && icon("plus.circle.fill", "zh_CN") == ["添加"] && icon("cube.transparent", "en") == ["cube transparent"])
        #expect(names { Button {} label: { Image(systemName: "info.circle") } } == ["信息"])
        #expect(names { Button {} label: { Image(systemName: "trash") }.accessibilityLabel("Delete") } == ["Delete"])
        #expect(names { Toggle("Light", isOn: .constant(true)) } == ["Light"])
        #expect(names { Toggle(isOn: .constant(true)) { VStack { Text(verbatim: "Light"); Text(verbatim: "of the lamp") } } } == ["Light, of the lamp"])
        #expect(names { TextField("Name", text: .constant("")) } == ["Name"])
        #expect(names { Slider(value: .constant(0.4)) { Text(verbatim: "Layer") } } == ["Layer"])
        #expect(names { VStack { Button("a") {}; Button("b") {} }.accessibilityLabel("both") } == ["a", "b"])
    }

    @Test func aShadowFollowsWhatIsDrawn() {
        let round = Screen { Circle().fill(Color.red).frame(width: 40, height: 40).shadow(radius: 4) }
        let cast = round.all.filter { $0.attributes["boxShadow"] != nil }
        #expect(cast.count == 1 && cast[0].attributes["borderRadius"] as? Double == 20)
        let card = Screen { Text(verbatim: "on a card").padding().background(Color.red).shadow(radius: 4) }
        #expect(card.all.filter { $0.attributes["boxShadow"] != nil }.count == 1)
        #expect(card.all.allSatisfy { $0.attributes["textShadow"] == nil }, "The card hides it")
        #expect(Screen { Text(verbatim: "alone").shadow(radius: 4) }.all.contains { $0.attributes["textShadow"] != nil })
    }

    /// What an automated test looks for: a name that no language changes, on the element that is used, with its value and state.
    @Test func aTestFindsWhatTheAppHasNamed() {
        func found(@ViewBuilder _ view: @escaping () -> some View) -> [String] {
            Screen { view() }.all.filter { $0.attributes["accessibilityId"] != nil }.map { node in
                let state = node.attributes["accessibilityStateDisabled"] as? Bool == true ? " off" : ""
                return "\(node.attributes["accessibilityCategory"] as? String ?? node.name) \(node.attributes["accessibilityId"]!) \(node.attributes["accessibilityValue"] as? String ?? "-")\(state)"
            }
        }
        #expect(found { Button("a") {}.accessibilityIdentifier("x") } == ["button x -"])
        // What is in a button is the button.
        #expect(found { Button {} label: { HStack { Text(verbatim: "a").accessibilityIdentifier("x") } } } == ["button x -"])
        #expect(found { Form { DisclosureGroup { Text(verbatim: "b") } label: { Text(verbatim: "a").accessibilityIdentifier("x") } } } == ["button x -"])
        #expect(found { Button("a") {}.padding(4).disabled(true).accessibilityIdentifier("x").accessibilityValue("ready") } == ["button x ready off"])
        #expect(found { Text(verbatim: "a").padding(4).background(Color.red).accessibilityIdentifier("x").accessibilityValue("3") } == ["label x 3"])
        #expect(found { TextField("a", text: .constant("")).accessibilityIdentifier("x") } == ["textfield x -"])
        #expect(found { Toggle(isOn: .constant(true)) { Text(verbatim: "a") }.accessibilityIdentifier("x").disabled(true) } == ["checkbox x - off"])
        #expect(found { Color.red.accessibilityIdentifier("x").accessibilityValue("red") } == ["view x red"])
        #expect(found { VStack { Button("a") {}; Button("b") {} }.accessibilityIdentifier("x").opacity(0.5).accessibilityValue("2") } == ["view x 2"])
        // Read as one, it is found as one.
        #expect(found { VStack { Text(verbatim: "a"); Text(verbatim: "b") }.accessibilityElement(children: .combine).accessibilityIdentifier("x") } == ["view x -"])
        // Around several, and each of those by its own.
        #expect(Set(found { VStack { Button("a") {}.accessibilityIdentifier("a"); Button("b") {}.accessibilityIdentifier("b") }.accessibilityIdentifier("both") })
            == ["view both -", "button a -", "button b -"])
        // What it is in says what it is.
        let containers = Screen { NavigationStack { Form { Button("a") {} }.navigationTitle("t") } }.all.compactMap { $0.attributes["accessibilityCategory"] as? String }
        #expect(containers.contains("list") && containers.contains("navigation-bar") && !containers.contains("scroll"))
        #expect(Screen { ScrollView { Text(verbatim: "a") } }.all.contains { $0.attributes["accessibilityCategory"] as? String == "scroll" })
    }
}
