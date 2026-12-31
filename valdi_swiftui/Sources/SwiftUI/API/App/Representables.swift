import UIKit

/// A view made of `UIView`s.
@MainActor @preconcurrency public protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = UIViewRepresentableContext<Self>
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ uiView: UIViewType, context: Context)
    static func dismantleUIView(_ uiView: UIViewType, coordinator: Coordinator)
    func makeCoordinator() -> Coordinator
    /// Nil to take the room that there is.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize?
}
@MainActor @preconcurrency public struct UIViewRepresentableContext<Representable: UIViewRepresentable> {
    /// Lives as long as the view does.
    public let coordinator: Representable.Coordinator
    public internal(set) var transaction: Transaction
    public internal(set) var environment: EnvironmentValues
}
extension UIViewRepresentable {
    public static func dismantleUIView(_ uiView: UIViewType, coordinator: Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize? { nil }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { RepresentableNode(view, context, ViewCarrier<Self>.self) }
}
extension UIViewRepresentable where Coordinator == Void {
    public func makeCoordinator() {}
}

/// A view that a `UIViewController` looks after.
@MainActor @preconcurrency public protocol UIViewControllerRepresentable: View where Body == Never {
    associatedtype UIViewControllerType: UIViewController
    associatedtype Coordinator = Void
    typealias Context = UIViewControllerRepresentableContext<Self>
    func makeUIViewController(context: Context) -> UIViewControllerType
    func updateUIViewController(_ uiViewController: UIViewControllerType, context: Context)
    static func dismantleUIViewController(_ uiViewController: UIViewControllerType, coordinator: Coordinator)
    func makeCoordinator() -> Coordinator
    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: UIViewControllerType, context: Context) -> CGSize?
}
@MainActor @preconcurrency public struct UIViewControllerRepresentableContext<Representable: UIViewControllerRepresentable> {
    public let coordinator: Representable.Coordinator
    public internal(set) var transaction: Transaction
    public internal(set) var environment: EnvironmentValues
}
extension UIViewControllerRepresentable {
    public static func dismantleUIViewController(_ uiViewController: UIViewControllerType, coordinator: Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: UIViewControllerType, context: Context) -> CGSize? { nil }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { RepresentableNode(view, context, ControllerCarrier<Self>.self) }
}
extension UIViewControllerRepresentable where Coordinator == Void {
    public func makeCoordinator() {}
}

/// The one thing that a representable made, a view or a controller, and how it is told.
@MainActor private protocol Carrier: AnyObject {
    associatedtype V: View
    init(_ view: V, _ environment: EnvironmentValues)
    var shown: UIView { get }
    func update(_ view: V, _ environment: EnvironmentValues)
    func size(_ view: V, _ proposal: ProposedViewSize) -> CGSize?
    func setShown(_ isShown: Bool)
    func dismantle()
}
private final class ViewCarrier<V: UIViewRepresentable>: Carrier {
    private let made: V.UIViewType
    private var context: V.Context
    init(_ view: V, _ environment: EnvironmentValues) {
        context = V.Context(coordinator: view.makeCoordinator(), transaction: .current, environment: environment)
        made = view.makeUIView(context: context)
    }
    var shown: UIView { made }
    func update(_ view: V, _ environment: EnvironmentValues) {
        (context.environment, context.transaction) = (environment, .current)
        view.updateUIView(made, context: context)
    }
    func size(_ view: V, _ proposal: ProposedViewSize) -> CGSize? { view.sizeThatFits(proposal, uiView: made, context: context) }
    func setShown(_ isShown: Bool) {}
    func dismantle() { V.dismantleUIView(made, coordinator: context.coordinator) }
}
private final class ControllerCarrier<V: UIViewControllerRepresentable>: Carrier {
    private let made: V.UIViewControllerType
    private var context: V.Context
    init(_ view: V, _ environment: EnvironmentValues) {
        context = V.Context(coordinator: view.makeCoordinator(), transaction: .current, environment: environment)
        made = view.makeUIViewController(context: context)
        made._dismiss = { environment.dismiss() }
        made.loadViewIfNeeded()
    }
    var shown: UIView { made.view }
    func update(_ view: V, _ environment: EnvironmentValues) {
        (context.environment, context.transaction) = (environment, .current)
        made._dismiss = { environment.dismiss() }
        view.updateUIViewController(made, context: context)
    }
    func size(_ view: V, _ proposal: ProposedViewSize) -> CGSize? {
        if let size = view.sizeThatFits(proposal, uiViewController: made, context: context) { return size }
        return made.preferredContentSize == .zero ? nil : made.preferredContentSize
    }
    func setShown(_ isShown: Bool) { made._setShown(isShown) }
    func dismantle() { V.dismantleUIViewController(made, coordinator: context.coordinator) }
}

private final class RepresentableNode<V: View, C: Carrier>: _TypedNode<V> where C.V == V {
    private var carrier: C?
    private var item: UIViewItem!
    private var properties = PropertyStorage()

    init(_ view: V, _ context: _NodeContext, _: C.Type) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { [item] }
    override var children: [_ViewNode] { item?.hosted ?? [] }

    override func evaluate() { reading { show() } }
    private func show() {
        properties.install(in: &view, of: self)
        if let carrier { carrier.update(view, environment) } else {
            let made = C(view, environment)
            carrier = made
            item = UIViewItem(self, made.shown) { [unowned self] in made.size(self.view, $0) }
            UIDisplay._setShown(made.shown, true)
            made.update(view, environment)
            made.setShown(isShown)
            // A tab that is away is there, and is not.
            graph.watchLayouts { [weak self] in
                guard let self, isMounted else { return false }
                carrier?.setShown(isShown)
                return true
            }
        }
    }
    override func unmount() {
        super.unmount()
        properties.unmount()
        guard let carrier else { return }
        carrier.setShown(false)
        UIDisplay._setShown(carrier.shown, false)
        carrier.dismantle()
    }
}

/// Takes all the room there is, unless it says how large it is, and shows the view with those in it.
@MainActor private final class UIViewItem: LayoutItem {
    private unowned let node: _ViewNode
    private let view: UIView
    private let size: (ProposedViewSize) -> CGSize?
    private let dispatcher = _TouchDispatcher(), place = GeometryPlace()
    init(_ node: _ViewNode, _ view: UIView, size: @escaping (ProposedViewSize) -> CGSize?) {
        (self.node, self.view, self.size) = (node, view, size)
        super.init(node.graph)
        view._windowPlace = { [place] in MainActor.assumeIsolated { place.frame(in: .global).origin } }
        view._onChange = { [weak graph = node.graph] in
            graph?.invalidateLayout()
            graph?.backend.requestUpdate()
        }
    }
    /// The nodes of the SwiftUI views that stand in the views.
    var hosted: [_ViewNode] {
        func find(_ view: UIView) -> [_ViewNode] { (view as? HostingView)?.node.map { [$0] } ?? view.subviews.flatMap(find) }
        return find(view)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        if let hosting = view as? HostingView { return size(proposal) ?? hosting.item(in: node).measure(proposal) }
        return size(proposal) ?? proposal.replacingUnspecifiedDimensions(by: view.frame.size)
    }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        if view.frame.size != frame.size { view.frame = CGRect(origin: .zero, size: frame.size) }
        view.layoutIfNeeded()
        place.move(to: frame, pass)
        show(view, frame, &pass, handlers: ["onTouch": { [weak self] event in
            guard let self else { return }
            let phase: _Touches.Phase = switch event.state { case 0: .began; case 2: .ended; default: .changed }
            dispatcher.dispatch(_Touches(phase, event.locations, time: event.number("eventTime")), in: view)
        }])
    }

    private func show(_ view: UIView, _ frame: CGRect, _ pass: inout RenderPass, handlers: [String: Element.Handler] = [:]) {
        guard !view.isHidden else { return }
        var attributes: [String: AttributeValue] = ["opacity": .number(Double(view.alpha))]
        if let color = view.backgroundColor { attributes["background"] = .string(Color(uiColor: color).resolved(in: node.environment).css) }
        if view.layer.cornerRadius > 0 { attributes["borderRadius"] = .number(Double(view.layer.cornerRadius)) }
        if view.layer.masksToBounds { attributes["slowClipping"] = .bool(true) }
        pass.add(elementID("view \(ObjectIdentifier(view))"), "view", frame, attributes, handlers: handlers) { inside in
            if let picture = view._picture {
                inside.add(elementID("picture \(picture)"), "ExternalTextureView", CGRect(origin: .zero, size: frame.size),
                           ["externalTextureId": .number(Double(picture)), "touchEnabled": .bool(false)])
            }
            show(view._layerPicture, frame.size, &inside)
            for layer in view._sublayers { show(layer, &inside) }
            if let hosting = view as? HostingView { hosting.render(in: node, frame.size, &inside) }
            for child in view.subviews { show(child, child.frame, &inside) }
        }
    }

    private func show(_ layer: CALayer, _ pass: inout RenderPass) {
        guard !layer.isHidden else { return }
        // A finger goes through it to the view.
        var attributes: [String: AttributeValue] = ["opacity": .number(Double(layer.opacity)), "touchEnabled": .bool(false)]
        if let color = layer.backgroundColor { attributes["background"] = .string(Color(cgColor: color).resolved(in: node.environment).css) }
        if layer.cornerRadius > 0 { attributes["borderRadius"] = .number(Double(layer.cornerRadius)) }
        if layer.masksToBounds { attributes["slowClipping"] = .bool(true) }
        pass.add(elementID("layer \(ObjectIdentifier(layer))"), "view", layer.frame, attributes) { inside in
            show(layer._picture, layer.frame.size, &inside)
            for layer in layer.sublayers ?? [] { show(layer, &inside) }
        }
    }
    /// What a layer shows ends where the layer does, whatever is in the layer.
    private func show(_ picture: (id: UInt32, frame: CGRect, isMirrored: Bool)?, _ size: CGSize, _ pass: inout RenderPass) {
        guard let picture else { return }
        var attributes: [String: AttributeValue] = ["externalTextureId": .number(Double(picture.id)), "touchEnabled": .bool(false)]
        if picture.isMirrored { attributes["scaleX"] = .number(-1) }
        let place = CGRect(origin: .zero, size: size)
        if place.insetBy(dx: -0.5, dy: -0.5).contains(picture.frame) {
            pass.add(elementID("picture \(picture.id)"), "ExternalTextureView", picture.frame, attributes)
        } else {
            pass.add(elementID("contents \(picture.id)"), "view", place, ["slowClipping": .bool(true), "touchEnabled": .bool(false)]) {
                $0.add(elementID("picture \(picture.id)"), "ExternalTextureView", picture.frame, attributes)
            }
        }
    }
}

// MARK: SwiftUI views in a controller

/// A `UIView` that shows a SwiftUI view.
@MainActor final class HostingView: UIView {
    private(set) var node: _TypedNode<AnyView>?
    private var overlap: OverlapItem?
    var root: AnyView { didSet { if let node { node.update(root, node.environment) } } }
    init(_ root: AnyView) {
        self.root = root
        super.init(frame: .zero)
    }
    /// Where the view stands in the tree is known only once it is shown.
    func item(in owner: _ViewNode) -> LayoutItem {
        if let node, node.parent === owner { node.update(root, owner.environment) } else {
            node?.unmount()
            node = AnyView._makeNode(root, _NodeContext(graph: owner.graph, parent: owner, environment: owner.environment))
            overlap = OverlapItem(owner.graph) { [unowned self] in node?.items ?? [] }
        }
        return overlap!
    }
    func render(in owner: _ViewNode, _ size: CGSize, _ pass: inout RenderPass) {
        let proposal = ProposedViewSize(size), item = item(in: owner), content = item.measure(proposal)
        item.render(CGRect(origin: CGPoint(x: (size.width - content.width) / 2, y: (size.height - content.height) / 2), size: content), proposal, &pass)
    }
    override func sizeThatFits(_ size: CGSize) -> CGSize { overlap?.measure(ProposedViewSize(size)) ?? .zero }
}

/// A controller that shows a SwiftUI view, among others that show `UIView`s.
open class UIHostingController<Content: View>: UIViewController {
    public init(rootView: Content) {
        self.rootView = rootView
        super.init()
    }
    open var rootView: Content { didSet { (viewIfLoaded as? HostingView)?.root = AnyView(rootView) } }
    open override func loadView() { view = HostingView(AnyView(rootView)) }
    /// How large the view is in that room, once it is on the screen.
    open func sizeThatFits(in size: CGSize) -> CGSize { view.sizeThatFits(size) }
}
