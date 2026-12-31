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
        let steps = SymbolDrawing(systemName: "wifi")!.series!.steps.count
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
    /// Whatever symbol has waves, bars, dots or rays by its name shows a value with them, filled or not, and in a circle as well.
    @Test func symbolsShowAValueWithWhatTheyAreMadeOf() {
        let known = ["speaker.wave.1": 1, "speaker.wave.2": 2, "speaker.wave.3": 3, "wave.3.right": 3, "wave.3.left": 3, "cellularbars": 4, "chart.bar": 3, "ellipsis": 3, "wifi": 4, "waveform": 5, "dot.radiowaves.left.and.right": 3,
                     "antenna.radiowaves.left.and.right": 2, "rainbow": 3, "water.waves": 3, "chart.bar.horizontal": 3, "ellipsis.message": 3, "wifi.router": 2, "person.wave.2": 2, "hand.rays": 5]
        for (name, count) in known.sorted(by: { $0.key < $1.key }) {
            for variant in ["", ".fill", ".circle", ".circle.fill"] {
                guard let symbol = SymbolDrawing(systemName: name + variant) else { Issue.record("\(name + variant)"); continue }
                #expect(symbol.series?.steps.count == count, "\(name + variant)")
                #expect(symbol.with(.slash).series == nil)
                /// How many of them are on, and how many are dimmed or not there.
                func shown(_ image: Image) -> (on: Int, off: Int, all: Int) {
                    let screen = Screen { image.font(.system(size: 40)) }, off = ForegroundStyle()._level(2, in: EnvironmentValues()), all = shapes(screen)
                    guard case .color(let color) = off.paint else { return (0, 0, 0) }
                    let dimmed = all.filter { $0.attributes["strokeColor"] as? String == color.css || $0.attributes["strokeColor"] == nil && $0.attributes["fillColor"] as? String == color.css }.count
                    return (count - dimmed, dimmed, all.count)
                }
                for value in [0, 0.3, 0.5, 1] {
                    let isOn = (0..<count).filter { value * Double(count) - Double($0) > 0 }.count, seen = shown(Image(systemName: name + variant, variableValue: value))
                    #expect(seen.on == isOn && seen.all > 0, "\(name + variant) at \(value): \(seen)")
                }
                // Without a value it is whole.
                #expect(shown(Image(systemName: name + variant)).off == 0)
            }
        }
        // No piece is lost, and none is there twice.
        for name in SymbolDrawing.icons.keys {
            guard let symbol = SymbolDrawing(systemName: name), !symbol.isFilled, let series = symbol.series else { continue }
            let pieces = SymbolDrawing.pieces(SymbolDrawing.outline(of: symbol.icon)!), shown = series.steps.flatMap { SymbolDrawing.pieces($0.outline) } + SymbolDrawing.pieces(series.rest.lines)
            #expect(pieces.sorted() == shown.sorted(), "\(name)")
        }
        // Others have none, though something in them is there more than once.
        for name in ["star", "sun.max", "list.bullet", "line.3.horizontal", "calendar", "hand.wave", "person.3", "gauge", "slider.horizontal.3"] { #expect(SymbolDrawing(systemName: name)!.series == nil, "\(name)") }
    }
    @Test func lightsGoThroughAnySuchSymbol() async {
        let screen = watched { Image(systemName: "speaker.wave.3.fill").symbolEffect(.variableColor.iterative.hideInactiveLayers, options: .speed(4)) }
        // The body is there all the time, and one wave after another.
        let all = await seen(screen, { shapes(screen).count }) { $0.count >= 3 }
        #expect(all.contains(4) && all.contains(2))
    }
    /// Left is left. Forward is where the language goes.
    @Test func aWiggleGoesWithTheLanguageOrNot() async {
        func first(_ effect: WiggleSymbolEffect, _ direction: LayoutDirection) async -> (x: Double, turn: Double) {
            let screen = watched { Image(systemName: "star").symbolEffect(effect).environment(\.layoutDirection, direction) }
            _ = await seen(screen, { shapes(screen)[0].parent!.number("translationX") + shapes(screen)[0].parent!.number("rotation") }) { $0.contains { abs($0) > 0.01 } }
            // The engine turns both around where the language goes to the left.
            let side: Double = direction == .rightToLeft ? -1 : 1, moved = shapes(screen)[0].parent!
            return (moved.number("translationX") * side, moved.number("rotation") * side)
        }
        for direction in LayoutDirection.allCases {
            let ahead: Double = direction == .rightToLeft ? -1 : 1
            for effect in [WiggleSymbolEffect.wiggle.right, .wiggle.custom(angle: 0.0)] { #expect(await first(effect, direction).x > 0) }
            #expect(await first(.wiggle.left, direction).x < 0)
            #expect(await first(.wiggle.clockwise, direction).turn > 0)
            #expect(await first(.wiggle.counterClockwise, direction).turn < 0)
            #expect(await first(.wiggle.forward, direction).x * ahead > 0)
            #expect(await first(.wiggle.backward, direction).x * ahead < 0)
        }
        #expect(WiggleSymbolEffect.wiggle.forward != .wiggle.right && WiggleSymbolEffect.wiggle.forward.left == .wiggle.left && WiggleSymbolEffect.wiggle.left.backward == .wiggle.backward)
    }
    @Observable final class Bouncing { var count = 0; var speed = 4.0; var name = "star"; var tab = 0; var other = false }
    /// It is done for a change of the value, and for nothing else.
    @Test func anEffectForAValueWaitsForIt() async {
        let model = Bouncing()
        let screen = watched {
            TabView(selection: Binding(get: { model.tab }, set: { model.tab = $0 })) {
                Tab("a", systemImage: "gear", value: 0) { Image(systemName: model.name).symbolEffect(.bounce, options: .speed(model.speed), value: model.count).opacity(model.other ? 0.5 : 1) }
                Tab("b", systemImage: "gear", value: 1) { Text("other") }
            }
        }
        func bounces() async -> Bool {
            var isMoved = false
            screen.session.update()
            for _ in 0..<250 { screen.pass(0.002); try? await Task.sleep(for: .milliseconds(1)); isMoved = isMoved || screen.all.contains { ($0.attributes["scaleX"] as? Double ?? 1) > 1.05 } }
            return isMoved
        }
        #expect(await !bounces())
        model.count = 1
        #expect(await bounces())
        for change in [{ model.speed = 5 }, { model.name = "heart" }, { model.other = true }, { model.tab = 1 }, { model.tab = 0 }] {
            change()
            #expect(await !bounces())
        }
        model.count = 2
        #expect(await bounces())
        #expect(SymbolEffectOptions.repeat(nil as Int?).times == nil && SymbolEffectOptions.repeat(3).times == .times(3) && SymbolEffectOptions.repeat(.periodic(nil)).times == .always && SymbolEffectOptions.repeating.repeat(nil as Int?).times == nil)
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
