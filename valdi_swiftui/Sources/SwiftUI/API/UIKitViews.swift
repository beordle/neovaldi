import UIKit

extension Color {
    public init(uiColor: UIColor) {
        let c = uiColor.cgColor.components!
        self.init(.sRGB, red: Double(c[0]), green: Double(c[1]), blue: Double(c[2]), opacity: Double(c[3]))
    }
    public init(_ color: UIColor) { self.init(uiColor: color) }
}
extension UIColor {
    @MainActor public convenience init(_ color: Color) {
        let c = color.resolve(in: EnvironmentValues())
        self.init(red: CGFloat(c.red), green: CGFloat(c.green), blue: CGFloat(c.blue), alpha: CGFloat(c.opacity))
    }
}

/// A view made of `UIView`s.
@MainActor @preconcurrency public protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = UIViewRepresentableContext<Self>
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ uiView: UIViewType, context: Context)
    static func dismantleUIView(_ uiView: UIViewType, coordinator: Coordinator)
    func makeCoordinator() -> Coordinator
}
@MainActor @preconcurrency public struct UIViewRepresentableContext<Representable: UIViewRepresentable> {
    /// Lives as long as the view does.
    public let coordinator: Representable.Coordinator
    public internal(set) var environment: EnvironmentValues
}
extension UIViewRepresentable {
    public static func dismantleUIView(_ uiView: UIViewType, coordinator: Coordinator) {}
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { UIViewNode(view, context) }
}
extension UIViewRepresentable where Coordinator == Void {
    public func makeCoordinator() {}
}

@MainActor private final class UIViewNode<V: UIViewRepresentable>: _TypedNode<V> {
    private var made: (view: V.UIViewType, context: V.Context)?
    private var item: UIViewItem!
    private var properties = PropertyStorage()

    override init(_ view: V, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { [item] }

    override func evaluate() {
        reading { show() }
    }
    private func show() {
        properties.install(in: &view, of: self)
        if made == nil {
            let context = V.Context(coordinator: view.makeCoordinator(), environment: environment)
            let shown = view.makeUIView(context: context)
            made = (shown, context)
            item = UIViewItem(graph, shown)
            UIDisplay._setShown(shown, true)
        }
        made!.context.environment = environment
        view.updateUIView(made!.view, context: made!.context)
    }
    override func unmount() {
        super.unmount()
        properties.unmount()
        guard let made else { return }
        UIDisplay._setShown(made.view, false)
        V.dismantleUIView(made.view, coordinator: made.context.coordinator)
    }
}

/// Takes all the room there is, and shows the view with those in it.
@MainActor private final class UIViewItem: LayoutItem {
    private let view: UIView
    private let dispatcher = _TouchDispatcher()
    init(_ graph: ViewGraph, _ view: UIView) {
        self.view = view
        super.init(graph)
        view._onChange = { [weak graph] in
            graph?.invalidateLayout()
            graph?.backend.requestUpdate()
        }
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions(by: view.frame.size) }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        if view.frame.size != frame.size { view.frame = CGRect(origin: .zero, size: frame.size) }
        show(view, frame, &pass, handlers: ["onTouch": { [weak self] event in
            guard let self else { return }
            let phase: _Touches.Phase = switch event.state { case 0: .began; case 2: .ended; default: .changed }
            dispatcher.dispatch(_Touches(phase, event.locations, time: event.number("eventTime")), in: view)
        }])
    }

    private func show(_ view: UIView, _ frame: CGRect, _ pass: inout RenderPass, handlers: [String: Element.Handler] = [:]) {
        guard !view.isHidden else { return }
        var attributes: [String: AttributeValue] = ["opacity": .number(Double(view.alpha))]
        if let color = view.backgroundColor { attributes["background"] = .string(Color(uiColor: color).resolved(in: EnvironmentValues()).css) }
        if view.layer.cornerRadius > 0 { attributes["borderRadius"] = .number(Double(view.layer.cornerRadius)) }
        pass.add(elementID("view \(ObjectIdentifier(view))"), "view", frame, attributes, handlers: handlers) { inside in
            if let picture = view._picture {
                inside.add(elementID("picture \(picture)"), "ExternalTextureView", CGRect(origin: .zero, size: frame.size),
                           ["externalTextureId": .number(Double(picture)), "touchEnabled": .bool(false)])
            }
            for child in view.subviews { show(child, child.frame, &inside) }
        }
    }
}
