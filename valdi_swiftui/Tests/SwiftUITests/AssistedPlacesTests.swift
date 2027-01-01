import Foundation
import Testing
@testable import SwiftUI

/// How who does not see the page gets from one thing to another, hears it, and moves it.
@MainActor struct AssistedPlacesTests {
    typealias Log = AssistedUseTests.Log
    private func english<V: View>(_ size: CGSize = CGSize(width: 200, height: 400), @ViewBuilder _ content: @escaping () -> V) -> Screen {
        Screen(size) { content().environment(\.locale, Locale(identifier: "en")) }
    }
    private func element(_ screen: Screen, _ name: String) -> UInt32 {
        let all = screen.all
        return (all.first { $0.attributes["accessibilityCategory"] != nil && $0.attributes["accessibilityLabel"] as? String == name } ?? all.first { $0.attributes["accessibilityLabel"] as? String == name || $0.attributes["value"] as? String == name })?.id ?? 0
    }
    private func said(_ screen: Screen, _ name: String) -> String { screen.backend.details[element(screen, name)] ?? "" }
    @discardableResult private func act(_ screen: Screen, _ name: String, _ index: Int, _ request: AccessibilityRequest = .named) -> Bool {
        defer { screen.session.update() }
        return screen.session.perform(request, on: element(screen, name), index: index)
    }

    // MARK: Rotors

    struct Mail: Identifiable { let id: Int, title: String, isUnread: Bool }
    /// Named entries are buttons; one brings the reader to its place, and first the place into sight.
    @Test func aRotorGoesToPlaces() {
        struct Inbox: View {
            let mails: [Mail], log: Log
            var body: some View {
                ScrollView { LazyVStack { ForEach(mails) { mail in Text(verbatim: mail.title).frame(height: 40) } } }.frame(height: 100)
                    .accessibilityElement(children: .contain).accessibilityLabel("inbox")
                    .accessibilityRotor("Unread") {
                        ForEach(mails) { mail in if mail.isUnread { AccessibilityRotorEntry(mail.title, id: mail.id) { log("prepare \(mail.id)") } } }
                    }
                    .accessibilityRotor(.headings, entries: mails.filter { $0.id < 2 }, entryLabel: \.title)
            }
        }
        let log = Log(), mails = (0..<40).map { Mail(id: $0, title: "mail \($0)", isUnread: $0 == 1 || $0 == 30) }
        let screen = english { Inbox(mails: mails, log: log) }
        #expect(said(screen, "inbox") == #"{"groups":[{"actions":["mail 1","mail 30"],"isRotor":true,"name":"Unread"},{"actions":["mail 0","mail 1"],"isRotor":true,"name":"Headings"}]}"#)
        #expect(!screen.texts.contains("mail 30"))
        #expect(act(screen, "inbox", 1) && log.lines == ["prepare 30"])
        screen.settle()
        #expect(screen.texts.contains("mail 30") && said(screen, "mail 30").contains(#""arrival":1"#))
        // They are counted on from one rotor to the next. That the reader has come to the one before is heard later.
        #expect(screen.session.perform(.named, on: element(screen, "inbox"), index: 3))
        screen.session.focus(on: element(screen, "mail 30"))
        screen.session.update()
        screen.settle()
        #expect(said(screen, "mail 1").contains(#""arrival":2"#) && !screen.texts.contains("mail 30") && !act(screen, "inbox", 4))
    }
    @Test func aRotorSelectsWords() {
        let text = "one two three", screen = english { Text(verbatim: text).accessibilityRotor("Words", textRanges: [text.range(of: "two")!, text.range(of: "three")!]) }
        #expect(said(screen, text) == #"{"groups":[{"actions":["two","three"],"isRotor":true,"name":"Words"}]}"#)
        act(screen, text, 0)
        #expect(said(screen, text).contains(#""arrival":1"#) && said(screen, text).contains(#""selects":[4,7]"#))
    }
    @Test func aRotorFindsNamesInANamespace() {
        struct Page: View {
            @Namespace private var space
            let isLong: Bool
            var body: some View {
                VStack {
                    Text("top").accessibilityRotor("Parts") {
                        if isLong { AccessibilityRotorEntry("long", id: 1, in: space) } else { AccessibilityRotorEntry("short", id: 2, in: space) }
                        Group { AccessibilityRotorEntry(Text("second"), id: 2, in: space) }
                    }
                    Text("a").accessibilityRotorEntry(id: 1, in: space)
                    Text("b").accessibilityRotorEntry(id: 2, in: space)
                }
            }
        }
        let screen = english { Page(isLong: true) }
        #expect(said(screen, "top").contains(#"["long","second"]"#))
        act(screen, "top", 1)
        #expect(said(screen, "b") == #"{"arrival":1}"# && said(screen, "a") == "")
    }

    // MARK: Relations

    @Test func whatBelongsTogetherIsTold() {
        struct Page: View {
            @Namespace private var space
            var body: some View {
                VStack {
                    Text("name").accessibilityLabeledPair(role: .label, id: "n", in: space)
                    Text("Ann").accessibilityLabeledPair(role: .content, id: "n", in: space)
                    ForEach(0..<3) { Text(verbatim: "part \($0)").accessibilityLinkedGroup(id: "g", in: space) }
                    Text("alone").accessibilityLinkedGroup(id: "h", in: space)
                }
            }
        }
        let screen = english { Page() }
        #expect(said(screen, "Ann") == #"{"labels":[\#(element(screen, "name"))]}"# && said(screen, "name") == "" && said(screen, "alone") == "")
        for (from, to) in [(0, 1), (1, 2), (2, 0)] { #expect(said(screen, "part \(from)") == #"{"next":{"element":\#(element(screen, "part \(to)")),"name":"Go to part \#(to)"}}"#) }
    }

    // MARK: Gestures

    /// Who has read a page goes on to the next.
    @Test func aPageThatWasReadIsTurned() {
        let log = Log()
        let screen = english { VStack {
            Text(verbatim: "page").accessibilityAddTraits(.causesPageTurn).accessibilityScrollAction { log("\($0)") }
            // There is no other page of it.
            Text(verbatim: "leaf").accessibilityAddTraits(.causesPageTurn)
        } }
        #expect(said(screen, "page") == #"{"actions":["Scroll Up","Scroll Back","Scroll Down","Scroll Forward"],"scrolls":true,"turnsPage":3}"# && !said(screen, "leaf").contains("turnsPage"))
        #expect(act(screen, "page", 3) && log.lines == ["trailing"])
    }
    @Test func zoomAndScrollAreActions() {
        let log = Log()
        let screen = english { Color.blue.frame(width: 100, height: 50).accessibilityLabel("map")
            .accessibilityZoomAction { log("\($0.direction) \($0.location) \($0.point)") }.accessibilityScrollAction { log("\($0)") } }
        #expect(said(screen, "map") == #"{"actions":["Zoom In","Zoom Out","Scroll Up","Scroll Back","Scroll Down","Scroll Forward"],"scrolls":true,"zooms":true}"#)
        #expect(act(screen, "map", 1) && act(screen, "map", 0, .zoom) && act(screen, "map", 4) && act(screen, "map", 2, .scroll) && !act(screen, "map", 9, .scroll))
        #expect(log.lines.count == 4 && log.lines[0].hasPrefix("zoomOut") && log.lines[1].hasPrefix("zoomIn") && log.lines[2...] == ["bottom", "bottom"])
        #expect(log.lines[0].contains("0.5") && log.lines[0].contains("x: 100.0, y: 200.0"))
    }
    @Test func aThingIsCarriedByName() {
        struct Board: View {
            @State var isMoved = false
            var body: some View {
                HStack {
                    Text("card").draggable("ace").accessibilityDragPoint(.leading, description: "Lift by the corner")
                    Text(verbatim: isMoved ? "taken" : "pile").frame(width: 100, height: 100).dropDestination(for: String.self) { words, place in
                        isMoved = words == ["ace"] && place == CGPoint(x: 100, y: 50)
                        return isMoved
                    }.accessibilityDropPoint(.leading, description: "Left").accessibilityDropPoint(.trailing, description: "Right")
                    Text("other").dropDestination(for: URL.self) { _, _ in true }
                }
            }
        }
        let screen = english { Board() }
        #expect(said(screen, "card") == #"{"actions":["Lift by the corner"]}"# && said(screen, "pile") == "")
        act(screen, "card", 0)
        #expect(said(screen, "card").contains(#"["Cancel Drag"]"#) && said(screen, "card").contains("Dragging") && said(screen, "pile") == #"{"actions":["Left","Right"]}"# && said(screen, "other") == "")
        // Called off, by its name or by the Escape key.
        act(screen, "card", 0)
        #expect(said(screen, "card").contains("Drag cancelled") && said(screen, "pile") == "")
        act(screen, "card", 0)
        #expect(screen.session.key("Escape", characters: "", modifiers: [], phase: .down))
        screen.session.update()
        #expect(said(screen, "pile") == "")
        act(screen, "card", 0); act(screen, "pile", 1)
        #expect(screen.texts.contains("taken") && said(screen, "card").contains("Dropped"))
    }
    @Test func fingersGoThrough() {
        let screen = english { VStack {
            Color.red.frame(width: 9, height: 9).accessibilityLabel("piano").accessibilityDirectTouch(options: .silentOnTouch)
            Color.red.frame(width: 9, height: 9).accessibilityLabel("pad").accessibilityDirectTouch(options: .requiresActivation)
            Color.red.frame(width: 9, height: 9).accessibilityLabel("none").accessibilityDirectTouch(false)
            Color.red.frame(width: 9, height: 9).accessibilityLabel("trait").accessibilityAddTraits(.allowsDirectInteraction)
        } }
        #expect(said(screen, "piano") == #"{"directTouch":"always","isHeard":true}"# && said(screen, "pad") == #"{"directTouch":"activated"}"# && said(screen, "none") == "" && said(screen, "trait") == #"{"directTouch":"always"}"#)
    }

    // MARK: What a thing is

    @Test func traitsSayWhatItIs() {
        let screen = english { VStack {
            TextField("find", text: .constant("")).accessibilityAddTraits(.isSearchField)
            Text("weather").accessibilityAddTraits(.isSummaryElement)
            Button("play") {}.accessibilityAddTraits(.startsMediaSession)
            Button("beep") {}.accessibilityAddTraits([.playsSound, .isSelected])
        } }
        #expect(said(screen, "find").contains(#""searches":true"#) && said(screen, "weather") == #"{"sumsUp":true}"# && said(screen, "play") == #"{"isHeard":true}"# && said(screen, "beep") == #"{"isHeard":true}"#)
    }
    @Test func aShapeIsThePlaceOfWhatIsRead() {
        let screen = english { Color.green.frame(width: 100, height: 60).accessibilityLabel("dot").contentShape(.accessibility, Circle()) }
        #expect(said(screen, "dot") == #"{"frame":[20,0,60,60]}"#)
        // Counted from the element that is read, wherever the shape was given.
        let padded = english { Color.green.frame(width: 100, height: 60).accessibilityLabel("dot").padding(10).contentShape(.accessibility, Rectangle()) }
        #expect(said(padded, "dot") == #"{"frame":[-10,-10,120,80]}"#)
        #expect(ContentShapeKinds.dragPreview != .contextMenuPreview && !ContentShapeKinds.interaction.contains(.accessibility))
    }
    @Test func theNameIsWhatViewsSay() {
        let screen = english { VStack {
            Button("Save") {}.accessibilityLabel { label in Text("Quickly"); label }
            Color.red.frame(width: 9, height: 9).accessibilityLabel { _ in Text("Red"); Image(systemName: "star").accessibilityLabel("starred") }
        } }
        #expect(element(screen, "Quickly, Save") != 0 && element(screen, "Red, starred") != 0 && screen.texts == ["Save"])
    }
    @Test func actionsOfACategoryAreAGroup() {
        let log = Log()
        let screen = english { Text("row").accessibilityActions(category: .edit) { Button("cut") { log("cut") }; Button("copy") { log("copy") } }
            .accessibilityActions(category: AccessibilityActionCategory("Share")) { Button("post") { log("post") } }.accessibilityAction(named: "open") { log("open") } }
        #expect(said(screen, "row") == #"{"actions":["open"],"groups":[{"actions":["cut","copy"],"isRotor":false,"name":"Edit"},{"actions":["post"],"isRotor":false,"name":"Share"}]}"#)
        for index in 0..<4 { act(screen, "row", index) }
        #expect(log.lines == ["open", "cut", "copy", "post"])
    }
    @Test func theScrollStatusIsToldAsItChanges() {
        struct Page: View { @State var number = 1; var body: some View { VStack { Button("next") { number += 1 }; Color.red.accessibilityLabel("pages").accessibilityScrollStatus("Page \(number) of 3") } } }
        let screen = english { Page() }
        #expect(said(screen, "pages") == #"{"status":{"text":"Page 1 of 3","waits":true}}"#)
        screen.send("onTap", to: "next")
        screen.session.update()
        #expect(said(screen, "pages").contains("Page 2 of 3"))
    }
    @Test func theReaderBeginsWhereTheAppSays() {
        struct Page: View {
            enum Part { case first, second }
            @AccessibilityFocusState private var part: Part?
            var body: some View { VStack { Text("a").accessibilityFocused($part, equals: .first); Text("b").accessibilityFocused($part, equals: .second) }.accessibilityDefaultFocus($part, .second).environment(\.accessibilityEnabled, true) }
        }
        let screen = english { Page() }
        for _ in 0..<3 { screen.session.update() }
        #expect(said(screen, "b") == #"{"focused":true,"tellsFocus":true}"# && said(screen, "a") == #"{"tellsFocus":true}"#)
    }

    // MARK: Speech

    @Test func partsAreReadInTheirOwnWay() {
        let code = Text(verbatim: "A1").speechSpellsOutCharacters().speechAdjustedPitch(3)
        let screen = english { VStack {
            Text("Code \(code), please.")
            Text("low").speechAdjustedPitch(-0.5)
            VStack { Text("a.b"); Text("c.d").speechAlwaysIncludesPunctuation(false) }.speechAlwaysIncludesPunctuation()
            Text("head").accessibilityHeading(.h2).accessibilityTextContentType(.narrative)
            Text(verbatim: "let a = 1").font(.body).accessibilityTextContentType(.sourceCode).accessibilityLabel("code")
        } }
        #expect(said(screen, "Code A1, please.") == #"{"speech":[{"pitch":1,"range":[5,7],"spellsOut":true}]}"# && said(screen, "low") == #"{"speech":[{"pitch":-0.5,"range":[0,3]}]}"#)
        #expect(said(screen, "a.b") == #"{"speech":[{"punctuation":true,"range":[0,3]}]}"# && said(screen, "c.d") == "")
        #expect(said(screen, "head") == #"{"contentType":"narrative","level":2}"# && said(screen, "code").contains("sourceCode"))
    }
    @Test func anAnnouncementWaitsOrNot() {
        let screen = english { VStack {
            Color.red.accessibilityLabel("a").accessibilityScrollStatus(Text("now").speechAnnouncementsQueued(false))
            Color.red.accessibilityLabel("b").accessibilityScrollStatus(Text("later").speechAnnouncementsQueued())
        } }
        #expect(said(screen, "a") == #"{"status":{"text":"now"}}"# && said(screen, "b") == #"{"status":{"text":"later","waits":true}}"#)
    }

    // MARK: What is seen

    @Test func aLongTouchShowsItLarge() {
        let log = Log()
        let screen = english(CGSize(width: 390, height: 600)) { VStack {
            Button("Files", systemImage: "folder") { log("files") }.accessibilityShowsLargeContentViewer()
            Text("small").dynamicTypeSize(.small).accessibilityShowsLargeContentViewer { Text("LARGE") }
        }.dynamicTypeSize(.accessibility2) }
        let holding = screen.all.filter { $0.attributes["onLongPress"] != nil }, count = screen.all.count
        #expect(holding.count == 2)
        func tell(_ index: Int, _ state: Int, _ x: Int = 4) {
            screen.session.event(element: holding[index].id, name: state == 0 ? "onLongPress" : "onTouch", arguments: "[{\"state\": \(state), \"x\": \(x), \"y\": 4}]")
            screen.session.update()
        }
        tell(0, 0)
        let panel = screen.backend.root!.children.last!
        #expect(panel.all.contains { $0.attributes["value"] as? String == "Files" } && panel.all.contains { $0.name == "shape" } && !panel.isRead && panel.attributes["touchEnabled"] as? Bool == false)
        #expect(abs(panel.place.midX - 195) < 1 && abs(panel.place.midY - 300) < 1 && panel.place.width >= 200)
        // Let go of on it, it is pressed; beside it, it is not.
        tell(0, 2)
        #expect(log.lines == ["files"] && screen.all.count == count)
        tell(0, 0); tell(0, 2, 2000)
        #expect(log.lines == ["files"])
        tell(1, 0)
        #expect(screen.texts.contains("LARGE"))
        tell(1, 2)
        #expect(!screen.texts.contains("LARGE"))
        #expect(!english { Button("a") {}.accessibilityShowsLargeContentViewer() }.all.contains { $0.attributes["onLongPress"] != nil })
    }
    @Test func aPictureKeepsItsColors() {
        struct Page: View { let isInverted: Bool; var body: some View { Color.red.accessibilityIgnoresInvertColors().accessibilityIgnoresInvertColors().environment(\.preferences.invertsColors, isInverted) } }
        func filters(_ isInverted: Bool) -> Int { english { Page(isInverted: isInverted) }.all.count { $0.attributes["colorMatrix"] != nil } }
        #expect(filters(true) == 1 && filters(false) == 0)
    }
    @Observable final class RotorRows { var ids = [6, 8] }
    /// Who goes somewhere else no longer waits for a place that was not there.
    @Test func aPlaceThatComesTooLateTakesNobodyThere() {
        struct Page: View {
            let model: RotorRows
            var body: some View { VStack { ForEach(model.ids, id: \.self) { Text(verbatim: "row \($0)") } }.accessibilityElement(children: .contain).accessibilityLabel("rows").accessibilityRotor("All") { AccessibilityRotorEntry("seven", id: 7) } }
        }
        for goesOn in [true, false] {
            let model = RotorRows(), screen = english { Page(model: model) }
            screen.session.focus(on: element(screen, "row 8"))
            #expect(act(screen, "rows", 0))
            screen.settle()
            if goesOn { screen.session.focus(on: element(screen, "row 6")); screen.session.update() }
            model.ids = [6, 7, 8]
            screen.session.update(); screen.settle()
            #expect(said(screen, "row 7").contains("arrival") == !goesOn)
        }
    }
}
