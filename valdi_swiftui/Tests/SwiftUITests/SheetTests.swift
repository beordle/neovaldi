import Foundation
import Testing
@testable import SwiftUI

/// What a view presents: how large, where, and how it goes away.
@MainActor struct SheetTests {
    static let phone = CGSize(width: 400, height: 800)
    private func pane(_ screen: Screen) -> RecordingBackend.Node? { screen.all.last { $0.attributes["glassMode"] != nil } }
    private func drag(_ screen: Screen, _ y: Double, _ state: Int = 2, speed: Double = 0) {
        let card = screen.all.last { $0.attributes["onDrag"] != nil }!
        screen.session.event(element: card.id, name: "onDrag", arguments: #"[{"deltaX":0,"deltaY":\#(y),"velocityY":\#(speed),"state":\#(state)}]"#)
        screen.session.update()
    }
    private func beside(_ screen: Screen) {
        let point = CGPoint(x: 3, y: 3), scrim = screen.touched(at: point).last!
        screen.session.event(element: scrim.id, name: "onTap", arguments: "[{}]")
        screen.session.update()
    }

    /// The largest begins below what the system shows at the top of the window, or a little below a window without that.
    @Test func aWholeSheetBeginsAtTheSafeArea() {
        let screen = Screen(Self.phone) { Text(verbatim: "page").sheet(isPresented: .constant(true)) { Text(verbatim: "sheet") } }
        #expect(pane(screen)!.place.minY == 10)
        screen.session.resize(Self.phone, safeArea: EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0))
        screen.session.update()
        #expect(pane(screen)!.place.minY == 50)
    }
    struct Tall: CustomPresentationDetent { static func height(in context: Context) -> CGFloat? { context.isEnabled ? context.maxDetentValue * 0.75 : nil } }
    @Test func aSheetStandsAtItsDetents() {
        struct Page: View {
            @State var detent = PresentationDetent.height(200)
            var body: some View { Text(verbatim: "page").sheet(isPresented: .constant(true)) { Button("\(detent == .medium)") { detent = .custom(Tall.self) }.presentationDetents([.height(200), .medium, .custom(Tall.self)], selection: $detent) } }
        }
        let screen = Screen(Self.phone) { Page() }
        #expect(pane(screen)!.place.minY == 600)
        // It follows a finger, and stops at the nearest.
        drag(screen, -100, 1)
        #expect(pane(screen)!.place.minY == 500)
        drag(screen, -150)
        #expect(screen.texts.contains("true") && pane(screen)!.place.minY == 396)
        screen.send("onTap", to: "true")
        #expect(pane(screen)!.place.minY == 800 - 790 * 0.75)
        drag(screen, 400)
        #expect(pane(screen)!.place.minY == 600)
    }
    @Test func aSheetIsPulledAwayUnlessItStays() {
        struct Page: View {
            @State var shows = true
            let stays: Bool
            var body: some View { Text(verbatim: "page \(shows)").sheet(isPresented: $shows) { Text(verbatim: "sheet").presentationDetents([.medium]).interactiveDismissDisabled(stays) } }
        }
        let free = Screen(Self.phone) { Page(stays: false) }, held = Screen(Self.phone) { Page(stays: true) }
        drag(free, 100, 1)
        #expect(pane(free)!.place.minY == 496)
        drag(free, 300)
        #expect(free.texts == ["page false"])
        drag(held, 100, 1)
        #expect(pane(held)!.place.minY == 416)
        drag(held, 300)
        #expect(held.texts.contains("page true"))
        // A flick is enough.
        let flicked = Screen(Self.phone) { Page(stays: false) }
        drag(flicked, 30, speed: 3000)
        #expect(flicked.texts == ["page false"])
    }
    /// What a sheet is to be like is said by what is in it, however far inside.
    @Test func aSheetHearsWhatAPageInItsStackSays() {
        func top<V: View>(@ViewBuilder _ sheet: @escaping () -> V) -> CGFloat {
            Screen(Self.phone) { Text(verbatim: "page").sheet(isPresented: .constant(true), content: sheet) }.all.first { $0.attributes["accessibilityCategory"] as? String == "dialog" }!.place.minY
        }
        #expect(top { NavigationStack { Text(verbatim: "sheet").presentationDetents([.height(200)]) } } == 600)
        #expect(top { VStack { Text(verbatim: "sheet"); Text(verbatim: "more").presentationDetents([.height(200)]) } } == 600)
        // The page that shows goes before the one under it.
        #expect(top { NavigationStack(path: .constant([1])) { Text(verbatim: "root").presentationDetents([.medium]).navigationDestination(for: Int.self) { _ in Text(verbatim: "sheet").presentationDetents([.height(200)]) } } } == 600)
        #expect(top { NavigationStack(path: .constant([1])) { Text(verbatim: "root").presentationDetents([.height(200)]).navigationDestination(for: Int.self) { _ in Text(verbatim: "sheet") } } } == 600)

        struct Page: View {
            @State var shows = true
            var body: some View { Text(verbatim: "page \(shows)").sheet(isPresented: $shows) { NavigationStack { Text(verbatim: "sheet").presentationDetents([.medium]).interactiveDismissDisabled() } } }
        }
        let held = Screen(Self.phone) { Page() }
        drag(held, 300)
        #expect(held.texts.contains("page true"))

        let dark = Screen(Self.phone) { NavigationStack { Text(verbatim: "page").preferredColorScheme(.dark) } }
        #expect(dark.all[0].attributes["background"] as? String == Color.black.resolved(in: EnvironmentValues()).css)
    }
    @Observable final class Wish { var wants = true }
    @Test func theSchemeThatAPageWantsIsOfTheWholeWindow() {
        struct Name: View { let name: String; @Environment(\.colorScheme) var scheme; var body: some View { Text(verbatim: "\(name) \(scheme == .dark ? "dark" : "light")") } }
        struct Page: View {
            let model: Wish
            var body: some View {
                NavigationStack {
                    Text(verbatim: "page").sheet(isPresented: .constant(true)) { Name(name: "sheet") }
                        .preferredColorScheme(model.wants ? .dark : nil).toolbar { ToolbarItem { Name(name: "bar") } }
                }
            }
        }
        let model = Wish(), screen = Screen(Self.phone) { Page(model: model) }
        #expect(screen.texts.contains("bar dark") && screen.texts.contains("sheet dark"))
        #expect(UITraitCollection.current.userInterfaceStyle == .dark)
        model.wants = false
        screen.session.update()
        #expect(screen.texts.contains("bar light") && screen.texts.contains("sheet light"))
        #expect(screen.all[0].attributes["background"] as? String == Color.white.resolved(in: EnvironmentValues()).css)
    }
    @Test func aSheetOfAToolbarButtonIsNoPartOfTheBar() {
        struct Inside: View { @Environment(\.colorScheme) var scheme; var body: some View { VStack { Label("Name", systemImage: "tag"); Text(verbatim: "dark \(scheme == .dark)") } } }
        let screen = Screen(Self.phone) {
            NavigationStack { Color.red.toolbar { ToolbarItem { Button("add") {}.sheet(isPresented: .constant(true)) { Inside() } } }.toolbarColorScheme(.dark, for: .navigationBar) }
        }
        #expect(screen.texts.contains("Name") && screen.texts.contains("dark false"))
    }
    @Test func whatIsBehindASheetMayStayInReach() {
        struct Page: View {
            @State var count = 0
            let interaction: PresentationBackgroundInteraction
            var body: some View { VStack { Button("count \(count)") { count += 1 }; Spacer() }.sheet(isPresented: .constant(true)) { Text(verbatim: "sheet").presentationDetents([.medium, .large]).presentationBackgroundInteraction(interaction) } }
        }
        let open = Screen(Self.phone) { Page(interaction: .enabled(upThrough: .medium)) }
        open.send("onTap", to: "count 0")
        #expect(open.texts.contains("count 1"))
        drag(open, -300)
        let text = open.text("count 1")
        #expect(!open.touched(at: CGPoint(x: text.midX, y: text.midY)).contains { $0.attributes["accessibilityLabel"] as? String == "count 1" })
    }
    @Test func aSheetGrowsBeforeWhatIsInItScrolls() {
        func scrolls(_ interaction: PresentationContentInteraction) -> Bool? {
            Screen(Self.phone) { Text(verbatim: "page").sheet(isPresented: .constant(true)) { ScrollView { Text(verbatim: "a") }.presentationDetents([.medium, .large]).presentationContentInteraction(interaction) } }
                .all.first { $0.name == "scroll" }!.attributes["scrollEnabled"] as? Bool
        }
        #expect(scrolls(.automatic) == false && scrolls(.scrolls) == nil)
    }
    @Test func aSheetHasTheGroundAndTheCornersThatItWants() {
        let screen = Screen(Self.phone) { Text(verbatim: "page").sheet(isPresented: .constant(true)) { Text(verbatim: "sheet").presentationDetents([.medium]).presentationBackground(Color.red).presentationCornerRadius(12) } }
        #expect(pane(screen) == nil && screen.boxes(.red)[0].size == CGSize(width: 384, height: 396))
        #expect((screen.all.first { $0.attributes["accessibilityCategory"] as? String == "dialog" }!.attributes["borderRadius"] as! String).hasPrefix("12"))
    }
    @Test func aWideWindowHasSheetsInItsMiddle() {
        func frame(_ sizing: some PresentationSizing) -> CGRect {
            let screen = Screen(CGSize(width: 1000, height: 1200)) { Text(verbatim: "page").sheet(isPresented: .constant(true)) { Color.red.frame(width: 300, height: 200).presentationSizing(sizing) } }
            return pane(screen)!.place
        }
        #expect(frame(.form) == CGRect(x: 210, y: 280, width: 580, height: 640))
        #expect(frame(.fitted) == CGRect(x: 350, y: 500, width: 300, height: 200))
        #expect(frame(.page.fitted(horizontal: false, vertical: true)).size == CGSize(width: 800, height: 200))
    }
    @Test func anItemIsASheet() {
        struct Item: Identifiable { let id: Int }
        struct Page: View { @State var item: Item? = Item(id: 1); let isCover: Bool
            var body: some View { let next = Button("next \(item?.id ?? 0)") { item = item!.id < 2 ? Item(id: 2) : nil }
                if isCover { Text(verbatim: "page").fullScreenCover(item: $item) { _ in next } } else { Text(verbatim: "page").sheet(item: $item) { _ in next } } } }
        for isCover in [true, false] {
            let screen = Screen(Self.phone) { Page(isCover: isCover) }
            screen.send("onTap", to: "next 1")
            screen.send("onTap", to: "next 2")
            #expect(screen.texts == ["page"])
        }
    }

    // MARK: Popovers and dialogs

    @Test func aPopoverIsAPaneOnlyWhereThereIsRoom() {
        func screen(_ size: CGSize, _ adaptation: PresentationAdaptation = .automatic) -> Screen {
            Screen(size) { Color.blue.frame(width: 40, height: 40).popover(isPresented: .constant(true)) { Color.red.frame(width: 120, height: 80).presentationCompactAdaptation(adaptation) } }
        }
        let wide = screen(CGSize(width: 1000, height: 800))
        #expect(pane(wide)!.place == CGRect(x: 440, y: 428, width: 120, height: 80))
        #expect(pane(screen(Self.phone))!.place.width == 400)
        #expect(pane(screen(Self.phone, .popover))!.place == CGRect(x: 140, y: 428, width: 120, height: 80))
        #expect(pane(screen(Self.phone, .fullScreenCover)) == nil)
    }
    @Test func aPopoverStandsWhereItsEdgeSays() {
        func place(_ edge: Edge, _ anchor: PopoverAttachmentAnchor = .rect(.bounds)) -> CGRect {
            pane(Screen(CGSize(width: 1000, height: 800)) { Color.blue.frame(width: 40, height: 40).popover(isPresented: .constant(true), attachmentAnchor: anchor, arrowEdge: edge) { Color.red.frame(width: 120, height: 80) } })!.place
        }
        #expect(place(.top).maxY == 372 && place(.leading).maxX == 472 && place(.trailing).minX == 528)
        #expect(place(.trailing, .point(.leading)).minX == 488)
    }
    struct Asking: View {
        @State var asks = false; @State var said = "none"
        var visibility = Visibility.automatic
        var body: some View {
            VStack { Button("ask \(said)") { asks = true }
                .confirmationDialog("Sure?", isPresented: $asks, titleVisibility: visibility) { Button("Yes") { said = "yes" }; Button("Remove", role: .destructive) { said = "removed" }; Button("No", role: .cancel) { said = "no" } } message: { Text(verbatim: "message") }
                Spacer() }
        }
    }
    @Test func aDialogComesOutOfItsView() {
        let screen = Screen(Self.phone) { Asking() }
        screen.send("onTap", to: "ask none")
        let button = screen.text("ask none"), pane = pane(screen)!.place
        #expect(pane.width == 270 && pane.minY > button.maxY && pane.minY < button.maxY + 30 && abs(pane.midX - button.midX) < 1)
        // A touch beside it cancels, so no button has to say so.
        #expect(screen.texts == ["ask none", "message", "Yes", "Remove"])
        beside(screen)
        #expect(screen.texts == ["ask no"])
        screen.send("onTap", to: "ask no")
        screen.send("onTap", to: "Remove")
        #expect(screen.texts == ["ask removed"])
        let titled = Screen(Self.phone) { Asking(asks: true, visibility: .visible) }
        #expect(titled.texts.contains("Sure?"))
    }
    @Test func aDialogInAScrollViewComesOutOfWhereItWasTouched() {
        struct Page: View { @State var asks = false
            var body: some View { ScrollView { Color.red.frame(height: 1000); Button("ask") { asks = true }.confirmationDialog("Sure?", isPresented: $asks) { Button("Yes") {} }; Color.red.frame(height: 1000) } } }
        let screen = Screen(Self.phone) { Page() }
        let text = screen.all.first { $0.attributes["value"] as? String == "ask" }!
        var node = text
        while node.attributes["onTap"] == nil { node = node.parent! }
        // It has been scrolled up by 900.
        let y = node.place.minY - 900
        screen.session.event(element: node.id, name: "onTap", arguments: #"[{"x":5,"y":5,"absoluteX":\#(node.place.minX + 5),"absoluteY":\#(y + 5)}]"#)
        screen.session.update()
        #expect(abs(pane(screen)!.place.minY - (y + node.place.height + 8)) < 8)
    }
    @Test func olderDialogsAreValues() {
        struct Page: View { @State var shows = true; @State var said = "none"
            var body: some View { Text(verbatim: said).actionSheet(isPresented: $shows) { ActionSheet(title: Text(verbatim: "title"), message: Text(verbatim: "message"), buttons: [.default(Text(verbatim: "one")) { said = "one" }, .cancel()]) } } }
        let screen = Screen(Self.phone) { Page() }
        #expect(screen.texts == ["none", "title", "message", "one"])
        screen.send("onTap", to: "one")
        #expect(screen.texts == ["one"])
    }
    @Test func alertsOfValuesAndErrors() {
        struct Broken: LocalizedError { var errorDescription: String? { "broken" }; var recoverySuggestion: String? { "again" } }
        struct Page: View { @State var number: Int? = 3; @State var error: Broken?
            var body: some View { Text(verbatim: "page").alert("number", item: $number) { value in Button("use \(value)") { error = Broken() } } message: { Text(verbatim: "is \($0)") }.background { Color.clear.alert(error: $error) { Button("fine") {} } } } }
        let screen = Screen(Self.phone) { Page() }
        #expect(screen.texts == ["page", "number", "is 3", "use 3"])
        screen.send("onTap", to: "use 3")
        #expect(screen.texts == ["page", "broken", "again", "fine"])
        screen.send("onTap", to: "fine")
        #expect(screen.texts == ["page"])
    }
    @Test func aFieldInAnAlertIsTypedIn() {
        struct Page: View { @State var name = ""; @State var asks = true
            var body: some View { Text(verbatim: "name \(name)").alert("Name", isPresented: $asks) { TextField("name", text: $name); Button("OK") {}; Button("Cancel", role: .cancel) {} } } }
        let screen = Screen(Self.phone) { Page() }
        let field = screen.all.first { $0.name == "textfield" }!
        screen.session.event(element: field.id, name: "onChange", arguments: #"[{"text":"ab"}]"#)
        screen.session.update()
        #expect(screen.texts.contains("name ab"))
        screen.send("onTap", to: "OK")
        #expect(screen.texts == ["name ab"])
    }
    @Test func aSheetWithChangesAsksBeforeItGoes() {
        struct Page: View { @State var shows = true; @State var said = "none"
            var body: some View { Text(verbatim: said).sheet(isPresented: $shows) { Text(verbatim: "sheet").presentationDetents([.medium]).dismissalConfirmationDialog("Save?", shouldPresent: true) { Button("Save") { said = "saved" } } } } }
        let screen = Screen(Self.phone) { Page() }
        drag(screen, 400)
        #expect(screen.texts == ["none", "sheet", "Save?", "Save", "关闭"])
        beside(screen)
        #expect(screen.texts == ["none", "sheet"])
        drag(screen, 400)
        screen.send("onTap", to: "Save")
        #expect(screen.texts == ["saved"])
    }
    @Test func anInspectorIsAColumnOrASheet() {
        func screen(_ size: CGSize) -> Screen { Screen(size) { Color.blue.inspector(isPresented: .constant(true)) { Color.red.inspectorColumnWidth(300) } } }
        #expect(screen(CGSize(width: 1000, height: 800)).boxes(.red) == [CGRect(x: 700, y: 0, width: 300, height: 800)])
        #expect(pane(screen(Self.phone))!.place.width == 400)
    }
    @Test func aPreviewStandsOverItsMenu() {
        let screen = Screen(Self.phone) { Text(verbatim: "text").contextMenu { Button("copy") {} } preview: { Color.red.frame(width: 200, height: 100) } }
        screen.send("onLongPress", to: "text", #"{"state":0,"absoluteX":200,"absoluteY":400,"x":10,"y":10}"#)
        let preview = screen.boxes(.red)[0]
        #expect(preview.size == CGSize(width: 200, height: 100) && pane(screen)!.place.minY >= preview.maxY)
        #expect(!Screen { Text(verbatim: "text").contextMenu(nil as ContextMenu<Text>?) }.all.contains { $0.attributes["onLongPress"] != nil })
    }
}
