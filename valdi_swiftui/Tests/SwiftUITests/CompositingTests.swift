import Foundation
import Testing
@testable import SwiftUI

@MainActor struct CompositingTests {
    private func apply(_ matrix: ColorMatrix, _ color: [Double]) -> [Double] {
        stride(from: 0, to: 20, by: 5).map { row in zip(matrix.rows[row..<(row + 5)], color + [1]).map(*).reduce(0, +) }
    }
    private func near(_ a: [Double], _ b: [Double]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) < 0.002 } }

    @Test func colorsBecomeWhatIsAsked() {
        let red = [1.0, 0, 0, 1]
        #expect(near(apply(.brightness(0.4), red), [1.4, 0.4, 0.4, 1]))
        #expect(near(apply(.contrast(0), red), [0.5, 0.5, 0.5, 1]) && near(apply(.contrast(-1), red), [0, 1, 1, 1]))
        #expect(near(apply(.saturation(0), red), [0.2126, 0.2126, 0.2126, 1]) && near(apply(.saturation(1), red), red))
        #expect(near(apply(.invert(1), [1, 1, 1, 0.5]), [0, 0, 0, 0.5]))
        #expect(near(apply(.luminanceToAlpha, [1, 1, 1, 1]), [0, 0, 0, 1]) && near(apply(.luminanceToAlpha, [0, 0, 0, 1]), [0, 0, 0, 0]))
        // A whole turn of the hue comes back, and none of it touches a gray.
        #expect(near(apply(.hueRotation(.degrees(360)), red), red) && near(apply(.hueRotation(.degrees(70)), [0.3, 0.3, 0.3, 1]), [0.3, 0.3, 0.3, 1]))
        // Multiplied by a color of sRGB, white becomes that color of a P3 display.
        #expect(near(apply(.multiply(Color.RGBA(red: 1, green: 0, blue: 0, opacity: 1)), [1, 1, 1, 1]), [0.9175, 0.2003, 0.1386, 1]))
    }
    @Test func aMaskIsTheLastThingInOnePicture() {
        let screen = Screen { Color.red.frame(width: 40, height: 40).mask(alignment: .topLeading) { Circle().frame(width: 10, height: 10) } }
        let mask = screen.all.first { $0.attributes["blendMode"] as? String == "destinationIn" }!
        #expect(mask.parent?.attributes["isolated"] as? Bool == true && mask.parent?.children.last === mask && mask.parent?.children.count == 2)
        #expect(mask.place == mask.parent?.place && mask.children.first?.frame == CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(mask.attributes["touchEnabled"] as? Bool == false)
    }
    @Test func whatChangesNothingAsksForNoPicture() {
        let names = ["blendMode", "colorMatrix", "contentBlur", "isolated"]
        let plain = Screen { Color.red.brightness(0).contrast(1).saturation(1).grayscale(0).hueRotation(.zero).colorMultiply(.white).blendMode(.normal).blur(radius: 0) }
        #expect(plain.all.allSatisfy { node in names.allSatisfy { node.attributes[$0] == nil } })
        let changed = Screen { Color.red.colorInvert().blendMode(.plusDarker).blur(radius: 3).compositingGroup() }
        #expect(names.allSatisfy { name in changed.all.contains { $0.attributes[name] != nil } })
    }
}
