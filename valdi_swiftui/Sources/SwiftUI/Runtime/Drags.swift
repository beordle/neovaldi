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
        /// Where the finger is, as the state of a view: a change of it may be animated, after those that were not.
        fileprivate let place: Location<CGPoint>
        fileprivate(set) var location: CGPoint { get { place.read() } set { place.write(newValue) } }
        fileprivate(set) var target: Target?
        fileprivate(set) var operation = DropOperation.cancel
        /// What each place that was asked said of it.
        fileprivate var asked: [ObjectIdentifier: Bool] = [:]
        /// Whether it was lifted without a finger, and is let go of by the name of a place.
        let isByName: Bool
        /// Whether it goes back to where it was taken from.
        fileprivate var isReturning = false
        /// Whether who took it still makes what it wants of it.
        fileprivate var isLoading = false
        private let report: (DragSession.Phase, CGPoint) -> Void
        fileprivate let side = SideView(), badge = SideView()
        init(providers: [NSItemProvider], items: [AnyHashable], allowed: DropOperation.Set, source: _ViewNode, preview: any View, size: CGSize?, start: CGPoint, grip: CGSize, isByName: Bool = false, report: @escaping (DragSession.Phase, CGPoint) -> Void) {
            (self.providers, self.items, self.allowed, self.source, self.preview, self.size) = (providers, items, allowed, source, AnyView(preview).shadow(color: .black.opacity(0.25), radius: 12, y: 4), size)
            (self.start, self.grip, self.isByName, self.report, place) = (start, grip, isByName, report, Location(start))
        }
        fileprivate func tell(_ phase: DragSession.Phase) { report(phase, location) }
        /// Makes what the taker wants of it. The source hears when that is done; where nothing is to be made, right after the end.
        func load(_ make: @escaping @MainActor () async -> Void) {
            isLoading = true
            Task { @MainActor in
                await make()
                isLoading = false
                tell(.dataTransferCompleted)
            }
        }
        /// As the target sees it, from its own corner.
        func info(in target: Target, _ phase: DropSession.Phase = .active) -> DropInfo {
            let place = target.place.now
            return DropInfo(location: place.coordinates.inside(location), drag: self, size: place.frame.size, phase: phase)
        }
    }

    func begin(_ drag: Drag) {
        end(cancels: true)
        // What is still on its way back makes room.
        if let current { remove(current) }
        current = drag
        drag.tell(.initial)
        move(to: drag.start)
    }
    /// Whether a place takes what is carried: asked once for each lot.
    private func isWanted(_ drag: Drag, by target: Target) -> Bool {
        let id = ObjectIdentifier(target.receiver)
        if let answer = drag.asked[id] { return answer }
        let answer = target.receiver.canTake(drag.info(in: target, .entering))
        drag.asked[id] = answer
        return answer
    }
    /// `named` is where it was sent by name: there also where the finger could not get to it.
    func move(to location: CGPoint, named: Target? = nil) {
        guard let drag = current else { return }
        drag.location = location
        let target = named.flatMap { isWanted(drag, by: $0) ? $0 : nil } ?? targets.last { $0.place.now.frame.contains(location) && $0.place.isShown(at: location) && isWanted(drag, by: $0) }
        var last = drag.operation
        if target?.receiver !== drag.target?.receiver {
            leave(drag)
            last = .copy
            if let target { target.receiver.entered(drag.info(in: target, .entering)) }
        }
        drag.target = target
        drag.operation = target.map { $0.receiver.moved(drag.info(in: $0)) ?? last } ?? .cancel
        drag.tell(.active)
        show()
    }

    // MARK: Without a finger

    private var named: Drag? { current.flatMap { $0.isByName && !$0.isReturning ? $0 : nil } }
    /// What a screen reader can have done to what is carried that way.
    func offers(_ target: Target) -> Bool { named.map { !$0.isLoading && isWanted($0, by: target) } ?? false }
    func letGo(on target: Target, at point: CGPoint) {
        guard named != nil else { return }
        move(to: point, named: target)
        end()
    }
    /// Puts back what is carried by name.
    var callOff: (() -> Void)? { named != nil ? { [unowned self] in end(cancels: true) } : nil }
    /// How the last of them went, for the one it was taken from.
    private var outcome: (source: ObjectIdentifier, isTaken: Bool)?
    func status(of source: _ViewNode) -> String? {
        let locale = source.environment.locale
        if let named, named.source === source { return locale.word("正在拖动，请选择放下的位置", "Dragging. Choose where to drop it.") }
        guard let outcome, outcome.source == ObjectIdentifier(source) else { return nil }
        return outcome.isTaken ? locale.word("已放下", "Dropped") : locale.word("已取消拖动", "Drag cancelled")
    }

    private func leave(_ drag: Drag) {
        if let target = drag.target { target.receiver.exited(drag.info(in: target, .exiting)) }
        drag.target = nil
    }
    /// The finger let go, or nothing is carried any more.
    func end(cancels: Bool = false) {
        guard let drag = current, !drag.isReturning else { return }
        let takes = !cancels && drag.operation != .cancel && drag.operation != .forbidden
        drag.tell(.ending(takes ? drag.operation : .cancel))
        let isTaken = takes && drag.target.map { $0.receiver.take(drag.info(in: $0, .ended(drag.operation))) } == true
        outcome = drag.isByName ? (ObjectIdentifier(drag.source), isTaken) : nil
        if isTaken {
            drag.tell(.ended(drag.operation))
            if !drag.isLoading { drag.tell(.dataTransferCompleted) }
            remove(drag)
        } else {
            drag.isReturning = true
            leave(drag)
            drag.tell(.ended(.cancel))
            // It goes back to where it was taken from.
            withAnimation(.easeOut(duration: 0.25)) { drag.location = drag.start }
            show()
            Task { [weak self, weak drag] in
                try? await Task.sleep(nanoseconds: 260_000_000)
                if let drag { self?.remove(drag) }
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
    func sourceWent(_ node: _ViewNode) {
        if outcome?.source == ObjectIdentifier(node) { outcome = nil }
        if let current, current.source === node { end(cancels: true); remove(current) }
    }
    private func show() {
        graph.invalidateLayout()
        graph.backend.requestUpdate()
    }

    /// What is carried, over everything else. No finger meets it, and nobody reads it.
    func render(_ pass: inout RenderPass) {
        guard let drag = current, drag.source.isMounted else { return }
        let proposal = ProposedViewSize(width: drag.size?.width, height: drag.size?.height)
        let item = drag.side.item(drag.preview, .center, drag.source), size = item.measure(proposal), id = item.elementID("drag")
        let location = graph.track(drag.source) { drag.location }
        // The finger is counted from the left.
        let frame = pass.window.inside(CGRect(x: location.x + drag.grip.width - size.width / 2, y: location.y + drag.grip.height - size.height / 2, width: size.width, height: size.height))
        pass.add(id, "view", frame, ["touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored"), "opacity": .number(0.9), "scaleX": .number(1.05), "scaleY": .number(1.05)],
                 entering: ["scaleX": .number(1), "scaleY": .number(1), "opacity": .number(1)]) { inside in
            item.render(CGRect(origin: .zero, size: size), proposal, &inside)
            // That there will be another one of it is said at its corner.
            if drag.operation == .copy {
                let badge = drag.badge.item(Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Color.green), .center, drag.source), room = badge.measure(.unspecified)
                badge.render(CGRect(x: size.width - room.width * 0.6, y: -room.height * 0.4, width: room.width, height: room.height), .unspecified, &inside)
            }
        }
    }
}
