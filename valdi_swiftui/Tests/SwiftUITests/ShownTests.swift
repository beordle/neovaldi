import Foundation
import Testing
@testable import SwiftUI

/// What is made and does not show is as if it were not there: it is not told that it appears, and says nothing to others.
@MainActor struct ShownTests {
    private struct Noted: View {
        let log: Log, name: String
        var body: some View { Color.red.preference(key: GeometryTests.Names.self, value: [name]).onAppear { log.lines.append("+\(name)") }.onDisappear { log.lines.append("-\(name)") } }
    }

    @Test func rowsComeAndGoWithAScroll() {
        let log = Log()
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { ForEach(0..<50) { Noted(log: log, name: "\($0)").frame(height: 100) } } } }
        #expect(log.lines == (0...6).map { "+\($0)" })
        log.lines = []
        screen.scroll(to: CGPoint(x: 0, y: 3000))
        #expect(Set(log.lines) == Set((0...6).map { "-\($0)" } + (28...36).map { "+\($0)" }).union(["+27"]))
        log.lines = []
        screen.scroll(to: .zero)
        #expect(log.lines.filter { $0.hasPrefix("+") } == (0...6).map { "+\($0)" })
    }

    @Test func onlyRowsThatShowSayTheirPreferences() {
        let log = Log()
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { ForEach(0..<50) { Noted(log: Log(), name: "\($0)").frame(height: 100) } } }.onPreferenceChange(GeometryTests.Names.self) { log.lines = $0 } }
        #expect(log.lines == (0...6).map(String.init))
        screen.scroll(to: CGPoint(x: 0, y: 4600))
        #expect(log.lines.first.flatMap(Int.init)! > 40 && log.lines.last == "49")
    }

    @Observable final class Rows { var ids = [1, 2, 3]; var isOther = false }
    /// The bar of a page asks the rows what they say of it before they are laid out anew.
    @Test func aBarAsksOnlyTheRowsThatThereAre() {
        struct Page: View {
            let model: Rows
            var body: some View {
                NavigationStack { ScrollView { LazyVStack { ForEach(model.ids, id: \.self) { id in
                    if model.isOther { HStack { Text(verbatim: "other \(id)") }.navigationTitle("other") } else { VStack { Text(verbatim: "row \(id)") }.navigationTitle("rows") }
                } } } }
            }
        }
        let model = Rows(), screen = Screen(CGSize(width: 300, height: 600)) { Page(model: model) }
        #expect(screen.texts.contains("rows"))
        model.ids = [4, 5]
        screen.session.update()
        #expect(screen.texts.filter { $0.hasPrefix("row ") } == ["row 4", "row 5"])
        // The rows stay, with something else in them.
        model.isOther = true
        screen.session.update()
        #expect(screen.texts.contains("other") && !screen.texts.contains("rows"))
        #expect(screen.texts.filter { $0.hasPrefix("other ") } == ["other 4", "other 5"])
    }

    @Test func onlyTheOneThatFitsIsThere() {
        struct Turning: View {
            let log: Log
            @State private var width: CGFloat = 200
            var body: some View {
                Button("turn") { width = width == 200 ? 50 : 200 }
                ViewThatFits { Noted(log: log, name: "wide").frame(width: 100); Noted(log: log, name: "small").frame(width: 10) }.frame(width: width, height: 20)
                    .onPreferenceChange(GeometryTests.Names.self) { log.lines += $0 }
            }
        }
        let log = Log(), screen = Screen { VStack { Turning(log: log) } }
        #expect(log.lines == ["+wide", "wide"])
        log.lines = []
        screen.send("onTap", to: "turn")
        #expect(log.lines.sorted() == ["+small", "-wide", "small"])
    }

    @Test func aViewThatDoesNotFitPresentsNothing() {
        let screen = Screen { ViewThatFits {
            Color.red.frame(width: 1000).sheet(isPresented: .constant(true)) { Text(verbatim: "wide") }
            Color.blue.frame(width: 10).sheet(isPresented: .constant(true)) { Text(verbatim: "small") }
        } }
        #expect(screen.texts == ["small"])
        // And what does not show dims nothing.
        let none = Screen { VStack { Text(verbatim: "tinted").foregroundStyle(.tint); ViewThatFits { Color.red.frame(width: 1000).sheet(isPresented: .constant(true)) { Text(verbatim: "wide") }; Color.blue.frame(width: 10) } } }
        #expect(none.texts == ["tinted"])
        #expect(none.all.first { $0.attributes["value"] as? String == "tinted" }!.attributes["color"] as? String == Color.blue.resolved(in: EnvironmentValues()).css)
    }

    @Test func aSheetStaysWhenItsRowGoesOutOfSight() {
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { ForEach(0..<50) { index in Color.red.frame(height: 100).sheet(isPresented: .constant(index == 1)) { Text(verbatim: "sheet") } } } } }
        #expect(screen.texts == ["sheet"])
        screen.scroll(to: CGPoint(x: 0, y: 3000))
        #expect(screen.texts == ["sheet"])
    }

    @Test func aSheetsPreferencesAreItsOwn() {
        let log = Log()
        _ = Screen { Color.red.sheet(isPresented: .constant(true)) { Noted(log: Log(), name: "sheet") }.onPreferenceChange(GeometryTests.Names.self) { log.lines.append("\($0)") } }
        #expect(log.lines == ["[]"])
    }

    @Test func partsThatAreLeftOutAreNotThere() {
        struct One: View {
            let log: Log
            @State private var index = 0
            var body: some View { VStack { Button("next") { index += 1 }; Group(subviews: ForEach(0..<3) { Noted(log: log, name: "\($0)") }) { $0[index] } } }
        }
        let log = Log(), screen = Screen { One(log: log) }
        #expect(log.lines == ["+0"])
        screen.send("onTap", to: "next")
        #expect(log.lines.sorted() == ["+0", "+1", "-0"])
    }

    @Test func partsOfPartsInALazyStackComeAndGo() {
        let log = Log()
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { Group(subviews: Group(subviews: ForEach(0..<50) { Noted(log: log, name: "\($0)").frame(height: 100) }) { ForEach($0) { $0.padding(0) } }) { $0 } } } }
        #expect(log.lines == (0...6).map { "+\($0)" })
        log.lines = []
        screen.scroll(to: CGPoint(x: 0, y: 3000))
        #expect(log.lines.filter { $0.hasPrefix("-") }.sorted() == (0...6).map { "-\($0)" } && log.lines.contains("+30"))
    }

    @Test func aTaskRunsWhileItsViewShows() async throws {
        @MainActor final class Count { var started = 0, cancelled = 0 }
        let count = Count()
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { ForEach(0..<50) { index in
            Color.red.frame(height: 100).task {
                guard index == 0 else { return }
                count.started += 1
                // Longer than the whole run: other tests may hold the main actor for minutes before the scroll.
                do { try await Task.sleep(for: .seconds(86_400)) } catch { count.cancelled += 1 }
            }
        } } } }
        func wait(_ done: () -> Bool) async throws { for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(5)) } }
        try await wait { count.started == 1 }
        screen.scroll(to: CGPoint(x: 0, y: 3000))
        try await wait { count.cancelled == 1 }
        screen.scroll(to: .zero)
        try await wait { count.started == 2 }
        #expect(count.started == 2 && count.cancelled == 1)
    }

    @Test func theFirstValueIsToldOnce() {
        let log = Log()
        let screen = Screen { ScrollView { LazyVStack(spacing: 0) { ForEach(0..<50) { index in Color.red.frame(height: 100).onChange(of: 1, initial: true) { log.lines.append("\(index)") } } } } }
        screen.scroll(to: CGPoint(x: 0, y: 3000))
        screen.scroll(to: .zero)
        #expect(log.lines.filter { $0 == "0" }.count == 1)
    }

    /// Whatever a view is in, what it says to the bar gets there.
    @Test func titlesComeOutOfContainers() {
        func titles<V: View>(@ViewBuilder _ view: @escaping (AnyView) -> V) -> [String] { Screen { NavigationStack { view(AnyView(Color.red.frame(height: 10).navigationTitle(Text(verbatim: "title")))) } }.texts }
        #expect(titles { view in ViewThatFits { view } } == ["title"])
        #expect(titles { view in ViewThatFits { Color.blue.frame(width: 1000).navigationTitle(Text(verbatim: "other")); view } } == ["title"])
        #expect(titles { view in LazyVStack { view } } == ["title"])
        #expect(titles { view in ScrollView { LazyVStack { ForEach(0..<3) { _ in view } } } } == ["title"])
        #expect(titles { view in GeometryReader { _ in view } } == ["title"])
        #expect(titles { view in ScrollView { view } } == ["title"])
        #expect(titles { view in Grid { GridRow { view } } } == ["title"])
        #expect(titles { view in Group(subviews: view) { $0 } } == ["title"])
    }
    @Test func aTitleThatComesLateMakesRoom() {
        let late = Screen { NavigationStack { GeometryReader { _ in Color.red.navigationTitle("t") } } }
        #expect(late.boxes(.red) == Screen { NavigationStack { Color.red.navigationTitle("t") } }.boxes(.red))
    }
}
