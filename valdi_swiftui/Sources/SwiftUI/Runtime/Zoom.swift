import Foundation

/// The views that pages grow out of, and which of them have one now.
@MainActor final class ZoomSources {
    struct Source { let place: WindowPlace; let look: _MatchedTransitionSourceLook; let environment: EnvironmentValues }
    private var sources: [MatchKey: (item: ObjectIdentifier, source: Source)] = [:]
    private var opened: [ObjectIdentifier: Set<MatchKey>] = [:]

    func put(_ key: MatchKey, _ item: LayoutItem, _ place: WindowPlace, _ look: _MatchedTransitionSourceLook, _ environment: EnvironmentValues) {
        sources[key] = (ObjectIdentifier(item), Source(place: place, look: look, environment: environment))
    }
    func leave(_ key: MatchKey, _ item: LayoutItem) { if sources[key]?.item == ObjectIdentifier(item) { sources[key] = nil } }
    /// Nil for one that is not there, or that nobody sees: scrolled away.
    func source(_ key: MatchKey) -> Source? {
        guard let source = sources[key]?.source else { return nil }
        let frame = source.place.now.frame
        return frame.width > 0 && frame.height > 0 && source.place.isShown(at: CGPoint(x: frame.midX, y: frame.midY)) ? source : nil
    }
    func isOpen(_ key: MatchKey) -> Bool { opened.values.contains { $0.contains(key) } }
    /// Returns whether that is another set than before.
    @discardableResult func open(_ keys: Set<MatchKey>, by owner: LayoutItem) -> Bool {
        let before = opened[ObjectIdentifier(owner)] ?? []
        opened[ObjectIdentifier(owner)] = keys.isEmpty ? nil : keys
        return before != keys
    }
}

/// Between a view and the page that grows out of it. The page is as much smaller as the view is, cut to the view's shape, with its top at the top of that;
/// so it covers the shape all the way, whatever the two look like.
struct ZoomFlight {
    static let animation = Animation.spring(duration: 0.42, bounce: 0)
    /// The page is there at once and the view under it goes then; on the way back the view is there first, and the page fades over it at the end.
    static let show = Animation.easeOut(duration: 0.14), leave = Animation.linear(duration: 0.01).delay(0.14)
    static let fade = Animation.easeIn(duration: 0.14).delay(0.24), back = Animation.linear(duration: 0.01).delay(0.2)

    /// How far from rest the shape, and what is in it, are at the other end.
    let shape, content: [String: AttributeValue]
    @MainActor init(_ source: ZoomSources.Source?, _ frame: CGRect, _ window: Coordinates) {
        guard let source, frame.width > 0, frame.height > 0 else {
            // It is gone, or nobody sees it: from a little farther, and back there.
            (shape, content) = (["scaleX": .number(0.85), "scaleY": .number(0.85), "opacity": .number(0), "translationX": .number(0), "translationY": .number(0), "borderRadius": .number(40)], [:])
            return
        }
        let there = window.inside(source.place.now.frame), scale = Double(max(there.width / frame.width, there.height / frame.height)), look = source.look
        var shape: [String: AttributeValue] = ["left": .number(there.minX), "top": .number(there.minY), "width": .number(there.width), "height": .number(there.height), "borderRadius": .number(Double(look.corner ?? 0)),
                                               "translationX": .number(0), "translationY": .number(0), "scaleX": .number(1), "scaleY": .number(1)]
        if let shadow = look.shadow { shape["boxShadow"] = .string("\(shadow.x) \(shadow.y) \(shadow.radius * 2) \(shadow.color.resolved(in: source.environment).css)") }
        if let background = look.background { shape["background"] = .string(background.resolved(in: source.environment).css) }
        self.shape = shape
        // The engine scales about the middle, and shifts to the right.
        content = ["scaleX": .number(scale), "scaleY": .number(scale), "translationX": .number((window.isMirrored ? -1 : 1) * Double(there.width - frame.width) / 2), "translationY": .number((scale - 1) * Double(frame.height) / 2)]
    }
}
/// How a finger pulls it away: it follows, and gets smaller the farther it is.
struct ZoomPull: Equatable {
    var way = CGSize.zero
    func attributes(_ size: CGSize) -> [String: AttributeValue] {
        let far = hypot(way.width, way.height), scale = Double(max(1 - far / max(size.width + size.height, 1), 0.5))
        return ["translationX": .number(Double(way.width)), "translationY": .number(Double(way.height)), "scaleX": .number(scale), "scaleY": .number(scale), "borderRadius": .number(Double(min(far, 40)))]
    }
    /// What becomes of a pull with this event: nothing, before it is one to the right or down; and at its end whether it goes on.
    @MainActor static func after(_ event: ElementEvent, _ pull: ZoomPull?, _ size: CGSize) -> (pull: ZoomPull?, ends: Bool, goes: Bool) {
        let x = CGFloat(event.number("deltaX")), y = CGFloat(event.number("deltaY"))
        if pull == nil, event.state != 0 || max(x, y) <= 0 || max(x, y) < max(-x, -y) { return (nil, false, false) }
        if event.state != 2 { return (ZoomPull(way: CGSize(width: x, height: y)), false, false) }
        return (nil, true, x + CGFloat(event.number("velocityX")) * 0.15 > size.width / 3 || y + CGFloat(event.number("velocityY")) * 0.15 > size.height / 4)
    }
}
extension RenderPass {
    /// Adds what grows out of a view and goes back into it. What `ground` says is behind the content, and fades with it.
    @MainActor mutating func addZoomed(_ item: LayoutItem, _ frame: CGRect, corner: CGFloat = 0, _ key: MatchKey, _ pull: ZoomPull?, _ attributes: [String: AttributeValue] = [:], ground: [String: AttributeValue] = [:],
                                       handlers: [String: Element.Handler] = [:], owner: AnyObject, _ children: (inout RenderPass) -> Void) {
        let zooms = item.graph.zooms, window = window, content = item.elementID("zoomed content"), fading = item.elementID("zoomed"), flight = ZoomFlight(zooms.source(key), frame, window), outer = transaction, own = CGRect(origin: .zero, size: frame.size)
        var shape = attributes
        shape.merge(["borderRadius": .number(Double(corner)), "slowClipping": .bool(true)]) { $1 }
        if let pull { shape.merge(pull.attributes(frame.size)) { $1 } }
        // It has the shadow of the view all along: where it fills the window nobody sees that.
        for name in ["boxShadow", "background"] { if let value = flight.shape[name] { shape[name] = value } }
        var leaving = Element.Leaving(attributes: [:], animation: ZoomFlight.animation, owner: owner)
        leaving.late = { [weak zooms] in
            // Where the view is by then.
            let flight = ZoomFlight(zooms?.source(key), frame, window)
            return (flight.shape, [content: (flight.content, nil), fading: (flight.content.isEmpty ? [:] : ["opacity": .number(0)], ZoomFlight.fade)])
        }
        add(item.elementID("zoom"), "view", frame, shape, handlers: handlers, entering: flight.shape, leaving: leaving) { shown in
            if outer.animation != nil { shown.transaction.animation = ZoomFlight.show }
            shown.add(fading, "view", own, ground, entering: ["opacity": .number(0)]) { inside in
                inside.transaction = outer
                inside.add(content, "view", own, [:], entering: flight.content, children: children)
            }
        }
    }
}
