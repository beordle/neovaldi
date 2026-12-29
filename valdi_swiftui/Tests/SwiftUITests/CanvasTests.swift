import Foundation
@testable import CoreGraphics
import Testing
@testable import SwiftUI

@MainActor struct CanvasTests {
    private func drawn(_ renderer: @escaping (inout GraphicsContext, CGSize) -> Void) -> RecordingBackend.Node {
        let screen = Screen { Canvas { renderer(&$0, $1) } symbols: { Color.red.frame(width: 10, height: 20).tag("red") }.frame(width: 100, height: 50) }
        return screen.all.first { $0.place.size == CGSize(width: 100, height: 50) && $0.attributes["touchEnabled"] as? Bool == false }!
    }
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
    }
}
