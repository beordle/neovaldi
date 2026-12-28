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
            .roundedRect(CGRect(x: 20, y: 8, width: 8, height: 8), CGSize(width: 4, height: 4)), .element(.closeSubpath),
        ])
        for (name, outline) in iconOutlines { #expect(!SymbolDrawing.path(outline, in: CGRect(x: 0, y: 0, width: 24, height: 24)).isEmpty, "\(name)") }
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
        screen.send("onTap", to: "third", #"{"x":250,"y":10}"#)
        #expect(screen.texts.last == "chosen c")
        #expect(screen.boxes(.thumb)[0].minX == 202)
        screen.send("onTap", to: "third", #"{"x":120,"y":10}"#)
        #expect(screen.texts.last == "chosen b")
    }
}
