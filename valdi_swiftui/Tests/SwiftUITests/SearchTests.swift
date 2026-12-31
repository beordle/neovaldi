import Foundation
import Testing
@testable import SwiftUI

@MainActor struct SearchTests {
    static let phone = CGSize(width: 400, height: 800)
    private func field(_ screen: Screen) -> RecordingBackend.Node { screen.all.first { $0.name == "textfield" }! }
    private func edit(_ screen: Screen, _ event: String, _ text: String = "") {
        screen.session.event(element: field(screen).id, name: event, arguments: #"[{"text":"\#(text)"}]"#)
        screen.session.update()
    }
    struct Names: View {
        @State var text = ""
        var place = SearchFieldPlacement.automatic
        var body: some View {
            NavigationStack {
                Inside().navigationTitle("title").searchable(text: $text, placement: place, prompt: "find")
                    .searchSuggestions { if text.isEmpty { Text(verbatim: "apple").searchCompletion("apple") } }
            }
        }
        struct Inside: View {
            @Environment(\.isSearching) var isSearching; @Environment(\.dismissSearch) var dismiss
            var body: some View { VStack { Text(verbatim: "searching \(isSearching)"); Button("stop") { dismiss() } } }
        }
    }
    @Test func aFieldStandsAtTheEndOfAPhone() {
        func place(_ screen: Screen) -> CGRect { field(screen).place }
        #expect(place(Screen(Self.phone) { Names() }).minY > 740)
        let drawer = place(Screen(Self.phone) { Names(place: .navigationBarDrawer(displayMode: .always)) })
        #expect(drawer.minY > 50 && drawer.minY < 170)
        #expect(place(Screen(CGSize(width: 1000, height: 800)) { Names() }).minX > 600)
    }
    @Test func aFieldInAColumnIsThatOfItsBar() {
        struct Columns: View { @State var text = ""; @State var chosen: Int?
            var body: some View { NavigationSplitView {
                List(0..<30, id: \.self, selection: $chosen) { NavigationLink("row \($0)", value: $0) }.navigationTitle("title").searchable(text: $text)
            } detail: { Color.red } } }
        let phone = Screen(Self.phone) { Columns() }, list = phone.all.first { $0.attributes["accessibilityCategory"] as? String == "list" }!
        #expect(field(phone).place.minY > 740 && list.place.minY == 0)
        let pad = Screen(CGSize(width: 1000, height: 800)) { Columns() }
        #expect(field(pad).place.minY < 200 && field(pad).place.maxX < 320)
    }
    /// It is larger than the buttons at the top, and further from the sides, until one writes in it.
    @Test func aFieldAtTheEndIsLarger() {
        func pane(_ screen: Screen) -> CGRect { screen.all.first { $0.name == "LiquidGlassView" && $0.place.width > 200 }!.place }
        struct Page: View { @State var text = ""; var body: some View { NavigationStack { Color.red.toolbar { ToolbarItem(placement: .bottomBar) { Button("b") {} } }.searchable(text: $text) } } }
        let alone = Screen(Self.phone) { Names() }, place = pane(alone), beside = pane(Screen(Self.phone) { Page() })
        #expect(place.minX == 28 && place.width == 344 && place.height == 48 && beside.minX > 76 && beside.maxX == 372 && beside.height == 48)
        edit(alone, "onEditBegin")
        #expect(pane(alone).height == 44)
    }
    @Test func theViewsInItKnowThatTheUserSearches() {
        let screen = Screen(Self.phone) { Names() }
        #expect(screen.texts.contains("searching false") && !screen.texts.contains("apple"))
        edit(screen, "onEditBegin")
        #expect(screen.texts.contains("searching true") && screen.texts.contains("apple"))
        // However small what is searched is, they have the page.
        #expect(screen.text("apple").minX < 30 && screen.text("apple").minY < 200)
        screen.send("onTap", to: "apple")
        #expect(field(screen).attributes["value"] as? String == "apple" && !screen.texts.filter { $0 == "searching true" }.isEmpty)
        screen.send("onTap", to: "stop")
        #expect(screen.texts.contains("searching false") && field(screen).attributes["value"] as? String == "")
    }
    private func hasList(_ screen: Screen) -> Bool { screen.all.contains { $0.attributes["accessibilityCategory"] as? String == "list" } }
    @Test func suggestionsCoverThePageOnlyWhileThereAreAny() {
        let screen = Screen(Self.phone) { Names() }
        #expect(!hasList(screen))
        edit(screen, "onEditBegin")
        #expect(hasList(screen))
        edit(screen, "onChange", "zz")
        #expect(!screen.texts.contains("apple") && !hasList(screen))
        edit(screen, "onChange", "")
        #expect(screen.texts.contains("apple") && hasList(screen))
    }
    @Test func suggestionsAroundAStackCoverItsPageOnlyWhileThereAreAny() {
        struct Around: View { @State var text = ""; var body: some View { NavigationStack { Color.red }.searchable(text: $text).searchSuggestions { Section { ForEach(["one", "two"].filter { $0.hasPrefix(text) }, id: \.self) { Text(verbatim: $0) } } } } }
        let screen = Screen(Self.phone) { Around() }
        edit(screen, "onEditBegin")
        #expect(screen.texts.contains("two") && hasList(screen))
        edit(screen, "onChange", "x")
        #expect(!hasList(screen))
    }
    @Test func theReturnKeyShowsWhatWasFound() {
        let screen = Screen(Self.phone) { Names() }
        edit(screen, "onEditBegin")
        edit(screen, "onReturn")
        #expect(!hasList(screen) && screen.texts.contains("searching true"))
        // What is typed next has suggestions again.
        edit(screen, "onChange", "a")
        edit(screen, "onChange", "")
        #expect(hasList(screen))
    }
    @Test func aSearchAroundAStackIsInItsBar() {
        struct Around: View { @State var text = ""; var body: some View { NavigationStack { Color.red }.searchable(text: $text).searchSuggestions { Text(verbatim: "hint") } } }
        let screen = Screen(Self.phone) { Around() }
        #expect(field(screen).place.minY > 740 && screen.all.filter { $0.name == "textfield" }.count == 1)
        edit(screen, "onEditBegin")
        #expect(screen.texts.contains("hint"))
    }
    @Test func scopesAndTokens() {
        struct Kind: Identifiable, Hashable { let id: String }
        struct Page: View {
            @State var text = ""; @State var scope = 1; @State var shown = true; @State var tokens = [Kind(id: "red")]
            var body: some View {
                NavigationStack {
                    Text(verbatim: "scope \(scope) \(tokens.map(\.id).joined())")
                        .searchable(text: $text, tokens: $tokens, isPresented: $shown) { Text(verbatim: "token \($0.id)") }
                        .searchScopes($scope) { Text(verbatim: "one").tag(1); Text(verbatim: "two").tag(2) }
                }
            }
        }
        let screen = Screen(Self.phone) { Page() }
        #expect(screen.texts.contains("token red"))
        screen.send("onTap", to: "two")
        #expect(screen.texts.contains("scope 2 red"))
        screen.send("onTap", to: "token red")
        #expect(screen.texts.contains("scope 2 "))
    }
    /// Each of the ways to give a field tokens, with each kind of a prompt.
    @Test func tokensOfEveryKind() {
        struct Kind: Identifiable, Hashable { let id: String; var isOut = false }
        struct Page: View {
            let way: Int
            @State var text = ""; @State var shown = true; @State var tokens = [Kind(id: "red")]; @State var suggested = [Kind(id: "red"), Kind(id: "blue")]
            private var key: LocalizedStringKey { "key" }
            private var resource: LocalizedStringResource { "resource" }
            private var word: String { "word" }
            @ViewBuilder func dress(_ page: some View) -> some View {
                switch way {
                case 0: page.searchable(text: $text, tokens: $tokens, prompt: resource) { Text(verbatim: "token \($0.id)") }
                case 1: page.searchable(text: $text, tokens: $tokens, isPresented: $shown, prompt: word) { Text(verbatim: "token \($0.id)") }
                case 2: page.searchable(text: $text, tokens: $tokens, suggestedTokens: $suggested, isPresented: $shown, prompt: word) { Text(verbatim: "token \($0.id)") }
                case 3: page.searchable(text: $text, tokens: $tokens, suggestedTokens: $suggested, isPresented: $shown, prompt: key) { Text(verbatim: "token \($0.id)") }
                case 4: page.searchable(text: $text, editableTokens: $tokens, prompt: word) { token in Menu("token \(token.wrappedValue.id) \(token.wrappedValue.isOut)") { Toggle("out", isOn: token.isOut) } }
                default: page.searchable(text: $text, editableTokens: $tokens, isPresented: $shown, prompt: resource) { token in Button("token \(token.wrappedValue.id) \(token.wrappedValue.isOut)") { token.isOut.wrappedValue.toggle() } }
                }
            }
            var body: some View { NavigationStack { dress(Text(verbatim: "\(tokens.map { $0.id + ($0.isOut ? "!" : "") })")) } }
        }
        for (way, prompt) in ["resource", "word", "word", "key", "word", "resource"].enumerated() {
            let screen = Screen(Self.phone) { Page(way: way) }
            #expect(field(screen).attributes["placeholder"] as? String == prompt, "\(way)")
            #expect(screen.texts.contains { $0.hasPrefix("token red") }, "\(way)")
            if way == 2 || way == 3 {
                screen.send("onTap", to: "token blue")
                #expect(screen.texts.contains(#"["red", "blue"]"#))
            }
            if way == 5 {
                screen.send("onTap", to: "token red false")
                #expect(screen.texts.contains(#"["red!"]"#) && screen.texts.contains("token red true"))
            }
        }
    }
    @Test func whatIsSelectedInTheFieldIsTheApps() {
        struct Page: View {
            @State var text = "some words"; @State var selection: TextSelection?
            var body: some View { NavigationStack { Button("all") { selection = TextSelection(range: text.startIndex..<text.endIndex) }.searchable(text: $text).searchSelection($selection) } }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "all")
        #expect(field(screen).attributes["selection"] as? [Double] == [0, 10])
    }
    @Test func theAppDecidesWhetherItSearches() {
        struct Page: View {
            @State var text = ""; @FocusState var isFocused: Bool
            var body: some View { NavigationStack { Button("go") { isFocused = true }.searchable(text: $text).searchFocused($isFocused) } }
        }
        let screen = Screen(Self.phone) { Page() }
        screen.send("onTap", to: "go")
        #expect(field(screen).attributes["focused"] as? Bool == true)
    }

    /// Whatever else a page has, it has one field, and its bar takes no room without anything in it.
    @Test func aPageHasOneFieldWhateverIsAroundIt() {
        struct Page: View {
            let place: SearchFieldPlacement, title: String, isInTabs, hasButton, scrolls: Bool
            @State var text = ""
            @State var isSearching: Bool
            var body: some View { if isInTabs { TabView { stack.tabItem { Text(verbatim: "tab") } } } else { stack } }
            var stack: some View {
                NavigationStack {
                    Group { if scrolls { List { Text(verbatim: "row") } } else { Text(verbatim: "row") } }
                        .navigationTitle(title).toolbar { if hasButton { ToolbarItem { Button("go") {} } } }.searchable(text: $text, isPresented: $isSearching, placement: place, prompt: "find")
                }
            }
        }
        for place in [SearchFieldPlacement.automatic, .toolbar, .navigationBarDrawer, .navigationBarDrawer(displayMode: .always)] {
            for title in ["", "title"] { for tabs in [false, true] { for button in [false, true] { for scrolls in [false, true] { for searches in [false, true] { for width in [390.0, 1000] {
                let screen = Screen(CGSize(width: width, height: 844)) { Page(place: place, title: title, isInTabs: tabs, hasButton: button, scrolls: scrolls, isSearching: searches) }
                screen.settle()
                let fields = screen.all.filter { $0.name == "textfield" }
                #expect(fields.count == 1, "\(place) \(title) tabs \(tabs) button \(button) scrolls \(scrolls) searches \(searches) \(width)")
                #expect(screen.all.contains { ($0.attributes["value"] as? String) == "row" })
            } } } } } }
        }
    }
    /// Where there is no letter before the caret, the key deletes the token there, whatever a tap on that does.
    @Test func theKeyThatDeletesTakesTheLastToken() {
        struct Word: Identifiable { let id: String }
        struct Page: View {
            let isEditable: Bool
            @State var text = "x"; @State var tokens = ["a", "b"].map(Word.init)
            var body: some View {
                NavigationStack {
                    let content = Text(verbatim: "tokens \(tokens.map(\.id))")
                    if isEditable { content.searchable(text: $text, editableTokens: $tokens) { token in Button("token \(token.wrappedValue.id)") {} } } else { content.searchable(text: $text, tokens: $tokens) { Text($0.id) } }
                }
            }
        }
        for isEditable in [false, true] {
            let screen = Screen(Self.phone) { Page(isEditable: isEditable) }
            func press() -> Bool { defer { screen.session.update(); screen.settle() }; return screen.session.key("Backspace", characters: "", modifiers: [], phase: .down) }
            screen.session.focus(on: field(screen).id)
            screen.session.update()
            // The letter goes first, which is the field's own doing.
            #expect(!press() && screen.texts.contains(#"tokens ["a", "b"]"#))
            screen.session.event(element: field(screen).id, name: "onChange", arguments: #"[{"text":"","selectionStart":0,"selectionEnd":0}]"#)
            screen.session.update()
            #expect(press() && screen.texts.contains(#"tokens ["a"]"#), "\(isEditable) \(screen.texts)")
            #expect(press() && screen.texts.contains("tokens []") && !press())
        }
    }
}
