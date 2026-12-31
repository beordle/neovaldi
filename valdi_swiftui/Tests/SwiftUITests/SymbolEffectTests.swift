import Foundation
import Testing
@testable import SwiftUI

/// Symbols that move, come, go and give way to others, layer by layer or as one.
@MainActor struct SymbolEffectTests {
    @Observable final class Model { var name = "plus.circle"; var isOn = false; var count = 0 }
    private struct Host<V: View>: View { @ViewBuilder let content: () -> V; var body: some View { content() } }
    private func watched<V: View>(@ViewBuilder _ view: @escaping () -> V) -> Screen {
        let screen = Screen { Host(content: view) }
        screen.clock.isWatched = true
        return screen
    }
    /// One that runs here, where its values are seen, and not in the engine.
    private static let slow = Animation.linear(duration: 1).delay(0.001)
    private typealias Node = RecordingBackend.Node
    private func shapes(_ screen: Screen) -> [Node] { screen.all.filter { $0.name == "shape" } }
    /// What each layer is moved in, in the order of the layers.
    private func layers(_ screen: Screen) -> [Node] { shapes(screen).map { $0.parent! }.reduce(into: []) { all, node in if !all.contains(where: { $0 === node }) { all.append(node) } } }
    private func number(_ name: String, _ nodes: [Node]) -> [Double] { nodes.map { $0.attributes[name] as? Double ?? .nan } }

    @Test func layersFollowOneAnother() {
        let model = Model()
        let screen = watched { Image(systemName: "plus.circle").symbolEffect(.scale.up.byLayer, isActive: model.isOn) }
        #expect(layers(screen).count == 2 && number("scaleX", layers(screen)) == [1, 1])
        model.isOn = true
        screen.session.update()
        // The plate begins at once, the sign a tenth of a second later; both get there.
        #expect(number("scaleX", layers(screen))[1] == 1)
        screen.pass(0.09)
        #expect(number("scaleX", layers(screen))[1] == 1)
        screen.play(1)
        #expect(number("scaleX", layers(screen)) == [1.25, 1.25])
        // As a whole it is one element that is moved, and its parts lie in it as they are.
        let whole = Screen { Image(systemName: "plus.circle").symbolEffect(.scale.up.byLayer.wholeSymbol) }
        #expect(layers(whole).count == 1 && number("scaleX", layers(whole)) == [1.25])
    }
    @Test func linesAreDrawnFromEitherEnd() {
        func ends(_ effect: DrawOffSymbolEffect) -> [Double] {
            let shape = shapes(Screen { Image(systemName: "plus").symbolEffect(effect) })[0]
            return number("strokeStart", [shape]) + number("strokeEnd", [shape])
        }
        #expect(ends(.drawOff) == [0, 0] && ends(.drawOff.nonReversed) == [1, 1] && ends(.drawOff.nonReversed.reversed) == [0, 0])
        let model = Model()
        let screen = watched { Image(systemName: "plus.circle").symbolEffect(.drawOff.individually, isActive: model.isOn) }
        model.isOn = true
        screen.session.update()
        screen.play(0.3)
        // The last layer goes first, and the other waits until it is gone.
        #expect(number("strokeEnd", shapes(screen)) != [1, 1] && number("strokeEnd", shapes(screen))[0] == 1)
        screen.play(1.5)
        #expect(number("strokeEnd", shapes(screen)) == [0, 0])
    }
    /// Everything that is seen until it is enough. Not by the clock: other tests may keep this one waiting.
    private func seen<T: Hashable>(_ screen: Screen, _ look: () -> T, until isEnough: ([T]) -> Bool) async -> [T] {
        var all: [T] = []
        for _ in 0..<5000 where !isEnough(all) {
            screen.pass(0.002)
            let now = look()
            if all.last != now { all.append(now) }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return all
    }
    /// Gives the tasks of a screen time.
    private func wait(_ screen: Screen) async {
        for _ in 0..<200 { screen.pass(0.002); try? await Task.sleep(for: .milliseconds(1)) }
    }
    /// The waves of the symbol that are lit; those that are only dimmed count as negative.
    private func lit(_ screen: Screen) -> [Int] {
        let colors = shapes(screen).map { $0.attributes["strokeColor"] as! String }, full = Color.primary.resolved(in: EnvironmentValues()).css
        return colors.enumerated().map { $1 == full ? $0 + 1 : -$0 - 1 }
    }
    @Test func lightsGoThroughTheLayers() async {
        func isSeen(_ effect: VariableColorSymbolEffect, _ options: SymbolEffectOptions, _ expected: [[Int]]) async {
            let screen = watched { Image(systemName: "wifi").symbolEffect(effect, options: options.speed(4)) }
            let all = await seen(screen, { lit(screen) }) { $0.count >= expected.count }
            #expect(all == expected)
        }
        let steps = SymbolDrawing(systemName: "wifi")!.steps!.count
        #expect(steps == 4)
        await isSeen(.variableColor, .default, [[1, 2, 3, 4], [1, -2, -3, -4], [1, 2, -3, -4], [1, 2, 3, -4], [1, 2, 3, 4], [1, -2, -3, -4]])
        await isSeen(.variableColor.iterative, .default, [[1, 2, 3, 4], [1, -2, -3, -4], [-1, 2, -3, -4], [-1, -2, 3, -4], [-1, -2, -3, 4], [1, -2, -3, -4]])
        // Hidden layers are not there, and the way back does not begin with the last once more.
        await isSeen(.variableColor.hideInactiveLayers.reversing, .repeat(.periodic(2, delay: 0)), [[1, 2, 3, 4], [1], [1, 2], [1, 2, 3], [1, 2, 3, 4], [1, 2, 3], [1, 2], [1], [1, 2, 3, 4]])
        // A symbol without such layers stays as it is.
        let star = watched { Image(systemName: "star").symbolEffect(.variableColor) }
        let before = star.backend.batches
        await wait(star)
        #expect(shapes(star).count == 1 && star.backend.batches <= before + 1)
    }
    @Test func aBounceGoesThroughTheLayers() async {
        let model = Model()
        let screen = watched { Image(systemName: "plus.circle").symbolEffect(.bounce.byLayer, options: .speed(4), value: model.count) }
        await wait(screen)
        #expect(number("scaleX", layers(screen)) == [1, 1])
        model.count = 1
        screen.session.update()
        let all = await seen(screen, { number("scaleX", layers(screen)) }) { $0.contains { $0[1] > 1.1 } && $0.last == [1, 1] }
        // The plate is on its way before the sign.
        #expect(all.last == [1, 1] && all.contains { $0[0] > 1.1 } && all.first { $0 != [1, 1] }?[1] == 1)
        // Another symbol does not bounce for that alone.
        let turned = Screen { Image(systemName: "arrow.clockwise.circle").symbolEffect(.rotate.byLayer, options: .speed(4)) }
        turned.clock.isWatched = true
        let turns = await seen(turned, { number("rotation", layers(turned)) }) { $0.count > 3 }
        // What the sign stands on does not turn with it.
        #expect(turns.allSatisfy { $0[0] == 0 } && turns.contains { $0[1] > 1 })
    }
    @Test func anEffectThatIsTakenAwayLeavesNothing() async {
        let model = Model()
        model.isOn = true
        let screen = watched { Image(systemName: "plus.circle").symbolEffect(.pulse.byLayer, options: .speed(4), isActive: model.isOn) }
        #expect(await seen(screen, { number("opacity", layers(screen)) }) { $0.count > 2 }.count > 2)
        model.isOn = false
        screen.session.update()
        #expect(await seen(screen, { number("opacity", layers(screen)) }) { $0.last == [1, 1] }.last == [1, 1])
        let removed = Screen { Image(systemName: "plus.circle").symbolEffectsRemoved().symbolEffect(.scale.up) }
        #expect(!removed.all.contains { ($0.attributes["scaleX"] as? Double ?? 1) != 1 })
    }

    private func change(_ from: String, _ to: String, _ transition: ContentTransition, isAnimated: Bool = true) -> Screen {
        let model = Model()
        model.name = from
        let screen = watched { Image(systemName: model.name).contentTransition(transition) }
        withAnimation(isAnimated ? Self.slow : nil) { model.name = to }
        screen.session.update()
        return screen
    }
    @Test func aSymbolTakesThePlaceOfAnother() {
        let screen = change("star", "plus", .symbolEffect(.replace.downUp))
        #expect(layers(screen).count == 2)
        screen.play(0.5)
        let half = number("scaleX", layers(screen))
        #expect(half.allSatisfy { $0 > 0.6 && $0 < 1 })
        screen.play(0.6)
        #expect(layers(screen).count == 1 && number("scaleX", layers(screen)) == [1] && number("opacity", layers(screen)) == [1])
        let up = change("star", "plus", .symbolEffect(.replace.upUp))
        up.play(0.5)
        #expect(number("scaleX", layers(up))[0] > 1 && number("scaleX", layers(up))[1] < 1)
        // The old is gone at once.
        #expect(layers(change("star", "plus", .symbolEffect(.replace.offUp))).count == 1)
        // Without an animation there is nothing between the two.
        #expect(layers(change("star", "plus", .symbolEffect, isAnimated: false)).count == 1)
        // Twice as fast.
        let fast = change("star", "plus", .symbolEffect(.replace.downUp, options: .speed(2)))
        fast.play(0.6)
        #expect(layers(fast).count == 1)
    }
    @Test func whatTwoSymbolsHaveInCommonStays() {
        let model = Model()
        let screen = watched { Image(systemName: model.name).contentTransition(.symbolEffect(.replace.magic(fallback: .upUp.byLayer))) }
        let plate = layers(screen)[0].id
        withAnimation(Self.slow) { model.name = "minus.circle" }
        screen.session.update()
        #expect(layers(screen).count == 3 && layers(screen).contains { $0.id == plate })
        screen.play(0.5)
        #expect(layers(screen).first { $0.id == plate }!.attributes["scaleX"] as? Double == 1)
        screen.play(1)
        #expect(layers(screen).map(\.id).first == plate && layers(screen).count == 2)
        // A stroke through a symbol is drawn, and taken back.
        model.name = "star"
        screen.session.update()
        let star = layers(screen)[0].id
        withAnimation(Self.slow) { model.name = "star.slash" }
        screen.session.update()
        screen.play(0.5)
        #expect(layers(screen).map(\.id).first == star && layers(screen).count == 2 && number("opacity", layers(screen)) == [1, 1])
        let stroke = number("strokeEnd", shapes(screen))
        #expect(stroke[0] == 1 && stroke[1] > 0.2 && stroke[1] < 0.8)
        screen.play(0.7)
        withAnimation(Self.slow) { model.name = "star" }
        screen.session.update()
        #expect(layers(screen).count == 2)
        screen.play(1.2)
        #expect(layers(screen).map(\.id) == [star])
    }
    @Test func onlySymbolsAreReplaced() {
        let model = Model()
        let screen = watched { Text(verbatim: model.name).contentTransition(.symbolEffect) }
        withAnimation(Self.slow) { model.name = "other" }
        screen.session.update()
        #expect(screen.texts == ["other"])
    }
    @Test func whatChangesIsOnePicture() {
        func pictures(_ transition: ContentTransition) -> Int {
            Screen { VStack { Text(verbatim: "a"); Image(systemName: "plus") }.contentTransition(transition).environment(\.contentTransitionAddsDrawingGroup, true) }.all.filter { $0.attributes["isolated"] as? Bool == true }.count
        }
        #expect(pictures(.opacity) == 2 && pictures(.identity) == 0)
    }

    private func coming<T: Transition>(_ transition: T, _ wishes: HostPreferences = HostPreferences()) -> (Screen, Model) {
        let model = Model()
        let screen = watched { VStack { if model.isOn { Image(systemName: "plus.circle").transition(transition) } } }
        screen.session.setPreferences(wishes)
        screen.session.update()
        withAnimation(Self.slow) { model.isOn = true }
        screen.session.update()
        return (screen, model)
    }
    @Test func aViewComesOutOfABlur() {
        for (configuration, way) in [(BlurReplaceTransition.Configuration.downUp, false), (.upUp, true)] {
            let (screen, model) = coming(.blurReplace(configuration))
            func scale() -> Double { screen.all.compactMap { $0.attributes["scaleX"] as? Double }.first { $0 != 1 } ?? 1 }
            func blur() -> Double { screen.all.compactMap { $0.attributes["contentBlur"] as? Double }.max() ?? 0 }
            screen.play(0.5);
            #expect(scale() < 1 && scale() > 0.6 && blur() > 5)
            screen.play(0.6)
            #expect(scale() == 1 && blur() == 0)
            withAnimation(Self.slow) { model.isOn = false }
            screen.session.update()
            screen.play(0.5)
            #expect(way ? scale() > 1 : scale() < 1)
            screen.play(0.6)
            #expect(shapes(screen).isEmpty)
        }
    }
    @Test func layersOfASymbolComeOneByOne() {
        let (screen, _) = coming(.symbolEffect(.drawOn.byLayer, options: .speed(0.5)))
        screen.play(0.15)
        #expect(number("strokeEnd", shapes(screen))[0] > 0 && number("strokeEnd", shapes(screen))[1] == 0)
        screen.play(3)
        #expect(number("strokeEnd", shapes(screen)) == [1, 1])
    }
    @Test func whoWantsLessMotionSeesAViewFade() {
        var wishes = HostPreferences()
        wishes.reducesMotion = true
        for transition in [AnyTransition.move(edge: .leading), .scale, .asymmetric(insertion: .slide, removal: .identity), .opacity.combined(with: .offset(x: 9)), AnyTransition(.blurReplace).animation(.linear(duration: 1))] {
            let model = Model(), screen = watched { VStack { if model.isOn { Color.red.frame(width: 20, height: 20).transition(transition) } } }
            screen.session.setPreferences(wishes)
            screen.session.update()
            // In the engine this time, which is told what moves.
            #expect(Set(screen.animates { withAnimation(.linear(duration: 1)) { model.isOn = true } }) == ["view.opacity"])
            screen.play(1.1)
            #expect(!screen.all.contains { $0.attributes["opacity"] as? Double == 0 } && screen.boxes(.red).count == 1)
        }
        // One that says that it moves nothing is as it is.
        struct Tinted: Transition {
            static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }
            func body(content: Content, phase: TransitionPhase) -> some View { content.saturation(phase.isIdentity ? 1 : 0) }
        }
        let (screen, _) = coming(Tinted(), wishes)
        #expect(!screen.backend.allAnimated.contains("view.opacity"))
        #expect(TransitionProperties().hasMotion && !OpacityTransition.properties.hasMotion && MoveTransition.properties.hasMotion)
    }

    @Test func aRectangleStandsAroundASymbol() {
        func places(_ view: Image, _ variant: SymbolVariants = .none) -> [CGRect] { shapes(Screen { view.font(.system(size: 40)).symbolVariant(variant) }).map(\.place) }
        #expect(places(Image(systemName: "plus.rectangle")).count == 2 && places(Image(systemName: "plus"), .rectangle) == places(Image(systemName: "plus.rectangle")))
        let wide = places(Image(systemName: "plus.rectangle"))[0], square = places(Image(systemName: "plus.square"))[0]
        #expect(wide.width > square.width && wide.height < square.height)
        #expect(SymbolVariants.fill.rectangle.contains(.rectangle) && SymbolVariants.fill.rectangle.contains(.fill) && !SymbolVariants.rectangle.contains(.fill) && SymbolVariants.circle.contains(.none))
    }
    @Test func aConfigurationSaysWhatWasAskedFor() {
        #expect(BounceSymbolEffect.bounce.up.byLayer != .bounce.up && BounceSymbolEffect.bounce.byLayer.wholeSymbol == .bounce)
        #expect(WiggleSymbolEffect.wiggle.custom(angle: .degrees(90)) == .wiggle.down && WiggleSymbolEffect.wiggle.forward.clockwise.configuration == WiggleSymbolEffect.wiggle.clockwise.configuration)
        #expect(VariableColorSymbolEffect.variableColor.iterative.cumulative == .variableColor && ReplaceSymbolEffect.downUp == .replace.downUp)
        let effects: [any SymbolEffect] = [.automatic, .replace, .appear, .drawOn.individually]
        #expect(Set(effects.map(\.configuration)).count == 4)
    }
}
