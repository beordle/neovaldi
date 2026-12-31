import Foundation
import Testing
@testable import SwiftUI

/// A character is half as wide as the font is high; a line is as high as the font, with the baseline at four fifths.
@MainActor struct TextTests {
    private func nodes(_ screen: Screen) -> [RecordingBackend.Node] { screen.all.filter { $0.name == "label" } }
    private func attribute(_ screen: Screen, _ text: String, _ name: String) -> Any? { screen.all.first { $0.attributes["value"] as? String == text }?.attributes[name] }
    private static let ten = Font.system(size: 10)

    /// How long something takes.
    @Test func durations() {
        func say(_ seconds: Double, _ style: DateComponentsFormatter.UnitsStyle, _ locale: String = "en_US", _ change: (DateComponentsFormatter) -> Void = { _ in }) -> String {
            let formatter = DateComponentsFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.calendar!.locale = Locale(identifier: locale)
            formatter.calendar!.timeZone = .gmt
            formatter.unitsStyle = style
            change(formatter)
            return formatter.string(from: seconds)!
        }
        #expect(say(3905, .positional) == "1:05:05" && say(65, .positional) == "1:05" && say(3600, .positional) == "1:00:00" && say(-65, .positional) == "-1:05")
        #expect(say(3905, .full) == "1 hour, 5 minutes, 5 seconds" && say(3600, .full) == "1 hour" && say(7205, .abbreviated) == "2h 5s" && say(0, .full) == "0 seconds")
        #expect(say(3905, .short) == "1 hr, 5 min, 5 sec" && say(3905, .full, "zh_Hans_CN") == "1小时5分钟5秒钟")
        #expect(say(65, .positional) { $0.allowedUnits = [.hour, .minute, .second]; $0.zeroFormattingBehavior = .pad } == "00:01:05")
        #expect(say(90_061, .full) { $0.maximumUnitCount = 2 } == "1 day, 1 hour" && say(63, .abbreviated) { $0.collapsesLargestUnit = true } == "63s")
        // The sign is there also where the first unit is none, and only where something is left of what is negative.
        let padded: (DateComponentsFormatter) -> Void = { $0.allowedUnits = [.hour, .minute, .second]; $0.zeroFormattingBehavior = .pad }
        #expect(say(-5, .positional, "en_US", padded) == "-00:00:05" && say(-65, .positional, "en_US", padded) == "-00:01:05" && say(-3605, .positional, "en_US", padded) == "-01:00:05")
        #expect(say(-5, .abbreviated, "en_US", padded) == "-0h 0m 5s" && say(-5, .positional) { $0.allowedUnits = [.hour, .minute]; $0.zeroFormattingBehavior = .pad } == "00:00")
        #expect(say(129_600, .full) { $0.allowedUnits = .hour } == "36 hours")
    }
    @Test func colorsHaveNames() {
        func name(_ color: SIMD4<Double>, _ locale: String = "en") -> String { _ColorNames.name(of: color, in: Locale(identifier: locale)) }
        #expect(name([1, 0, 0, 1]) == "red" && name([0, 0, 1, 1]) == "blue" && name([1, 1, 0, 1]) == "yellow" && name([0, 0, 0, 1]) == "black" && name([1, 1, 1, 1]) == "white" && name([0, 0, 0, 0]) == "clear")
        #expect(name([0, 0, 0.4, 1]) == "dark blue" && name([0, 0, 1, 1], "zh_CN") == "蓝色" && name([0.5, 0.5, 0.5, 1]) == "gray" && name([0.6, 0.35, 0.1, 1]) == "brown")
    }
    /// Lines of text follow each other as those of one text do, and keep their distance from all else.
    @Test func textsBelowEachOther() {
        func gap<V: View>(_ below: V) -> CGFloat {
            let screen = Screen { VStack { Text(verbatim: "above").font(Self.ten); below } }
            return (screen.boxes(.red).first ?? screen.text("below")).minY - screen.text("above").maxY
        }
        let text = Text(verbatim: "below").font(Self.ten)
        #expect([gap(text), gap(text.frame(width: 90).foregroundStyle(.red))] == [0, 0])
        #expect([gap(VStack { text; text }.fixedSize()), gap(HStack { text; Spacer() }), gap(Color.red.frame(height: 9))] == [0, 0, 8])
        #expect([gap(Color.red.frame(height: 9)), gap(text.padding(.top, 3))] == [8, 11])
        let row = Screen { HStack { Text(verbatim: "a").font(Self.ten); Text(verbatim: "b").font(Self.ten) } }
        #expect(row.text("b").minX - row.text("a").maxX == 8)
    }

    /// A container keeps the distance that those in it want that stand at its edges, whichever way it is written.
    @Test func containersPassOnHowFarTheirViewsWantToBe() {
        func gap<V: View>(_ below: V) -> CGFloat {
            let screen = Screen { VStack { Text(verbatim: "above").font(Self.ten); below.background(Color.green) } }
            return screen.boxes(.green)[0].minY - screen.text("above").maxY
        }
        let text = Text(verbatim: "b").font(Self.ten), box = Color.red.frame(width: 9, height: 9)
        func gaps<V: View>(_ content: V) -> [[CGFloat]] {
            [[gap(VStack { content }), gap(VStackLayout() { content })], [gap(HStack { content }), gap(HStackLayout() { content }), gap(AnyLayout(HStackLayout()) { content })], [gap(ZStack { content }), gap(ZStackLayout() { content })]]
        }
        #expect(gaps(text) == [[0, 0], [0, 0, 0], [0, 0]])
        #expect(gaps(box) == [[8, 8], [8, 8, 8], [8, 8]])
        // Of a column only the first is at its top; in a row and in a pile all are.
        #expect(gaps(Group { text; box }) == [[0, 0], [8, 8, 8], [8, 8]])
        #expect(gaps(Group { box; text }) == [[8, 8], [8, 8, 8], [8, 8]])
        #expect(gap(VStack { HStack { VStack { text; box }; text }; box }) == 0)
        // And from below.
        let turned = Screen { VStack { VStack { box; text }.background(Color.green); Text(verbatim: "last").font(Self.ten) } }
        #expect(turned.text("last").minY == turned.boxes(.green)[0].maxY)
    }

    @Test func oneKindOfTextStaysOneLabel() {
        let screen = Screen { (Text("a") + Text(verbatim: "b") + Text("c \(3)")).font(Self.ten) }
        #expect(screen.texts == ["abc 3"])
    }

    @Test func partsOfSeveralKindsStandOnOneBaseline() {
        let screen = Screen(CGSize(width: 200, height: 100)) { Text(verbatim: "ab").font(.system(size: 20)) + Text(verbatim: "cd").bold() + Text(verbatim: "ef").baselineOffset(3) }
        let all = screen.texts
        #expect(all == ["ab", "cd", "ef"])
        let a = screen.text("ab"), c = screen.text("cd"), e = screen.text("ef")
        #expect(c.minX == a.maxX && e.minX == c.maxX)
        #expect(abs(a.minY + 16 - (c.minY + 17 * 0.8)) < 0.01 && abs(c.minY - e.minY - 3) < 0.01)
        #expect(attribute(screen, "cd", "font") as? String == "system-bold 17.0")
        // For a screen reader it is one text.
        let whole = screen.all.first { $0.attributes["accessibilityCategory"] as? String == "text" }!
        #expect(whole.attributes["accessibilityLabel"] as? String == "abcdef" && whole.attributes["accessibilityNavigation"] as? String == "leaf")
    }

    @Test func markdownInAKeyIsShownAndItsLinksOpen() {
        let name = "**x**"
        let screen = Screen { Text("**B** and *i* `c` ~~s~~ [\(name)](https://a.b/\(7)) 100%") }
        #expect(screen.texts == ["B", " and ", "i", " ", "c", " ", "s", " ", "**x**", " 100%"])
        #expect(attribute(screen, "B", "font") as? String == "system-bold 17.0")
        #expect(attribute(screen, "i", "font") as? String == "system-italic 17.0")
        #expect(attribute(screen, "c", "font") as? String == "monospace 17.0")
        #expect(attribute(screen, "s", "textDecoration") as? String == "strikethrough")
        #expect(attribute(screen, "**x**", "accessibilityCategory") as? String == "link")
        screen.send("onTap", to: "**x**")
        #expect(screen.backend.openedURLs.map(\.absoluteString) == ["https://a.b/7"])
        var opened: [URL] = []
        let own = Screen { Text("[go](app://x)").environment(\.openURL, OpenURLAction { opened.append($0); return .handled }) }
        own.send("onTap", to: "go")
        #expect(opened.map(\.absoluteString) == ["app://x"] && own.backend.openedURLs.isEmpty)
        let other = Screen { Text("[go](app://x)").environment(\.openURL, OpenURLAction { _ in .systemAction(URL(string: "https://c.d")!) }) }
        other.send("onTap", to: "go")
        #expect(other.backend.openedURLs.map(\.absoluteString) == ["https://c.d"])
        #expect(Screen { Text(verbatim: "**B**") }.texts == ["**B**"])
        #expect(Screen { Text(name) }.texts == ["**x**"])
    }

    @Test(arguments: [
        ("a * b * c", ["a * b * c"]), ("snake_case_name", ["snake_case_name"]), ("***x***", ["be:x"]), ("**a *b* c**", ["b:a ", "be:b", "b: c"]), (#"\*a\*"#, ["*a*"]),
        ("**open", ["**open"]), ("see https://a.b/c.", ["see ", "l:https://a.b/c", "."]), ("[a] (b)", ["[a] (b)"]), ("`**a**`", ["c:**a**"]), ("*a**b*", ["e:a**b"]),
        ("你好**世界**！", ["你好", "b:世界", "！"]), ("[*a* b](u)", ["le:a", "l: b"]), ("<https://a.b>", ["l:https://a.b"]), ("a ~b~ ~~c~~", ["a ", "s:b", " ", "s:c"]),
    ])
    func markdownIsReadAsItIsWritten(_ source: String, _ wanted: [String]) {
        let runs = InlineMarkdown.runs(of: source).map { run in
            let marks = (run.link == nil ? "" : "l") + (run.intent.contains(.stronglyEmphasized) ? "b" : "") + (run.intent.contains(.emphasized) ? "e" : "") + (run.intent.contains(.code) ? "c" : "") + (run.intent.contains(.strikethrough) ? "s" : "")
            return marks.isEmpty ? run.text : "\(marks):\(run.text)"
        }
        #expect(runs == wanted)
    }

    @Test func numbersInAKeyAreWrittenForTheLanguage() {
        let german = Locale(identifier: "de_DE")
        func say(_ key: LocalizedStringKey, _ locale: Locale = german) -> String { var values = EnvironmentValues(); values.locale = locale; return Text(key).string(in: values) }
        #expect(say("\(1234567) \(Int32(5)) \(UInt(7))") == "1.234.567 5 7")
        #expect(say("\(1.5) \(CGFloat(2)) \(Float(0.5))") == "1,500000 2,000000 0,500000")
        #expect(say("\(1.256, specifier: "%.1f") \(5, specifier: "%03d")") == "1,3 005")
        #expect(say("\(0.25, format: .percent) \("s") \(true ? "yes" : "no")%") == "25\u{A0}% s yes%")
        #expect(say("\(Color.red as Color? != nil ? "" : "")\(accessibilityName: .blue)", Locale(identifier: "zh_CN")) == "蓝色")
        #expect(LocalizedStringKey("a \(1) \("b") %").key == "a %lld %@ %%")
        #expect(LocalizedStringKey("a \(1)") == "a \(1)" && LocalizedStringKey("a \(1)") != "a \(2)" && LocalizedStringKey("a") == "a")
    }

    @Test func aTranslationIsFoundByTheEnvironmentsLanguage() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("text-\(ProcessInfo.processInfo.processIdentifier).bundle")
        defer { try? FileManager.default.removeItem(at: folder) }
        for (name, content) in [("en", #""greet %@ %lld" = "%2$lld times **%1$@**";"#), ("zh-Hans", #""greet %@ %lld" = "%@，%lld次";"#)] {
            let place = folder.appendingPathComponent("\(name).lproj")
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try content.write(to: place.appendingPathComponent("Localizable.strings"), atomically: true, encoding: .utf8)
        }
        let plurals: [String: Any] = ["%lld files": ["NSStringLocalizedFormatKey": "%#@n@ here", "n": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "lld", "one": "%lld file", "other": "%lld files", "zero": "none"]]]
        try PropertyListSerialization.data(fromPropertyList: plurals, format: .xml, options: 0).write(to: folder.appendingPathComponent("en.lproj/Localizable.stringsdict"))
        let bundle = try #require(Bundle(url: folder))
        func say(_ key: LocalizedStringKey, _ locale: String) -> String { var values = EnvironmentValues(); values.locale = Locale(identifier: locale); return Text(key, bundle: bundle).string(in: values) }
        #expect(say("greet \("Ann") \(3)", "en_US") == "3 times Ann")
        #expect(say("greet \("Ann") \(3)", "zh_CN") == "Ann，3次")
        #expect(say("greet \("Ann") \(3)", "fr_FR") == "greet Ann 3")
        #expect([0, 1, 2].map { say("\($0) files", "en") } == ["none here", "1 file here", "2 files here"])
        #expect(String(localized: "greet \("Bo") \(2)", bundle: bundle, locale: Locale(identifier: "en")) == "2 times **Bo**")
    }

    @Test func aWordGoesWithTheNumberThatItStandsBeside() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("plural-\(ProcessInfo.processInfo.processIdentifier).bundle")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("en.lproj"), withIntermediateDirectories: true)
        func entry(_ format: String) -> [String: Any] {
            ["NSStringLocalizedFormatKey": format, "n": ["one": "%lld apple", "other": "%lld apples"], "m": ["one": "a box", "other": "%lld boxes"], "k": ["one": "%lld apple in %#@m@", "other": "%lld apples in %#@m@"]]
        }
        let plurals = ["%@ has %lld": entry("%@ has %#@n@, 100%%"), "%@ got %lld": entry("%2$#@n@ for %1$@"), "%lld": entry("%1$#@n@"), "%lld and %lld": entry("%#@m@, %#@n@"), "%lld in %lld": entry("%#@k@")]
        try PropertyListSerialization.data(fromPropertyList: plurals, format: .xml, options: 0).write(to: folder.appendingPathComponent("en.lproj/Localizable.stringsdict"))
        let bundle = try #require(Bundle(url: folder)), english = Locale(identifier: "en")
        func say(_ key: LocalizedStringKey) -> String { var values = EnvironmentValues(); values.locale = english; return Text(key, bundle: bundle).string(in: values) }
        #expect(say("\("Bob") has \(1)") == "Bob has 1 apple, 100%" && say("\("Bob") has \(2)") == "Bob has 2 apples, 100%")
        #expect(say("\("Bob") got \(1)") == "1 apple for Bob")
        #expect(say("\(1)") == "1 apple" && say("\(3)") == "3 apples")
        #expect(say("\(1) and \(2)") == "a box, 2 apples" && say("\(2) and \(1)") == "2 boxes, 1 apple")
        #expect(say("\(1) in \(2)") == "1 apple in 2 boxes" && say("\(2) in \(1)") == "2 apples in a box")
        #expect(String(localized: "\(1)", bundle: bundle, locale: english) == "1 apple")
        let resource = LocalizedStringResource("\(1)", locale: english, bundle: .atURL(folder))
        #expect(String(localized: resource) == "1 apple" && Text(resource).text == "1 apple")
    }

    /// A string catalog, by the files that the tool makes of it.
    @Test func theTextsOfACatalog() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("catalog-\(ProcessInfo.processInfo.processIdentifier).bundle")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func unit(_ text: String) -> [String: Any] { ["stringUnit": ["state": "translated", "value": text]] }
        func plural(_ one: String, _ other: String) -> [String: Any] { ["variations": ["plural": ["one": unit(one), "other": unit(other)]]] }
        let catalog: [String: Any] = ["sourceLanguage": "en", "version": "1.0", "strings": [
            "Save": ["localizations": ["de": unit("Sichern")]],
            "Only here": [:] as [String: Any],
            "%@ has %lld files": ["localizations": ["en": plural("%@ has one file", "%@ has %lld files"), "de": plural("Eine Datei hat %@", "%2$lld Dateien hat %1$@")]],
            "%lld of %lld": ["localizations": ["en": ["stringUnit": ["value": "%#@done@ in %#@all@"], "substitutions": [
                "done": ["argNum": 1, "formatSpecifier": "lld"].merging(plural("%arg part", "%arg parts")) { $1 }, "all": ["argNum": 2, "formatSpecifier": "lld"].merging(plural("a box", "%arg boxes")) { $1 }] as [String: Any]]]],
            "MY_TITLE": ["extractionState": "manual", "localizations": ["en": unit("The \"title\""), "de": unit("Der Titel")]],
            "device": ["localizations": ["en": ["variations": ["device": ["iphone": unit("Tap"), "mac": unit("Click")]]]]],
        ]]
        let file = folder.appendingPathComponent("Localizable.xcstrings"), names = folder.appendingPathComponent("names.swift")
        try JSONSerialization.data(withJSONObject: catalog).write(to: file)
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        tool.arguments = ["python3", URL(fileURLWithPath: #filePath).appendingPathComponent("../../../tools/compile_strings.py").standardizedFileURL.path, folder.path, file.path, "--swift", names.path]
        try tool.run()
        tool.waitUntilExit()
        #expect(tool.terminationStatus == 0)
        let bundle = try #require(Bundle(url: folder))
        func say(_ key: LocalizedStringKey, _ locale: String) -> String { var values = EnvironmentValues(); values.locale = Locale(identifier: locale); return Text(key, bundle: bundle).string(in: values) }
        #expect(say("Save", "de_DE") == "Sichern" && say("Save", "en_US") == "Save" && say("Only here", "de") == "Only here")
        #expect(say("\("Ann") has \(1) files", "en") == "Ann has one file" && say("\("Ann") has \(4) files", "en") == "Ann has 4 files")
        #expect(say("\("Ann") has \(1) files", "de") == "Eine Datei hat Ann" && say("\("Ann") has \(4) files", "de") == "4 Dateien hat Ann")
        // A reader whose language the app does not have gets that of its author.
        #expect(say("MY_TITLE", "fr_FR") == "The \"title\"" && say("\(1) of \(3)", "fr") == "1 part in 3 boxes" && say("\(2) of \(1)", "de") == "2 parts in a box")
        #expect(say("device", "en") == "Tap")
        #expect(try String(contentsOf: names, encoding: .utf8).contains(#"static var myTitle: LocalizedStringResource { LocalizedStringResource("MY_TITLE", defaultValue: "The \"title\"", table: "Localizable") }"#))
    }

    @Test func measurementsAreWrittenAsARegionDoes() {
        func say<U: Dimension>(_ value: Double, _ unit: U, _ style: Measurement<U>.FormatStyle, _ locale: String) -> String { style.locale(Locale(identifier: locale)).format(Measurement(value: value, unit: unit)) }
        #expect(say(1234.5, UnitArea.squareKilometers, .measurement(width: .abbreviated, usage: .asProvided), "en_US") == "1,234.5 km²")
        #expect(say(1234.5, UnitArea.squareKilometers, .measurement(width: .abbreviated, usage: .asProvided), "zh_CN") == "1,234.5平方公里")
        #expect(say(8848, UnitLength.meters, .measurement(width: .wide, usage: .asProvided), "de_DE") == "8.848 Meter")
        #expect(say(100, UnitLength.kilometers, .measurement(width: .abbreviated, usage: .road), "en_US") == "62 mi" && say(100, UnitLength.kilometers, .measurement(width: .abbreviated, usage: .road), "zh_CN") == "100公里")
        #expect(say(20, UnitTemperature.celsius, .measurement(width: .abbreviated, usage: .weather), "en_US") == "68°F" && say(20, UnitTemperature.celsius, .measurement(width: .narrow, hidesScaleName: true), "en_US") == "68°")
        #expect(say(-1234.567, UnitLength.meters, .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))), "de_DE") == "-1.234,6 m")
        #expect(say(3, UnitLength(symbol: "ell", converter: UnitConverterLinear(coefficient: 1.1)), .measurement(width: .wide), "en_US") == "3\u{A0}ell")
        var environment = EnvironmentValues()
        environment.locale = Locale(identifier: "zh_CN")
        #expect(Text(Measurement(value: 5, unit: UnitLength.kilometers), format: .measurement(width: .abbreviated, usage: .asProvided)).string(in: environment) == "5公里")
        // The library knows those of odd names too.
        let units: [Measurement<Dimension>] = [UnitLength.fathoms, UnitPressure.inchesOfMercury, UnitVolume.metricCups, UnitFuelEfficiency.litersPer100Kilometers, UnitMass.stones, UnitArea.acres, UnitEnergy.kilowattHours, UnitAcceleration.gravity]
            .map { Measurement(value: 2, unit: $0) }
        #expect(units.map { $0.formatted(.measurement(width: .wide, usage: .asProvided).locale(Locale(identifier: "en_US"))) }
            == ["2 fathoms", "2 inches of mercury", "2 metric cups", "2 liters per 100 kilometers", "2 stones", "2 acres", "2 kilowatt-hours", "2 g-force"])
    }

    @Test func aResourceIsShownAsAKeyIs() {
        let screen = Screen { VStack { Text(LocalizedStringResource("**B** \(1234)")); Text(LocalizedStringResource("[a](https://a.b)")) } }
        #expect(screen.texts == ["B", " 1,234", "a"] && attribute(screen, "B", "font") as? String == "system-bold 17.0")
        screen.send("onTap", to: "a")
        #expect(screen.backend.openedURLs.map(\.absoluteString) == ["https://a.b"])
        var german = EnvironmentValues()
        german.locale = Locale(identifier: "de_DE")
        #expect(Text(LocalizedStringResource("\(1.5)")).string(in: german) == "1,500000")
        #expect(Text(LocalizedStringResource("some.key", defaultValue: "**x** \(2)")).string(in: german) == "x 2")
        #expect(Text("a \(LocalizedStringResource("**b**"))").string(in: german) == "a b")
        #expect(String(localized: "\(1.5, format: .number)", locale: german.locale) == "1,5")
    }

    @Test func aTextIsReadWithItsPicturesOrAsItsAuthorSays() {
        func said(_ text: Text) -> [String] { Screen { text }.all.compactMap { $0.attributes["accessibilityLabel"] as? String } }
        #expect(said(Text(Image(systemName: "heart"))) == ["喜爱"])
        #expect(said(Text("a \(Image(systemName: "heart")) b")) == ["a 喜爱 b"])
        #expect(said(Text("a").accessibilityLabel("b")) == ["b"] && said(Text("a")).isEmpty)
        let sum = Text("1 ") + Text("kg").accessibilityLabel("kilogram").bold()
        #expect(said(sum) == ["1 kilogram"] && Screen { sum }.texts == ["1 ", "kg"])
        #expect(Text("\(Text("a").accessibilityLabel(Text("b"))) c").spoken(in: EnvironmentValues()) == "b c")
        #expect(Text("a").accessibilityLabel("b") != Text("a"))
    }

    @Test func signsThatCloseNothingAreReadInOneGo() {
        func time(_ count: Int) -> Duration {
            let texts = ["*a ", "[a ", "**a _b "].map { String(repeating: $0, count: count) }
            return ContinuousClock().measure { for text in texts { #expect(InlineMarkdown.runs(of: text).map(\.text) == [text]) } }
        }
        _ = time(100)
        // Eight times the text takes about eight times as long, not sixty-four times.
        #expect((0..<3).map { _ in time(8000) / time(1000) }.min()! < 24)
        #expect(InlineMarkdown.runs(of: "[a [b](u) *c **d* e").map(\.text) == ["[a ", "b", " ", "c **d", " e"])
    }

    @Test func anAttributedStringBringsItsAttributes() throws {
        var string = AttributedString("one two")
        let range = try #require(string.range(of: "two"))
        string[range].foregroundColor = .red
        string[range].font = .system(size: 30)
        string[range].backgroundColor = .yellow
        string[range].underlineStyle = Text.LineStyle(pattern: .dot, color: .green)
        let screen = Screen { Text(string).font(Self.ten).kerning(2) }
        #expect(screen.texts == ["one ", "two"])
        #expect(attribute(screen, "two", "font") as? String == "system 30.0" && attribute(screen, "one ", "font") as? String == "system 10.0")
        #expect(attribute(screen, "two", "color") as? String == Color.red.resolved(in: EnvironmentValues()).css)
        #expect(attribute(screen, "one ", "letterSpacing") as? Double == 2)
        #expect(screen.boxes(.yellow).map(\.size) == [CGSize(width: 45, height: 30)])
        let markdown = try AttributedString(markdown: "# Head\n\nA **b** [c](/d)", baseURL: URL(string: "https://x.y"))
        #expect(String(markdown.characters) == "HeadA b c")
        #expect(markdown.runs.compactMap(\.link).map(\.absoluteString) == ["https://x.y/d"])
        #expect(markdown.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized })
    }

    @Test func linesHaveTheHeightAndTheSpaceThatIsAskedFor() {
        func height(_ change: @escaping (Text) -> some View) -> CGFloat {
            let screen = Screen { change(Text(verbatim: "aaaa bbbb cccc").font(Self.ten)).frame(width: 25).background(.red) }
            return screen.boxes(.red)[0].height
        }
        #expect(height { $0 } == 30)
        #expect(height { $0.lineSpacing(4) } == 38)
        #expect(height { $0.lineHeight(.exact(points: 25)) } == 75)
        #expect(height { $0.lineHeight(.multiple(factor: 1.5)) } == 45)
        #expect(height { $0.lineHeight(.leading(increase: 3)) } == 39)
        #expect(height { $0.lineSpacing(4).lineLimit(2) } == 24)
        #expect(height { $0.lineLimit(5, reservesSpace: true) } == 50)
        #expect(height { $0.font(Self.ten.leading(.loose)) } == 36)
    }

    @Test func wordsStayWholeAndPunctuationWithItsWord() {
        func lines(_ text: String, _ width: CGFloat) -> [String] { Screen { Text(verbatim: text).font(Self.ten).lineHeight(.multiple(factor: 1)).frame(width: width) }.texts }
        #expect(lines("the quick brown", 50) == ["the quick ", "brown"])
        #expect(lines("今天天气，很好", 20) == ["今天天", "气，很好"])
        #expect(lines("abcdefghij", 25) == ["abcde", "fghij"])
        #expect(lines("a\n\nb", 50) == ["a", "b"])
        #expect(Screen { Text(verbatim: "aaaa bbbb").font(Self.ten).lineSpacing(1).multilineTextAlignment(.trailing).frame(width: 45) }.texts == ["aaaa bbbb"])
        let screen = Screen { Text(verbatim: "aaaa bb").font(Self.ten).lineSpacing(1).multilineTextAlignment(.trailing).frame(width: 25) }
        #expect(screen.text("bb").maxX == screen.text("aaaa ").minX + 20)
    }

    @Test func whatDoesNotFitIsCutWhereItIsAskedTo() {
        func shown(_ mode: Text.TruncationMode) -> String { Screen { (Text(verbatim: "abcdef") + Text(verbatim: "ghijkl").bold()).font(Self.ten).lineLimit(1).truncationMode(mode).frame(width: 30) }.texts.joined() }
        #expect(shown(.tail) == "abcde…" && shown(.head) == "…hijkl" && shown(.middle) == "abc…kl")
        let small = Screen { (Text(verbatim: "abcde") + Text(verbatim: "fghij").bold()).font(Self.ten).lineLimit(1).minimumScaleFactor(0.5).frame(width: 30) }
        #expect(small.texts == ["abcde", "fghij"])
        #expect((attribute(small, "abcde", "font") as? String).flatMap { Double($0.dropFirst(7)) }.map { $0 > 5.5 && $0 <= 6 } == true)
        let tight = Screen { Text(verbatim: "abcdefghij").font(Self.ten).lineLimit(1).allowsTightening(true).truncationMode(.middle).frame(width: 49) }
        #expect(tight.texts == ["abcd…ghij"])
    }

    @Test func severalLinesAreCutWhereItIsAskedToo() {
        func shown(_ mode: Text.TruncationMode, _ text: Text = Text(verbatim: "one two three four end")) -> [String] { Screen { text.font(Self.ten).lineLimit(2).truncationMode(mode).frame(width: 40) }.texts }
        #expect(shown(.middle) == shown(.middle, Text(verbatim: "one two three four ") + Text(verbatim: "end")))
        #expect(shown(.middle).first == "one two " && shown(.middle).last!.hasSuffix("end") && shown(.middle).last!.contains("…"))
        #expect(shown(.head).last!.hasPrefix("…") && shown(.tail) == ["one two three four end"])
        // Nothing disappears without a sign, however much room there is.
        #expect(Screen { Text("**a** b\nc").font(Self.ten).lineLimit(1).fixedSize() }.texts == ["a", " b…"])
    }

    @Test func stylesOfTheSurroundingsReachAllTexts() {
        let screen = Screen {
            VStack { Text("a"); Text("b").italic(false).kerning(1); Text("c").underline(false) }.italic().kerning(3).underline().textScale(.secondary).font(Self.ten)
        }
        #expect(attribute(screen, "a", "font") as? String == "system-italic 8.0" && attribute(screen, "b", "font") as? String == "system 8.0")
        #expect(attribute(screen, "a", "letterSpacing") as? Double == 3 && attribute(screen, "b", "letterSpacing") as? Double == 1)
        #expect(attribute(screen, "a", "textDecoration") as? String == "underline" && attribute(screen, "c", "textDecoration") == nil)
        let caps = Screen { Text(verbatim: "Ab").font(Self.ten.lowercaseSmallCaps()) }
        #expect(caps.texts == ["A", "B"] && attribute(caps, "B", "font") as? String == "system \(10 * 0.78)")
    }

    @Test func textGrowsWithTheSizeThatTheUserReads() {
        struct Sized: View {
            @ScaledMetric var side = 10.0
            var body: some View { Color.red.frame(width: side, height: side) }
        }
        let screen = Screen {
            VStack {
                Text("a"); Text("b").font(.system(size: 17)); Text("c").font(.custom("Inter", size: 34)); Text("d").font(.custom("Inter", fixedSize: 20)); Text("e").dynamicTypeSize(...DynamicTypeSize.xLarge)
                Sized()
            }.dynamicTypeSize(.xxxLarge)
        }
        #expect(["a", "b", "c", "d", "e"].map { attribute(screen, $0, "font") as? String } == ["system 23.0", "system 17.0", "Inter 46.0", "Inter 20.0", "system 19.0"])
        #expect(abs(screen.boxes(.red)[0].width - 10 * 23 / 17) < 0.01)
    }

    /// The older name of the same size, with cases of its own.
    @Test func theSizeOfTextHasTwoNames() {
        struct Named: View { @Environment(\.sizeCategory) private var size; var body: some View { Text(verbatim: "\(size) \(size.isAccessibilityCategory)") } }
        #expect(Screen { Named().dynamicTypeSize(.accessibility2) }.texts == ["accessibilityLarge true"])
        #expect(Screen { Named().environment(\.sizeCategory, .small) }.texts == ["small false"])
        #expect(attribute(Screen { Text("a").environment(\.sizeCategory, .extraExtraExtraLarge) }, "a", "font") as? String == "system 23.0")
        #expect(ContentSizeCategory.allCases.count == DynamicTypeSize.allCases.count && ContentSizeCategory.large < .accessibilityMedium)
    }

    @Test func picturesStandInTheText() {
        let screen = Screen { Text("a \(Image(systemName: "star")) b").font(Self.ten) }
        #expect(screen.texts.filter { ["a ", " b"].contains($0) } == ["a ", " b"])
        #expect(screen.text(" b").minX > screen.text("a ").maxX + 5)
    }

    @Test func linesInColorsAndPatternsAreDrawn() {
        let plain = Screen { Text(verbatim: "a").underline() }
        #expect(attribute(plain, "a", "textDecoration") as? String == "underline")
        let drawn = Screen { Text(verbatim: "a").underline(pattern: .dash, color: .red) }
        #expect(attribute(drawn, "a", "textDecoration") == nil && drawn.all.count > plain.all.count)
        let both = Screen { Text(verbatim: "a").underline().strikethrough() }
        #expect(both.all.count > plain.all.count)
    }

    @Test func aTextWithTwoLinksIsNamedOnceAndIdentified() {
        let screen = Screen { Text("[a](x:1) [b](x:2)").accessibilityIdentifier("links") }
        let named = screen.all.filter { $0.attributes["accessibilityId"] as? String == "links" }
        #expect(named.count == 1 && named[0].attributes["accessibilityLabel"] as? String == "a b" && named[0].attributes["accessibilityNavigation"] as? String == "cover")
    }
}

/// These set the time that texts go by, one after the other.
@MainActor @Suite(.serialized) struct LiveTextTests {
    private static let start = Date(timeIntervalSince1970: 1_700_000_000)
    private func say(_ text: Text, at offset: TimeInterval, _ locale: String = "en_US") -> String {
        var values = EnvironmentValues()
        values.locale = Locale(identifier: locale)
        values.timeZone = TimeZone(identifier: "UTC")!
        return ResolvedText(text, values, at: Self.start + offset).string
    }

    @Test func datesAreWrittenAsTheirStyleSays() {
        let date = Text(Self.start, style: .date), time = Text(Self.start, style: .time)
        #expect(say(date, at: 0) == "November 14, 2023" && say(time, at: 0).hasPrefix("10:13"))
        #expect(say(date, at: 0, "zh_CN") == "2023年11月14日")
        let timer = Text(Self.start, style: .timer), relative = Text(Self.start, style: .relative), offset = Text(Self.start, style: .offset)
        #expect([0, 62.5, -5, 3725].map { say(timer, at: $0) } == ["0:00", "1:02", "0:05", "1:02:05"])
        #expect([5, 125, 7320, -3600].map { say(relative, at: $0) } == ["5 sec", "2 min, 5 sec", "2 hr, 2 min", "1 hr"])
        #expect([5, -7320, 86400 * 40].map { say(offset, at: $0) } == ["+5 seconds", "-2 hours", "+1 month"])
        #expect(say(relative, at: 125, "zh_CN") == "2分钟5秒" || say(relative, at: 125, "zh_CN") == "2 分钟5 秒")
        #expect(say(Text(Self.start...Self.start + 3600), at: 0).contains("–"))
    }

    @Test func aTimerCountsWithinItsInterval() {
        let interval = Self.start...Self.start + 90
        #expect([-10, 0, 30.5, 90, 200].map { say(Text(timerInterval: interval), at: $0) } == ["1:30", "1:30", "1:00", "0:00", "0:00"])
        #expect([-10, 30.5, 200].map { say(Text(timerInterval: interval, countsDown: false), at: $0) } == ["0:00", "0:30", "1:30"])
        #expect(say(Text(timerInterval: interval, pauseTime: Self.start + 10), at: 60) == "1:20")
        #expect(say(Text(timerInterval: Self.start...Self.start + 5400, showsHours: false), at: 0) == "90:00")
    }

    @Test func timesThatAreFarAwayAreWaitedForInParts() async {
        let wait = WallClock.wait
        defer { WallClock.wait = wait }
        var waited: [TimeInterval] = []
        WallClock.wait = { waited.append($0); try await Task.sleep(nanoseconds: 1_000_000_000_000) }
        let screen = Screen { Text(timerInterval: Date.distantFuture...Date.distantFuture) }
        for _ in 0..<100 where waited.isEmpty { await Task.yield() }
        #expect(screen.texts == ["0:00"] && waited == [86_400])
        let left = SystemFormatStyle.Timer(countingDownIn: Self.start..<Date.distantFuture)
        #expect(String(left.format(Self.start).characters).hasPrefix("17"))
    }

    /// Between now and the moment that it names, a text says the same: what is new is never late.
    @Test func anOffsetSaysWhenItChanges() {
        let english = Locale(identifier: "en_US")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let withSeconds: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .day, .hour, .minute, .second], without: Set<Date.ComponentsFormatStyle.Field> = [.hour, .minute]
        for allowed in [withSeconds, without] {
            for count in 1...2 {
                for start in [-86_401, -86_400, -3601.5, -3600, -90, -61, -60, -2.5, 0, 59.5, 3599] as [TimeInterval] {
                    let offset = DateOffsetText(anchor: Self.start, allowed: allowed, count: count, isWide: false, sign: .never)
                    var now = Self.start + start
                    for _ in 0..<5 {
                        let (text, next) = offset.reading(at: now, english, calendar)
                        guard let next, next > now else { Issue.record("Nothing comes after \(now.timeIntervalSince(Self.start))"); break }
                        // It names a moment a little after the change.
                        for part in [0.1, 0.5, 1] where next.timeIntervalSince(now) > 0.01 {
                            let then = now + (next.timeIntervalSince(now) - 0.003) * part
                            #expect(offset.text(at: then, english, calendar) == String(text.characters), "\(count) units, \(then.timeIntervalSince(Self.start))")
                        }
                        now = next
                    }
                }
            }
        }
        let left = SystemFormatStyle.DateOffset(to: Self.start), hour = Self.start - 3600
        #expect(left.discreteInput(after: hour).map { $0.timeIntervalSince(hour) < 1.1 } == true)
    }

    @Test func aNameGoesOnWithTheTime() async {
        let (now, wait) = (WallClock.now, WallClock.wait)
        defer { (WallClock.now, WallClock.wait) = (now, wait) }
        nonisolated(unsafe) var time = Self.start
        WallClock.now = { time }
        WallClock.wait = { time += $0 }
        let screen = Screen { Toggle(isOn: .constant(true)) { Text(timerInterval: Self.start...Self.start + 3) } }
        func name() -> String? { screen.all.first { $0.attributes["accessibilityCategory"] as? String == "checkbox" }?.attributes["accessibilityLabel"] as? String }
        #expect(name() == "0:03")
        for _ in 0..<200 where name() != "0:00" { await Task.yield(); screen.session.update() }
        #expect(name() == "0:00")
    }

    @Test func aTextThatShowsTheTimeGoesOn() async throws {
        let (now, wait) = (WallClock.now, WallClock.wait)
        defer { (WallClock.now, WallClock.wait) = (now, wait) }
        nonisolated(unsafe) var time = Self.start
        var waited: [TimeInterval] = []
        WallClock.now = { time }
        WallClock.wait = { waited.append($0); time += $0 }
        let screen = Screen { Text(timerInterval: Self.start...Self.start + 3) }
        #expect(screen.texts == ["0:03"])
        for text in ["0:02", "0:01", "0:00"] {
            for _ in 0..<100 where screen.texts != [text] { await Task.yield(); screen.session.update() }
            #expect(screen.texts == [text])
        }
        for _ in 0..<20 { await Task.yield(); screen.session.update() }
        #expect(waited.count == 3)
    }
}

@MainActor struct FormatAndLabelTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    @Test func clocksSayTheTime() {
        let hour = start..<start.addingTimeInterval(3600)
        func timer(_ passed: TimeInterval, _ style: SystemFormatStyle.Timer) -> String { String(style.format(start.addingTimeInterval(passed)).characters) }
        #expect(timer(0, .timer(countingUpIn: hour)) == "0:00")
        #expect(timer(65.5, .timer(countingUpIn: hour)) == "1:05")
        #expect(timer(65.5, .timer(countingDownIn: hour)) == "58:55")
        #expect(timer(9999, .timer(countingUpIn: hour)) == "1:00:00")
        let watch = SystemFormatStyle.Stopwatch.stopwatch(startingAt: start)
        #expect(String(watch.format(start.addingTimeInterval(61.256)).characters) == "01:01.25")
    }
    @Test func offsetsHaveTheUnitsThatAreDocumented() {
        func say<F: FormatStyle>(_ style: F, _ days: Double) -> String where F.FormatInput == Date, F.FormatOutput == AttributedString {
            String(style.locale(Locale(identifier: "en_US")).format(start.addingTimeInterval(days * 86_400)).characters)
        }
        #expect(say(SystemFormatStyle.DateOffset(to: start), 16) == "2 weeks, 2 days")
        #expect(say(.offset(to: start), 16) == "16 days")
        #expect(!say(SystemFormatStyle.DateReference(to: start), 20.0 / 86_400).contains("second") && !say(.reference(to: start), 20.0 / 86_400).contains("second"))
        #expect(SystemFormatStyle.DateReference(to: start, allowedFields: [.hour], thresholdField: .day) == .reference(to: start, allowedFields: [.hour, .day]))
    }
    @Test func stylesCanBeKeptInAFile() throws {
        struct Settings: Codable, Equatable { var date = Text.DateStyle.timer, text = Font.TextStyle.caption2 }
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(Settings())) == Settings())
    }
    @Test func aTextFollowsAFormatThatChanges() {
        let real = WallClock.now
        defer { WallClock.now = real }
        let now = start
        WallClock.now = { now.addingTimeInterval(5) }
        #expect(Screen { Text(.currentDate, format: .stopwatch(startingAt: now, maxPrecision: .seconds(1))) }.texts == ["00:05"])
    }
    @Test func labelsKeepRoomForTheirIcons() {
        let ten = Font.system(size: 10)
        let screen = Screen { VStack(alignment: .leading) { Label { Text("a") } icon: { Color.red.frame(width: 10, height: 10) }; Label { Text("b") } icon: { Color.red.frame(width: 30, height: 10) } }
            .font(ten).labelReservedIconWidth(20).labelIconToTitleSpacing(4) }
        #expect(screen.text("a").minX == screen.boxes(.red)[0].midX + 10 + 4)
        #expect(screen.text("b").minX == screen.boxes(.red)[1].maxX + 4)
        #expect(Screen { Label("x", systemImage: "star").labelStyle(.titleOnly) }.texts == ["x"])
    }

    @Test func aTextOfSeveralLooksRunsAsItsLettersDo() {
        let screen = Screen(CGSize(width: 200, height: 100)) { (Text("one ") + Text("two").bold()).frame(width: 200, alignment: .leading).environment(\.layoutDirection, .rightToLeft) }
        #expect(screen.text("one ").maxX <= screen.text("two").minX + 0.01, "Letters that run from the left are not turned around")
        #expect(abs(screen.text("two").maxX - 200) < 1, "but the line begins at the right")
    }
    @Test func aFontCanBeWider() {
        let plain = Screen { Text("wide").font(.system(size: 10)).accessibilityIdentifier("t") }, wide = Screen { Text("wide").font(.system(size: 10).width(.expanded)).accessibilityIdentifier("t") }
        let label = wide.all.first { $0.attributes["value"] as? String == "wide" }!
        func width(_ screen: Screen) -> CGFloat { screen.all.first { $0.attributes["accessibilityId"] as? String == "t" }!.place.width }
        #expect(width(wide) > width(plain) * 1.1 && label.parent?.attributes["scaleX"] as? Double == 1.2)
        #expect(width(Screen { Text("wide").font(.system(size: 10)).fontWidth(.condensed).accessibilityIdentifier("t") }) < width(plain))
    }
    @Test func aPlaceholderStandsForEveryLook() {
        let screen = Screen { (Text("one ") + Text("two").bold()).redacted(reason: .placeholder) }
        #expect(screen.texts.isEmpty && screen.all.contains { $0.attributes["accessibilityNavigation"] as? String == "ignored" && $0.attributes["background"] != nil })
    }
    @Test func aLinkWithAShadowIsOneLink() {
        var opened: [URL] = []
        let screen = Screen { Text("see [it](x:1)").foregroundStyle(Color.red.shadow(.drop(color: .black, radius: 2)).shadow(.inner(radius: 1))).environment(\.openURL, OpenURLAction { opened.append($0); return .handled }) }
        let links = screen.all.filter { $0.attributes["accessibilityCategory"] as? String == "link" }
        #expect(links.count == 1 && links.first?.attributes["accessibilityLabel"] as? String == "it")
        if let link = links.first { screen.session.event(element: link.id, name: "onTap", arguments: "[{}]") }
        #expect(opened.map(\.absoluteString) == ["x:1"])
    }
}
