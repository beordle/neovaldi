import Foundation

/// Where in the window something can be let go of.
@MainActor protocol DropReceiver: AnyObject {
    func canTake(_ info: DropInfo) -> Bool
    func entered(_ info: DropInfo)
    /// What would happen, were it let go of here; nil for what it said last.
    func moved(_ info: DropInfo) -> DropOperation?
    func exited(_ info: DropInfo)
    func take(_ info: DropInfo) -> Bool
}

/// The things that a finger carries through the window, one lot at a time.
@MainActor final class Drags {
    struct Target {
        let receiver: any DropReceiver
        let place: WindowPlace
        let size: CGSize
        @MainActor var frame: CGRect { CGRect(origin: place.now, size: size) }
    }
    /// The latest is the one on top. Gathered with each layout.
    var targets: [Target] = []
    private(set) var current: Drag?
    private unowned let graph: ViewGraph
    init(_ graph: ViewGraph) { self.graph = graph }

    @MainActor final class Drag {
        let id = UUID()
        let providers: [NSItemProvider], items: [AnyHashable], allowed: DropOperation.Set
        let source: _ViewNode
        /// How it looks, and how large that is where that is known.
        let preview: any View, size: CGSize?
        let start: CGPoint
        /// From the finger to the middle of what it carries.
        let grip: CGSize
        fileprivate(set) var location: CGPoint
        fileprivate(set) var target: Target?
        fileprivate(set) var operation = DropOperation.cancel
        fileprivate var refused: Set<ObjectIdentifier> = []
        let tell: (DragSession.Phase) -> Void
        fileprivate let side = SideView(), badge = SideView()
        init(providers: [NSItemProvider], items: [AnyHashable], allowed: DropOperation.Set, source: _ViewNode, preview: any View, size: CGSize?, start: CGPoint, grip: CGSize, tell: @escaping (DragSession.Phase) -> Void) {
            (self.providers, self.items, self.allowed, self.source, self.preview, self.size) = (providers, items, allowed, source, preview, size)
            (self.start, self.grip, self.tell, location) = (start, grip, tell, start)
        }
        /// As the target sees it, from its own corner.
        func info(in frame: CGRect, _ phase: DropSession.Phase = .active) -> DropInfo {
            DropInfo(location: CGPoint(x: location.x - frame.minX, y: location.y - frame.minY), drag: self, size: frame.size, phase: phase)
        }
    }

    func begin(_ drag: Drag) {
        end(cancels: true)
        current = drag
        drag.tell(.initial)
        move(to: drag.start)
    }
    func move(to location: CGPoint) {
        guard let drag = current else { return }
        drag.location = location
        let target = targets.last { target in
            let frame = target.frame, id = ObjectIdentifier(target.receiver)
            guard frame.contains(location), target.place.isShown(at: location), !drag.refused.contains(id) else { return false }
            // Asked once for each lot, and not again of the one that it is over.
            if drag.target?.receiver === target.receiver || target.receiver.canTake(drag.info(in: frame, .entering)) { return true }
            drag.refused.insert(id)
            return false
        }
        var last = drag.operation
        if target?.receiver !== drag.target?.receiver {
            leave(drag)
            last = .copy
            if let target { target.receiver.entered(drag.info(in: target.frame, .entering)) }
        }
        drag.target = target
        drag.operation = target.map { $0.receiver.moved(drag.info(in: $0.frame)) ?? last } ?? .cancel
        drag.tell(.active)
        show()
    }
    private func leave(_ drag: Drag) {
        if let target = drag.target { target.receiver.exited(drag.info(in: target.frame, .exiting)) }
        drag.target = nil
    }
    /// The finger let go, or nothing is carried any more.
    func end(cancels: Bool = false) {
        guard let drag = current else { return }
        let takes = !cancels && drag.operation != .cancel && drag.operation != .forbidden
        drag.tell(.ending(takes ? drag.operation : .cancel))
        if takes, let target = drag.target, target.receiver.take(drag.info(in: target.frame, .ended(drag.operation))) {
            drag.tell(.ended(drag.operation))
            remove(drag)
        } else {
            leave(drag)
            drag.tell(.ended(.cancel))
            // It goes back to where it was taken from.
            withAnimation(.easeOut(duration: 0.25)) {
                drag.location = drag.start
                graph.animation = Transaction.current.animation
                show()
            }
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 260_000_000)
                self?.remove(drag)
            }
        }
    }
    private func remove(_ drag: Drag) {
        drag.side.unmount()
        drag.badge.unmount()
        guard current === drag else { return }
        current = nil
        show()
    }
    func sourceWent(_ node: _ViewNode) { if let current, current.source === node { end(cancels: true); remove(current) } }
    private func show() {
        graph.invalidateLayout()
        graph.backend.requestUpdate()
    }

    /// What is carried, over everything else. No finger meets it, and nobody reads it.
    func render(_ pass: inout RenderPass) {
        guard let drag = current, drag.source.isMounted else { return }
        let proposal = ProposedViewSize(width: drag.size?.width, height: drag.size?.height)
        let item = drag.side.item(drag.preview, .center, drag.source), size = item.measure(proposal), id = item.elementID("drag")
        let frame = CGRect(x: drag.location.x + drag.grip.width - size.width / 2, y: drag.location.y + drag.grip.height - size.height / 2, width: size.width, height: size.height)
        pass.add(id, "view", frame, ["touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored"), "opacity": .number(0.9), "scaleX": .number(1.05), "scaleY": .number(1.05)],
                 entering: ["scaleX": .number(1), "scaleY": .number(1), "opacity": .number(1)]) { inside in
            item.render(CGRect(origin: .zero, size: size), proposal, &inside)
            // That there will be another one of it is said at its corner.
            if drag.operation == .copy {
                let badge = drag.badge.item(Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Color.green), .center, drag.source), room = badge.measure(.unspecified)
                badge.render(CGRect(x: size.width - room.width * 0.6, y: -room.height * 0.4, width: room.width, height: room.height), .unspecified, &inside)
            }
        }
        pass.elements[pass.elements.count - 1].castShadow(Shadow(x: 0, y: 4, radius: 12, color: "rgba(0, 0, 0, 0.25)"))
    }
}
