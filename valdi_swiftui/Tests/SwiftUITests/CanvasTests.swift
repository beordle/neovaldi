import Foundation
@testable import CoreGraphics
import Testing
@testable import SwiftUI

@MainActor struct CanvasTests {
    private func drawn(_ renderer: @escaping (inout GraphicsContext, CGSize) -> Void) -> RecordingBackend.Node {
        let screen = Screen { Canvas { renderer(&$0, $1) } symbols: { Color.red.frame(width: 10, height: 20).tag("red") }.frame(width: 100, height: 50) }
        return screen.all.first { $0.place.size == CGSize(width: 100, height: 50) && $0.attributes["touchEnabled"] as? Bool == false }!
    }
    @Test func nothingIsDrawnBesideIt() { #expect(drawn { $0.draw(Text(verbatim: "abcd"), at: CGPoint(x: 100, y: 50)); _ = $1 }.attributes["slowClipping"] as? Bool == true) }
    private let box = Path(CGRect(x: 10, y: 10, width: 20, height: 10))

    @Test func aTransformMovesWhatFollows() {
        let canvas = drawn { context, _ in
            context.translateBy(x: 5, y: 5)
            context.scaleBy(x: 2, y: 2)
            #expect(context.clipBoundingRect == CGRect(x: -2.5, y: -2.5, width: 50, height: 25))
            context.fill(box, with: .color(.red))
        }
        let path = canvas.children[0].attributes["path"] as! [Double]
        #expect(path.contains(25) && path.contains(40))
    }
    @Test func textsPicturesAndSymbolsArePlaced() {
        let canvas = drawn { context, size in
            let text = context.resolve(Text(verbatim: "abcd").font(.system(size: 10)))
            #expect(text.measure(in: size) == CGSize(width: 20, height: 10) && text.firstBaseline(in: size) == 8)
            context.draw(text, at: CGPoint(x: 50, y: 25))
            context.draw(Image(decorative: CGImage(width: 8, height: 4, []), scale: 2), at: .zero, anchor: .topLeading)
            let symbol = context.resolveSymbol(id: "red")!
            #expect(symbol.size == CGSize(width: 10, height: 20) && context.resolveSymbol(id: "blue") == nil)
            context.draw(symbol, at: CGPoint(x: 10, y: 10))
            context.opacity = 0.5
            context.draw(symbol, in: CGRect(x: 40, y: 0, width: 20, height: 40))
        }
        let places = canvas.children.map(\.frame)
        #expect(places == [CGRect(x: 40, y: 20, width: 20, height: 10), CGRect(x: 0, y: 0, width: 4, height: 2), CGRect(x: 5, y: 0, width: 10, height: 20), CGRect(x: 40, y: 0, width: 20, height: 40)])
        #expect(canvas.children[3].attributes["opacity"] as? Double == 0.5 && canvas.children[3].children[0].attributes["scaleX"] as? Double == 2)
    }
    @Test func clipsCutWhatFollowsTogether() {
        let canvas = drawn { context, _ in
            context.fill(box, with: .color(.red))
            context.clip(to: Path(ellipseIn: CGRect(x: 0, y: 0, width: 40, height: 40)))
            context.fill(box, with: .color(.red))
            context.fill(box, with: .color(.blue))
            context.clip(to: Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 9, y: 0)); $0.addLine(to: CGPoint(x: 0, y: 9)) }, options: .inverse)
            context.fill(box, with: .color(.green))
        }
        #expect(canvas.children.count == 3 && canvas.children[1].attributes["slowClipping"] as? Bool == true && canvas.children[1].children.count == 2)
        let inverse = canvas.children[2]
        #expect(inverse.attributes["isolated"] as? Bool == true && inverse.children.last!.attributes["blendMode"] as? String == "destinationOut")
    }
    @Test func theLastFilterIsDoneFirst() {
        let canvas = drawn { context, _ in
            context.addFilter(.alphaThreshold(min: 0.5, color: .red))
            context.addFilter(.blur(radius: 5))
            context.drawLayer { $0.fill(box, with: .color(.black)) }
        }
        let outer = canvas.children[0]
        #expect(outer.attributes["colorMatrix"] != nil && outer.children[0].attributes["contentBlur"] as? Double == 10 && outer.children[0].children[0].attributes["isolated"] as? Bool == true)
        let shadow = drawn { $0.addFilter(.shadow(color: .black, radius: 5, x: 1, y: 2)); $0.fill($1.width > 0 ? box : Path(), with: .color(.red)) }
        #expect(shadow.children.count == 2 && shadow.children[0].frame.origin == CGPoint(x: 1, y: 2) && shadow.children[0].attributes["contentBlur"] as? Double == 5.8)
    }
    @Test func whatIsFilteredFadesAfterwards() {
        let canvas = drawn { context, _ in
            context.opacity = 0.4
            context.addFilter(.alphaThreshold(min: 0.5, color: .red))
            context.fill(box, with: .color(.black))
        }
        let faded = canvas.children[0], filtered = faded.children[0]
        #expect(faded.attributes["opacity"] as? Double == 0.4 && filtered.attributes["colorMatrix"] != nil)
        #expect(filtered.all.contains { ($0.attributes["fillColor"] ?? $0.attributes["background"]) as? String == Color.black.resolved(in: EnvironmentValues()).css })
    }
    @Test func aThresholdHasTwoEnds() {
        func alpha(_ node: RecordingBackend.Node, _ alpha: Double) -> Double { let m = node.attributes["colorMatrix"] as! [Double]; return min(max(m[18] * alpha + m[19], 0), 1) }
        let between = drawn { $0.addFilter(.alphaThreshold(min: 0.3, max: 0.6, color: .red)); $0.fill($1.width > 0 ? box : Path(), with: .color(.black)) }.children[0]
        #expect(between.children.count == 2 && between.children[1].attributes["blendMode"] as? String == "destinationOut")
        for (value, isSeen) in [(0.2, false), (0.45, true), (0.8, false)] { #expect(alpha(between.children[0], value) * (1 - alpha(between.children[1], value)) == (isSeen ? 1 : 0)) }
        #expect(drawn { $0.addFilter(.alphaThreshold(min: 0.3, color: .red)); $0.fill($1.width > 0 ? box : Path(), with: .color(.black)) }.children[0].attributes["isolated"] == nil)
    }
    @Test func theEnvironmentCanBeSet() {
        let canvas = drawn { context, _ in
            context.fill(box, with: .color(.primary))
            context.environment.colorScheme = .dark
            context.fill(box, with: .color(.primary))
        }
        let colors = canvas.children.map { $0.attributes["fillColor"] as? String }
        #expect(colors == [Color.black.resolved(in: EnvironmentValues()).css, Color.white.resolved(in: EnvironmentValues()).css])
    }
    @Test func aSymbolIsOneViewHoweverOftenItIsDrawn() {
        final class Model { var appeared = 0; var evaluated = 0 }
        struct Symbol: View { let model: Model; var body: some View { model.evaluated += 1; return Color.red.frame(width: 2, height: 2).onAppear { model.appeared += 1 } } }
        struct Page: View {
            let model: Model
            @State var count = 200
            var body: some View {
                VStack {
                    Button("go") { count = 3 }
                    Canvas { context, _ in for index in 0..<count { context.draw(context.resolveSymbol(id: 0)!, at: CGPoint(x: index, y: 5)) } } symbols: { Symbol(model: model).tag(0) }.frame(width: 100, height: 50)
                }
            }
        }
        let model = Model(), screen = Screen { Page(model: model) }
        // Only the drawing reads the count.
        #expect(screen.boxes(.red).count == 200 && model.appeared == 1 && model.evaluated == 1)
        screen.send("onTap", toNamed: "go")
        #expect(screen.boxes(.red).count == 3 && screen.backend.created == 0)
    }
    @Test func blendingStaysInTheCanvas() {
        let canvas = drawn { context, _ in context.blendMode = .plusLighter; context.fill(box, with: .color(.red)) }
        #expect(canvas.attributes["isolated"] as? Bool == true && canvas.children[0].attributes["blendMode"] as? String == "plusLighter")
    }
    @Test func gradientsLieWhereTheirPointsAre() {
        let canvas = drawn { context, _ in
            context.fill(box, with: .linearGradient(Gradient(colors: [.red, .blue]), startPoint: CGPoint(x: 10, y: 0), endPoint: CGPoint(x: 30, y: 0)))
            context.translateBy(x: 10, y: 0)
            context.fill(box, with: .radialGradient(Gradient(colors: [.red, .blue]), center: CGPoint(x: 20, y: 15), startRadius: 0, endRadius: 10))
        }
        #expect((canvas.children[0].attributes["fillGradient"] as! String).hasPrefix("linear-gradient(270.0deg") && canvas.children[0].frame == CGRect(x: 10, y: 10, width: 20, height: 10))
        #expect(canvas.children[1].frame.midX == 30 && canvas.children[1].frame.midY == 15)
        let light = drawn { context, _ in context.fill(box, with: .linearGradient(Gradient(colors: [.red, .blue]), startPoint: .zero, endPoint: CGPoint(x: 30, y: 0), options: .linearColor)) }
        #expect((light.children[0].attributes["fillGradient"] as! String).hasPrefix("linear-gradient(270.0deg in srgb-linear, "))
    }
}
