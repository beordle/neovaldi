import Foundation
@testable import SwiftUI
import Testing
@testable import UIKit

/// What apps ask UIKit for beside their views.
@MainActor @Suite(.serialized) struct SystemTests {
    @Test func theWindowIsAsLargeAsTheScreenAndKnowsItsEdges() {
        let screen = Screen { Text(verbatim: "a") }
        screen.session.resize(CGSize(width: 390, height: 844), safeArea: EdgeInsets(top: 59, leading: 1, bottom: 34, trailing: 2), displayScale: 3)
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }
        #expect(window?.safeAreaInsets == UIEdgeInsets(top: 59, left: 1, bottom: 34, right: 2))
        #expect(window?.bounds.size == CGSize(width: 390, height: 844) && window?.windowScene?.keyWindow === window)
        #expect(UIScreen.main.bounds == CGRect(x: 0, y: 0, width: 390, height: 844) && UIScreen.main.scale == 3 && UIScreen.main.nativeBounds.width == 1170)
        #expect(UITraitCollection.current.userInterfaceIdiom == .phone && UITraitCollection.current.displayScale == 3)
        screen.session.setColorScheme(.dark)
        #expect(UITraitCollection.current.userInterfaceStyle == .dark)
        screen.session.setColorScheme(.light)
        screen.session.resize(CGSize(width: 1024, height: 768))
        #expect(UIScreen.main.traitCollection.userInterfaceIdiom == .pad && window?.frame.width == 1024)
    }

    @MainActor private enum Start {
        static var seen: [String] = []
        static func look() {
            let screen = UIScreen.main, traits = UITraitCollection.current
            seen.append("\(Int(screen.bounds.width))x\(Int(screen.bounds.height))@\(Int(screen.scale)) \(traits.userInterfaceStyle) \(traits.accessibilityContrast) \(traits.userInterfaceIdiom) \(Int(UIApplication.shared.windows[0].safeAreaInsets.top))")
        }
    }
    final class StartDelegate: NSObject, UIApplicationDelegate {
        func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { Start.look(); return true }
    }
    struct StartedApp: App {
        @UIApplicationDelegateAdaptor(StartDelegate.self) var delegate
        let width = UIScreen.main.bounds.width
        init() { Start.look() }
        var body: some Scene { WindowGroup { Text(verbatim: "\(Int(width))") } }
    }
    @Test func anAppThatStartsKnowsWhatIsAroundIt() {
        StartedApp.main()
        #expect(Start.seen.isEmpty)
        let backend = RecordingBackend(), root = AppRoot.current!
        let session = HostingSession(size: CGSize(width: 820, height: 1180), safeArea: EdgeInsets(top: 24, leading: 0, bottom: 0, trailing: 0), displayScale: 2, colorScheme: .dark,
                                     preferences: { var wishes = HostPreferences(); wishes.increasesContrast = true; return wishes }(), backend: backend) { root.view }
        session.update()
        #expect(Start.seen == ["820x1180@2 dark high pad 24", "820x1180@2 dark high pad 24"])
        #expect(backend.root!.all.contains { $0.attributes["value"] as? String == "820" })
        // It is one app, however often it is shown anew.
        session.setColorScheme(.light)
        session.update()
        #expect(Start.seen.count == 2)
    }

    @Test func aWindowEndsTheTyping() {
        var times = 0
        UIWindow._endEditing = { times += 1 }
        defer { UIWindow._endEditing = {} }
        #expect(UIApplication.shared.windows.first!.endEditing(true) && times == 1)
        #expect(!UIView().endEditing(true) && times == 1)
    }

    @Test func whatHappensIsFelt() {
        var felt: [[Int]] = []
        UIFeedbackGenerator._vibrate = { felt.append($0) }
        defer { UIFeedbackGenerator._vibrate = { _ in } }
        func one(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: CGFloat = 1) -> Int {
            felt = []
            UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
            return felt.first?.first ?? 0
        }
        #expect(one(.light) < one(.medium) && one(.medium) < one(.heavy) && one(.heavy, 0.5) < one(.heavy) && one(.heavy, 0) == 0)
        felt = []
        UISelectionFeedbackGenerator().selectionChanged()
        for type in [UINotificationFeedbackGenerator.FeedbackType.success, .warning, .error] { UINotificationFeedbackGenerator().notificationOccurred(type) }
        #expect(felt.count == 4 && Set(felt).count == 4)
        // It begins and ends with something that is felt.
        #expect(felt.allSatisfy { $0.count % 2 == 1 })
    }

    @Test func aCopiedTextIsThereUntilTheUserLeaves() {
        var copied: [String] = []
        UIPasteboard._copy = { copied.append($0) }
        defer { UIPasteboard._copy = { _ in } }
        UIPasteboard.general.string = "word"
        #expect(copied == ["word"] && UIPasteboard.general.string == "word")
        UIPasteboard.general._wasLeft()
        #expect(UIPasteboard.general.string == nil)
    }

    @Test func colorsFollowTheTraits() {
        let made = UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
        func white(_ color: UIColor, _ style: UIUserInterfaceStyle) -> CGFloat {
            var white: CGFloat = -1, alpha: CGFloat = 0
            color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&white, green: nil, blue: nil, alpha: &alpha)
            return white
        }
        #expect(white(made, .dark) == 1 && white(made, .light) == 0)
        var hue: CGFloat = 0, brightness: CGFloat = 0
        UIColor(hue: 0.7, saturation: 0.5, brightness: 0.8, alpha: 1).getHue(&hue, saturation: nil, brightness: &brightness, alpha: nil)
        #expect(abs(hue - 0.7) < 1e-9 && abs(brightness - 0.8) < 1e-9)
        #expect(white(.label, .dark) > 0.9 && white(.label, .light) < 0.1)
        // SwiftUI asks again where the color is shown.
        func paint(_ scheme: ColorScheme) -> String? { Screen { Color(uiColor: made).environment(\.colorScheme, scheme) }.all.compactMap { $0.attributes["background"] as? String }.last }
        #expect(paint(.dark) != nil && paint(.dark) != paint(.light))
    }

    @Test func aColorIsMadeForTheDeviceThatThereIs() {
        let screen = Screen { Text(verbatim: "a") }
        screen.session.resize(CGSize(width: 1024, height: 768), displayScale: 2)
        final class Seen: @unchecked Sendable { var traits: [UITraitCollection] = [] }
        let seen = Seen()
        _ = Color(uiColor: UIColor { seen.traits.append($0); return .red })
        #expect(!seen.traits.isEmpty && seen.traits.allSatisfy { $0.userInterfaceIdiom == .pad && $0.displayScale == 2 })
        #expect(Set(seen.traits.map(\.userInterfaceStyle)) == [.light, .dark] && Set(seen.traits.map(\.accessibilityContrast)) == [.normal, .high])
    }

    @Test func onlyTheFontsOfTheSystemHaveNames() {
        #expect(UIFont(name: "No Such Font", size: 12) == nil)
        #expect(UIFont.systemFont(ofSize: 12, weight: .bold).pointSize == 12)
        #expect(UIFont.preferredFont(forTextStyle: .largeTitle).pointSize > UIFont.preferredFont(forTextStyle: .body).pointSize)
    }

    @Test func aFieldSaysWhatItIsFor() {
        let screen = Screen { VStack { TextField("name", text: .constant("")).textContentType(.name); TextField("other", text: .constant("")) } }
        let fields = screen.all.filter { $0.attributes["onEditBegin"] != nil }
        for field in fields { screen.session.event(element: field.id, name: "onEditBegin", arguments: "[{}]"); screen.session.update() }
        // The page forgets it with the next field.
        #expect(fields.count == 2 && screen.backend.describedFields == ["name"])
    }

    @Test func placesAreMadeAsInC() {
        #expect(CGPointMake(1, 2) == CGPoint(x: 1, y: 2) && CGSizeMake(3, 4) == CGSize(width: 3, height: 4) && CGRectMake(1, 2, 3, 4) == CGRect(x: 1, y: 2, width: 3, height: 4))
        #expect(CGRect(x: 0, y: 0, width: 10, height: 10).inset(by: UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)) == CGRect(x: 2, y: 1, width: 4, height: 6))
    }

    @Test func controlsTakePicturesOfTheApp() {
        let none = ImageResource(name: "none", bundle: .main)
        let screen = Screen(CGSize(width: 390, height: 844)) {
            TabView {
                Tab("first", image: none) {
                    VStack {
                        Button("go", image: none) {}
                        Toggle("on", image: none, isOn: .constant(true))
                        ContentUnavailableView("nothing", image: "none")
                    }
                }
            }
        }
        // The title alone is read.
        for title in ["first", "go", "on", "nothing"] { #expect(screen.all.contains { $0.attributes.values.contains { ($0 as? String) == title } }, "\(title)") }
    }
}
