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
    private var safeArea = EdgeInsets()
    private var displayScale: CGFloat
    private var colorScheme = ColorScheme.light
    private var scenePhase = ScenePhase.active
    private let openedURLs = OpenedURLs()
    private let makeRoot: () -> any View

    /// `now` counts seconds that only go forward; the views move by it.
    public init<V: View>(size: CGSize, displayScale: CGFloat = 1, backend: any ElementBackend, now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime },
                         @ViewBuilder root: @escaping () -> V) {
        self.backend = backend
        self.size = size
        self.displayScale = displayScale
        graph = ViewGraph(backend: backend, now: now)
        rootElement = graph.makeElementID()
        makeRoot = root
        shownSizeClass = size.width < 600 ? .compact : .regular
        self.root = makeNode(root(), _NodeContext(graph: graph, parent: nil, environment: environment))
        item = OverlapItem(graph) { [unowned self] in self.root.items }
    }

    public func resize(_ size: CGSize, safeArea: EdgeInsets = EdgeInsets(), displayScale: CGFloat? = nil) {
        let displayScale = displayScale ?? self.displayScale
        guard size != self.size || safeArea != self.safeArea || displayScale != self.displayScale else { return }
        self.size = size
        self.safeArea = safeArea
        if sizeClass != shownSizeClass || displayScale != self.displayScale {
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

    /// Whether the app is in front of the user.
    public func setActive(_ isActive: Bool) {
        let phase = isActive ? ScenePhase.active : .background
        guard phase != scenePhase else { return }
        scenePhase = phase
        updateEnvironment()
        // At once: a browser gives a page that is not seen no more frames, and this is when an app saves.
        update()
    }

    /// Hands a URL that the app was opened with to its `onOpenURL`.
    public func open(_ url: URL) { openedURLs.open(url) }

    /// A phone's width is compact, as is a narrow window's.
    private var sizeClass: UserInterfaceSizeClass { size.width < 600 ? .compact : .regular }
    private var shownSizeClass = UserInterfaceSizeClass.compact
    private var environment: EnvironmentValues {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme
        environment.scenePhase = scenePhase
        environment.horizontalSizeClass = sizeClass
        environment.displayScale = displayScale
        environment.openedURLs = openedURLs
        environment.isTintDimmed = isTintDimmed
        environment.files = FileAccess(backend: backend)
        environment.openURL = OpenURLAction { [unowned backend] url in
            backend.openURL(url)
            return .handled
        }
        return environment
    }
    private var isTintDimmed = false
    private func updateEnvironment() {
        shownSizeClass = sizeClass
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
        graph.touches.update()
        graph.clock.tick()
        let moves = tree.moves(at: graph.clock.time)
        if !moves.isEmpty { backend.submit(moves) }
        // An `onAppear` or `onChange` may change state in turn, and a layout may evaluate views. A view that
        // never comes to rest gets its next turn with the next frame.
        for _ in 0..<8 where graph.isDirty {
            for _ in 0..<graph.pendingSteps + 8 {
                guard graph.beginStep() else { break }
                bringEnvironment()
                graph.evaluateDirty()
                if isTintDimmed != graph.isWindowCovered {
                    isTintDimmed.toggle()
                    updateEnvironment()
                    bringEnvironment()
                }
                if graph.needsLayout { layout() }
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
    var isMoving: Bool { graph.clock.isMoving || !graph.ghosts.isEmpty || graph.isDirty || tree.due != nil }

    private func layout() {
        let area = CGRect(x: safeArea.leading, y: safeArea.top, width: max(0, size.width - safeArea.leading - safeArea.trailing),
                          height: max(0, size.height - safeArea.top - safeArea.bottom))
        let proposal = ProposedViewSize(area.size), content = item.measure(proposal)
        let background: Color = (item.presentationTraits.colorScheme ?? colorScheme) == .dark ? .black : .white
        func render() -> RenderPass {
            var pass = RenderPass()
            (pass.ghosts, pass.transaction) = (graph.ghosts, graph.transaction)
            pass.safeArea = SafeArea(inner: area, outer: CGRect(origin: .zero, size: size))
            pass.add(rootElement, "view", CGRect(origin: .zero, size: size), ["background": .string(background.resolved(in: EnvironmentValues()).css)]) {
                item.render(CGRect(origin: CGPoint(x: area.midX - content.width / 2, y: area.midY - content.height / 2), size: content), proposal, &$0)
                for item in graph.presented {
                    // A screen reader, and a test, only gets at what a finger gets at: nothing that is behind.
                    for index in $0.elements.indices { $0.elements[index].attributes["accessibilityNavigation"] = .string("ignored") }
                    item.render(in: CGRect(origin: .zero, size: size), safeArea, &$0)
                }
            }
            return pass
        }
        var pass = render()
        // A view that takes its place from one that is placed after it is placed again.
        for _ in 0..<3 where graph.matches.isStale() { pass = render() }
        let number = graph.transactionNumber
        graph.ghosts.finish(&pass.elements[0], number)
        graph.didLayout()
        let edits = tree.edits(to: pass.elements[0], environment, at: graph.clock.time)
        if !edits.isEmpty { backend.submit(edits) }
        graph.ghosts.forgetUnseen(number)
        // What came with a transition is there now as it looks before it, and goes to its place from there.
        let arrivals = graph.ghosts.takeArrivals().filter { $0.node.isMounted }
        if !arrivals.isEmpty { graph.layoutAgain() }
        arrivals.forEach { $0.action() }
    }

    /// An element's callback was called, with its arguments as a JSON array.
    public func event(element: UInt32, name: String, arguments: String) {
        tree.handler(element, name)?(ElementEvent(json: arguments))
    }
}
