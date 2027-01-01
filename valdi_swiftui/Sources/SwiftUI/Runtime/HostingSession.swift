import Foundation

/// A root view on an engine. The engine's host asks for `update()` before each frame that was asked for, and
/// hands in what happens to the elements.
@MainActor public final class HostingSession {
    private let backend: any ElementBackend
    private let graph: ViewGraph
    private(set) var root: _ViewNode!
    private var item: OverlapItem!
    private let tree = ElementTree()
    private let rootElement: UInt32
    private var size: CGSize
    /// How fast the fingers go that drag something, by the element.
    private var drags: [UInt32: Speed] = [:]
    private var safeArea: EdgeInsets
    private var displayScale: CGFloat
    private var colorScheme: ColorScheme
    private var scenePhase = ScenePhase.active
    private var preferences: HostPreferences
    private let openedURLs = OpenedURLs()
    private let undoManager = UndoManager()
    private let makeRoot: () -> any View

    /// `now` counts seconds that only go forward; the views move by it. `root` is first asked for when `UIScreen` knows what is around it.
    /// For `coveredBottom` see `resize`.
    public init<V: View>(size: CGSize, safeArea: EdgeInsets = EdgeInsets(), coveredBottom: CGFloat = 0, displayScale: CGFloat = 1, colorScheme: ColorScheme = .light, preferences: HostPreferences = HostPreferences(),
                         backend: any ElementBackend, now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }, @ViewBuilder root: @escaping () -> V) {
        self.backend = backend
        (self.size, self.safeArea, self.displayScale, self.colorScheme, self.preferences) = (size, safeArea, displayScale, colorScheme, preferences)
        graph = ViewGraph(backend: backend, now: now)
        graph.coveredBottom = coveredBottom
        rootElement = graph.makeElementID()
        makeRoot = { root().modifier(PresentedControllers(presenter: UIApplication.shared.keyWindow!.rootViewController!)).modifier(PageScope()) }
        (shownSizeClass, shownVerticalClass, wasTall) = (sizeClass, verticalSizeClass, isTall)
        tellScreen()
        UIDisplay._width = { [weak backend] text, font in backend?.measureText(text, font: Font(font).attribute, maxWidth: nil, maxLines: 1, letterSpacing: 0).size.width }
        UIApplication.shared._open = { [weak backend] in backend?.openURL($0) }
        self.root = makeNode(makeRoot(), _NodeContext(graph: graph, parent: nil, environment: environment))
        item = OverlapItem(graph) { [unowned self] in self.root.items }
    }
    /// The views go with their window: their tasks end, and what they said to each other holds none of them.
    isolated deinit {
        root.unmount()
        graph.ghosts.close()
        PastValues.isShown(in: graph)
    }

    /// `coveredBottom` is how much of the window lies under what is not the app's, such as a browser's bars. It is part of the safe
    /// area, but unlike the rest of that, where a bar of the app lies partly, nothing there can be seen well or touched.
    public func resize(_ size: CGSize, safeArea: EdgeInsets = EdgeInsets(), coveredBottom: CGFloat = 0, displayScale: CGFloat? = nil) {
        let displayScale = displayScale ?? self.displayScale
        guard size != self.size || safeArea != self.safeArea || coveredBottom != graph.coveredBottom || displayScale != self.displayScale else { return }
        self.size = size
        self.safeArea = safeArea
        graph.coveredBottom = coveredBottom
        tellScreen(scale: displayScale)
        if sizeClass != shownSizeClass || verticalSizeClass != shownVerticalClass || isTall != wasTall || displayScale != self.displayScale {
            self.displayScale = displayScale
            updateEnvironment()
        }
        graph.invalidateLayout()
        backend.requestUpdate()
    }

    public func setColorScheme(_ scheme: ColorScheme) {
        guard scheme != colorScheme else { return }
        colorScheme = scheme
        updateEnvironment()
    }

    /// What the user asked of the whole system.
    public func setPreferences(_ preferences: HostPreferences) {
        guard preferences != self.preferences else { return }
        self.preferences = preferences
        updateEnvironment()
    }

    /// Whether the app is in front of the user.
    public func setActive(_ isActive: Bool) {
        let phase = isActive ? ScenePhase.active : .background
        guard phase != scenePhase else { return }
        scenePhase = phase
        UIApplication.shared._setActive(isActive)
        updateEnvironment()
        // At once: a browser gives a page that is not seen no more frames, and this is when an app saves.
        update()
    }

    /// Hands a URL that the app was opened with to its `onOpenURL`.
    public func open(_ url: URL) {
        openedURLs.open(url)
        UIApplication.shared._opened(url)
    }

    /// A phone's width is compact, as is a narrow window's. Of the phones that lie on their side only the largest are wide, those from 414 points across.
    private var sizeClass: UserInterfaceSizeClass { size.width < 600 || size.height < 414 ? .compact : .regular }
    /// So is the height of a phone that lies on its side.
    private var verticalSizeClass: UserInterfaceSizeClass { size.height < 480 ? .compact : .regular }
    private var isTall: Bool { size.height > size.width }
    private var shownSizeClass = UserInterfaceSizeClass.compact, shownVerticalClass = UserInterfaceSizeClass.compact, wasTall = false
    /// The scheme that the app wants to be shown in, whatever the device is set to. It is of the whole window, also of what stands around the
    /// view that asks for it.
    private var preferredScheme: ColorScheme?
    /// The one that the views asked for in the last layout.
    private var wantedScheme: ColorScheme?
    private var shownScheme: ColorScheme { preferredScheme ?? colorScheme }
    private var environment: EnvironmentValues {
        var environment = EnvironmentValues()
        environment.colorScheme = shownScheme
        environment.scenePhase = scenePhase
        environment.horizontalSizeClass = sizeClass
        environment.isWindowNarrow = sizeClass == .compact
        environment.isWindowTall = isTall
        environment.verticalSizeClass = verticalSizeClass
        environment.layoutDirection = Locale.Language(identifier: environment.locale.identifier).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
        environment.displayScale = displayScale
        environment.preferences = preferences
        environment.openedURLs = openedURLs
        environment.undoManager = undoManager
        environment.isTintDimmed = isTintDimmed
        environment.files = FileAccess(backend: backend)
        environment.openURL = OpenURLAction { [unowned backend] url in
            backend.openURL(url)
            return .handled
        }
        return environment
    }
    /// What an app finds in `UIScreen` and in its window.
    private func tellScreen(scale: CGFloat? = nil) {
        // These are of the window, where left is left in every language.
        let insets = UIEdgeInsets(top: safeArea.top, left: safeArea.leading, bottom: safeArea.bottom, right: safeArea.trailing)
        UIScreen.main._become(size: size, scale: scale ?? displayScale, safeArea: insets)
        UIScreen.main._become(isDark: shownScheme == .dark, isContrasted: preferences.increasesContrast)
    }
    private var isTintDimmed = false
    private func updateEnvironment() {
        UIScreen.main._become(isDark: shownScheme == .dark, isContrasted: preferences.increasesContrast)
        var settings = UIAccessibility._Settings()
        (settings.reducesMotion, settings.reducesTransparency, settings.darkensColors) = (preferences.reducesMotion, preferences.reducesTransparency, preferences.increasesContrast)
        (settings.invertsColors, settings.lacksColors, settings.isReadAloud) = (preferences.invertsColors, preferences.lacksColors, preferences.isAssisted)
        UIAccessibility._settings = settings
        (shownSizeClass, shownVerticalClass, wasTall) = (sizeClass, verticalSizeClass, isTall)
        isEnvironmentOld = true
        graph.invalidateLayout()
        backend.requestUpdate()
    }
    /// What is around the views changed, which is shown before what they changed themselves.
    private var isEnvironmentOld = false
    private func bringEnvironment() {
        guard isEnvironmentOld else { return }
        isEnvironmentOld = false
        _ = root.update(any: makeRoot(), environment)
    }

    /// Brings the elements up to date with the state.
    public func update() {
        undoManager.endEvent()
        endHover()
        StoredEntry.refreshAll()
        graph.touches.update()
        graph.clock.tick()
        let moves = tree.moves(at: graph.clock.time)
        if !moves.isEmpty { backend.submit(moves) }
        // An `onAppear` or `onChange` may change state in turn, and a layout may evaluate views. A view that
        // never comes to rest gets its next turn with the next frame.
        // So may what it wants of the window.
        func heed() {
            guard isTintDimmed != graph.isWindowCovered || preferredScheme != wantedScheme else { return }
            (isTintDimmed, preferredScheme) = (graph.isWindowCovered, wantedScheme)
            updateEnvironment()
        }
        for _ in 0..<8 {
            // Whether something covers the window may have come out in the last layout.
            heed()
            guard graph.isDirty else { break }
            for _ in 0..<graph.pendingSteps + 8 {
                guard graph.beginStep() else { break }
                bringEnvironment()
                graph.evaluateDirty()
                heed()
                bringEnvironment()
                if graph.needsLayout {
                    layout()
                    graph.tellWatchers()
                }
                graph.endStep()
            }
            graph.runAfterUpdate()
            giveUpFocus()
            if !graph.isDirty { graph.didUpdate() }
        }
        graph.didUpdate()
        if tree.isMoving { graph.clock.follow(tree) }
        if let due = tree.due { graph.clock.call(tree, at: due) {} }
        graph.clock.plan()
        if graph.isDirty { backend.requestUpdate() }
    }
    /// Whether something is on its way that will arrive.
    var isMoving: Bool { graph.clock.isMoving || !graph.ghosts.isEmpty || graph.ghosts.isDeparting || graph.isDirty || tree.due != nil }

    private func layout() {
        var pass = render()
        for _ in 0..<8 {
            if graph.isIncomplete {
                // Views that come in sight may be of other sizes than were reckoned with. Once more, before anything of it shows.
                graph.beginAnotherLayout()
            } else if !graph.matches.isStale() { break }
            // Or a view takes its place from one that was placed after it.
            pass = render()
        }
        let number = graph.transactionNumber
        graph.ghosts.finish(&pass.elements[0], number, graph)
        graph.didLayout()
        let edits = tree.edits(to: pass.elements[0], environment, at: graph.clock.time)
        if !edits.isEmpty { backend.submit(edits) }
        UIDisplay._magnify(tree.magnifications(in: pass.elements[0]))
        for (element, details) in tree.newDetails(environment.locale) { backend.describe(element, details) }
        graph.ghosts.forgetUnseen(number)
        // What came with a transition is there now as it looks before it, and goes to its place from there.
        let arrivals = graph.ghosts.takeArrivals().filter { $0.node.isMounted }
        if !arrivals.isEmpty { graph.layoutAgain() }
        arrivals.forEach { $0.action() }
    }

    private func render() -> RenderPass {
        let area = CGRect(x: safeArea.leading, y: safeArea.top, width: max(0, size.width - safeArea.leading - safeArea.trailing),
                          height: max(0, size.height - safeArea.top - safeArea.bottom))
        graph.window.size = area.size
        let proposal = ProposedViewSize(area.size), content = item.measure(proposal)
        wantedScheme = item.presentationTraits.colorScheme
        let background: Color = shownScheme == .dark ? .black : .white
        var pass = RenderPass()
        graph.ghosts.mayLeave = [:]
        (pass.ghosts, pass.transaction) = (graph.ghosts, graph.transaction)
        pass.safeArea = SafeArea(inner: area, outer: CGRect(origin: .zero, size: size))
        graph.drags.targets = []
        graph.spokenGoal.scrolls = []
        pass.add(rootElement, "view", CGRect(origin: .zero, size: size), ["background": .string(background.resolved(in: EnvironmentValues()).css)],
                 isRightToLeft: root.environment.layoutDirection == .rightToLeft) {
            item.render(CGRect(origin: CGPoint(x: area.midX - content.width / 2, y: area.midY - content.height / 2), size: content), proposal, &$0)
            for item in graph.presented where item.comes() {
                // Nothing that is behind is got at.
                graph.drags.targets = []
                item.render(in: CGRect(origin: .zero, size: size), safeArea, &$0)
            }
            graph.drags.render(&$0)
            graph.largeContent.render(&$0, area)
        }
        return pass
    }

    /// A mouse or a pen is at this point of the window and touches nothing. Before the engine says what it came over or left.
    public func hover(at point: CGPoint) {
        guard graph.pointer != point else { return }
        graph.pointer = point
        graph.hovering.values.forEach { $0(point) }
        if !graph.hovering.isEmpty { StoredEntry.refreshAll() }
    }

    /// The element that has the focus of the keys or of a screen reader, whom to tell when it goes on, and which of them wanted it there last.
    private var focused: (element: UInt32, links: [FocusLink], wanted: [Bool])?
    /// The keys, or a screen reader, came to an element, or to none.
    public func focus(on element: UInt32?) {
        guard element != focused?.element else { return }
        if element != nil { graph.spokenGoal.arrive() }
        let last = focused, links = element.flatMap { tree.details(of: $0)?.focus } ?? []
        focused = element.map { ($0, links, []) }
        links.forEach { $0.report(true) }
        last?.links.forEach { $0.report(false) }
    }

    /// The app takes the focus away by saying that it is no longer there. The page sees the same in what is said of the element.
    private func giveUpFocus() {
        guard let last = focused?.wanted, let element = focused?.element, let wanted = tree.details(of: element)?.focus.map(\.isFocused) else { return }
        focused?.wanted = wanted
        if last.count == wanted.count, zip(last, wanted).contains(where: { $0 && !$1 }) { focus(on: nil) }
    }

    /// A key was pressed, held or let go. Whether that was for the app, and is to have no other effect.
    public func key(_ name: String, characters: String, modifiers: EventModifiers, phase: KeyPress.Phases) -> Bool {
        guard let key = KeyEquivalent(name: name) else { return false }
        // One key that is two: whoever asks for either finds it held.
        let isBoth = preferences.lacksCommandKey && modifiers.contains(.control) && !modifiers.contains(.command)
        // What has a name types something as well, which a browser does not say. Caps Lock makes another character, but no other key.
        let press = KeyPress(phase: phase, key: key.cased(isCapital: modifiers.contains(.shift)), characters: characters.isEmpty && name.count > 1 ? String(key.character) : characters,
                             modifiers: isBoth ? modifiers.union(.command) : modifiers)
        defer { StoredEntry.refreshAll() }
        if let focused, tree.hears(press, in: focused.element) { return true }
        guard phase == .down else { return false }
        if modifiers.isDisjoint(with: [.command, .control, .option]) {
            // These press the control that has the focus, and what else is typed into a field is its text.
            if key == .return || key == .space, let focused, tree.isPressed(focused.element) { return false }
            if graph.isEditingText, key != .escape { return false }
        }
        // A shortcut names the keys that it wants and no others.
        for held in isBoth ? [modifiers.subtracting(.control).union(.command), modifiers] : [modifiers] {
            let press = KeyPress(phase: phase, key: press.key, characters: press.characters, modifiers: held)
            guard let perform = tree.wanted?.shortcut(for: press) ?? graph.commands.first(where: { $0.keys.isPressed(press) })?.perform else { continue }
            perform()
            return true
        }
        guard key == .escape, modifiers.isEmpty, let escape = graph.drags.callOff ?? focused.flatMap({ tree.escape(from: $0.element) }) else { return false }
        escape()
        return true
    }

    /// Something was done to an element by its name; `index` says which of its named actions. Whether the app knows how.
    public func perform(_ request: AccessibilityRequest, on element: UInt32, index: Int = 0) -> Bool {
        let details = tree.details(of: element), action: (() -> Void)? = switch request {
        case .activate: details?.activate
        case .escape: graph.drags.callOff ?? tree.escape(from: element)
        case .increment: details?.adjust.map { adjust in { adjust(.increment) } }
        case .decrement: details?.adjust.map { adjust in { adjust(.decrement) } }
        case .named: details.flatMap { let all = $0.all; return all.indices.contains(index) ? all[index].perform : nil }
        case .zoom: details?.zoom.map { zoom in { zoom.perform(index == 0 ? .zoomIn : .zoomOut) } }
        case .scroll: details?.scroll.flatMap { scroll in Edge(rawValue: Int8(index)).map { edge in { scroll.perform(edge) } } }
        }
        action?()
        StoredEntry.refreshAll()
        return action != nil
    }

    /// The elements that the pointer is over. The engine tells only the innermost that hears of it, and first that it has left the
    /// one before: which of those around it has left too is known when nothing else came.
    private var hovered: Set<UInt32> = []
    private var exit: ElementEvent?
    var wheelHearer: ((CGPoint, CGSize) -> Void)? { tree.wheelHearer(among: hovered) }
    private func hover(_ element: UInt32, _ event: ElementEvent) {
        guard (event.fields["hovered"] as? NSNumber)?.boolValue == true else {
            exit = event
            return backend.requestUpdate()
        }
        exit = nil
        let now = tree.hoverers(around: element)
        for gone in hovered.subtracting(now) { tree.handler(gone, "onHoverChange")?(ElementEvent(json: #"[{"hovered":false}]"#)) }
        for new in now where !hovered.contains(new) { tree.handler(new, "onHoverChange")?(event) }
        hovered = Set(now)
    }
    private func endHover() {
        guard let exit else { return }
        for gone in hovered { tree.handler(gone, "onHoverChange")?(exit) }
        (hovered, self.exit) = ([], nil)
    }

    /// An element's callback was called, with its arguments as a JSON array.
    public func event(element: UInt32, name: String, arguments: String) {
        var event = ElementEvent(json: arguments)
        if name == "onDrag" {
            if event.state == 0 { drags[element] = nil }
            // The engine says how fast it went from the last move to this one, which is nothing when it lifts where it was. What is thrown goes on as fast as it went lately.
            if event.fields["eventTime"] != nil {
                drags[element, default: Speed()].add(event.number("eventTime"), CGFloat(event.number("deltaX")), CGFloat(event.number("deltaY")))
                let speed = drags[element]!.now
                (event.fields["velocityX"], event.fields["velocityY"]) = (NSNumber(value: Double(speed.width)), NSNumber(value: Double(speed.height)))
            }
            if event.state == 2 { drags[element] = nil }
        }
        if name == "onTap", event.fields["absoluteX"] != nil { graph.lastTouch = (element, event.place) }
        if name == "onChange", let text = event.string("text") { tree.typed(text, in: element) }
        if name == "onHoverChange" { hover(element, event) } else { tree.handler(element, name)?(event) }
        StoredEntry.refreshAll()
    }
}
