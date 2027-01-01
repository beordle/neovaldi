import Foundation
@testable import CoreGraphics
import Testing
@testable import SwiftUI

@MainActor struct PaintTests {
    private let environment = EnvironmentValues()
    private var dark: EnvironmentValues { var environment = EnvironmentValues(); environment.colorScheme = .dark; return environment }
    private func color(_ style: some ShapeStyle, _ environment: EnvironmentValues = EnvironmentValues()) -> Color.RGBA { style._resolve(in: environment).paint.color }

    @Test func theLevelsOfAStyleAreFainter() {
        #expect(abs(color(Color.red.secondary).opacity - 0.5) < 1e-9 && abs(color(Color.red.tertiary).opacity - 0.25) < 1e-9)
        #expect(color(.secondary) == Color.secondary.resolved(in: environment))
        var inRed = EnvironmentValues()
        inRed.foreground = AnyShapeStyle(Color.red)
        #expect(color(.primary, inRed) == color(Color.red) && color(.secondary, inRed) == color(Color.red.secondary))
        // A level is one of the styles that there are: it does not add up.
        inRed.foreground = AnyShapeStyle(.secondary)
        inRed.foreground = AnyShapeStyle(.secondary)
        #expect(color(.foreground, inRed) == color(Color.red.secondary) && color(.primary, inRed) == color(Color.red))
    }
    @Test func severalStylesAreTheLevels() {
        let screen = Screen { VStack { Text(verbatim: "a").foregroundStyle(.secondary); Text(verbatim: "b").foregroundStyle(.tertiary) }.foregroundStyle(.red, .blue) }
        func color(_ text: String) -> String? { screen.all.first { $0.attributes["value"] as? String == text }!.attributes["color"] as? String }
        #expect(color("a") == Color.blue.resolved(in: environment).css && color("b") == Color.blue.resolved(in: environment).opacity(0.5).css)
    }
    @Test func theBackgroundIsWhatWasSet() {
        #expect(color(.background) == color(Color.white) && color(.background, dark) == color(Color.black))
        var red = EnvironmentValues()
        red.backgroundStyle = AnyShapeStyle(Color.red)
        #expect(color(.background, red) == color(Color.red))
        let screen = Screen { Text(verbatim: "a").background().backgroundStyle(.red) }
        #expect(screen.boxes(.red).count == 1)
    }
    @Test func colorsMixAsTheyLook() {
        let middle = Color.black.mix(with: .white, by: 0.5).resolved(in: environment), device = Color.black.mix(with: .white, by: 0.5, in: .device).resolved(in: environment)
        #expect(abs(device.red - 0.5) < 1e-6 && abs(middle.red - 0.389) < 0.005 && abs(middle.red - middle.blue) < 1e-6)
        #expect(Color.red.mix(with: .blue, by: 0).resolved(in: environment).css == Color.red.resolved(in: environment).css)
        let same = Oklab(color(Color.red)).color(opacity: 1), red = color(Color.red)
        #expect(abs(same.red - red.red) < 1e-4 && abs(same.green - red.green) < 1e-4 && abs(same.blue - red.blue) < 1e-4)
    }
    @Test func aResolvedColorHasItsLight() {
        let gray = Color(.sRGB, white: 0.5).resolve(in: environment)
        #expect(abs(gray.linearRed - 0.2140) < 0.001 && abs(gray.red - 0.5) < 0.001 && gray.opacity == 1)
        let back = Color(gray).resolved(in: environment)
        #expect(abs(back.red - color(Color(.sRGB, white: 0.5)).red) < 1e-4)
        #expect(Color.red.description == "red" && Color(.sRGB, red: 1, green: 0, blue: 0).description.hasPrefix("#"))
    }
    @Test func aGradientInTheMiddleOfNowhereGetsItsOwnPlace() {
        let screen = Screen { RadialGradient(colors: [.red, .blue], center: .topLeading, startRadius: 0, endRadius: 50).frame(width: 100, height: 50) }
        let shape = screen.all.first { $0.attributes["fillGradient"] != nil }!
        #expect((shape.attributes["fillGradient"] as! String).hasPrefix("radial-gradient(in oklab, "))
        #expect(abs(shape.place.midX - 50) < 0.01 && abs(shape.place.midY - 175) < 0.01 && shape.place.width == shape.place.height)
        #expect(screen.all.contains { ($0.attributes["fillGradient"] as? String)?.contains(" 44.7") == true })
    }
    @Test func anAskewGradientRunsAlongItsLine() {
        // From (25, 0) to (75, 100) of a box of 100: the engine's diagonal of a place around that line's middle.
        let paint = GradientPaint(stops: [.init(color: .mask, location: 0), .init(color: .clear, location: 1)], kind: .linear(UnitPoint(x: 0.25, y: 0), UnitPoint(x: 0.75, y: 1)))
        let (frame, css) = paint.placed(in: CGSize(width: 100, height: 100), around: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(frame == CGRect(x: 0, y: -50, width: 100, height: 200) && css.hasPrefix("linear-gradient(315.0deg in oklab, "))
        #expect(css.contains("25.0%") && css.contains("75.0%"))
    }
    /// The angles are those of the box stretched to a square, so what the engine fills is as much wider than it is high.
    @Test func anAngularGradientIsStretchedWithItsBox() {
        var paint = GradientPaint(stops: [.init(color: .mask, location: 0), .init(color: .clear, location: 1)], kind: .angular(.center, .zero, .degrees(360)))
        let size = CGSize(width: 200, height: 100), whole = CGRect(origin: .zero, size: size)
        #expect(paint.placed(in: size, around: whole).frame == whole)
        paint.kind = .angular(.topLeading, .zero, .degrees(360))
        #expect(paint.placed(in: size, around: whole).frame == CGRect(x: -200, y: -100, width: 400, height: 200))
        // A part of a larger one, and one of a canvas, whose angles are those of its points.
        (paint.kind, paint.bounds) = (.angular(.center, .zero, .degrees(360)), CGRect(x: 0, y: 0, width: 400, height: 100))
        #expect(paint.placed(in: size, around: whole).frame == CGRect(x: 0, y: 0, width: 400, height: 100))
        (paint.kind, paint.bounds) = (.angular(UnitPoint(x: 100, y: 50), .zero, .degrees(360)), GraphicsContext.Shading.points)
        #expect(paint.placed(in: size, around: whole).frame == CGRect(x: 0, y: -50, width: 200, height: 200))
    }
    /// Where a color of a gradient is needed here, it is the engine's: each counts by its opacity.
    @Test func theColorsOfAGradientCountByTheirOpacity() {
        func middle(_ mixing: GradientPaint.Mixing, _ a: Color, _ b: Color) -> Color.RGBA {
            GradientPaint(stops: [.init(color: color(a), location: 0), .init(color: color(b), location: 1)], kind: .linear(.top, .bottom), mixing: mixing).color(at: 0.5)
        }
        let red = Color(red: 1, green: 0, blue: 0), clear = Color(red: 0, green: 0, blue: 0, opacity: 0)
        for mixing in [GradientPaint.Mixing.encoded, .perceptual, .light] {
            let faint = middle(mixing, red, clear)
            #expect(abs(faint.red - 1) < 1e-3 && abs(faint.green) < 0.02 && abs(faint.blue) < 0.02 && abs(faint.opacity - 0.5) < 1e-9)
        }
        #expect(abs(middle(.encoded, .black, .white).red - 0.5) < 1e-3 && abs(middle(.perceptual, .black, .white).red - 0.389) < 0.005 && abs(middle(.light, .black, .white).red - 0.735) < 0.002)
        let half = GradientPaint(stops: [.init(color: color(.black), location: 0), .init(color: color(.white), location: 1)], kind: .linear(.top, .bottom), mixing: .encoded).part(from: 0.25, to: 0.75)
        #expect(half.stops.map(\.location) == [-0.5, 1.5] && abs(half.color(at: 0).red - 0.25) < 1e-3)
    }
    @Test func aMeshIsAPictureOfItsColors() throws {
        let points: [SIMD2<Float>] = [[0, 0], [1, 0], [0, 1], [1, 1]], white = Color(.displayP3, white: 1), black = Color(.displayP3, white: 0)
        let mesh = MeshGradient(width: 2, height: 2, points: points, colors: [white, black, white, black], smoothsColors: false)
        guard case .picture(let paint) = mesh._resolve(in: environment).paint, case .picture(let again) = mesh._resolve(in: environment).paint else { Issue.record("No picture"); return }
        #expect(paint.picture === again.picture && paint.picture.width == 64 && paint.picture.height == 64)
        let screen = Screen { mesh.clipShape(Circle()).frame(width: 40, height: 40) }
        #expect(screen.all.contains { $0.name == "ExternalTextureView" && $0.place.size == CGSize(width: 40, height: 40) })
    }
    @Test func aFileOfPixelsIsAPNG() {
        let file = [UInt8](PNG.file(1, 1, [255, 0, 0, 255]))
        // What any encoder writes for one red pixel that is not compressed, but for the order of its chunks.
        #expect(Array(file.prefix(33)) == [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 0x1F, 0x15, 0xC4, 0x89])
        #expect(Array(file.suffix(12)) == [0, 0, 0, 0, 73, 69, 78, 68, 0xAE, 0x42, 0x60, 0x82])
    }
    @Test func aShadowInsideIsCutToItsShape() {
        let screen = Screen { Circle().fill(.red.shadow(.inner(radius: 4))).frame(width: 40, height: 40) }
        let group = screen.all.first { $0.attributes["isolated"] as? Bool == true }!
        #expect(group.children.count == 2 && group.children[1].attributes["blendMode"] as? String == "destinationIn")
        #expect(group.children[0].attributes["contentBlur"] as? Double == 4.64)
        let drop = Screen { Circle().fill(.red.shadow(.drop(radius: 4, y: 2))).frame(width: 40, height: 40) }
        #expect(drop.all.contains { ($0.attributes["boxShadow"] as? String)?.hasPrefix("0.0 2.0 4.0 ") == true })
    }
    private struct Triangle: Shape { nonisolated func path(in r: CGRect) -> Path { Path { $0.move(to: r.origin); $0.addLine(to: CGPoint(x: r.maxX, y: r.minY)); $0.addLine(to: CGPoint(x: r.minX, y: r.maxY)); $0.closeSubpath() } } }
    private func fills(_ style: some ShapeStyle) -> [RecordingBackend.Node] { Screen { Triangle().fill(style).frame(width: 40, height: 40) }.all.filter { $0.attributes["contentBlur"] != nil } }
    @Test func aStyleFadesWithItsShadowOnce() {
        let shadow = fills(.red.shadow(.drop(color: .black, radius: 4)).opacity(0.5))
        #expect(shadow.count == 1 && shadow[0].children[0].attributes["fillColor"] as? String == Color.black.resolved(in: environment).opacity(0.5).css)
        let box = Screen { Rectangle().fill(.red.opacity(0.5).shadow(.drop(color: .black, radius: 4))).frame(width: 40, height: 40) }
        #expect(box.all.contains { ($0.attributes["boxShadow"] as? String)?.hasSuffix(", 0.5)") == true })
    }
    @Test func whatIsPartlyClearCastsAShadowWhereItIsNot() {
        let gradient = fills(LinearGradient(colors: [.clear, .red], startPoint: .top, endPoint: .bottom).shadow(.drop(color: .black, radius: 4)))
        #expect(gradient.count == 1 && gradient[0].attributes["colorMatrix"] as? [Double] == ColorMatrix.silhouette(Color.black.resolved(in: environment)).rows)
        #expect(gradient[0].children[0].attributes["fillGradient"] != nil)
        let picture = fills(ImagePaint(image: Image(decorative: CGImage(width: 8, height: 8, []), scale: 1)).shadow(.drop(color: .black, radius: 4)))
        #expect(picture.count == 1 && picture[0].attributes["colorMatrix"] != nil && picture[0].all.contains { $0.name == "ExternalTextureView" })
    }
    @Test func picturesFillWhatHasNoSizeAndWhatIsLarge() {
        let picture = Image(decorative: CGImage(width: 8, height: 8, []), scale: 1)
        func tiles(_ width: CGFloat, _ height: CGFloat, _ scale: CGFloat) -> [CGRect] {
            Screen { Rectangle().fill(ImagePaint(image: picture, scale: scale)).frame(width: width, height: height) }.all.filter { $0.name == "ExternalTextureView" }.map(\.frame)
        }
        #expect(tiles(0, 20, 1).isEmpty && tiles(20, 0, 1).isEmpty && tiles(24, 16, 1).count == 6)
        // A pattern so fine that it would take 20000 pictures takes fewer that are as many times larger.
        let fine = tiles(200, 400, 0.25)
        #expect(fine.count > 500 && fine.count <= 1600 && fine.allSatisfy { $0.width == 8 })
    }
    @Test func lettersHaveAllTheirShadows() {
        func text(_ style: some ShapeStyle) -> Screen { Screen { Text(verbatim: "a").foregroundStyle(style) } }
        let two = text(.red.shadow(.drop(radius: 4)).shadow(.drop(color: .blue, radius: 9)))
        let labels = two.all.filter { $0.name == "label" }
        #expect(labels.count == 2 && labels[0].parent!.attributes["contentBlur"] as? Double == 4.64 && (labels[1].attributes["textShadow"] as? String)?.hasPrefix("0.0 0.0 9.0") == true)
        #expect(labels[0].parent!.attributes["accessibilityNavigation"] as? String == "ignored")
        let inner = text(.red.shadow(.inner(radius: 4))).all.first { $0.attributes["isolated"] as? Bool == true }!
        #expect(inner.children.count == 2 && inner.children[0].children.last!.attributes["blendMode"] as? String == "destinationOut" && inner.children[1].attributes["blendMode"] as? String == "destinationIn")
        // It is still the one text that is described.
        let named = Screen { Text(verbatim: "a").foregroundStyle(.red.shadow(.drop(radius: 4)).shadow(.drop(radius: 9))).accessibilityIdentifier("t") }
        #expect(named.all.first { $0.attributes["accessibilityId"] as? String == "t" }?.attributes["textShadow"] != nil)
    }
    @Test func aResolvedColorIsKept() throws {
        let color = Color.Resolved(red: 1, green: 0.5, blue: 0, opacity: 0.5)
        #expect(try JSONDecoder().decode(Color.Resolved.self, from: JSONEncoder().encode(color)) == color)
        #expect(color.description == "#FF800080")
    }
    @Test func aStyleIsBlended() {
        let screen = Screen { Rectangle().fill(.red.blendMode(.multiply)).frame(width: 40, height: 40) }
        #expect(screen.all.contains { $0.attributes["blendMode"] as? String == "multiply" })
    }
}
