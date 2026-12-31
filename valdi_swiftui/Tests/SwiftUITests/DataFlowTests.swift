import Combine
import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private final class Store: ObservableObject { @Published var name = "one"; init(_ name: String = "one") { self.name = name } }
@Observable private final class Seen { var name = "seen" }

struct TitleKey: FocusedValueKey { typealias Value = String }
private struct TextKey: FocusedValueKey { typealias Value = Binding<String> }
extension FocusedValues {
    var title: String? { get { self[TitleKey.self] } set { self[TitleKey.self] = newValue } }
    fileprivate var typed: Binding<String>? { get { self[TextKey.self] } set { self[TextKey.self] = newValue } }
}

@MainActor struct DataFlowTests {
    private static func defaults(_ name: String = #function) -> UserDefaults {
        UserDefaults.standard.removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name)!
    }

    @Test func anEnvironmentObjectIsFollowedAndWritten() {
        struct Inner: View {
            @EnvironmentObject var store: Store
            var body: some View { VStack { Text(verbatim: store.name); TextField("name", text: $store.name) } }
        }
        let store = Store()
        let screen = Screen { Inner().environmentObject(Store("outer")).environmentObject(store) }
        #expect(screen.texts.contains("outer"), "The nearest one counts")
        let other = Screen { Inner().environmentObject(store) }
        store.name = "two"
        other.session.update()
        #expect(other.texts.contains("two"))
    }

    @Test func anObservableObjectOfTheEnvironmentMayBeMissing() {
        struct Inner: View {
            @Environment(Seen.self) var seen: Seen?
            var body: some View { Text(verbatim: seen?.name ?? "none") }
        }
        let seen = Seen()
        #expect(Screen { Inner() }.texts == ["none"])
        let screen = Screen { Inner().environment(seen) }
        seen.name = "new"
        screen.session.update()
        #expect(screen.texts == ["new"])
    }

    @Test func storedValuesOfEveryKindComeBack() {
        enum Size: String { case small, large }
        struct Page: View {
            @AppStorage("bool") var bool = false
            @AppStorage("url") var url = URL(string: "https://a.b")!
            @AppStorage("date") var date = Date(timeIntervalSince1970: 0)
            @AppStorage("data") var data = Data([1])
            @AppStorage("size") var size = Size.small
            @AppStorage("maybe") var maybe: Int?
            @AppStorage("maybeSize") var maybeSize: Size?
            var body: some View {
                VStack {
                    Text(verbatim: "\(bool) \(url.absoluteString) \(date.timeIntervalSince1970) \(data.count) \(size.rawValue) \(maybe ?? -1) \(maybeSize?.rawValue ?? "-")")
                    Button("set") { (bool, url, date, data, size, maybe, maybeSize) = (true, URL(string: "https://c.d")!, Date(timeIntervalSince1970: 5), Data([1, 2]), .large, 3, .small) }
                    Button("clear") { (maybe, maybeSize) = (nil, nil) }
                }
            }
        }
        let store = Self.defaults()
        let screen = Screen { Page().defaultAppStorage(store) }
        #expect(screen.texts[0] == "false https://a.b 0.0 1 small -1 -")
        screen.send("onTap", to: "set")
        #expect(screen.texts[0] == "true https://c.d 5.0 2 large 3 small")
        #expect(store.integer(forKey: "maybe") == 3 && store.string(forKey: "size") == "large")
        #expect(Screen { Page().defaultAppStorage(store) }.texts[0] == "true https://c.d 5.0 2 large 3 small")
        screen.send("onTap", to: "clear")
        #expect(store.object(forKey: "maybe") == nil && screen.texts[0].hasSuffix("large -1 -"))
    }

    @Test func aStoredValueNeedNotBeComparable() {
        struct Entry: Codable { var name: String }
        struct Entries: RawRepresentable {
            var all: [Entry]
            init(_ all: [Entry]) { self.all = all }
            init?(rawValue: String) { guard let all = try? JSONDecoder().decode([Entry].self, from: Data(rawValue.utf8)) else { return nil }; self.all = all }
            var rawValue: String { String(decoding: (try? JSONEncoder().encode(all)) ?? Data(), as: UTF8.self) }
        }
        final class Log { var evaluations = 0 }
        struct Page: View {
            let log: Log
            @AppStorage("list") var list = Entries([Entry(name: "a")])
            @State var count = 0
            var body: some View {
                log.evaluations += 1
                return VStack { Text(verbatim: "\(count) \(list.all.map(\.name).joined())"); Button("count") { count += 1 }; Button("add") { list.all.append(Entry(name: "b")) } }
            }
        }
        let store = Self.defaults(), log = Log()
        let screen = Screen { Page(log: log).defaultAppStorage(store) }
        screen.send("onTap", to: "add")
        #expect(screen.texts[0] == "0 ab" && log.evaluations == 2)
        screen.send("onTap", to: "count")
        #expect(screen.texts[0] == "1 ab" && log.evaluations == 3)
    }

    @Test func whatTheAppWritesPastItsViewsIsSeen() async throws {
        struct Page: View {
            @AppStorage("n") var n = 7
            @AppStorage("n") var same: Int?
            var body: some View { Text(verbatim: "\(n) \(same ?? -1)") }
        }
        let store = Self.defaults()
        let screen = Screen { Page().defaultAppStorage(store) }
        #expect(screen.texts == ["7 -1"])
        store.set(5, forKey: "n")
        screen.session.update()
        #expect(screen.texts == ["5 5"])
        // Another object for the same defaults, and another entry of them.
        UserDefaults(suiteName: "whatTheAppWritesPastItsViewsIsSeen()")!.set(6, forKey: "n")
        store.set(1, forKey: "other")
        screen.session.update()
        #expect(screen.texts == ["6 6"])
        store.removeObject(forKey: "n")
        screen.session.update()
        #expect(screen.texts == ["7 -1"])
        // Also when nothing else happens: then it asks for a frame itself.
        let asked = screen.backend.updatesAsked
        store.set(8, forKey: "n")
        for _ in 0..<500 where screen.backend.updatesAsked == asked { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(screen.backend.updatesAsked > asked)
        screen.session.update()
        #expect(screen.texts == ["8 8"])
        // What cannot be compared as it is does not keep the page awake.
        for value: Any in [Double.nan, [1, "a"], ["a": [2]]] {
            store.set(value, forKey: "n")
            screen.session.update()
            let asked = screen.backend.updatesAsked
            for _ in 0..<3 { screen.session.update() }
            #expect(screen.backend.updatesAsked == asked)
        }
    }

    @Test func viewsOfOneKeyShareIt() {
        struct One: View {
            let name: String
            @SceneStorage("sharedByTwo") var count = 0
            var body: some View { Button("\(name) \(count)") { count += 1 } }
        }
        SceneValues.store!.removeObject(forKey: "SceneStorage sharedByTwo")
        let screen = Screen { VStack { One(name: "a"); One(name: "b") } }
        screen.send("onTap", to: "a 0")
        #expect(screen.texts == ["a 1", "b 1"])
        #expect(Screen { One(name: "c") }.texts == ["c 1"])
    }

    #if !canImport(Darwin)
    /// Foundation writes them only when it is told to: a host does that for all that the app has.
    @Test func whatIsSetInAnyDefaultsComesIntoTheirFiles() throws {
        // Foundation puts them below the HOME of the environment, which its own home directory does not follow.
        let environment = ProcessInfo.processInfo.environment
        let home = environment["HOME"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser
        let own = environment["XDG_CONFIG_HOME"].map { URL(fileURLWithPath: $0) } ?? home.appendingPathComponent(".config")
        let names = ["one", "two"].map { "whatIsSetInAnyDefaults-\($0)-\(UUID().uuidString)" }
        defer { for name in names { UserDefaults.standard.removePersistentDomain(forName: name) } }
        for (number, name) in names.enumerated() { UserDefaults(suiteName: name)!.set([number, 2], forKey: "list") }
        UserDefaults._writeAll()
        for (number, name) in names.enumerated() {
            let kept = try PropertyListSerialization.propertyList(from: Data(contentsOf: own.appendingPathComponent("\(name).plist")), format: nil) as? [String: [Int]]
            #expect(kept == ["list": [number, 2]])
        }
    }
    #endif

    @Test func aPublisherIsHeardOnceAndWhileTheViewIsThere() {
        final class Log { var heard: [Int] = [], starts = 0 }
        struct Page: View {
            let subject: PassthroughSubject<Int, Never>, log: Log
            @State var count = 0
            @State var isShown = true
            var body: some View {
                VStack {
                    Button("hide") { isShown = false }
                    if isShown { Text(verbatim: "count \(count)").onReceive(subject) { log.heard.append($0); count += $0 } }
                }
            }
        }
        let subject = PassthroughSubject<Int, Never>(), log = Log()
        let screen = Screen { Page(subject: subject, log: log) }
        subject.send(2)
        screen.session.update()
        subject.send(3)
        screen.session.update()
        #expect(screen.texts.last == "count 5" && log.heard == [2, 3])
        screen.send("onTap", to: "hide")
        subject.send(4)
        #expect(log.heard == [2, 3])
        // One that speaks at once does so after the view was made.
        struct Now: View {
            let value = CurrentValueSubject<Int, Never>(7)
            @State var heard = 0
            var body: some View { Text(verbatim: "\(heard)").onReceive(value) { heard = $0 } }
        }
        #expect(Screen { Now() }.texts == ["7"])
    }

    /// As on Apple's systems, and on a web page.
    @Test func aQueueDeliversWhatIsPublished() async {
        let subject = PassthroughSubject<Int, Never>(), queue = DispatchQueue(label: "deliver", qos: .userInitiated)
        var kept: Set<AnyCancellable> = []
        let received: [Int] = await withCheckedContinuation { continuation in
            subject.debounce(for: .milliseconds(20), scheduler: queue).receive(on: DispatchQueue.main).delay(for: 0.01, scheduler: queue, options: .init(qos: .utility)).first().collect()
                .sink { continuation.resume(returning: $0) }.store(in: &kept)
            for number in 1...3 { subject.send(number) }
        }
        #expect(received == [3])
        typealias Time = DispatchQueue.SchedulerTimeType
        let start = Time(DispatchTime(uptimeNanoseconds: 5_000_000_000))
        #expect(start.advanced(by: .seconds(-2)).distance(to: start) == .seconds(2) && Time.Stride.seconds(0.5) == .milliseconds(500))
        #expect(Time.Stride.seconds(3).timeInterval == .seconds(3) || Time.Stride.seconds(3).timeInterval == .nanoseconds(3_000_000_000))
        #expect(start.advanced(by: Time.Stride(.never)).dispatchTime == .distantFuture)
    }
    @Test func theFocusedFieldSaysWhatItIs() {
        struct Fields: View {
            @State var a = "x"
            @State var b = "y"
            @FocusState var focus: String?
            var body: some View {
                VStack {
                    TextField("a", text: $a).focused($focus, equals: "a").focusedValue(\.title, "field a").focusedValue(\.typed, $a)
                    TextField("b", text: $b).focused($focus, equals: "b").focusedValue(\.title, "field b")
                }.focusedSceneValue(\.title, "window").defaultFocus($focus, "a")
            }
        }
        struct Bar: View {
            @FocusedValue(\.title) var title
            @FocusedBinding(\.typed) var typed
            var body: some View { VStack { Text(verbatim: "\(title ?? "none"): \(typed ?? "-")"); Button("clear") { typed = "" } } }
        }
        let screen = Screen { VStack { Bar(); Fields() } }
        // The engine says that the field that was asked to has the focus.
        let fields = screen.all.filter { $0.attributes["onEditBegin"] != nil }
        #expect(fields.count == 2 && fields.first?.attributes["focused"] as? Bool == true)
        #expect(screen.texts.contains("window: -"))
        func tell(_ index: Int, _ event: String) {
            screen.session.event(element: fields[index].id, name: event, arguments: "[{}]")
            screen.session.update()
        }
        tell(0, "onEditBegin")
        #expect(screen.texts.contains("field a: x"))
        screen.send("onTap", to: "clear")
        #expect(screen.texts.contains("field a: "))
        tell(0, "onEditEnd")
        tell(1, "onEditBegin")
        #expect(screen.texts.contains("field b: -"))
        tell(1, "onEditEnd")
        #expect(screen.texts.contains("window: -"))
    }

    /// Where there is nothing to say, what is said around it is heard.
    @Test func aFocusedValueMayBeMissing() {
        struct Page: View {
            struct Bar: View { @FocusedValue(\.title) var title; var body: some View { Text(verbatim: "bar \(title ?? "nothing")") } }
            @State var name: String?
            var body: some View { VStack { Bar(); Button("name") { name = name == nil ? "own" : nil }; VStack { Text("x").focusedSceneValue(\.title, name) }.focusedSceneValue(\.title, "around") } }
        }
        let screen = Screen(CGSize(width: 300, height: 400)) { Page() }
        #expect(screen.texts.contains("bar around"))
        screen.send("onTap", to: "name")
        #expect(screen.texts.contains("bar own"))
        screen.send("onTap", to: "name")
        #expect(screen.texts.contains("bar around"))
        var values = FocusedValues(); values.title = "a"
        #expect(values != FocusedValues())
        var others = FocusedValues(); others.title = "a"
        #expect(values == others)
    }
    @Test func focusedObjectsAreFollowed() {
        struct Bar: View {
            @FocusedObject var store: Store?
            @FocusedValue(Seen.self) var seen
            var body: some View { Text(verbatim: "\(store?.name ?? "none") \(seen?.name ?? "none")") }
        }
        struct Page: View {
            let store: Store, seen: Seen
            @State var isShown = false
            var body: some View { VStack { Bar(); Button("show") { isShown.toggle() }; if isShown { Text("x").focusedSceneObject(store).focusedSceneValue(seen) } } }
        }
        let store = Store(), seen = Seen()
        let screen = Screen { Page(store: store, seen: seen) }
        #expect(screen.texts[0] == "none none")
        screen.send("onTap", to: "show")
        #expect(screen.texts[0] == "one seen")
        (store.name, seen.name) = ("two", "new")
        screen.session.update()
        #expect(screen.texts[0] == "two new")
        screen.send("onTap", to: "show")
        #expect(screen.texts[0] == "none none")
    }

    @Test func bindingsOfOtherKinds() {
        var number = 1, maybe: Int? = 3
        let binding = Binding(get: { number }, set: { number = $0 })
        let any = Binding<AnyHashable>(binding)
        any.wrappedValue = AnyHashable(5)
        #expect(number == 5 && any.wrappedValue == AnyHashable(5))
        any.wrappedValue = AnyHashable("not a number")
        #expect(number == 5)
        let optional = Binding<Int?>(binding)
        optional.wrappedValue = 6
        #expect(number == 6)
        let some = Binding(Binding(get: { maybe }, set: { maybe = $0 }))
        some?.wrappedValue = 4
        #expect(maybe == 4)
        maybe = nil
        #expect(Binding(Binding(get: { maybe }, set: { maybe = $0 })) == nil)
    }

    // MARK: App

    final class Delegate: NSObject, UIApplicationDelegate, ObservableObject {
        @Published var log: [String] = []
        func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { log.append("launched"); return true }
        func applicationDidBecomeActive(_ application: UIApplication) { log.append("active") }
        func applicationDidEnterBackground(_ application: UIApplication) { log.append("away") }
        func applicationWillEnterForeground(_ application: UIApplication) { log.append("back") }
    }
    struct Shown: View {
        @EnvironmentObject var delegate: Delegate
        @Environment(\.scenePhase) var phase
        var body: some View { Text(verbatim: delegate.log.joined(separator: " ") + " \(phase)") }
    }
    struct Main: App {
        @UIApplicationDelegateAdaptor(Delegate.self) var delegate
        @State private var count = 0
        var body: some Scene {
            WindowGroup("main", id: "main") { VStack { Shown(); Button("count \(count)") { count += 1 }; Text(verbatim: "said \(delegate.log.count)") } }
                .onChange(of: count) { old, new in delegate.log.append("\(old)-\(new)") }
            WindowGroup(for: Int.self) { Text(verbatim: "other \($0.wrappedValue ?? 0)") }
        }
    }
    @Test func anAppHasStateAndADelegate() {
        Main.main()
        let screen = Screen { AppRoot.current!.view }
        #expect(screen.texts == ["launched active active", "count 0", "said 2"])
        screen.send("onTap", to: "count 0")
        #expect(screen.texts == ["launched active 0-1 active", "count 1", "said 3"])
        screen.session.setActive(false)
        #expect(screen.texts[0] == "launched active 0-1 away background" && UIApplication.shared.applicationState == .background)
        screen.session.setActive(true)
        #expect(screen.texts[0] == "launched active 0-1 away back active active")
        #expect(Screen { WindowGroup(for: Int.self, content: { Text(verbatim: "\($0.wrappedValue)") }, defaultValue: { 4 })._root() }.texts == ["4"])
        #expect(Screen { WindowGroup("T", for: Int.self) { Text(verbatim: "\($0.wrappedValue ?? 0)") }._root() }.texts == ["0"])
        #expect(Screen { WindowGroup("T" as String, id: "t", content: { Text(verbatim: "\($0.wrappedValue)") }, defaultValue: { 5 })._root() }.texts == ["5"])
        #expect(Screen { Limited()._root() }.texts == ["there"])
    }

    @Test func aWindowKeepsItsDefaultValue() {
        final class Count { var made = 0 }
        struct Page: View {
            let seen: Seen, count: Count
            var body: some View {
                let name = seen.name
                WindowGroup(for: Int.self, content: { $number in Button("\(number) \(name)") { number += 10 } }, defaultValue: { count.made += 1; return count.made })._root()
            }
        }
        let seen = Seen(), count = Count()
        let screen = Screen { Page(seen: seen, count: count) }
        #expect(screen.texts == ["1 seen"])
        seen.name = "again"
        screen.session.update()
        #expect(screen.texts == ["1 again"])
        screen.send("onTap", to: "1 again")
        #expect(screen.texts == ["11 again"] && count.made == 1)
    }

    @Test func whatTheUserAsksOfTheSystemReachesTheViews() {
        struct Page: View {
            @Environment(\.accessibilityReduceMotion) var isStill
            @Environment(\.colorSchemeContrast) var contrast
            @Environment(\.supportsMultipleWindows) var hasWindows
            var body: some View { Text(verbatim: "\(isStill) \(contrast) \(hasWindows)") }
        }
        let screen = Screen { Page() }
        #expect(screen.texts == ["false standard false"])
        var wishes = HostPreferences()
        (wishes.reducesMotion, wishes.increasesContrast) = (true, true)
        screen.session.setPreferences(wishes)
        screen.session.update()
        #expect(screen.texts == ["true increased false"])
    }
    @Test func theChangesOfOneEventAreTakenBackTogether() {
        final class Numbers { var all: [Int] = [] }
        struct Page: View {
            let numbers: Numbers
            @Environment(\.undoManager) var undoManager
            @State var turn = 0
            func add(_ number: Int) {
                numbers.all.append(number)
                undoManager?.registerUndo(withTarget: numbers) { _ in remove() }
                turn += 1
            }
            func remove() {
                let last = numbers.all.removeLast()
                undoManager?.registerUndo(withTarget: numbers) { _ in add(last) }
                turn += 1
            }
            var body: some View {
                VStack {
                    Text(verbatim: "\(turn > 0 ? "" : "")\(numbers.all) \(undoManager?.undoActionName ?? "")")
                    Button("two") { add(1); add(2); undoManager?.setActionName("pair") }
                    Button("undo") { undoManager?.undo() }
                    Button("redo") { undoManager?.redo() }
                }
            }
        }
        let screen = Screen { Page(numbers: Numbers()) }
        screen.send("onTap", to: "two")
        screen.send("onTap", to: "two")
        #expect(screen.texts[0] == "[1, 2, 1, 2] pair")
        screen.send("onTap", to: "undo")
        #expect(screen.texts[0] == "[1, 2] pair")
        screen.send("onTap", to: "undo")
        #expect(screen.texts[0] == "[] ")
        screen.send("onTap", to: "redo")
        screen.send("onTap", to: "redo")
        #expect(screen.texts[0] == "[1, 2, 1, 2] pair")
        let manager = UndoManager()
        manager.levelsOfUndo = 1
        let numbers = Numbers()
        for _ in 0..<2 { manager.registerUndo(withTarget: numbers) { $0.all.append(0) }; manager.endEvent() }
        #expect(manager.undoCount == 1 && !manager.canRedo)
        manager.removeAllActions(withTarget: numbers)
        #expect(!manager.canUndo)
    }
    @Test func allStepsMayBeForgottenAtAnyTime() {
        final class Target {}
        let manager = UndoManager(), target = Target()
        manager.registerUndo(withTarget: target) { _ in manager.removeAllActions() }
        manager.undo()
        #expect(!manager.canUndo && !manager.canRedo && !manager.isUndoing && manager.groupingLevel == 0)
        manager.beginUndoGrouping()
        manager.registerUndo(withTarget: target) { _ in }
        manager.removeAllActions()
        manager.endUndoGrouping()
        #expect(!manager.canUndo && manager.groupingLevel == 0)
        manager.disableUndoRegistration()
        manager.removeAllActions()
        #expect(manager.isUndoRegistrationEnabled)
    }

    // MARK: Controllers

    final class Controller: UIViewController {
        var log: [String] = []
        override func viewDidLoad() { log.append("load") }
        override func viewWillAppear(_ animated: Bool) { log.append("will") }
        override func viewDidAppear(_ animated: Bool) { log.append("did") }
        override func viewDidLayoutSubviews() { log.append("layout \(Int(view.bounds.width))") }
        override func viewDidDisappear(_ animated: Bool) { log.append("gone") }
    }
    struct Hosted: UIViewControllerRepresentable {
        let controller: Controller
        let text: String
        func makeCoordinator() -> UIHostingController<Text> { UIHostingController(rootView: Text(verbatim: text)) }
        func makeUIViewController(context: Context) -> Controller {
            controller.addChild(context.coordinator)
            controller.view.addSubview(context.coordinator.view)
            context.coordinator.view.frame = CGRect(x: 10, y: 20, width: 80, height: 40)
            return controller
        }
        func updateUIViewController(_ uiViewController: Controller, context: Context) { context.coordinator.rootView = Text(verbatim: text) }
        func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: Controller, context: Context) -> CGSize? { CGSize(width: 100, height: 100) }
        static func dismantleUIViewController(_ uiViewController: Controller, coordinator: UIHostingController<Text>) { uiViewController.log.append("dismantled") }
    }
    @Test func aControllerIsToldWhatHappensToItsView() {
        struct Page: View {
            let controller: Controller
            @State var count = 0
            var body: some View { VStack(spacing: 0) { Button("next") { count += 1 }; if count < 2 { Hosted(controller: controller, text: "ab\(count)") } } }
        }
        let controller = Controller()
        let screen = Screen(CGSize(width: 200, height: 200)) { Page(controller: controller) }
        #expect(controller.log == ["load", "will", "did", "layout 100"])
        // The text is in the middle of the hosting view, which is where the controller put it.
        let text = screen.text("ab0"), next = screen.text("next")
        #expect(text.midX == 50 + 10 + 40 && text.midY == next.maxY + 20 + 20)
        screen.send("onTap", to: "next")
        #expect(screen.texts == ["next", "ab1"])
        screen.send("onTap", to: "next")
        #expect(controller.log.suffix(2) == ["gone", "dismantled"] && screen.texts == ["next"])
    }
    @Test func viewsGiveWayWhereTheySaySo() {
        let outer = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100)), inner = UIView(frame: CGRect(x: 10, y: 10, width: 50, height: 20))
        inner.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        outer.addSubview(inner)
        outer.frame.size = CGSize(width: 150, height: 130)
        #expect(inner.frame == CGRect(x: 10, y: 40, width: 100, height: 20))
    }
}

private struct Limited: Scene {
    var body: some Scene {
        SceneBuilder.buildOptional(nil)
        if #available(iOS 26, *) { WindowGroup("T", id: "a") { Text("there") } }
    }
}
