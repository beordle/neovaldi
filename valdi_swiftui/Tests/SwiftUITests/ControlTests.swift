import Combine
import Foundation
import Testing
@testable import SwiftUI

@MainActor struct ControlTests {
    @Test(arguments: [
        ("plus", "plus", false, nil, false), ("trash", "trash", false, nil, false), ("star.fill", "star", true, nil, false),
        ("checkmark.circle.fill", "check", true, SymbolDrawing.Plate.circle, false), ("wifi.slash", "wifi", false, nil, true),
        ("record.circle", "record", false, nil, false), ("exclamationmark.triangle.fill", "warning", true, nil, false),
        ("sparkles", "sparkle", true, nil, false), ("airplane.circle", "airplane", false, SymbolDrawing.Plate.circle, false),
    ])
    func namesOfSymbols(_ name: String, _ icon: String, _ filled: Bool, _ plate: SymbolDrawing.Plate?, _ slashed: Bool) {
        #expect(SymbolDrawing(systemName: name) == SymbolDrawing(icon: icon, isFilled: filled, plate: plate, isSlashed: slashed))
    }
    @Test func aLabelOfAButtonHasTheLinesThatItIsGiven() {
        let screen = Screen { Button("a label of more than one line") {}.buttonStyle(.bordered).lineLimit(1) }
        #expect(screen.text("a label of more than one line").height == 17)
    }

    @Test func unknownSymbolsAreNone() {
        #expect(SymbolDrawing(systemName: "no.such.symbol") == nil)
        #expect(SymbolDrawing(systemName: "") == nil)
    }
    /// Many symbols are told by their names alone.
    @Test(arguments: ["a.circle.fill", "z.square", "0.circle", "09.circle", "50.square.fill", "rectangle.bottomhalf.filled", "rectangle.portrait.leftthird.inset.filled",
                      "rectangle.center.inset.filled", "square.trailinghalf.filled", "circle.tophalf.filled", "square.righthalf.filled"])
    func symbolsThatAreComposed(_ name: String) throws {
        let symbol = try #require(SymbolDrawing(systemName: name)), outline = try #require(SymbolDrawing.outline(of: symbol.icon))
        // All of it is inside of the grid.
        #expect(CGRect(x: 0, y: 0, width: 24, height: 24).contains(SymbolDrawing.path(outline, in: CGRect(x: 0, y: 0, width: 24, height: 24)).boundingRect))
        #expect(symbol.isFilled == name.contains("fill"))
    }
    @Test(arguments: ["a", "12", "51.circle", "123.circle", "ab.circle", "rectangle.bottomhalf", "rectangle.middle.filled", "circle.leftthird.inset.filled", "plus.tophalf.filled"])
    func symbolsThatAreNotThere(_ name: String) { #expect(SymbolDrawing(systemName: name) == nil) }
    @Test func whatIsFilledOfASymbolLiesWhereItsNameSays() throws {
        let grid = CGRect(x: 0, y: 0, width: 24, height: 24)
        func filled(_ name: String) throws -> CGRect { SymbolDrawing.path(try #require(ComposedSymbol(name)).parts.filled, in: grid).boundingRect }
        #expect(try filled("rectangle.bottomhalf.filled") == CGRect(x: 3, y: 12, width: 18, height: 7))
        #expect(try filled("rectangle.lefthalf.filled").maxX == 12 && filled("rectangle.trailinghalf.filled").minX == 12)
        #expect(try filled("rectangle.tophalf.inset.filled").maxY == 12 && filled("rectangle.tophalf.inset.filled").minY > 5)
        // A name that has its half in the table is filled as well, though nothing said `.fill`.
        #expect(SymbolDrawing(systemName: "circle.lefthalf.filled")?.isFilled == true && SymbolDrawing(systemName: "circle")?.isFilled == false)
    }
    @Test func outlinesFillTheirPlace() {
        #expect(SymbolDrawing.path("M12 5 L12 19 O 12 12 4 Z", in: CGRect(x: 0, y: 0, width: 48, height: 24)).segments == [
            .element(.move(to: CGPoint(x: 24, y: 5))), .element(.line(to: CGPoint(x: 24, y: 19))),
            .ellipse(CGRect(x: 20, y: 8, width: 8, height: 8)), .element(.closeSubpath),
        ])
        for (name, outline) in iconOutlines { #expect(!SymbolDrawing.path(outline, in: CGRect(x: 0, y: 0, width: 24, height: 24)).isEmpty, "\(name)") }
    }

    @Test func aFigureIsSolid() throws {
        for name in ["figure.wave", "figure.outdoor.cycle", "figure.2.and.child.holdinghands"] {
            let figure = try #require(SymbolDrawing(systemName: name)), outline = try #require(SymbolDrawing.outline(of: figure.icon))
            let parts = SymbolDrawing.parts(of: figure.icon, outline)
            #expect(figure.isFilled && !parts.filled.isEmpty && !parts.lines.isEmpty, "\(name)")
        }
        // In a circle it has the lines of the others there.
        #expect(try #require(SymbolDrawing(systemName: "figure.walk.circle")).isFilled == false)
        // The wheels stay open.
        #expect(SymbolDrawing.parts(of: "figureTwo", SymbolDrawing.outline(of: "figureTwo")!).filled.split(separator: "O").count == 2)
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
        #expect(SymbolDrawing(systemName: "bell.badge.fill").map { $0.icon == "bell" && $0.isFilled } == true)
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
        #expect(cards.map(\.height) == [104, 52])
        #expect(cards.allSatisfy { $0.minX == 16 && $0.width == 168 })
        #expect(cards[0].contains(screen.text("two")) && cards[1].contains(screen.text("loose")))
        #expect(screen.text("header").maxY <= cards[0].minY)
        #expect(screen.boxes(.rowSeparator).count == 1)
    }

    @Test func aGroupOpensWithinItsCard() {
        let screen = Screen { Form { DisclosureGroup("more") { Text(verbatim: "inside") }; Text(verbatim: "after") } }
        #expect(screen.boxes(.card)[0].height == 104)
        screen.send("onTap", to: "more")
        #expect(screen.texts == ["more", "inside", "after"])
        #expect(screen.boxes(.card)[0].height == 156)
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

    /// A label whose text is only made in its body, from what the environment and its own state say.
    private struct OwnLabel: View {
        let log: Log
        @State private var count = 0
        @Environment(\.locale) private var locale
        var body: some View { Text(verbatim: "Name \(locale.identifier) \(count)").onAppear { log.lines.append("appears"); count += 1 }.task { log.lines.append("task") } }
    }
    @Test func aLabelOfTheAppsOwnNamesItsControl() {
        func names<V: View>(@ViewBuilder _ view: @escaping (OwnLabel) -> V) -> [String] {
            Screen(CGSize(width: 400, height: 800)) { view(OwnLabel(log: Log())).environment(\.locale, Locale(identifier: "en")) }.all.filter { $0.attributes["accessibilityCategory"] != nil || $0.name == "textfield" }
                .map { $0.attributes["accessibilityLabel"] as? String ?? "?" }
        }
        #expect(names { label in Toggle(isOn: .constant(true)) { label } } == ["Name en 0"])
        #expect(names { label in Slider(value: .constant(0.4)) { label } } == ["Name en 0"])
        #expect(names { label in Stepper(value: .constant(4)) { label } } == ["Name en 0, Decrement", "Name en 0, Increment"])
        #expect(names { label in DatePicker(selection: .constant(Date()), displayedComponents: .date) { label } } == ["Name en 0"])
        #expect(names { label in Picker(selection: .constant(0)) { Text(verbatim: "a").tag(0) } label: { label } } == ["Name en 0"])
        #expect(names { label in Gauge(value: 0.4) { label } } == ["Name en 0"] && names { label in ProgressView(value: 0.4) { label } } == ["Name en 0"])
        #expect(names { label in ColorPicker(selection: .constant(Color.red)) { label } } == ["Name en 0"])
        #expect(names { label in Label { label } icon: { Image(systemName: "star") }.labelStyle(.iconOnly).accessibility(["accessibilityCategory": .string("image")]) } == ["Name en 0"])
        for field in [AnyView(TextField(text: .constant("")) { OwnLabel(log: Log()) }), AnyView(SecureField(text: .constant("")) { OwnLabel(log: Log()) })] {
            #expect(Screen { field }.all.compactMap { $0.attributes["placeholder"] as? String } == ["Name zh_CN 0"])
        }
    }
    @MainActor @Observable final class Words { var text = "old" }
    @Test func aNameFollowsItsLabelAndDoesNothingElse() {
        struct Label: View { let words: Words; var body: some View { Text(verbatim: words.text) } }
        let words = Words(), log = Log()
        let screen = Screen { VStack { Slider(value: .constant(0.4)) { Label(words: words) }; Toggle(isOn: .constant(true)) { OwnLabel(log: log) } } }
        func name(_ category: String) -> String? { screen.all.first { $0.attributes["accessibilityCategory"] as? String == category }!.attributes["accessibilityLabel"] as? String }
        #expect(name("input") == "old")
        words.text = "new"
        screen.session.update()
        #expect(name("input") == "new")
        #expect(log.lines.filter { $0 == "appears" }.count == 1, "What is only read does not appear")
    }
    @Test func aLabelDoesEachThingOnce() {
        struct Badge: View {
            let subject: PassthroughSubject<Int, Never>, words: Words, log: Log
            var body: some View {
                Text(verbatim: words.text).onAppear { log.lines.append("appears") }.onReceive(subject) { log.lines.append("hears \($0)") }
                    .onChange(of: words.text) { log.lines.append("changes") }.onDisappear { log.lines.append("goes") }
            }
        }
        struct Page: View {
            let badge: Badge
            @State var isShown = true
            var body: some View { VStack { if isShown { Toggle(isOn: .constant(true)) { badge } }; Button("hide") { isShown = false } } }
        }
        let subject = PassthroughSubject<Int, Never>(), words = Words(), log = Log()
        let screen = Screen { Page(badge: Badge(subject: subject, words: words, log: log)) }
        subject.send(1)
        screen.session.update()
        words.text = "new"
        screen.session.update()
        screen.send("onTap", to: "hide")
        screen.settle()
        subject.send(2)
        #expect(log.lines == ["appears", "hears 1", "changes", "goes"])
    }
    @Test func aNameIsInTheLanguageOfItsPlace() {
        func names<V: View>(_ attribute: String, @ViewBuilder _ view: @escaping (Text) -> V) -> Set<String> {
            Set(Screen { view(Text(1234.5, format: .number)).environment(\.locale, Locale(identifier: "de_DE")) }.all.compactMap { $0.attributes[attribute] as? String })
        }
        #expect(names("accessibilityLabel") { label in Toggle(isOn: .constant(true)) { label } } == ["1.234,5"])
        #expect(names("placeholder") { label in TextField(text: .constant("")) { label } } == ["1.234,5"])
    }
    @Test func aToggleInAMenuIsARow() {
        let screen = Screen(CGSize(width: 390, height: 700)) { Menu { Toggle("Wrap", isOn: .constant(true)) } label: { Text(verbatim: "Open") }.toggleStyle(.switch) }
        screen.send("onTap", to: "Open")
        let row = screen.all.first { $0.attributes["accessibilityLabel"] as? String == "Wrap" }
        #expect(row?.attributes["accessibilityCategory"] as? String == "button" && row?.attributes["accessibilityStateSelected"] as? Bool == true)
        #expect(!screen.all.contains { $0.attributes["accessibilityCategory"] as? String == "checkbox" })
    }
    @Test func aWheelThatLosesItsChoiceShowsWhatIsLeft() {
        struct Rows: View {
            @State var count = 20
            var body: some View { VStack { Picker("Row", selection: .constant(15)) { ForEach(0..<count, id: \.self) { Text(verbatim: "r\($0)").tag($0) } }.pickerStyle(.wheel); Button("Go") { count = 3 } } }
        }
        let screen = Screen { Rows() }
        #expect(screen.texts.contains("r15"))
        screen.send("onTap", to: "Go")
        #expect(screen.texts.filter { $0 != "Go" } == ["r0", "r1", "r2"])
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
    @Test func aButtonWritesInTheStyleThatTheAppSets() {
        func color(@ViewBuilder _ view: @escaping () -> some View) -> String? { Screen { view() }.all.first { $0.attributes["value"] as? String == "go" }?.attributes["color"] as? String }
        func css(_ color: Color) -> String { color.resolved(in: EnvironmentValues()).css }
        let button = Button {} label: { Text(verbatim: "go") }
        #expect(color { button } == css(.blue) && color { button.foregroundStyle(.red) } == css(.red) && color { VStack { button }.foregroundColor(.red) } == css(.red))
        #expect(color { button.buttonStyle(.borderedProminent) } == css(.white) && color { button.buttonStyle(.borderedProminent).foregroundColor(.red) } == css(.red))
        #expect(color { button.buttonStyle(.bordered).foregroundStyle(.red) } == css(.red) && color { button.buttonStyle(.glassProminent).foregroundStyle(.red) } == css(.red))
        // The gray of a header is not the app's, and what cannot be pressed looks so.
        #expect(color { List { Section { Text(verbatim: "a") } header: { button } } } == css(.blue))
        #expect(color { button.disabled(true).foregroundStyle(.red) } == css(.tertiary))
    }

    @Test func choicesMayStandInSections() {
        struct Page<Style: PickerStyle>: View {
            let style: Style
            var body: some View {
                Form {
                    Picker("Topping", selection: .constant("b" as String?)) {
                        Section { Text(verbatim: "None").tag(nil as String?) }
                        Section("More") { ForEach(["a", "b"], id: \.self) { Text(verbatim: $0).tag($0 as String?) } }
                    }.pickerStyle(style)
                }
            }
        }
        let size = CGSize(width: 400, height: 800)
        #expect(Screen(size) { Page(style: .menu) }.texts == ["Topping", "b"])
        #expect(Screen(size) { Page(style: .navigationLink) }.texts == ["Topping", "b"])
        #expect(Screen(size) { Page(style: .segmented) }.texts == ["None", "a", "b"])
    }
}
