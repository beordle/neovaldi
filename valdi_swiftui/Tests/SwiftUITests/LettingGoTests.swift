import Combine
import Testing
@testable import SwiftUI

/// What is gone from the page is let go of: a view's own object ends with the view, whatever had shown it. An app stops its timers,
/// its camera and its music by that.
@MainActor struct LettingGoTests {
    final class Alive { var count = 0 }
    final class Held: ObservableObject {
        @Published var number = 0
        let alive: Alive
        init(_ alive: Alive) { self.alive = alive; alive.count += 1 }
        deinit { let alive = alive; MainActor.assumeIsolated { alive.count -= 1 } }
    }
    /// A page with everything that a view may hold its object by.
    struct Owner: View {
        @StateObject var held: Held
        @State var other: Held
        @State private var frame = CGRect.zero
        @FocusState private var isFocused: Bool
        @Namespace private var space
        init(_ alive: Alive) { _held = StateObject(wrappedValue: Held(alive)); _other = State(initialValue: Held(alive)) }
        var body: some View {
            VStack {
                Text("owner \(held.number) \(other.number)")
                Button("more") { held.number += 1; other.number += 1 }
                TextField("name", text: Binding(get: { "\(held.number)" }, set: { _ in other.number += 1 })).focused($isFocused)
                Text("card").draggable("card").accessibilityLabel { _ in Text("card \(held.number)") }.accessibilityShowsLargeContentViewer().accessibilityZoomAction { _ in held.number += 1 }
                    .accessibilityRotor("rotor") { AccessibilityRotorEntry("entry", id: 1, in: space) { held.number += 1 } }.dynamicTypeSize(.accessibility1)
                Text("pile").dropDestination(for: String.self) { _, _ in held.number += 1; return true }.accessibilityLinkedGroup(id: 1, in: space)
                Toggle("on", isOn: Binding(get: { held.number > 0 }, set: { held.number = $0 ? 1 : 0 }))
                Color.blue.frame(width: 20, height: 20).matchedGeometryEffect(id: "blue", in: space)
                    .gesture(DragGesture().onChanged { _ in held.number += 1 }.simultaneously(with: TapGesture().onEnded { other.number += 1 }))
                    .contextMenu { Button("again") { held.number += 1 } }
                GeometryReader { proxy in Color.clear.onAppear { frame = proxy.frame(in: .global) } }.frame(height: 5)
                ScrollView { LazyVStack { ForEach(0..<4, id: \.self) { Text("line \($0 + held.number)") } } }.frame(height: 40).refreshable { held.number += 1 }
            }
            .onChange(of: held.number) { other.number += 1 }
            .onReceive(held.$number) { _ in }
            .onDisappear { held.number += 1 }
            .task { _ = held.number; await Task.yield(); other.number += 1 }
            .toolbar { Button("bar") { held.number += 1 } }
            .environmentObject(held)
            .animation(.default, value: held.number)
        }
    }
    @Observable final class Shown { var isShown = false }
    enum Way: CaseIterable { case condition, transition, sheet, cover, popover, push, value, row, lazyRow, tab, overlay, background, menu, inspector, identity, reader, any }

    struct Page: View {
        let way: Way, shown: Shown, alive: Alive
        @ViewBuilder var owner: some View { if shown.isShown { Owner(alive) } }
        var isShown: Binding<Bool> { Binding(get: { shown.isShown }, set: { shown.isShown = $0 }) }
        var body: some View {
            switch way {
            case .condition: VStack { owner }
            case .transition: VStack { if shown.isShown { Owner(alive).transition(.move(edge: .bottom).combined(with: .opacity)) } }
            case .sheet: Text("page").sheet(isPresented: isShown) { NavigationStack { Owner(alive) } }
            case .cover: Text("page").fullScreenCover(isPresented: isShown) { Owner(alive) }
            case .popover: Text("page").popover(isPresented: isShown) { Owner(alive) }
            case .push: NavigationStack { Text("page").navigationDestination(isPresented: isShown) { Owner(alive) } }
            case .value:
                NavigationStack(path: Binding(get: { shown.isShown ? [1] : [] }, set: { shown.isShown = !$0.isEmpty })) {
                    Text("page").navigationDestination(for: Int.self) { _ in Owner(alive) }
                }
            case .row: List { Text("first"); owner; Text("last") }
            case .lazyRow: ScrollView { LazyVStack { ForEach(shown.isShown ? [1, 2] : [2], id: \.self) { if $0 == 1 { Owner(alive) } else { Text("last") } } } }
            case .tab: TabView { ForEach(shown.isShown ? [1, 2] : [2], id: \.self) { number in Group { if number == 1 { Owner(alive) } else { Text("last") } }.tabItem { Text("\(number)") } } }
            case .overlay: Text("page").overlay { owner }
            case .background: Text("page").background { owner }
            case .menu: Menu("menu") { owner }
            case .inspector: Text("page").inspector(isPresented: isShown) { Owner(alive) }
            case .identity: VStack { owner }.id(shown.isShown)
            case .reader: GeometryReader { _ in owner }
            case .any: VStack { shown.isShown ? AnyView(Owner(alive)) : AnyView(Text("none")) }
            }
        }
    }

    @Test(arguments: Way.allCases, [false, true]) func anObjectEndsWithItsView(_ way: Way, isAnimated: Bool) async {
        let shown = Shown(), alive = Alive()
        let screen = Screen(CGSize(width: 390, height: 844)) { Page(way: way, shown: shown, alive: alive) }
        // The view of an inspector is made with the page, and the first value of its state with it.
        let atFirst = alive.count
        for round in 1...3 {
            withAnimation(isAnimated ? .default : nil) { shown.isShown = true }
            screen.session.update(); screen.settle()
            if screen.texts.contains("more") { screen.send("onTap", to: "more") }
            for _ in 0..<5 { await Task.yield() }
            screen.session.update(); screen.settle()
            if way != .menu { #expect(alive.count > atFirst, "\(way) is not shown") }
            withAnimation(isAnimated ? .default : nil) { shown.isShown = false }
            screen.session.update(); screen.settle()
            for _ in 0..<5 { await Task.yield() }
            screen.session.update(); screen.settle()
            #expect(alive.count == atFirst, "\(way), round \(round)")
        }
    }
    /// A window that is closed takes everything with it.
    @Test(arguments: Way.allCases) func aSessionEnds(_ way: Way) async {
        let alive = Alive()
        weak var session: HostingSession?
        do {
            let shown = Shown()
            let screen = Screen(CGSize(width: 390, height: 844)) { Page(way: way, shown: shown, alive: alive) }
            shown.isShown = true
            screen.session.update(); screen.settle()
            // While something is shown large, and something is carried without a finger.
            if let card = screen.all.first(where: { $0.details?.contains("rotor") == true }) {
                _ = screen.session.perform(.named, on: card.id, index: 2)
                screen.all.filter { $0.attributes["onLongPress"] != nil }.forEach { screen.session.event(element: $0.id, name: "onLongPress", arguments: "[{\"state\": 0, \"x\": 4, \"y\": 4}]") }
                screen.session.update()
            }
            session = screen.session
        }
        for _ in 0..<5 { await Task.yield() }
        #expect(session == nil)
        #expect(alive.count == 0)
    }
    /// It is closed while what was on it is on its way out or in: nothing will ever end that way.
    @Test(arguments: Way.allCases, [0.0, 0.05]) func aSessionEndsInTheMiddleOfAnAnimation(_ way: Way, after: Double) async {
        for leaves in [true, false] {
            let alive = Alive()
            weak var session: HostingSession?
            do {
                let shown = Shown()
                let screen = Screen(CGSize(width: 390, height: 844)) { Page(way: way, shown: shown, alive: alive) }
                if leaves {
                    shown.isShown = true
                    screen.session.update(); screen.settle()
                }
                withAnimation(.linear(duration: 1)) { shown.isShown = !leaves }
                screen.session.update()
                if after > 0 { screen.pass(after) }
                session = screen.session
            }
            for _ in 0..<5 { await Task.yield() }
            #expect(session == nil && alive.count == 0, "\(way), leaves \(leaves)")
        }
    }
}
