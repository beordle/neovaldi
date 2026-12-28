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
    private var colorScheme = ColorScheme.light
    private let makeRoot: () -> any View

    public init<V: View>(size: CGSize, backend: any ElementBackend, @ViewBuilder root: @escaping () -> V) {
        self.backend = backend
        self.size = size
        graph = ViewGraph(backend: backend)
        rootElement = graph.makeElementID()
        makeRoot = root
        self.root = makeNode(root(), _NodeContext(graph: graph, parent: nil, environment: EnvironmentValues()))
        item = OverlapItem(graph) { [unowned self] in self.root.items }
    }

    public func resize(_ size: CGSize, safeArea: EdgeInsets = EdgeInsets()) {
        guard size != self.size || safeArea != self.safeArea else { return }
        self.size = size
        self.safeArea = safeArea
        graph.invalidateLayout()
        backend.requestUpdate()
    }

    public func setColorScheme(_ scheme: ColorScheme) {
        guard scheme != colorScheme else { return }
        colorScheme = scheme
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        _ = root.update(any: makeRoot(), environment)
        backend.requestUpdate()
    }

    /// Brings the elements up to date with the state.
    public func update() {
        // An `onAppear` or `onChange` may change state in turn, and a layout may evaluate views. A view that
        // never comes to rest gets its next turn with the next frame.
        for _ in 0..<8 where graph.isDirty {
            graph.evaluateDirty()
            if graph.needsLayout { layout() }
            graph.runAfterUpdate()
        }
        if graph.isDirty { backend.requestUpdate() }
    }

    private func layout() {
        let area = CGRect(x: safeArea.leading, y: safeArea.top, width: max(0, size.width - safeArea.leading - safeArea.trailing),
                          height: max(0, size.height - safeArea.top - safeArea.bottom))
        let proposal = ProposedViewSize(area.size), content = item.measure(proposal)
        let background: Color = colorScheme == .dark ? .black : .white
        var pass = RenderPass()
        pass.add(rootElement, "view", CGRect(origin: .zero, size: size), ["background": .string(background.resolved(in: EnvironmentValues()).css)]) {
            item.render(CGRect(origin: CGPoint(x: area.midX - content.width / 2, y: area.midY - content.height / 2), size: content), proposal, &$0)
            for item in graph.presented { item.render(in: CGRect(origin: .zero, size: size), safeArea, &$0) }
        }
        graph.didLayout()
        let edits = tree.edits(to: pass.elements[0], animation: graph.animation)
        graph.animation = nil
        if !edits.isEmpty { backend.submit(edits) }
    }

    /// An element's callback was called, with its arguments as a JSON array.
    public func event(element: UInt32, name: String, arguments: String) {
        tree.handler(element, name)?(ElementEvent(json: arguments))
    }
}
