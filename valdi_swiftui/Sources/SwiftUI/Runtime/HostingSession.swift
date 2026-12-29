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

    public init<V: View>(size: CGSize, displayScale: CGFloat = 1, backend: any ElementBackend, @ViewBuilder root: @escaping () -> V) {
        self.backend = backend
        self.size = size
        self.displayScale = displayScale
        graph = ViewGraph(backend: backend)
        rootElement = graph.makeElementID()
        makeRoot = root
        (shownSizeClass, shownVerticalClass) = (sizeClass, verticalSizeClass)
        self.root = makeNode(root(), _NodeContext(graph: graph, parent: nil, environment: environment))
        item = OverlapItem(graph) { [unowned self] in self.root.items }
    }

    public func resize(_ size: CGSize, safeArea: EdgeInsets = EdgeInsets(), displayScale: CGFloat? = nil) {
        let displayScale = displayScale ?? self.displayScale
        guard size != self.size || safeArea != self.safeArea || displayScale != self.displayScale else { return }
        self.size = size
        self.safeArea = safeArea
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

    /// A phone's width is compact, as is a narrow window's. Of the phones that lie on their side only the largest are wide, those from 414 points across.
    private var sizeClass: UserInterfaceSizeClass { size.width < 600 || size.height < 414 ? .compact : .regular }
    /// So is the height of a phone that lies on its side.
    private var verticalSizeClass: UserInterfaceSizeClass { size.height < 480 ? .compact : .regular }
    private var shownSizeClass = UserInterfaceSizeClass.compact, shownVerticalClass = UserInterfaceSizeClass.compact
    private var environment: EnvironmentValues {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme
        environment.scenePhase = scenePhase
        environment.horizontalSizeClass = sizeClass
        environment.verticalSizeClass = verticalSizeClass
        environment.layoutDirection = Locale.Language(identifier: environment.locale.identifier).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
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
        (shownSizeClass, shownVerticalClass) = (sizeClass, verticalSizeClass)
        _ = root.update(any: makeRoot(), environment)
        backend.requestUpdate()
    }

    /// Brings the elements up to date with the state.
    public func update() {
        // An `onAppear` or `onChange` may change state in turn, and a layout may evaluate views. A view that
        // never comes to rest gets its next turn with the next frame.
        for _ in 0..<8 where graph.isDirty || isTintDimmed != graph.isWindowCovered {
            graph.evaluateDirty()
            if isTintDimmed != graph.isWindowCovered {
                isTintDimmed.toggle()
                updateEnvironment()
            }
            if graph.needsLayout {
                layout()
                graph.tellWatchers()
            }
            graph.runAfterUpdate()
        }
        if graph.isDirty { backend.requestUpdate() }
    }

    private func layout() {
        var root = render()
        // Views that come in sight may be of other sizes than were reckoned with. Once more, before anything of it shows.
        for _ in 0..<8 where graph.needsAnotherLayout {
            graph.didLayout()
            root = render()
        }
        graph.didLayout()
        let edits = tree.edits(to: root, animation: graph.animation)
        graph.animation = nil
        if !edits.isEmpty { backend.submit(edits) }
    }

    private func render() -> Element {
        let area = CGRect(x: safeArea.leading, y: safeArea.top, width: max(0, size.width - safeArea.leading - safeArea.trailing),
                          height: max(0, size.height - safeArea.top - safeArea.bottom))
        graph.window.size = area.size
        let proposal = ProposedViewSize(area.size), content = item.measure(proposal)
        let background: Color = (item.presentationTraits.colorScheme ?? colorScheme) == .dark ? .black : .white
        var pass = RenderPass()
        pass.safeArea = SafeArea(inner: area, outer: CGRect(origin: .zero, size: size))
        pass.add(rootElement, "view", CGRect(origin: .zero, size: size), ["background": .string(background.resolved(in: EnvironmentValues()).css)],
                 isRightToLeft: root.environment.layoutDirection == .rightToLeft) {
            item.render(CGRect(origin: CGPoint(x: area.midX - content.width / 2, y: area.midY - content.height / 2), size: content), proposal, &$0)
            for item in graph.presented where item.comes() {
                // A screen reader, and a test, only gets at what a finger gets at: nothing that is behind.
                for index in $0.elements.indices { $0.elements[index].attributes["accessibilityNavigation"] = .string("ignored") }
                item.render(in: CGRect(origin: .zero, size: size), safeArea, &$0)
            }
        }
        return pass.elements[0]
    }

    /// An element's callback was called, with its arguments as a JSON array.
    public func event(element: UInt32, name: String, arguments: String) {
        tree.handler(element, name)?(ElementEvent(json: arguments))
    }
}
