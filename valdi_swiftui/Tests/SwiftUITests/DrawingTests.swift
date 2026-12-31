import Foundation
import Testing
@testable import SwiftUI

@MainActor struct DrawingTests {
    private let environment = EnvironmentValues()
    private func css<S: ShapeStyle>(_ style: S) -> String { style._resolve(in: environment).css }

    /// The engine counts from "to the bottom", clockwise in eight steps.
    @Test(arguments: [
        (UnitPoint.top, UnitPoint.bottom, 0.0), (.topTrailing, .bottomLeading, 45), (.trailing, .leading, 90), (.bottomTrailing, .topLeading, 135),
        (.bottom, .top, 180), (.bottomLeading, .topTrailing, 225), (.leading, .trailing, 270), (.topLeading, .bottomTrailing, 315),
    ])
    func gradientsRunFromStartToEnd(_ start: UnitPoint, _ end: UnitPoint, _ degrees: Double) {
        #expect(css(LinearGradient(colors: [.red, .blue], startPoint: start, endPoint: end)).hasPrefix("linear-gradient(\(degrees)deg in oklab, "))
    }
    @Test func angularGradientsStartAtTheRight() {
        #expect(css(AngularGradient(colors: [.red, .blue], center: .center)).hasPrefix("conic-gradient(ellipse from 90.0deg in oklab, "))
        // Half a turn: the other half is the end's color, and then the start's.
        let half = css(AngularGradient(colors: [.red, .blue], center: .center, startAngle: .degrees(0), endAngle: .degrees(180)))
        #expect(half.components(separatedBy: "%").count == 5 && half.contains(" 50.0%") && half.contains(" 75.0%"))
    }
    /// Mixed as the eye sees it, unless the numbers of the display were asked for; the engine does it, so the stops are those that were given.
    @Test func gradientsMixInTheirSpace() {
        let gradient = Gradient(colors: [.red, .blue])
        for style in [AnyShapeStyle(gradient), AnyShapeStyle(AnyGradient(gradient)), AnyShapeStyle(gradient.colorSpace(.perceptual)), AnyShapeStyle(.radialGradient(gradient, center: .center, startRadius: 0, endRadius: 50)),
                      AnyShapeStyle(.ellipticalGradient(gradient)), AnyShapeStyle(.conicGradient(gradient, center: .center)), AnyShapeStyle(Color.red.gradient), AnyShapeStyle(gradient.colorSpace(.device).colorSpace(.perceptual))] {
            #expect(css(style).contains("in oklab, ") && css(style).components(separatedBy: "rgba").count <= 4)
        }
        #expect(css(gradient.colorSpace(.device)).hasPrefix("linear-gradient(0.0deg, rgba"))
        #expect(css(.conicGradient(gradient.colorSpace(.device), center: .center)).hasPrefix("conic-gradient(ellipse from 90.0deg, rgba"))
        #expect(css(.radialGradient(gradient.colorSpace(.device), endRadius: 50)).hasPrefix("radial-gradient(rgba"))
    }
    @Test func opacityOfAnyStyle() {
        #expect(css(Color.red.opacity(0.5)) == css(AnyShapeStyle(Color.red).opacity(0.5)))
        #expect(css(LinearGradient(colors: [.black, .white], startPoint: .top, endPoint: .bottom).opacity(0.5)).contains("0.5)"))
    }
    @Test func anglesAreReckonedWith() {
        var angle = Angle.degrees(30) + .degrees(20)
        angle += .degrees(10)
        angle -= .degrees(40)
        #expect(abs(angle.degrees - 20) < 1e-9 && abs((-angle).degrees + 20) < 1e-9 && abs((.zero - angle).magnitude - angle.radians) < 1e-9)
        angle *= 3
        angle /= 2
        #expect(abs(angle.degrees - 30) < 1e-9 && angle * 2 / 4 < angle)
    }
    @Test func huesAreColors() {
        #expect(Color(hue: 1.0 / 3, saturation: 1, brightness: 1).resolved(in: environment) == Color(red: 0, green: 1, blue: 0).resolved(in: environment))
        #expect(Color(hue: 0, saturation: 0, brightness: 0.5).resolved(in: environment) == Color(white: 0.5).resolved(in: environment))
    }

    @Test func anArcRoundsACorner() {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addArc(tangent1End: CGPoint(x: 10, y: 0), tangent2End: CGPoint(x: 10, y: 10), radius: 4)
        #expect(path.elements.count == 3)
        guard case .line(let from) = path.elements[1], case .curve(let to, let one, let two) = path.elements[2] else { Issue.record("No arc"); return }
        func near(_ a: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool { hypot(a.x - x, a.y - y) < 1e-6 }
        #expect(near(from, 6, 0) && near(to, 10, 4))
        // The handles lie on the two lines.
        #expect(abs(one.y) < 1e-6 && one.x > 6 && abs(two.x - 10) < 1e-6 && two.y < 4)
        // On one line there is no corner.
        path.addArc(tangent1End: CGPoint(x: 10, y: 20), tangent2End: CGPoint(x: 10, y: 30), radius: 4)
        #expect(path.elements.last == .line(to: CGPoint(x: 10, y: 20)))
    }
    @Test func dashesTakeTurnsAlongTheLine() {
        var line = Path()
        line.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10)])
        // From 0 to 8, a gap to 12 around the corner, and from there to the end.
        let round = line.dashed(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [8, 4]))
        #expect(round.elements == [.move(to: .zero), .line(to: CGPoint(x: 8, y: 0)), .move(to: CGPoint(x: 10, y: 2)), .line(to: CGPoint(x: 10, y: 10))])
        // The engine makes ends round: flat ones are drawn half a line shorter.
        let flat = line.dashed(StrokeStyle(lineWidth: 2, dash: [8, 4]))
        #expect(flat.elements == [.move(to: CGPoint(x: 1, y: 0)), .line(to: CGPoint(x: 7, y: 0)), .move(to: CGPoint(x: 10, y: 3)), .line(to: CGPoint(x: 10, y: 9))])
        let later = line.dashed(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [8, 4], dashPhase: 8))
        #expect(later.elements.first == .move(to: CGPoint(x: 4, y: 0)))
        #expect(line.dashed(StrokeStyle(lineWidth: 2, dash: [0, 0])) == line)
    }
    @Test func aPathIsAShape() {
        let screen = Screen { Path(CGRect(x: 0, y: 0, width: 10, height: 10)).fill(.red, style: FillStyle(eoFill: true)).frame(width: 40, height: 40) }
        let shape = screen.all.first { $0.name == "shape" }!
        #expect(shape.place.size == CGSize(width: 40, height: 40) && shape.attributes["fillRule"] as? String == "evenodd")
    }
    /// A view of the engine is sharp at any size, where a large path is drawn coarser.
    @Test func boxesInOnePathAreViews() {
        func drawn(_ color: Color, _ boxes: [CGRect]) -> [RecordingBackend.Node] {
            let screen = Screen { Path { path in boxes.forEach { path.addRect($0) } }.fill(color).frame(width: 400, height: 40) }
            return screen.all.filter { $0.attributes["background"] as? String == color.resolved(in: EnvironmentValues()).css || $0.name == "shape" }
        }
        let apart = [CGRect(x: 0, y: 0, width: 10, height: 40), CGRect(x: 380, y: 0, width: 10, height: 40)], meeting = [CGRect(x: 0, y: 0, width: 100, height: 40), CGRect(x: 50, y: 0, width: 100, height: 40)]
        let two = drawn(.red.opacity(0.5), apart)
        #expect(two.map(\.name) == ["view", "view"] && two[1].place.minX - two[0].place.minX == 380 && two.allSatisfy { $0.place.size == apart[0].size })
        #expect(drawn(.red, meeting).map(\.name) == ["view", "view"])
        // Where both lie over each other it would be darker.
        #expect(drawn(.red.opacity(0.5), meeting).map(\.name) == ["shape"])
    }
    /// So many that views would take their time are one picture, also where they lie over each other; and so is a path with more edges than the engine asks quickly.
    @Test func thousandsOfBoxesAreOnePicture() {
        func drawn(_ color: Color = .red, _ add: @escaping (inout Path) -> Void) -> [RecordingBackend.Node] {
            Screen(CGSize(width: 400, height: 400)) { Path(add).fill(color).frame(width: 320, height: 400) }.all.filter { ["shape", "ExternalTextureView"].contains($0.name) || $0.attributes["background"] as? String == color.resolved(in: EnvironmentValues()).css }
        }
        func dots(_ count: Int) -> (inout Path) -> Void { { path in (0..<count).forEach { path.addEllipse(in: CGRect(x: 10 + CGFloat($0 % 80), y: 20 + CGFloat($0 / 80), width: 5, height: 5)) } } }
        let many = drawn(.red, dots(3200))
        #expect(many.map(\.name) == ["ExternalTextureView"] && many[0].place.size == CGSize(width: 84, height: 44))
        #expect(drawn(.red, dots(1000)).count == 1000 && drawn(.red.opacity(0.5), dots(1000)).map(\.name) == ["ExternalTextureView"])
        #expect(drawn { path in path.addLines((0..<500).map { CGPoint(x: CGFloat($0) / 2, y: $0 % 2 == 0 ? 10 : 90) }) }.map(\.name) == ["ExternalTextureView"])
        #expect(drawn { path in path.addLines((0..<100).map { CGPoint(x: CGFloat($0) / 2, y: $0 % 2 == 0 ? 10 : 90) }) }.map(\.name) == ["shape"])
    }
    @Test func aPathAsPixels() {
        /// How opaque each pixel is, from 0 to 255.
        func rows(_ path: Path, isEvenOdd: Bool = false) -> [[UInt8]] {
            let picture = PathPicture(path, .init(red: 1, green: 0, blue: 0, opacity: 1), isEvenOdd: isEvenOdd, scale: 1)!
            guard case .file(let file) = picture.image._source else { return [] }
            // After the head of the file, of its data and of the one block; a zero before each row.
            let bytes = [UInt8](file)[(8 + 25 + 8 + 2 + 5)...], width = picture.image.width
            return (0..<picture.image.height).map { row in (0..<width).map { bytes[bytes.startIndex + row * (width * 4 + 1) + 1 + $0 * 4 + 3] } }
        }
        #expect(rows(Path(CGRect(x: 0.5, y: 0, width: 2, height: 1.5))) == [[128, 255, 128], [64, 128, 64]])
        let two = Path { $0.addRect(CGRect(x: 0, y: 0, width: 2, height: 1)); $0.addRect(CGRect(x: 1, y: 0, width: 2, height: 1)) }
        #expect(rows(two) == [[255, 255, 255]] && rows(two, isEvenOdd: true) == [[255, 0, 255]])
        let slope = rows(Path { $0.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 4, y: 0), CGPoint(x: 0, y: 1)]) })[0]
        #expect(zip(slope, [223, 159, 96, 32]).allSatisfy { abs(Int($0) - $1) <= 1 }, "\(slope)")
        let circle = rows(Path(ellipseIn: CGRect(x: 0, y: 0, width: 20, height: 20)))
        #expect(abs(circle.joined().reduce(0.0) { $0 + Double($1) / 255 } - 100 * .pi) < 1 && zip(circle.joined(), circle.reversed().joined()).allSatisfy { abs(Int($0) - Int($1)) <= 1 } && circle[10][10] == 255 && circle[0][0] == 0)
        #expect(PathPicture(Path(CGRect(x: 0, y: 0, width: 5000, height: 10)), .clear, isEvenOdd: false, scale: 1) == nil)
    }
    @Test func aRotatedShapeHasItsPointsTurned() {
        let path = Rectangle().rotation(.degrees(90)).path(in: CGRect(x: 0, y: 0, width: 20, height: 10))
        let box = path.boundingRect
        #expect(abs(box.minX - 5) < 1e-9 && abs(box.minY + 5) < 1e-9 && abs(box.width - 10) < 1e-9 && abs(box.height - 20) < 1e-9)
    }

    @Test func aBoxIsAroundTheCurveAndNotItsHandles() {
        let box = Path(ellipseIn: CGRect(x: 2, y: 3, width: 20, height: 10)).boundingRect
        #expect(abs(box.minX - 2) < 1e-6 && abs(box.minY - 3) < 1e-6 && abs(box.width - 20) < 1e-6 && abs(box.height - 10) < 1e-6)
        var bow = Path()
        bow.move(to: .zero)
        bow.addQuadCurve(to: CGPoint(x: 10, y: 0), control: CGPoint(x: 5, y: 10))
        #expect(bow.boundingRect == CGRect(x: 0, y: 0, width: 10, height: 5))
    }

    @Test func aCanvasDrawsInOrder() {
        let screen = Screen {
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.red))
                var faint = context
                faint.opacity = 0.5
                faint.stroke(Path(ellipseIn: CGRect(x: 0, y: 0, width: 5, height: 5)), with: .color(.blue), lineWidth: 2)
                context.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: 5, height: 5)), with: .style(.blue))
            }.frame(width: 30, height: 20)
        }
        let drawn = screen.all.first { $0.children.count == 3 }!
        #expect(drawn.place.size == CGSize(width: 30, height: 20) && drawn.children.map(\.name) == ["view", "shape", "shape"])
        #expect((drawn.children[1].attributes["strokeColor"] as? String)?.contains("0.5") == true)
    }

    @Test func materialsAreGlass() {
        let screen = Screen { Text(verbatim: "a").padding(10).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8)).font(.system(size: 10)) }
        let glass = screen.all.first { $0.name == "LiquidGlassView" }!
        #expect(glass.place.size == CGSize(width: 25, height: 30) && glass.attributes["borderRadius"] as? Double == 8 && glass.attributes["refractStrength"] as? Double == 0)
        #expect(glass.attributes["hasShadow"] as? Bool == false)
        // No box: the color of the pane.
        let other = Screen { Path { $0.addLines([.zero, CGPoint(x: 9, y: 0), CGPoint(x: 0, y: 9)]) }.fill(.regularMaterial) }
        #expect(other.all.contains { $0.name == "shape" && $0.attributes["fillColor"] != nil })
    }
    @Test func interactiveGlassBulgesWhilePressed() {
        let screen = Screen { Button {} label: { Text(verbatim: "go").padding(10).glassEffect(.regular.interactive()) } }
        func refraction() -> Double { screen.all.first { $0.name == "LiquidGlassView" }!.attributes["refractStrength"] as! Double }
        let rest = refraction()
        screen.send("onTouch", to: "go", #"{"state": 0}"#)
        #expect(refraction() > rest)
        screen.send("onTouch", to: "go", #"{"state": 2}"#)
        #expect(refraction() == rest)
    }
    @Test func aFontIsAskedForByItsDesignAndWeight() {
        func font(_ view: some View) -> String? { Screen { view }.all.first { $0.name == "label" }?.attributes["font"] as? String }
        #expect(font(Text(verbatim: "a").font(.system(size: 9, weight: .bold, design: .monospaced))) == "monospace-bold 9.0")
        #expect(font(Text(verbatim: "a").font(.system(.caption, design: .monospaced))) == "monospace 12.0")
        #expect(font(Text(verbatim: "a").monospaced().italic()) == "monospace 17.0")
        #expect(font(VStack { Text(verbatim: "a") }.fontDesign(.monospaced).font(.caption.bold())) == "monospace-bold 12.0")
        #expect(font(Text(verbatim: "a").monospacedDigit()) == "system 17.0")
    }
    @Test func aVariantFillsWhatCanBeFilled() {
        func isFilled(_ name: String, _ variant: SymbolVariants) -> Bool {
            Screen { Image(systemName: name).symbolVariant(variant) }.all.contains { $0.attributes["fillColor"] != nil }
        }
        for name in ["cube", "printer", "house", "safari", "circle.hexagongrid"] { #expect(isFilled(name, .fill) && !isFilled(name, .none), "\(name)") }
        for name in ["plus", "xmark", "magnifyingglass", "chevron.down"] { #expect(!isFilled(name, .fill) && isFilled(name, .circle.fill), "\(name)") }
        #expect(isFilled("cube.fill", .none))
    }
}
