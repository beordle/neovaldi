import Foundation
import CoreGraphics
import Testing
@testable import SwiftUI

@MainActor struct GlassTests {
    private func glass(_ screen: Screen) -> [RecordingBackend.Node] { screen.all.filter { $0.name == "LiquidGlassView" } }

    @Test func glassThatIsNearFlowsTogether() {
        for (spacing, joins) in [(20.0, true), (5, false)] {
            let screen = Screen { GlassEffectContainer(spacing: spacing) { HStack(spacing: 10) { ForEach(0..<2) { Button("b\($0)") {}.glassEffect() } } } }
            let pieces = glass(screen)
            #expect(pieces.count == 2 && pieces[0].parent === pieces[1].parent && (pieces[0].attributes["mergeGroup"] != nil) == joins)
            #expect(pieces.allSatisfy { ($0.attributes["mergeRadius"] as? Double) == (joins ? 16 : nil) })
            // Each lies under its own button still.
            for (index, piece) in pieces.enumerated() { #expect(piece.place.contains(screen.text("b\(index)"))) }
        }
    }
    /// Light along an edge cannot be seen on white: there a shadow all around, or a line where glass flows together, shows where it ends.
    @Test func lightGlassHasAnOutline() {
        func looks(_ scheme: ColorScheme, spacing: CGFloat) -> [String: Any] {
            glass(Screen { GlassEffectContainer(spacing: spacing) { HStack(spacing: 10) { ForEach(0..<2) { Button("b\($0)") {}.glassEffect() } } }.environment(\.colorScheme, scheme) })[0].attributes
        }
        let light = looks(.light, spacing: 5), dark = looks(.dark, spacing: 5)
        #expect(light["hasShadow"] as? Bool == true && light["borderWidth"] != nil && light["outerStrokeAlpha"] == nil && looks(.light, spacing: 20)["outerStrokeAlpha"] != nil)
        #expect(dark["hasShadow"] as? Bool == false && dark["borderWidth"] == nil && dark["rimIntensity"] as? Double == 1 && looks(.dark, spacing: 20)["outerStrokeAlpha"] == nil)
    }
    /// What gives way as it moves shows beyond the box that its content is cut to.
    @Test func onlyGlassThatHoldsNothingGivesWay() {
        #expect(glass(Screen { Button("alone") {}.glassEffect() })[0].attributes["glassRigid"] == nil)
        let screen = Screen { Menu("menu") { Button("first") {} } }
        screen.send("onTap", to: "menu")
        #expect(glass(screen).last?.attributes["glassRigid"] as? Bool == true)
    }
    @Test func aUnionIsOneGlass() {
        struct Page: View {
            @Namespace private var space
            var body: some View { GlassEffectContainer { HStack(spacing: 10) { ForEach(0..<3) { index in Color.clear.frame(width: 20, height: 20).glassEffect().glassEffectUnion(id: index < 2 ? 1 : 2, namespace: space) } } } }
        }
        let pieces = glass(Screen { Page() })
        #expect(pieces.map(\.place.width) == [50, 20])
    }
    @Test func newGlassComesOutOfThatBesideIt() {
        struct Page: View {
            @State var isOpen = false
            var body: some View { VStack { Button("go") { withAnimation { isOpen = true } }; GlassEffectContainer(spacing: 20) { HStack(spacing: 10) { ForEach(0..<(isOpen ? 2 : 1), id: \.self) { _ in Color.clear.frame(width: 20, height: 20).glassEffect() } } } } }
        }
        let screen = Screen { Page() }
        screen.send("onTap", toNamed: "go")
        #expect(glass(screen).count == 2 && screen.backend.animated.contains("LiquidGlassView.left"))
    }
    @Test func aBoxInItsFrameIsGlassToo() {
        func places(_ view: some View) -> [CGRect] { Screen { view.frame(width: 200, height: 400) }.all.compactMap { $0.name == "LiquidGlassView" ? $0.place : nil } }
        #expect(places(Color.clear.frame(width: 60, height: 40).glassEffect(.regular, in: .circle)) == [CGRect(x: 80, y: 180, width: 40, height: 40)])
        #expect(places(Color.clear.frame(width: 60, height: 40).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8).inset(by: 2))) == [CGRect(x: 72, y: 182, width: 56, height: 36)])
        #expect(places(Color.clear.frame(width: 60, height: 40).glassEffect(in: RoundedRectangle(cornerRadius: 8).offset(x: 5))) == [CGRect(x: 75, y: 180, width: 60, height: 40)])
    }
    @Test func mirrorImagesAreNoViewsOfTheirOwn() {
        final class Count { var number = 0 }
        let count = Count()
        struct Page: View {
            let count: Count
            @State var isOn = false
            var body: some View { VStack { Button("go") { isOn = true }; (isOn ? Color.green : .red) }.onAppear { count.number += 1 }.backgroundExtensionEffect() }
        }
        let screen = Screen { Page(count: count) }
        screen.session.resize(CGSize(width: 200, height: 400), safeArea: EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0))
        screen.session.update()
        #expect(count.number == 1 && screen.boxes(.red).count == 5)
        #expect(screen.all.filter { $0.attributes["accessibilityLabel"] as? String == "go" }.count == 1)
        screen.send("onTap", toNamed: "go")
        #expect(screen.boxes(.red).isEmpty && screen.boxes(.green).count == 5 && screen.backend.created == 0)
    }
    @Test func noGlassIsNone() {
        #expect(glass(Screen { Text(verbatim: "a").glassEffect(.identity) }).isEmpty)
        // Pressed and made smaller as one: it stays with what stands on it.
        let small = Screen { GlassEffectContainer { Text(verbatim: "a").glassEffect().scaleEffect(0.5) } }
        #expect(glass(small)[0].parent?.attributes["scaleX"] as? Double == 0.5)
    }
    @Test func aPictureGoesOnBesideTheSafeArea() {
        let screen = Screen { Color.red.backgroundExtensionEffect() }
        screen.session.resize(CGSize(width: 200, height: 400), safeArea: EdgeInsets(top: 50, leading: 0, bottom: 0, trailing: 0))
        screen.session.update()
        let mirrored = screen.all.first { $0.attributes["scaleY"] as? Double == -1 }!
        #expect(mirrored.parent!.parent!.place == CGRect(x: 0, y: 0, width: 200, height: 50) && mirrored.place == CGRect(x: 0, y: -300, width: 200, height: 350))
    }
    @Test func aRedactedViewKeepsItsPlace() {
        let plain = Screen { Text(verbatim: "secret").font(.system(size: 10)).accessibilityIdentifier("t") }, hidden = Screen { Text(verbatim: "secret").font(.system(size: 10)).redacted(reason: .placeholder) }
        #expect(!hidden.texts.contains("secret") && plain.texts.contains("secret"))
        #expect(hidden.all.contains { $0.place.width == 30 && $0.attributes["background"] != nil })
        #expect(Screen { Text(verbatim: "secret").redacted(reason: .privacy) }.texts.contains("secret"))
        #expect(!Screen { Text(verbatim: "secret").privacySensitive().redacted(reason: .privacy) }.texts.contains("secret"))
        #expect(Screen { Text(verbatim: "secret").unredacted().redacted(reason: .placeholder) }.texts.contains("secret"))
    }
    @Test func aSymbolHasItsColors() {
        func colors(_ screen: Screen) -> [String] { screen.all.compactMap { $0.attributes["fillColor"] as? String } }
        let css = { (color: Color) in color.resolved(in: EnvironmentValues()).css }
        #expect(colors(Screen { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.white, .orange) }) == [css(.orange), css(.white)])
        #expect(colors(Screen { Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor) }) == [css(.yellow), css(.white)])
        #expect(colors(Screen { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red) }) == [css(.red)])
        let half = Screen { Image(systemName: "wifi", variableValue: 0.5) }, whole = Screen { Image(systemName: "wifi", variableValue: 1) }
        #expect(Set(half.all.compactMap { $0.attributes["strokeColor"] as? String }).count == 2 && Set(whole.all.compactMap { $0.attributes["strokeColor"] as? String }).count == 1)
    }
    @Test func anEffectMovesASymbol() {
        struct Page: View {
            @State var isOff = false
            var body: some View { VStack { Image(systemName: "star").symbolEffect(.disappear, isActive: isOff); Button("go") { isOff = true } } }
        }
        let screen = Screen { Page() }
        screen.send("onTap", toNamed: "go")
        #expect(screen.all.contains { $0.attributes["opacity"] as? Double == 0 && $0.attributes["rotation"] != nil } && screen.backend.animated.contains("view.opacity"))
    }
    @Test func aSheetIsAContainer() {
        struct Page: View { var body: some View { Color.clear.sheet(isPresented: .constant(true)) { ConcentricRectangle().fill(.red).padding(10) } } }
        let screen = Screen(CGSize(width: 390, height: 844)) { Page() }
        #expect(screen.all.contains { ($0.attributes["borderRadius"] as? String)?.hasPrefix("28.0 28.0") == true })
    }
}
