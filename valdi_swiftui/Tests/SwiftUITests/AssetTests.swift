import Foundation
@testable import SwiftUI
import Testing
@testable import UIKit

/// Catalogs as `tools/compile_assets.py` leaves them in a bundle, from the sources that an app has them in.
@MainActor @Suite(.serialized) struct AssetTests {
    /// A folder of its own for each test: a catalog is read once.
    private final class Folder {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("assets-\(UUID().uuidString)")
        init() { try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        deinit { try? FileManager.default.removeItem(at: url) }
        func write(_ path: String, _ content: Data) {
            let file = url.appendingPathComponent(path)
            try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try! content.write(to: file)
        }
        func write(_ path: String, _ content: String) { write(path, Data(content.utf8)) }
        func text(_ path: String) -> String { (try? String(contentsOf: url.appendingPathComponent(path), encoding: .utf8)) ?? "" }
        var bundle: Bundle { Bundle(path: url.path)! }
        /// What the tool says of what it leaves out.
        func compile(_ catalog: String, _ options: String...) -> String {
            let tool = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../tools/compile_assets.py").standardized.path
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["python3", tool, url.path, url.appendingPathComponent(catalog).path] + options
            process.standardError = pipe
            process.standardOutput = pipe
            try! process.run()
            let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            #expect(process.terminationStatus == 0)
            return said
        }
    }
    private static func png(_ width: UInt8, _ height: UInt8) -> Data {
        Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, width, 0, 0, 0, height, 8, 6, 0, 0, 0])
    }
    private static func color(_ red: String, _ green: String, _ blue: String, space: String = "srgb", dark: Bool = false) -> String {
        #"{"idiom":"universal",\#(dark ? #""appearances":[{"appearance":"luminosity","value":"dark"}],"# : "")"color":{"color-space":"\#(space)","components":{"red":"\#(red)","green":"\#(green)","blue":"\#(blue)","alpha":"0.500"}}}"#
    }
    /// An app's catalog with one of everything.
    private static func catalog() -> Folder {
        let folder = Folder()
        folder.write("A.xcassets/Contents.json", #"{"info":{"version":1,"author":"xcode"}}"#)
        folder.write("A.xcassets/blue-bg.colorset/Contents.json", #"{"colors":[\#(color("0xFF", "128", "0.250")),\#(color("0x00", "0", "1.000", dark: true))]}"#)
        folder.write("A.xcassets/wide.colorset/Contents.json", #"{"colors":[\#(color("1.000", "0.000", "0.000", space: "display-p3"))]}"#)
        folder.write("A.xcassets/grey.colorset/Contents.json", #"{"colors":[{"idiom":"universal","color":{"color-space":"extended-gray","components":{"white":"0.300","alpha":"1.000"}}}]}"#)
        folder.write("A.xcassets/own.colorset/Contents.json", #"{"colors":[{"idiom":"universal","color":{"platform":"ios","reference":"systemRedColor"}}]}"#)
        folder.write("A.xcassets/AccentColor.colorset/Contents.json", #"{"colors":[\#(color("0x10", "0x20", "0x30"))]}"#)
        folder.write("A.xcassets/empty.colorset/Contents.json", #"{"colors":[{"idiom":"universal"}]}"#)
        folder.write("A.xcassets/Moods/Contents.json", #"{"properties":{"provides-namespace":true}}"#)
        folder.write("A.xcassets/Moods/URLIcon.imageset/Contents.json", #"""
            {"images":[{"idiom":"universal","scale":"1x","filename":"a.png"},{"idiom":"universal","scale":"2x","filename":"a 2.png"},{"idiom":"universal","scale":"3x"},
                       {"idiom":"universal","scale":"1x","filename":"dark.png","appearances":[{"appearance":"luminosity","value":"dark"}]},
                       {"idiom":"ipad","scale":"1x","filename":"pad.png"},{"idiom":"watch","scale":"1x","filename":"watch.png"}],
             "properties":{"template-rendering-intent":"template"}}
            """#)
        for (name, width) in [("a.png", 10), ("a 2.png", 20), ("dark.png", 11), ("pad.png", 12), ("watch.png", 13)] { folder.write("A.xcassets/Moods/URLIcon.imageset/" + name, png(UInt8(width), 10)) }
        folder.write("A.xcassets/Plain/drawn.imageset/Contents.json", #"{"images":[{"idiom":"universal","filename":"d.svg"}]}"#)
        folder.write("A.xcassets/Plain/drawn.imageset/d.svg", #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 12"/>"#)
        folder.write("A.xcassets/paper.imageset/Contents.json", #"{"images":[{"idiom":"universal","filename":"p.pdf"}]}"#)
        folder.write("A.xcassets/paper.imageset/p.pdf", "%PDF-1.4")
        folder.write("A.xcassets/AppIcon.appiconset/Contents.json", "{}")
        return folder
    }

    private func around(dark: Bool = false, contrast: Bool = false, scale: CGFloat = 1, pad: Bool = false) -> _AssetCatalog.Surroundings { .init(isDark: dark, isContrasted: contrast, scale: scale, isPad: pad) }

    @Test func picturesSuitTheirSurroundings() {
        let folder = Self.catalog()
        let said = folder.compile("A.xcassets")
        #expect(said.contains("paper.imageset/p.pdf") && !said.contains("AppIcon"))
        let catalog = _AssetCatalog.of(folder.bundle), name = "Moods/URLIcon"
        func width(_ around: _AssetCatalog.Surroundings) -> Int? { catalog.picture(name, around)?.image.width }
        #expect(width(around()) == 10 && width(around(scale: 2)) == 20 && width(around(scale: 3)) == 20)
        // Made for the dark, or for a tablet, though another has more pixels.
        #expect(width(around(dark: true, scale: 2)) == 11 && width(around(scale: 2, pad: true)) == 12)
        #expect(catalog.picture(name, around(scale: 2))?.scale == 2 && catalog.picture(name, around())?.isTemplate == true)
        #expect(catalog.picture("drawn", around(scale: 3)).map { [$0.image.width, $0.image.height] } == [24, 12])
        #expect(catalog.picture("URLIcon", around()) == nil && catalog.picture("paper", around()) == nil)
        #expect(_AssetCatalog.of(folder.bundle) === catalog)
    }

    @Test func colorsAreReadInEveryNotation() {
        let folder = Self.catalog()
        _ = folder.compile("A.xcassets")
        let catalog = _AssetCatalog.of(folder.bundle)
        func parts(_ name: String, dark: Bool = false) -> [Double] { catalog.color(name).map { let c = $0[isDark: dark, isContrasted: false]; return [c.x, c.y, c.z, c.w].map { ($0 * 100).rounded() / 100 } } ?? [] }
        #expect(parts("blue-bg") == [1, 0.5, 0.25, 0.5] && parts("blue-bg", dark: true) == [0, 0, 1, 0.5])
        // The red of a wide screen lies outside of sRGB.
        #expect(parts("wide")[0] > 1.05 && parts("wide")[1] < -0.2)
        #expect(parts("grey") == [0.3, 0.3, 0.3, 1])
        #expect(catalog.color("own")![isDark: true, isContrasted: false] == _SystemColors.all["systemRed"]![isDark: true, isContrasted: false])
        #expect(catalog.color("empty") == nil && catalog.accent != nil)
        // What is not there is clear, and an app that asks for it by UIKit hears nil.
        #expect(catalog.expectedColor("none")[isDark: false, isContrasted: false].w == 0)
        #expect(UIColor(named: "none", in: folder.bundle, compatibleWith: nil) == nil && UIColor(named: "blue-bg", in: folder.bundle, compatibleWith: nil) != nil)
    }

    @Test func namesBecomeSymbolsAsInXcode() {
        let folder = Self.catalog()
        _ = folder.compile("A.xcassets", "--swift", folder.url.appendingPathComponent("Assets.swift").path, "--module")
        let made = folder.text("Assets.swift")
        for part in ["static let blueBg = ColorResource(name: \"blue-bg\", bundle: resourceBundle)", "static let accent = ColorResource(name: \"AccentColor\"", "enum Moods {",
                     "static let urlIcon = ImageResource(name: \"Moods/URLIcon\"", "Bundle.module", "SwiftUI.Color(ColorResource.blueBg)", "static let drawn = ImageResource(name: \"drawn\""] {
            #expect(made.contains(part), "\(part)")
        }
        #expect(!made.contains("paper") && !made.contains("empty"))
    }

    @Test func aDrawingIsAsLargeAsABrowserHasIt() {
        let folder = Folder()
        let drawings = ["units": (#"width="1in" height="48pt""#, [96, 64]), "metric": (#"width="25.4mm" height="2.54cm""#, [96, 96]), "font": (#"width="2em" height="1e1""#, [32, 10]),
                        "percent": (#"width="100%" height="100%" viewBox="0 0 24 12""#, [24, 12]), "one": (#"width="48" viewBox="0 0 24 12""#, [48, 24]),
                        "wrong": (#"viewBox="0 0 100% 100%""#, []), "nothing": (#"viewBox="0 0 0 5""#, []), "unknown": (#"width="3foo" height="NaN""#, [])]
        for (name, drawing) in drawings {
            folder.write("A.xcassets/\(name).imageset/Contents.json", #"{"images":[{"idiom":"universal","filename":"d.svg"}]}"#)
            folder.write("A.xcassets/\(name).imageset/d.svg", #"<svg xmlns="http://www.w3.org/2000/svg" \#(drawing.0)/>"#)
        }
        // What one of them does not say is no reason to be without the others.
        let said = folder.compile("A.xcassets"), catalog = _AssetCatalog.of(folder.bundle)
        for (name, drawing) in drawings {
            #expect((catalog.picture(name, around()).map { [$0.image.width, $0.image.height] } ?? []) == drawing.1, "\(name)")
            #expect(said.contains("\(name).imageset/d.svg") == drawing.1.isEmpty, "\(name)")
        }
    }

    @Test func aGroupMayHaveAnyName() {
        let folder = Folder(), color = #"{"colors":[\#(Self.color("1", "1", "1"))]}"#
        folder.write("A.xcassets/v1.0/ok.colorset/Contents.json", color)
        folder.write("A.xcassets/Icons.old/Contents.json", #"{"properties":{"provides-namespace":true}}"#)
        folder.write("A.xcassets/Icons.old/ok.colorset/Contents.json", color)
        folder.write("A.xcassets/heart.dataset/Contents.json", "{}")
        let said = folder.compile("A.xcassets"), catalog = _AssetCatalog.of(folder.bundle)
        #expect(catalog.color("ok") != nil && catalog.color("Icons.old/ok") != nil)
        #expect(said.contains("heart.dataset: this kind") && !said.contains("v1.0") && !said.contains("Icons.old:"))
    }

    /// Two squares and a circle on a baseline at 200, as wide as 80 of 100, in the weights that a template has at least.
    private static func template() -> String {
        func group(_ name: String, _ x: Int, _ size: Int) -> String {
            """
            <g id="\(name)" transform="matrix(1 0 0 1 \(x) 200)">
             <path class="hierarchical-0:secondary multicolor-0:systemRedColor" d="M10-\(size)h60v\(size)h-60z"/>
             <path class="hierarchical-1:primary multicolor-1:custom" d="M20,-10 a5 5 0 1 0 10 0 a5 5 0 1 0 -10 0 Z"/>
            </g>
            """
        }
        return """
            <svg xmlns="http://www.w3.org/2000/svg" width="800" height="600"><style>.multicolor-1:custom {fill:#00FF00}</style>
            <g id="Guides"><line id="Baseline-S" x1="0" x2="800" y1="200" y2="200"/><line id="Capline-S" x1="0" x2="800" y1="130" y2="130"/>
            <line id="left-margin-Regular-S" x1="300" x2="300" y1="0" y2="300"/><line id="right-margin-Regular-S" x1="380" x2="380" y1="0" y2="300"/></g>
            <g id="Symbols">\(group("Ultralight-S", 100, 60))\(group("Regular-S", 300, 80))\(group("Black-S", 500, 100))</g></svg>
            """
    }
    @Test func anAppDrawsItsOwnSymbols() {
        let folder = Folder()
        for (name, content) in [("mark", Self.template()), ("broken", "<svg"), ("bare", "<svg xmlns=\"http://www.w3.org/2000/svg\"/>")] {
            folder.write("A.xcassets/\(name).symbolset/Contents.json", #"{"symbols":[{"idiom":"universal","filename":"s.svg"}]}"#)
            folder.write("A.xcassets/\(name).symbolset/s.svg", content)
        }
        let said = folder.compile("A.xcassets", "--swift", folder.url.appendingPathComponent("Assets.swift").path)
        #expect(said.contains("broken.symbolset/s.svg") && said.contains("bare.symbolset/s.svg") && !said.contains("mark.symbolset"))
        #expect(folder.text("Assets.swift").contains("static let mark = ImageResource(name: \"mark\""))
        let bundle = folder.bundle, symbol = _AssetCatalog.of(bundle).symbol("mark")!
        // A template of three weights has the others between them, and those of other scales are as much larger or smaller.
        func top(_ weight: Font.Weight) -> CGFloat? { symbol.drawing(weight: weight.rawValue)?.drawing.top }
        #expect(top(.regular) == -80 && top(.black) == -100 && top(.thin) == -65 && symbol.drawing()?.factor == 1.25)
        #expect(symbol.drawing()?.drawing.width == 80)

        let image = UIImage(named: "mark", in: bundle, compatibleWith: nil)
        #expect(image?.isSymbolImage == true && image?.cgImage == nil && abs(image!.size.width - 17) < 0.01)
        #expect(UIImage(named: "broken", in: bundle, compatibleWith: nil) == nil)

        func colors(_ mode: SymbolRenderingMode?) -> [String] {
            Screen { Image("mark", bundle: bundle).symbolRenderingMode(mode).foregroundStyle(.blue, .orange).font(.system(size: 100)) }.all.compactMap { $0.attributes["fillColor"] as? String }
        }
        func css(_ color: Color) -> String { color.resolved(in: EnvironmentValues()).css }
        // One color for all of it is one shape.
        #expect(colors(.monochrome) == [css(.blue)])
        #expect(colors(.palette) == [css(.orange), css(.blue)])
        #expect(colors(.multicolor) == [css(.red), css(Color(red: 0, green: 1, blue: 0))])

        // It stands on the line of the letters beside it, and a screen reader says its name.
        let line = Screen { HStack(alignment: .firstTextBaseline, spacing: 0) { Image("mark", bundle: bundle); Text(verbatim: "a"); Button {} label: { Image("mark", bundle: bundle) } }.font(.system(size: 100)) }
        let drawn = line.all.first { $0.attributes["path"] != nil }!
        #expect(drawn.frame.size == CGSize(width: 100, height: 100))
        #expect(line.all.contains { ($0.attributes["accessibilityLabel"] as? String) == "mark" })
    }

    @Test func everySymbolCanBeCompiled() {
        let folder = Folder(), color = #"{"colors":[\#(Self.color("1", "1", "1"))]}"#
        // Three that mean something else in Swift, one that is called as its neighbor's folder, one without a letter, and two that need quotes.
        for name in ["self", "init", "Protocol/b", "1a", "1a/x", "★", "Self/a", "default"] { folder.write("A.xcassets/\(name).colorset/Contents.json", color) }
        for name in ["1a", "Self", "Protocol"] { folder.write("A.xcassets/\(name)/Contents.json", #"{"properties":{"provides-namespace":true}}"#) }
        let said = folder.compile("A.xcassets", "--swift", folder.url.appendingPathComponent("Assets.swift").path), made = folder.text("Assets.swift")
        for part in ["UIKit.UIColor(resource: ColorResource.`Self`.a)", "SwiftUI.Color(ColorResource.`default`)", "enum `Self` {", "static let _1a = "] { #expect(made.contains(part), "\(part)") }
        for part in ["`self`", "`init`", "Protocol", "static let _ ="] { #expect(!made.contains(part), "\(part)") }
        for name in ["self", "init", "Protocol/b", "1a/x", "★"] { #expect(said.contains("warning: \(name): "), "\(name)") }
        // They are there by their names.
        let catalog = _AssetCatalog.of(folder.bundle)
        #expect(catalog.color("1a/x") != nil && catalog.color("★") != nil && catalog.color("self") != nil)
    }

    @Test func viewsShowWhatTheColorSchemeAsksFor() {
        let folder = Self.catalog()
        _ = folder.compile("A.xcassets")
        let bundle = folder.bundle
        func shown(_ view: some View) -> [RecordingBackend.Node] { Screen { view }.all.filter { $0.name == "ExternalTextureView" } }
        let image = Image(ImageResource(name: "Moods/URLIcon", bundle: bundle)).renderingMode(.original)
        #expect(shown(image).first?.place.size == CGSize(width: 10, height: 10))
        #expect(shown(image.environment(\.colorScheme, .dark)).first?.place.size == CGSize(width: 11, height: 10))
        // Twice the pixels, in half the room.
        #expect(shown(image.environment(\.displayScale, 2)).first?.place.size == CGSize(width: 10, height: 5))
        #expect(shown(Image("none", bundle: bundle)).isEmpty)
        func paint(_ scheme: ColorScheme) -> String? { Screen { Color("blue-bg", bundle: bundle).environment(\.colorScheme, scheme) }.all.compactMap { $0.attributes["background"] as? String }.last }
        #expect(paint(.light) != nil && paint(.light) != paint(.dark))
        // Its name is read, unless it is only an ornament.
        #expect(shown(Image("drawn", bundle: bundle)).first?.attributes["accessibilityLabel"] as? String == "drawn")
        #expect(shown(Image(decorative: "drawn", bundle: bundle)).first?.attributes["accessibilityLabel"] == nil)
        #expect(shown(Image("drawn", bundle: bundle, label: Text(verbatim: "a boat"))).first?.attributes["accessibilityLabel"] as? String == "a boat")
        #expect(shown(Label { Text(verbatim: "sail") } icon: { Image(decorative: "drawn", bundle: bundle) }).count == 1)
    }

    @Test func picturesThatLieInTheBundleAreFoundByName() {
        let folder = Folder()
        folder.write("logo.png", Self.png(8, 8))
        folder.write("logo@2x.png", Self.png(16, 16))
        let bundle = folder.bundle
        #expect(UIImage(named: "logo", in: bundle, compatibleWith: UITraitCollection(displayScale: 2))?.scale == 2)
        #expect(UIImage(named: "logo.png", in: bundle, compatibleWith: UITraitCollection(displayScale: 1))?.size == CGSize(width: 8, height: 8))
        #expect(UIImage(named: "other", in: bundle, compatibleWith: nil) == nil && UIImage(named: "", in: bundle, compatibleWith: nil) == nil)
    }
}
