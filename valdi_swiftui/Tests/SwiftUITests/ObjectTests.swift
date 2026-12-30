import Combine
import Foundation
import Testing
@testable import SwiftUI

private final class Model: ObservableObject {
    @Published var count = 0
    var quiet = 0
}

@MainActor struct ObjectTests {
    @Test func aViewFollowsItsObject() {
        struct Page: View {
            @ObservedObject var model: Model
            var body: some View { Text(verbatim: "\(model.count) \(model.quiet)") }
        }
        let model = Model(), screen = Screen { Page(model: model) }
        model.quiet = 5
        screen.session.update()
        #expect(screen.texts == ["0 0"])
        model.count = 1
        screen.session.update()
        #expect(screen.texts == ["1 5"])
    }
    @Test func aStateObjectIsMadeOnce() {
        final class Counted: ObservableObject {
            nonisolated(unsafe) static var made = 0
            @Published var on = false
            init() { Self.made += 1 }
        }
        struct Child: View {
            @StateObject private var object = Counted()
            var body: some View { Toggle("on", isOn: $object.on); Text(verbatim: object.on ? "yes" : "no") }
        }
        struct Page: View {
            @State var n = 0
            var body: some View { Button("n\(n)") { n += 1 }; Child() }
        }
        let screen = Screen { Page() }
        screen.send("onTap", to: "n0")
        screen.send("onTap", to: "n1")
        #expect(Counted.made == 1 && screen.texts.contains("no"))
    }
    @Test func storedValuesAreSharedAndKept() {
        let store = UserDefaults(suiteName: "tests-\(UUID().uuidString)")!
        struct Row: View {
            @AppStorage var on: Bool
            let name: String
            init(_ name: String, _ store: UserDefaults) { self.name = name; _on = AppStorage(wrappedValue: false, "on", store: store) }
            var body: some View { Button("\(name) \(on ? "yes" : "no")") { on.toggle() } }
        }
        let screen = Screen { VStack { Row("a", store); Row("b", store) } }
        screen.send("onTap", to: "a no")
        #expect(screen.texts == ["a yes", "b yes"] && store.bool(forKey: "on"))
    }
    @Test func focusGoesBothWays() {
        enum Field { case a, b }
        struct Page: View {
            @FocusState var field: Field?
            var body: some View {
                VStack {
                    TextField("a", text: .constant("")).focused($field, equals: .a)
                    TextField("b", text: .constant("")).focused($field, equals: .b)
                    Button("b!") { field = .b }
                    Text(verbatim: field.map { "\($0)" } ?? "none")
                }
            }
        }
        let screen = Screen { Page() }
        func field(_ name: String) -> RecordingBackend.Node { screen.all.first { $0.attributes["placeholder"] as? String == name }! }
        func isFocused(_ name: String) -> Bool { field(name).attributes["focused"] as? Bool == true }
        screen.send("onTap", to: "b!")
        #expect(screen.texts.contains("b") && isFocused("b") && !isFocused("a"))
        // The user goes on to the other field, and then away.
        screen.session.event(element: field("a").id, name: "onEditBegin", arguments: "[{}]")
        screen.session.event(element: field("b").id, name: "onEditEnd", arguments: "[{}]")
        screen.session.update()
        #expect(isFocused("a") && !isFocused("b"))
        screen.session.event(element: field("a").id, name: "onEditEnd", arguments: "[{}]")
        screen.session.update()
        #expect(screen.texts.contains("none"))
    }

    /// Whoever listens to a property hears its value at once, and then each new one while the property still has the old.
    @Test func aPublishedPropertyTellsOfEachValue() {
        final class Pair: ObservableObject { @Published var a = 1; @Published var b = 0 }
        let pair = Pair()
        var heard: [[Int]] = [], changes = 0
        let watches = [pair.$a.sink { heard.append([$0, pair.a]) }, pair.objectWillChange.sink { changes += 1 }]
        pair.a = 2
        #expect(heard == [[1, 1], [2, 1]] && changes == 1)
        pair.$a.map { $0 * 10 }.assign(to: &pair.$b)
        #expect(pair.b == 20 && changes == 2)
        pair.a = 3
        #expect(pair.b == 30 && pair.a == 3 && changes == 4)
        watches.forEach { $0.cancel() }
        weak var gone: Pair?
        do { let other = Pair(); other.$a.assign(to: &other.$b); gone = other }
        #expect(gone == nil)
    }
    /// One that has nothing `@Published` says by itself when it changes, to whoever asked for its publisher before.
    @Test func anObjectWithoutPublishedPropertiesTellsOfItsChanges() {
        final class Settings: ObservableObject {
            private var raw = "a"
            var name: String { get { raw } set { objectWillChange.send(); raw = newValue } }
        }
        class Base: ObservableObject { @Published var count = 0 }
        final class Derived: Base { var other = 0 }
        struct Page: View {
            @StateObject private var settings = Settings()
            @StateObject private var derived = Derived()
            var body: some View {
                VStack {
                Text(verbatim: "\(settings.name) \(derived.count) \(derived.other)")
                Picker("name", selection: $settings.name) { ForEach(["a", "b"], id: \.self) { Text(verbatim: "is \($0)") } }.pickerStyle(.segmented)
                Button("more") { derived.count += 1 }
                Button("other") { derived.objectWillChange.send(); derived.other += 1 }
                }
            }
        }
        let screen = Screen { Page() }
        screen.send("onTap", to: "is b")
        #expect(screen.texts[0] == "b 0 0")
        screen.send("onTap", to: "more")
        screen.send("onTap", to: "other")
        #expect(screen.texts[0] == "b 1 1")
        let one = Settings(), two = Derived()
        #expect(one.objectWillChange === one.objectWillChange && two.objectWillChange === two.objectWillChange && one.objectWillChange !== Settings().objectWillChange)
        // Each object has its own, also where one that is gone stood before.
        for _ in 0..<300 {
            var told = 0
            let object = Settings(), watch = object.objectWillChange.sink { told += 1 }
            object.name = "b"
            #expect(told == 1)
            watch.cancel()
        }
    }
    /// Whoever listens is let go with the object, also where nobody cancels; and may ask for the publisher of another one while it goes.
    @Test func whatListensGoesWithTheObject() {
        final class Listener: Subscriber {
            deinit { _ = Pair().objectWillChange }
            func receive(subscription: Subscription) { subscription.request(.unlimited) }
            func receive(_ input: Void) -> Subscribers.Demand { .none }
            func receive(completion: Subscribers.Completion<Never>) {}
        }
        final class Pair: ObservableObject { @Published var a = 1; @Published var b = 0 }
        weak var listener: Listener?
        var pair: Pair? = Pair()
        do {
            let one = Listener()
            listener = one
            pair?.objectWillChange.subscribe(one)
        }
        pair?.a = 2
        #expect(listener != nil)
        pair = nil
        #expect(listener == nil)
    }
    /// Another value in place of the property's wrapper does not end the object.
    @Test func aPropertyMadeAnewKeepsItsObject() {
        final class One: ObservableObject { @Published var a = 1; func renew() { _a = Published(initialValue: 5) } }
        let one = One()
        var told = 0
        let watch = one.objectWillChange.sink { told += 1 }
        one.a = 2
        one.renew()
        one.a = 6
        #expect(told == 2)
        watch.cancel()
    }
    /// Whichever thread asks first, all get the same publisher.
    @Test func threadsGetTheSamePublisher() {
        final class Settings: ObservableObject {}
        for _ in 0..<3000 {
            let object = Settings()
            nonisolated(unsafe) var found = [ObservableObjectPublisher?](repeating: nil, count: 4)
            let lock = NSLock()
            DispatchQueue.concurrentPerform(iterations: 4) { index in
                let publisher = object.objectWillChange
                lock.withLock { found[index] = publisher }
            }
            #expect(found.allSatisfy { $0 === object.objectWillChange })
        }
    }
    /// The names are those of Apple's module also where they are written with it.
    @Test func namesMayBeWrittenWithTheirModule() {
        final class Thing: Combine.ObservableObject {
            @Combine.Published var n = 0
            let will: Combine.ObservableObjectPublisher = Combine.ObservableObjectPublisher()
            var objectWillChange: Combine.ObservableObjectPublisher { will }
        }
        final class Other: Combine.ObservableObject { @Combine.Published var n = 0 }
        func changes<T: Combine.ObservableObject>(of object: T, _ change: () -> Void) -> Int {
            var told = 0
            let watch: Combine.AnyCancellable = object.objectWillChange.sink { _ in told += 1 }
            change()
            watch.cancel()
            return told
        }
        let other = Other(), thing = Thing(), published: Combine.Published<Int>.Publisher = other.$n
        var heard: [Int] = []
        let watch = published.sink { heard.append($0) }
        #expect(changes(of: other) { other.n = 1 } == 1 && changes(of: thing) { thing.will.send() } == 1 && heard == [0, 1])
        watch.cancel()
    }
}
