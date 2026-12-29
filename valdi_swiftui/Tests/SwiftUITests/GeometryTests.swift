import Foundation
import Testing
@testable import SwiftUI

@MainActor struct GeometryTests {
    struct Names: PreferenceKey {
        static let defaultValue: [String] = []
        static func reduce(value: inout [String], nextValue: () -> [String]) { value += nextValue() }
    }
    struct Bounds: PreferenceKey {
        static let defaultValue: [String: Anchor<CGRect>] = [:]
        static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
    }
    struct Width: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    @Test func preferencesAreGatheredInOrder() {
        let log = Log()
        let screen = Screen {
            VStack {
                Color.red.preference(key: Names.self, value: ["a"]).preference(key: Names.self, value: ["b"])
                HStack { Color.red.preference(key: Names.self, value: ["c"]); Color.red }.transformPreference(Names.self) { $0.append("d") }
            }
            .background { Color.blue.preference(key: Names.self, value: ["e"]) }
            .onPreferenceChange(Names.self) { log.lines.append($0.joined()) }
        }
        #expect(log.lines == ["bcde"])
        _ = screen
    }

    @Test func aChangeOfAPreferenceIsToldOnce() {
        struct Changing: View {
            let log: Log
            @State private var name = "a"
            var body: some View { Button("change") { name += "x" }.preference(key: Names.self, value: [name]).onPreferenceChange(Names.self) { log.lines += $0 } }
        }
        let log = Log(), screen = Screen { Changing(log: log) }
        screen.send("onTap", to: "change")
        screen.session.setColorScheme(.dark)
        screen.session.update()
        #expect(log.lines == ["a", "ax"])
    }

    @Test func theWidestSaysHowWideAllAre() {
        struct Even: View {
            @State private var width: CGFloat?
            func cell(_ text: String) -> some View {
                Text(verbatim: text).background(GeometryReader { Color.clear.preference(key: Width.self, value: $0.size.width) }).frame(width: width, alignment: .leading).background(Color.green)
            }
            var body: some View { VStack { cell("ab"); cell("abcdef") }.font(.system(size: 10)).onPreferenceChange(Width.self) { width = $0 } }
        }
        #expect(Screen { Even() }.boxes(.green).map(\.width) == [30, 30])
    }

    @Test func anAnchorIsWhereItsViewIs() {
        struct Chosen: View {
            @State private var chosen = "one"
            var body: some View {
                VStack(spacing: 0) { ForEach(["one", "three"], id: \.self) { name in
                    Button(name) { chosen = name }.font(.system(size: 10)).anchorPreference(key: Bounds.self, value: .bounds) { [name: $0] }
                } }
                .padding(10)
                .backgroundPreferenceValue(Bounds.self) { bounds in
                    GeometryReader { proxy in
                        let place = proxy[bounds[chosen]!]
                        Color.red.frame(width: place.width, height: place.height).offset(x: place.minX, y: place.minY)
                    }
                }
            }
        }
        let screen = Screen { Chosen() }
        #expect(screen.boxes(.red) == [screen.text("one")])
        screen.send("onTap", to: "three")
        #expect(screen.boxes(.red) == [screen.text("three")])
        // It lies behind, though it was made last.
        #expect(screen.all.firstIndex { $0.place == screen.boxes(.red)[0] }! < screen.all.firstIndex { $0.attributes["value"] as? String == "three" }!)
    }

    @Test func pointsAndListsAreAnchorsToo() {
        struct Points: PreferenceKey { static var defaultValue: Anchor<[CGPoint]>? { nil }; static func reduce(value: inout Anchor<[CGPoint]>?, nextValue: () -> Anchor<[CGPoint]>?) { value = value ?? nextValue() } }
        let log = Log()
        _ = Screen { ZStack(alignment: .topLeading) {
            Color.red.frame(width: 40, height: 20).anchorPreference(key: Points.self, value: .init([.bottomTrailing, .point(CGPoint(x: 1, y: 2))])) { $0 }.padding(5)
        }.overlayPreferenceValue(Points.self, alignment: .topLeading) { points in GeometryReader { proxy in
            let _ = log.lines.append(proxy[points!].map { "\($0.x) \($0.y)" }.joined(separator: ", "))
            Color.clear
        } } }
        #expect(log.lines == ["45.0 25.0, 6.0 7.0"])
    }

    @Test func framesInSpaces() {
        var seen: [CGRect?] = []
        _ = Screen {
            VStack(spacing: 0) {
                Color.clear.frame(height: 30)
                GeometryReader { proxy in
                    let _ = seen = [proxy.frame(in: .local), proxy.frame(in: .global), proxy.frame(in: .named("box")), proxy.bounds(of: .named("box")), proxy.bounds(of: .named("none"))]
                    Color.red
                }.frame(width: 50, height: 60)
            }
            .padding(10).coordinateSpace(.named("box")).offset(x: 7)
        }
        #expect(seen == [CGRect(x: 0, y: 0, width: 50, height: 60), CGRect(x: 82, y: 185, width: 50, height: 60), CGRect(x: 75, y: 40, width: 50, height: 60), CGRect(x: -75, y: -40, width: 200, height: 110), nil])
    }

    @Test func aFrameFollowsAScroll() {
        let log = Log()
        let screen = Screen { ScrollView { VStack(spacing: 0) {
            Color.red.frame(height: 100)
            GeometryReader { proxy in Text(verbatim: "at \(Int(proxy.frame(in: .scrollView).minY))") }.frame(height: 50)
            Color.blue.frame(height: 1000).onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { log.lines.append("\($0) \($1)") }
        } } }
        #expect(screen.texts == ["at 100"])
        screen.scroll(to: CGPoint(x: 0, y: 30))
        #expect(screen.texts == ["at 70"])
        #expect(log.lines == ["150.0 150.0", "150.0 120.0"])
    }

    @Test func aReaderIsOnlyEvaluatedForWhatItRead() {
        let log = Log()
        let screen = Screen { ScrollView { GeometryReader { proxy in let _ = log.lines.append("\(proxy.size.width)"); Color.red }.frame(height: 1000) } }
        screen.scroll(to: CGPoint(x: 0, y: 30))
        #expect(log.lines == ["200.0"])
    }

    @Test func aGroupMovesAsOne() {
        let screen = Screen { Color.red.frame(width: 10, height: 10).padding(5).geometryGroup() }
        #expect(screen.all.contains { $0.frame == CGRect(x: 90, y: 190, width: 20, height: 20) })
        #expect(screen.boxes(.red) == [CGRect(x: 95, y: 195, width: 10, height: 10)])
    }
}

@MainActor struct SafeAreaTests {
    private func phone<V: View>(@ViewBuilder _ view: @escaping () -> V) -> Screen {
        let screen = Screen { view() }
        screen.session.resize(CGSize(width: 200, height: 400), safeArea: EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0))
        screen.session.update()
        return screen
    }

    @Test func anInsetMakesRoom() {
        let screen = phone { Color.red.safeAreaInset(edge: .bottom, spacing: 5) { Color.blue.frame(height: 40) } }
        #expect(screen.boxes(.blue) == [CGRect(x: 0, y: 330, width: 200, height: 40)])
        #expect(screen.boxes(.red) == [CGRect(x: 0, y: 50, width: 200, height: 275)])
        let side = phone { Color.red.safeAreaInset(edge: .leading, alignment: .top, spacing: 0) { Color.blue.frame(width: 40, height: 20) } }
        #expect(side.boxes(.blue) == [CGRect(x: 0, y: 50, width: 40, height: 20)])
        #expect(side.boxes(.red) == [CGRect(x: 40, y: 50, width: 160, height: 320)])
    }

    @Test func whatScrollsGoesOnBehindAnInset() {
        for isBar in [false, true] {
            let screen = phone {
                let scroll = ScrollView { Color.red.frame(height: 1000) }
                if isBar { scroll.safeAreaBar(edge: .top, spacing: 0) { Color.blue.frame(height: 40) } } else { scroll.safeAreaInset(edge: .top, spacing: 0) { Color.blue.frame(height: 40) } }
            }
            #expect(screen.all.first { $0.name == "scroll" }!.place == CGRect(x: 0, y: 0, width: 200, height: 400))
            // It begins below the bar.
            #expect(screen.boxes(.red)[0].minY == 90)
            #expect(screen.all.contains { $0.name == "ValdiVariableBlurView" } == isBar)
        }
    }

    @Test func paddingOfTheSafeAreaScrolls() {
        let screen = phone { ScrollView(.horizontal) { Color.red.frame(width: 500, height: 20) }.safeAreaPadding(.horizontal, 20) }
        #expect(screen.all.first { $0.name == "scroll" }!.place.width == 200)
        #expect(screen.boxes(.red)[0].minX == 20)
        #expect(phone { Color.red.safeAreaPadding(10) }.boxes(.red) == [CGRect(x: 10, y: 60, width: 180, height: 300)])
    }

    @Test func aViewKnowsTheInsets() {
        var insets = EdgeInsets()
        _ = phone { GeometryReader { proxy in let _ = insets = proxy.safeAreaInsets; Color.red } }
        #expect(insets == EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0))
        _ = phone { GeometryReader { proxy in let _ = insets = proxy.safeAreaInsets; Color.red }.ignoresSafeArea() }
        #expect(insets == EdgeInsets())
    }

    @Test func whatIgnoresTheSafeAreaIsAligned() {
        #expect(phone { Color.red.frame(width: 20, height: 20).frame(maxHeight: .infinity, alignment: .bottom).ignoresSafeArea(edges: .bottom) }.boxes(.red)[0].maxY == 400)
        #expect(phone { VStack { Spacer() }.edgesIgnoringSafeArea(.top).background(Color.red) }.boxes(.red)[0].minY == 0)
    }

    @Test func marginsAreAroundWhatScrolls() {
        let screen = Screen { ScrollView { Color.red.frame(height: 1000) }.contentMargins(.horizontal, 10).contentMargins(.top, 30, for: .scrollContent).contentMargins(20, for: .scrollContent) }
        #expect(screen.boxes(.red) == [CGRect(x: 20, y: 30, width: 160, height: 1000)])
        #expect(screen.all.first { $0.name == "scroll" }!.place.width == 200)
    }

    @Test func framesOfTheContainer() {
        let screen = Screen { ScrollView(.horizontal) { HStack(spacing: 10) { ForEach(0..<4) { _ in Color.red.containerRelativeFrame(.horizontal, count: 3, span: 2, spacing: 10) } } }.contentMargins(.horizontal, 20, for: .scrollContent) }
        // (160 - 2 · 10) / 3 · 2 + 10
        #expect(abs(screen.boxes(.red)[0].width - 310.0 / 3) < 0.001)
        #expect(Screen { VStack { Color.red.containerRelativeFrame([.horizontal, .vertical]) { length, axis in axis == .horizontal ? length / 2 : length / 4 } } }.boxes(.red).map(\.size) == [CGSize(width: 100, height: 100)])
        let small = Screen { Color.red.frame(width: 10, height: 10).containerRelativeFrame(.horizontal, alignment: .trailing) }
        small.session.resize(CGSize(width: 300, height: 400))
        small.session.update()
        #expect(small.boxes(.red)[0].maxX == 300)
    }
}

@MainActor struct DirectionTests {
    private let small = Font.system(size: 10)

    @Test func fromTheRight() {
        let screen = Screen { HStack(spacing: 5) { Color.red.frame(width: 20, height: 10); Color.blue.frame(width: 30, height: 10); Spacer() }.padding(.leading, 7).environment(\.layoutDirection, .rightToLeft) }
        #expect(screen.boxes(.red).map(\.maxX) == [193])
        #expect(screen.boxes(.blue).map(\.maxX) == [168])
        let column = Screen { VStack(alignment: .leading, spacing: 0) { Color.red.frame(width: 20, height: 10); Color.blue.frame(width: 50, height: 10) }.environment(\.layoutDirection, .rightToLeft) }
        #expect(column.boxes(.red)[0].maxX == column.boxes(.blue)[0].maxX)
    }

    @Test func andBackAgain() {
        let screen = Screen {
            HStack(spacing: 0) {
                HStack(spacing: 0) { Color.red.frame(width: 20, height: 10); Color.blue.frame(width: 20, height: 10) }.environment(\.layoutDirection, .leftToRight)
                Color.green.frame(width: 20, height: 10)
            }.environment(\.layoutDirection, .rightToLeft)
        }
        #expect([Color.green, .red, .blue].map { screen.boxes($0)[0].minX } == [70, 90, 110])
    }

    @Test func textIsAlignedToWhereALineBegins() {
        func align(_ alignment: TextAlignment, _ direction: LayoutDirection) -> String? {
            Screen { Text(verbatim: "a").multilineTextAlignment(alignment).environment(\.layoutDirection, direction) }.all.first { $0.name == "label" }!.attributes["textAlign"] as? String
        }
        #expect(align(.leading, .leftToRight) == nil)
        #expect(align(.leading, .rightToLeft) == "right")
        #expect(align(.trailing, .rightToLeft) == nil)
        #expect(align(.center, .rightToLeft) == "center")
    }

    @Test func onlyWhatWantsToIsMirrored() {
        func isMirrored(_ screen: Screen) -> Bool { screen.all.contains { $0.attributes["scaleX"] as? Double == -1 } }
        #expect(isMirrored(Screen { Color.red.flipsForRightToLeftLayoutDirection(true).environment(\.layoutDirection, .rightToLeft) }))
        #expect(!isMirrored(Screen { Color.red.flipsForRightToLeftLayoutDirection(true) }))
        #expect(!isMirrored(Screen { Color.red.environment(\.layoutDirection, .rightToLeft) }))
    }

    @Test func aLayoutIsToldTheDirection() {
        struct Asking: Layout {
            let log: Log
            func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { let isRight = subviews.layoutDirection == .rightToLeft; MainActor.assumeIsolated { log.lines = ["\(isRight)"] }; return .zero }
            func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {}
        }
        let log = Log()
        _ = Screen { Asking(log: log) { Color.red }.environment(\.layoutDirection, .rightToLeft) }
        #expect(log.lines == ["true"])
    }

    @Test func textGrowsWithItsStyle() {
        func height(_ font: Font, _ size: DynamicTypeSize) -> CGFloat { Screen { Text(verbatim: "a").font(font).dynamicTypeSize(size) }.text("a").height }
        #expect(height(.body, .large) == 17)
        #expect(height(.body, .xxxLarge) == 23)
        #expect(height(.caption2, .xSmall) == 11)
        #expect(height(.largeTitle.bold(), .accessibility5) == 60)
        #expect(height(.system(size: 17), .accessibility5) == 17)
        #expect(Screen { Text(verbatim: "a").dynamicTypeSize(...DynamicTypeSize.xLarge).dynamicTypeSize(.accessibility1) }.text("a").height == 19)
    }

    @Test func aMetricGrowsToo() {
        struct Box: View { @ScaledMetric(relativeTo: .body) var side = 17.0; var body: some View { Color.red.frame(width: side, height: side) } }
        #expect(Screen { Box() }.boxes(.red)[0].width == 17)
        #expect(Screen { Box().dynamicTypeSize(.accessibility1) }.boxes(.red)[0].width == 28)
    }

    @Test func aModifierGoesByWhatIsAround() {
        struct Wide: EnvironmentalModifier { func resolve(in environment: EnvironmentValues) -> some ViewModifier { Framed(width: environment.dynamicTypeSize.isAccessibilitySize ? 100 : 50) } }
        struct Framed: ViewModifier { let width: CGFloat; func body(content: Content) -> some View { content.frame(width: width) } }
        #expect(Screen { Color.red.modifier(Wide()) }.boxes(.red)[0].width == 50)
        #expect(Screen { Color.red.modifier(Wide()).dynamicTypeSize(.accessibility2) }.boxes(.red)[0].width == 100)
        #expect(Screen { Color.red.modifier(EmptyModifier()) }.boxes(.red)[0].width == 200)
    }

    @Test func aPhoneOnItsSideIsCompactInHeight() {
        struct Says: View { @Environment(\.verticalSizeClass) private var height; @Environment(\.horizontalSizeClass) private var width; var body: some View { Text(verbatim: "\(width!) \(height!)") } }
        let screen = Screen(CGSize(width: 390, height: 844)) { Says() }
        #expect(screen.texts == ["compact regular"])
        screen.session.resize(CGSize(width: 844, height: 390))
        screen.session.update()
        #expect(screen.texts == ["regular compact"])
    }
}

private struct IsLoud: ContainerValueKey { static let defaultValue = false }
extension ContainerValues { fileprivate var isLoud: Bool { get { self[IsLoud.self] } set { self[IsLoud.self] = newValue } } }

@MainActor struct SubviewTests {
    private struct Cards<Content: View>: View {
        @ViewBuilder let content: Content
        var body: some View {
            VStack(spacing: 0) { Group(subviews: content) { views in
                Text(verbatim: "\(views.count) cards")
                ForEach(views) { view in view.foregroundStyle(view.containerValues.isLoud ? Color.red : Color.blue).padding(1) }
                views.prefix(1).count == 1 ? Text(verbatim: "some") : nil
            } }.font(.system(size: 10))
        }
    }

    @Test func aContainerTakesItsContentApart() {
        let screen = Screen { Cards { Text(verbatim: "a"); ForEach(0..<2) { Text(verbatim: "each \($0)") }; Text(verbatim: "b").containerValue(\.isLoud, true).padding(3) } }
        #expect(screen.texts == ["4 cards", "a", "each 0", "each 1", "b", "some"])
        func color(_ text: String) -> String? { screen.all.first { $0.attributes["value"] as? String == text }!.attributes["color"] as? String }
        #expect(color("a") == Color.blue.resolved(in: EnvironmentValues()).css)
        #expect(color("b") == Color.red.resolved(in: EnvironmentValues()).css)
    }

    @Test func partsKeepTheirStateAndCanChange() {
        struct Changing: View {
            @State private var count = 1
            var body: some View { Button("more \(count)") { count += 1 }; if count > 1 { Text(verbatim: "two") } }
        }
        let screen = Screen { Cards { Changing(); Text(verbatim: "end") } }
        #expect(screen.texts == ["2 cards", "more 1", "end", "some"])
        screen.send("onTap", to: "more 1")
        #expect(screen.texts == ["3 cards", "more 2", "two", "end", "some"])
        screen.send("onTap", to: "more 2")
        #expect(screen.texts.contains("more 3"))
    }

    @Test func sectionsAreToldApart() {
        let screen = Screen {
            VStack { ForEach(sections: Group { Text(verbatim: "loose"); Section("one") { Text(verbatim: "a"); Text(verbatim: "b") }.containerValue(\.isLoud, true); Text(verbatim: "rest") }) { section in
                section.header
                Text(verbatim: "\(section.content.count) \(section.containerValues.isLoud)")
                section.content
            } }
        }
        #expect(screen.texts == ["1 false", "loose", "one", "2 true", "a", "b", "1 false", "rest"])
        #expect(Screen { Group(sections: EmptyView()) { Text(verbatim: "\($0.count)") } }.texts == ["1"])
    }

    @Test func tagsAreValuesToo() {
        #expect(Screen { ForEach(subviews: Group { Color.red.tag(3); Color.red.tag("x") }) { view in Text(verbatim: "\(view.containerValues.tag(for: Int.self) ?? 0) \(view.containerValues.hasTag("x"))") } }.texts == ["3 false", "0 true"])
    }

    @Test func aPreferenceOfAPartIsToldWhereItIsShown() {
        let log = Log()
        _ = Screen { Group(subviews: Color.red.preference(key: GeometryTests.Names.self, value: ["a"])) { $0 }.onPreferenceChange(GeometryTests.Names.self) { log.lines += $0 } }
        #expect(log.lines == ["a"])
    }
}
