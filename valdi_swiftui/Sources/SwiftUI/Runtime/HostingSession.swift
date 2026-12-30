import Foundation

/// A root view on an engine. The engine's host asks for `update()` before each frame that was asked for, and
/// hands in what happens to the elements.
@MainActor public final class HostingSession {
    private let backend: any ElementBackend
    private let graph: ViewGraph
    private var root: _ViewNode!
    private var item: OverlapItem!
    private let tree = ElementTree()
    private let rootElement: UInt32
    private var size: CGSize
    private var safeArea: EdgeInsets
    private var displayScale: CGFloat
    private var colorScheme: ColorScheme
    private var scenePhase = ScenePhase.active
    private var preferences: HostPreferences
    private let openedURLs = OpenedURLs()
    private let undoManager = UndoManager()
    private let makeRoot: () -> any View

    /// `now` counts seconds that only go forward; the views move by it. `root` is first asked for when `UIScreen` knows what is around it.
    public init<V: View>(size: CGSize, safeArea: EdgeInsets = EdgeInsets(), displayScale: CGFloat = 1, colorScheme: ColorScheme = .light, preferences: HostPreferences = HostPreferences(),
                         backend: any ElementBackend, now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }, @ViewBuilder root: @escaping () -> V) {
        self.backend = backend
        (self.size, self.safeArea, self.displayScale, self.colorScheme, self.preferences) = (size, safeArea, displayScale, colorScheme, preferences)
        graph = ViewGraph(backend: backend, now: now)
        rootElement = graph.makeElementID()
        makeRoot = { root().modifier(PageScope()) }
        (shownSizeClass, shownVerticalClass) = (sizeClass, verticalSizeClass)
        tellScreen()
        UIApplication.shared._open = { [weak backend] in backend?.openURL($0) }
        self.root = makeNode(makeRoot(), _NodeContext(graph: graph, parent: nil, environment: environment))
        item = OverlapItem(graph) { [unowned self] in self.root.items }
    }

    public func resize(_ size: CGSize, safeArea: EdgeInsets = EdgeInsets(), displayScale: CGFloat? = nil) {
        let displayScale = displayScale ?? self.displayScale
        guard size != self.size || safeArea != self.safeArea || displayScale != self.displayScale else { return }
        self.size = size
        self.safeArea = safeArea
        tellScreen(scale: displayScale)
        if sizeClass != shownSizeClass || verticalSizeClass != shownVerticalClass || displayScale != self.displayScale {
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
    public func open(_ url: URL) { openedURLs.open(url) }

    /// A phone's width is compact, as is a narrow window's. Of the phones that lie on their side only the largest are wide, those from 414 points across.
    private var sizeClass: UserInterfaceSizeClass { size.width < 600 || size.height < 414 ? .compact : .regular }
    /// So is the height of a phone that lies on its side.
    private var verticalSizeClass: UserInterfaceSizeClass { size.height < 480 ? .compact : .regular }
    private var shownSizeClass = UserInterfaceSizeClass.compact, shownVerticalClass = UserInterfaceSizeClass.compact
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
        (shownSizeClass, shownVerticalClass) = (sizeClass, verticalSizeClass)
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
        pass.add(rootElement, "view", CGRect(origin: .zero, size: size), ["background": .string(background.resolved(in: EnvironmentValues()).css)],
                 isRightToLeft: root.environment.layoutDirection == .rightToLeft) {
            item.render(CGRect(origin: CGPoint(x: area.midX - content.width / 2, y: area.midY - content.height / 2), size: content), proposal, &$0)
            for item in graph.presented where item.comes() {
                // Nothing that is behind is got at.
                graph.drags.targets = []
                item.render(in: CGRect(origin: .zero, size: size), safeArea, &$0)
            }
            graph.drags.render(&$0)
        }
        return pass
    }

    /// An element's callback was called, with its arguments as a JSON array.
    public func event(element: UInt32, name: String, arguments: String) {
        let event = ElementEvent(json: arguments)
        if name == "onTap", event.fields["absoluteX"] != nil { graph.lastTouch = (element, event.place) }
        tree.handler(element, name)?(event)
        StoredEntry.refreshAll()
    }
}
