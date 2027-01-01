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

private final class RepresentableNode<V: View, C: Carrier>: _TypedNode<V>, HostsViews where C.V == V {
    private var carrier: C?
    private var item: UIViewItem!
    private var properties = PropertyStorage()
    let hostedViews = HostedViews()

    init(_ view: V, _ context: _NodeContext, _: C.Type) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { [item] }
    override var children: [_ViewNode] { item?.hosted ?? [] }

    override func evaluate() { reading { show() } }
    private func show() {
        properties.install(in: &view, of: self)
        UIViewItem.answer(for: self)
        if let carrier { item.updating { carrier.update(view, environment) } } else {
            let made = C(view, environment)
            carrier = made
            item = UIViewItem(self, made.shown) { [unowned self] in made.size(self.view, $0) }
            UIDisplay._setShown(made.shown, true)
            item.updating { made.update(view, environment) }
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
        hostedViews.leave(self)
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
    /// While it is laid out and drawn, what the views change of each other is seen at once.
    private var isShowing = false
    init(_ node: _ViewNode, _ view: UIView, size: @escaping (ProposedViewSize) -> CGSize?) {
        (self.node, self.view, self.size) = (node, view, size)
        super.init(node.graph)
        view._windowPlace = { [place] in MainActor.assumeIsolated { place.frame(in: .global).origin } }
        view._onChange = { [weak self] in
            guard let self else { return }
            guard isShowing || isUpdating else { return graph.liveLayoutChanged() }
            // What is changed in the middle of an update is drawn with that, and gets there as the change says.
            let change = Transaction.current
            guard change.animation != nil, !change.isLike(own ?? Transaction()) else { return }
            own = change
            graph.wait(for: change.completions)
        }
    }
    /// While the app brings it up to date, and with what it animated then or while it was laid out.
    private var isUpdating = false, own: Transaction?
    func updating(_ body: () -> Void) {
        let was = isUpdating
        isUpdating = true
        defer { isUpdating = was }
        body()
    }
    private var lastFrame: CGRect?
    /// Where a view asks how large what it writes is, which it may before it is anywhere.
    private static weak var asked: _ViewNode?
    static func answer(for node: _ViewNode) {
        asked = node
        UIView.answerForAnimations()
        UIDisplay._measure = { view, contents, width, height in
            let host = ContentsHost.of(view)
            guard let owner = [host.hosted.node?.parent, asked].compactMap(\.self).first(where: \.isMounted) else { return nil }
            return host.measure(contents, width, height, in: owner, isRightToLeft: view.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        }
        if case .color(let tint) = TintShapeStyle()._resolve(in: node.environment).paint { UIView._tint = UIColor(red: tint.red, green: tint.green, blue: tint.blue, alpha: tint.opacity) }
    }
    private func showing<T>(_ body: () -> T) -> T {
        let was = isShowing
        isShowing = true
        defer { isShowing = was }
        Self.answer(for: node)
        view._languageIsRightToLeft = node.environment.layoutDirection == .rightToLeft
        return body()
    }

    /// The nodes of the SwiftUI views that stand in the views.
    var hosted: [_ViewNode] {
        // One that shows something itself has others in it all the same.
        func find(_ view: UIView) -> [_ViewNode] {
            let node = (view._host as? HostedView ?? (view._host as? ContentsHost)?.hosted)?.node
            return (node?.parent === self.node ? [node!] : []) + view.subviews.flatMap(find)
        }
        return find(view)
    }
    /// The size of its fonts, as the views were told of it.
    private var typeSize: DynamicTypeSize?
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        showing {
            if let size = size(proposal) { return size }
            if let hosting = view as? HostingView { return hosting.item(in: node).measure(proposal) }
            tellOfType()
            let wish = view._fit(proposal.width.flatMap { $0.isFinite ? $0 : nil })
            // A side that it has a size of its own for is that long, unless it does not mind another.
            func length(_ proposed: CGFloat?, _ wish: (length: CGFloat, isOwn: Bool, hugs: Bool, resists: Bool)) -> CGFloat {
                guard let proposed else { return wish.length }
                guard wish.isOwn else { return proposed }
                return max(min(proposed, wish.hugs ? wish.length : .infinity), wish.resists ? wish.length : 0)
            }
            return CGSize(width: length(proposal.width, wish.width), height: length(proposal.height, wish.height))
        }
    }
    private func tellOfType() {
        guard typeSize != node.environment.dynamicTypeSize else { return }
        typeSize = node.environment.dynamicTypeSize
        func tell(_ view: UIView) {
            if view is UILabel { view.invalidateIntrinsicContentSize() }
            view.subviews.forEach(tell)
        }
        tell(view)
    }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        showing {
            tellOfType()
            place.move(to: frame, pass)
            if let safe = pass.safeArea {
                // As far as it reaches beside the safe area.
                let isMirrored = node.environment.layoutDirection == .rightToLeft
                let (leading, trailing) = (max(safe.inner.minX - frame.minX, 0), max(frame.maxX - safe.inner.maxX, 0))
                view._safeArea = UIEdgeInsets(top: max(safe.inner.minY - frame.minY, 0), left: isMirrored ? trailing : leading, bottom: max(frame.maxY - safe.inner.maxY, 0), right: isMirrored ? leading : trailing)
            }
            if view.frame.size != frame.size { view.frame = CGRect(origin: .zero, size: frame.size) }
            view.layoutIfNeeded()
            let outer = pass.transaction, inside = own ?? outer
            // Where the view stands is for the views around it to say, and goes as they do.
            if let own, outer.animation == nil, lastFrame == nil || lastFrame == frame { pass.transaction = own }
            (own, lastFrame) = (nil, frame)
            defer { pass.transaction = outer }
            var shown: [ObjectIdentifier: HostedView] = [:]
            show(view, frame, &pass, &shown, inside, handlers: ["onTouch": { [weak self] event in
                guard let self else { return }
                let phase: _Touches.Phase = switch event.state { case 0: .began; case 2: .ended; default: .changed }
                press(phase, event.locations)
                dispatcher.dispatch(_Touches(phase, event.locations, time: event.number("eventTime")), in: view)
            }])
            // A view that has gone from here takes what is drawn in it along.
            for (id, host) in drawn where shown[id] == nil && host.node?.parent === node { host.leave() }
            drawn = shown
        }
    }
    private var drawn: [ObjectIdentifier: HostedView] = [:]

    /// The glass under the finger.
    private var pressed: [() -> UIVisualEffectView?] = []
    private func press(_ phase: _Touches.Phase, _ points: [CGPoint]) {
        guard phase != .changed else { return }
        pressed.forEach { $0()?._isPressed = false }
        pressed = []
        guard phase == .began, let point = points.first else { return }
        func find(_ view: UIView, _ point: CGPoint) {
            guard view.isUserInteractionEnabled, !view.isHidden, view.alpha > 0.01, view.bounds.contains(point) else { return }
            if let view = view as? UIVisualEffectView {
                view._isPressed = true
                pressed.append { [weak view] in view }
            }
            for child in view.subviews.reversed() {
                let inside = CGPoint(x: point.x - child.frame.minX + child.bounds.minX, y: point.y - child.frame.minY + child.bounds.minY)
                if !child.isHidden, child.isUserInteractionEnabled, child.bounds.contains(inside) { return find(child, inside) }
            }
        }
        find(view, point)
    }

    private func show(_ view: UIView, _ frame: CGRect, _ pass: inout RenderPass, _ shown: inout [ObjectIdentifier: HostedView], _ transaction: Transaction? = nil, handlers: [String: Element.Handler] = [:]) {
        guard !view.isHidden else { return }
        let id = ObjectIdentifier(view), radii = view._radii
        var attributes: [String: AttributeValue] = ["opacity": .number(Double(view.alpha))]
        if let color = view.backgroundColor { attributes["background"] = .string(Color(uiColor: color).resolved(in: node.environment).css) }
        if radii.contains(where: { $0 > 0 }) {
            attributes["borderRadius"] = Set(radii).count == 1 ? .number(Double(radii[0])) : .string(radii.map { "\(Double($0))" }.joined(separator: " "))
        }
        if view.layer.borderWidth > 0 {
            attributes["borderWidth"] = .number(Double(view.layer.borderWidth))
            attributes["borderColor"] = .string(Color(cgColor: view.layer.borderColor ?? UIColor.black.cgColor).resolved(in: node.environment).css)
        }
        if view.layer.masksToBounds { attributes["slowClipping"] = .bool(true) }
        pass.add(elementID("view \(id)"), "view", frame, attributes, isRightToLeft: false, handlers: handlers) { inside in
            if let transaction { inside.transaction = transaction }
            if let effect = view._effect { show(effect, of: view, frame.size, radii, &inside) }
            if let picture = view._picture {
                inside.add(elementID("picture \(picture)"), "ExternalTextureView", CGRect(origin: .zero, size: frame.size),
                           ["externalTextureId": .number(Double(picture)), "touchEnabled": .bool(false)])
            }
            show(view._layerPicture, frame.size, &inside)
            for layer in view._sublayers { show(layer, &inside) }
            if let hosting = view as? HostingView { hosting.render(in: node, frame.size, &inside) }
            if let (contents, place) = view._contents() {
                let host = ContentsHost.of(view)
                host.render(contents, place.offsetBy(dx: -view.bounds.minX, dy: -view.bounds.minY), in: node, isRightToLeft: view.effectiveUserInterfaceLayoutDirection == .rightToLeft, &inside, clipID: elementID("cut \(id)"))
                shown[id] = host.hosted
            }
            if let scroll = view as? UIScrollView, !(view is UITextView) { showScrolled(scroll, frame.size, &inside, &shown) } else {
                // An app may move its bounds itself.
                for child in view.subviews { show(child, child.frame.offsetBy(dx: -view.bounds.minX, dy: -view.bounds.minY), &inside, &shown) }
            }
            if let effect = view._effect as? UIGlassContainerEffect {
                let flow = view._host as? GlassFlow ?? GlassFlow()
                view._host = flow
                flow.spacing = effect.spacing
                flow.gather(&inside.elements)
            }
        }
        describe(view, &pass)
    }

    /// What was asked of the engine last, by the view: it is asked once for each wish.
    private var wishes: [ObjectIdentifier: Int] = [:]
    /// What a scroll view shows, in the engine's own scroller, which one axis moves: one that goes to the sides as well stands in one that goes up and down.
    private func showScrolled(_ view: UIScrollView, _ size: CGSize, _ pass: inout RenderPass, _ shown: inout [ObjectIdentifier: HostedView]) {
        let id = ObjectIdentifier(view), inset = view.contentInset, room = CGRect(origin: .zero, size: size)
        let whole = CGSize(width: max(view.contentSize.width + inset.left + inset.right, size.width), height: max(view.contentSize.height + inset.top + inset.bottom, size.height))
        let isWide = whole.width > size.width + 0.5 || view.alwaysBounceHorizontal, isTall = whole.height > size.height + 0.5 || view.alwaysBounceVertical || !isWide
        let wish = view._wish.flatMap { wishes[id] == $0.number ? nil : $0 }, wanted = view._wish?.offset
        if let wish {
            wishes[id] = wish.number
            if wish.isAnimated { view._wasSent() }
        }
        func attributes(isVertical: Bool) -> [String: AttributeValue] {
            var all: [String: AttributeValue] = ["horizontal": .bool(!isVertical), "accessibilityCategory": .string("scroll"), "scrollEnabled": .bool(view.isScrollEnabled), "bounces": .bool(view.bounces),
                                                 "showsVerticalScrollIndicator": .bool(view.showsVerticalScrollIndicator), "showsHorizontalScrollIndicator": .bool(view.showsHorizontalScrollIndicator)]
            if view.isPagingEnabled { all["pagingEnabled"] = .bool(true) }
            if view.keyboardDismissMode != .none { all["dismissKeyboardOnDrag"] = .bool(true) }
            if isVertical, view.alwaysBounceVertical { all["bouncesVerticalWithSmallContent"] = .bool(true) }
            if !isVertical, view.alwaysBounceHorizontal { all["bouncesHorizontalWithSmallContent"] = .bool(true) }
            if let wanted {
                all[isVertical ? "contentOffsetY" : "contentOffsetX"] = .number(Double(isVertical ? wanted.y + inset.top : wanted.x + inset.left))
                all["contentOffsetAnimated"] = .bool(view._wish?.isAnimated == true)
            }
            return all
        }
        func handlers(isVertical: Bool) -> [String: Element.Handler] {
            ["onScroll": { [weak view] event in
                guard let view else { return }
                let at = event.location
                view._scrolled(to: isVertical ? CGPoint(x: isWide ? view.contentOffset.x : at.x - inset.left, y: at.y - inset.top) : CGPoint(x: at.x - inset.left, y: isTall ? view.contentOffset.y : at.y - inset.top))
            }, "onDragStart": { [weak view] _ in view?._dragBegan() },
             "onDragEnd": { [weak view] in view?._dragEnded(velocity: CGPoint(x: $0.number("velocityX"), y: $0.number("velocityY"))) },
             "onScrollEnd": { [weak view] _ in view?._rested() }]
        }
        func document(_ pass: inout RenderPass) {
            pass.add(elementID("document \(id)"), "view", CGRect(origin: .zero, size: whole), isRightToLeft: false) { inside in
                for child in view.subviews { show(child, child.frame.offsetBy(dx: inset.left, dy: inset.top), &inside, &shown) }
            }
            pass.elements[pass.elements.count - 1].attributes["position"] = .string("relative")
        }
        guard isWide, isTall else { return pass.add(elementID("scroll \(id)"), "scroll", room, attributes(isVertical: isTall), handlers: handlers(isVertical: isTall)) { document(&$0) } }
        pass.add(elementID("scroll \(id)"), "scroll", room, attributes(isVertical: true), handlers: handlers(isVertical: true)) { outer in
            outer.add(elementID("sideways \(id)"), "scroll", CGRect(x: 0, y: 0, width: size.width, height: whole.height), attributes(isVertical: false), handlers: handlers(isVertical: false)) { document(&$0) }
            outer.elements[outer.elements.count - 1].attributes["position"] = .string("relative")
        }
    }

    /// What an effect puts under what is in its view.
    private func show(_ effect: UIVisualEffect, of view: UIView, _ size: CGSize, _ radii: [CGFloat], _ pass: inout RenderPass) {
        let box = CGRect(origin: .zero, size: size), purpose = "effect \(ObjectIdentifier(view))", first = pass.elements.count
        let isRound = radii.contains { $0 > 0 }, corners = UnevenRoundedRectangle(topLeadingRadius: radii[0], bottomLeadingRadius: radii[3], bottomTrailingRadius: radii[2], topTrailingRadius: radii[1])
        var environment = node.environment
        switch effect {
        case let effect as UIGlassEffect:
            environment.isPressed = (view as? UIVisualEffectView)?._isPressed == true
            let glass = (effect._style == .clear ? Glass.clear : .regular).tint(effect.tintColor.map { Color(uiColor: $0) }).interactive(effect.isInteractive)
            // Nothing said of its corners, glass is a capsule.
            let path = isRound || view.cornerConfiguration != ._none ? corners.path(in: box) : Capsule().path(in: box)
            draw(path, GlassStyle(glass: glass)._resolve(in: environment), box, &pass, purpose: purpose)
            if first < pass.elements.count, pass.elements[first].elementClass == "LiquidGlassView" { pass.elements[first].glass = GlassTag() }
        case let effect as UIBlurEffect:
            let (material, scheme) = effect._style.look
            if let scheme { environment.colorScheme = scheme }
            draw(corners.path(in: box), material._resolve(in: environment), box, &pass, purpose: purpose)
        default: return
        }
        // Given to the view in an animation, it comes with it; taken away in one, it goes so. Else it is there at once.
        for index in pass.elements.indices[first...] {
            pass.elements[index].entering["opacity"] = .number(0)
            let leaving = Element.Leaving(attributes: ["opacity": .number(0)], animation: .linear(duration: 0), owner: self)
            pass.elements[index].leaving = leaving
            pass.ghosts?.mayLeave[pass.elements[index].id] = leaving
        }
    }

    /// What a screen reader is told of a view.
    private func describe(_ view: UIView, _ pass: inout RenderPass) {
        let last = pass.elements.count - 1
        if view.accessibilityElementsHidden { return pass.elements[last].attributes["accessibilityNavigation"] = .string("ignored") }
        if let identifier = view.accessibilityIdentifier { pass.elements[last].attributes["accessibilityId"] = .string(identifier) }
        // A label reads its own text, as long as nothing else is said of it.
        if let label = view as? UILabel {
            guard label.isAccessibilityElement else { return pass.elements[last].attributes["accessibilityNavigation"] = .string("ignored") }
            if label.accessibilityLabel == label.text, label.accessibilityTraits == .staticText, label.accessibilityValue == nil, label.accessibilityHint == nil { return }
        } else if !view.isAccessibilityElement { return }
        let traits = view.accessibilityTraits
        var said: [String: AttributeValue] = ["accessibilityNavigation": .string("leaf"), "accessibilityCategory": .string(AccessibilityTraits(traits).category ?? "view")], details = SpokenDetails()
        for (name, text) in [("accessibilityLabel", view.accessibilityLabel), ("accessibilityValue", view.accessibilityValue), ("accessibilityHint", view.accessibilityHint)] { if let text { said[name] = .string(text) } }
        if traits.contains(.selected) { said["accessibilityStateSelected"] = .bool(true) }
        if traits.contains(.notEnabled) { said["accessibilityStateDisabled"] = .bool(true) }
        details.marks = AccessibilityTraits(traits).marks
        if traits.contains(.allowsDirectInteraction) { details.directTouch = [] }
        if traits.contains(.adjustable) {
            details.adjust = { [weak view] direction in
                switch direction { case .increment: view?.accessibilityIncrement(); case .decrement: view?.accessibilityDecrement(); @unknown default: break }
            }
        }
        pass.elements[last].attributes.merge(said) { $1 }
        pass.elements[last].details.add(details)
    }

    private func show(_ layer: CALayer, _ pass: inout RenderPass) {
        guard !layer.isHidden else { return }
        // A finger goes through it to the view.
        var attributes: [String: AttributeValue] = ["opacity": .number(Double(layer.opacity)), "touchEnabled": .bool(false)]
        if let color = layer.backgroundColor { attributes["background"] = .string(Color(cgColor: color).resolved(in: node.environment).css) }
        if layer.cornerRadius > 0 { attributes["borderRadius"] = .number(Double(layer.cornerRadius)) }
        if layer.borderWidth > 0 {
            attributes["borderWidth"] = .number(Double(layer.borderWidth))
            attributes["borderColor"] = .string(Color(cgColor: layer.borderColor ?? UIColor.black.cgColor).resolved(in: node.environment).css)
        }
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
    private let hosted: HostedView
    init(_ root: AnyView) {
        hosted = HostedView(root)
        super.init(frame: .zero)
        _host = hosted
    }
    func become(_ root: AnyView) { hosted.become(root) }
    func item(in owner: _ViewNode) -> LayoutItem { hosted.item(in: owner, owner.environment) }
    func render(in owner: _ViewNode, _ size: CGSize, _ pass: inout RenderPass) {
        let proposal = ProposedViewSize(size), item = item(in: owner), content = item.measure(proposal)
        // In it the language goes its own way again.
        pass.add(item.elementID("hosted"), "view", CGRect(origin: .zero, size: size), isRightToLeft: owner.environment.layoutDirection == .rightToLeft) {
            item.render(CGRect(origin: CGPoint(x: (size.width - content.width) / 2, y: (size.height - content.height) / 2), size: content), proposal, &$0)
        }
    }
    override func sizeThatFits(_ size: CGSize) -> CGSize { hosted.known?.measure(ProposedViewSize(size)) ?? .zero }
}

/// Insets that count from the left, in whichever direction the language goes.
private struct AddedSafeArea: ViewModifier {
    let insets: UIEdgeInsets
    @Environment(\.layoutDirection) private var direction
    func body(content: Content) -> some View {
        let isMirrored = direction == .rightToLeft
        content.safeAreaPadding(EdgeInsets(top: insets.top, leading: isMirrored ? insets.right : insets.left, bottom: insets.bottom, trailing: isMirrored ? insets.left : insets.right))
    }
}

/// A controller that shows a SwiftUI view, among others that show `UIView`s.
open class UIHostingController<Content: View>: UIViewController {
    public init(rootView: Content) {
        self.rootView = rootView
        super.init()
    }
    open var rootView: Content { didSet { changed() } }
    /// The view that it shows has them in its safe area.
    open override var additionalSafeAreaInsets: UIEdgeInsets { didSet { if additionalSafeAreaInsets != oldValue { changed() } } }
    private func changed() { (viewIfLoaded as? HostingView)?.become(whole) }
    private var whole: AnyView { AnyView(rootView.modifier(AddedSafeArea(insets: additionalSafeAreaInsets))) }
    open override func loadView() { view = HostingView(whole) }
    /// How large the view is in that room, once it is on the screen.
    open func sizeThatFits(in size: CGSize) -> CGSize { view.sizeThatFits(size) }
}

extension UIBlurEffect.Style {
    /// As dense as the material of that name, and light or dark whatever is around where the name says so.
    var look: (Material, ColorScheme?) {
        switch self {
        case .extraLight: (.thick, .light)
        case .light: (.thin, .light)
        case .dark: (.regular, .dark)
        case .extraDark: (.thick, .dark)
        case .regular: (.regular, nil)
        case .prominent: (.thick, nil)
        case .systemUltraThinMaterial: (.ultraThin, nil)
        case .systemThinMaterial: (.thin, nil)
        case .systemMaterial: (.regular, nil)
        case .systemThickMaterial: (.thick, nil)
        case .systemChromeMaterial: (.bar, nil)
        case .systemUltraThinMaterialLight: (.ultraThin, .light)
        case .systemThinMaterialLight: (.thin, .light)
        case .systemMaterialLight: (.regular, .light)
        case .systemThickMaterialLight: (.thick, .light)
        case .systemChromeMaterialLight: (.bar, .light)
        case .systemUltraThinMaterialDark: (.ultraThin, .dark)
        case .systemThinMaterialDark: (.thin, .dark)
        case .systemMaterialDark: (.regular, .dark)
        case .systemThickMaterialDark: (.thick, .dark)
        case .systemChromeMaterialDark: (.bar, .dark)
        }
    }
}
