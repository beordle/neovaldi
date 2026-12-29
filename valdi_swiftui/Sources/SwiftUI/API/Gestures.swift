import Foundation

@MainActor @preconcurrency public protocol Gesture<Value> {
    associatedtype Value
    /// The callbacks of the element that the gesture is on.
    func _handlers(_ changed: ((Value) -> Void)?, _ ended: ((Value) -> Void)?) -> _GestureHandlers
}
public struct _GestureHandlers { var handlers: [String: Element.Handler] }

public struct _GestureAction<Base: Gesture>: Gesture {
    let base: Base
    var changed: ((Base.Value) -> Void)?
    var ended: ((Base.Value) -> Void)?
    public func _handlers(_ changed: ((Base.Value) -> Void)?, _ ended: ((Base.Value) -> Void)?) -> _GestureHandlers {
        func both(_ a: ((Base.Value) -> Void)?, _ b: ((Base.Value) -> Void)?) -> ((Base.Value) -> Void)? {
            guard let a, let b else { return a ?? b }
            return { a($0); b($0) }
        }
        return base._handlers(both(self.changed, changed), both(self.ended, ended))
    }
}
extension Gesture {
    public func onChanged(_ action: @escaping (Value) -> Void) -> _GestureAction<Self> where Value: Equatable { _GestureAction(base: self, changed: action) }
    public func onEnded(_ action: @escaping (Value) -> Void) -> _GestureAction<Self> { _GestureAction(base: self, ended: action) }
}

public struct TapGesture: Gesture {
    public typealias Value = Void
    public init(count: Int = 1) { self.count = count }
    let count: Int
    public func _handlers(_ changed: ((Value) -> Void)?, _ ended: ((Value) -> Void)?) -> _GestureHandlers {
        _GestureHandlers(handlers: [count > 1 ? "onDoubleTap" : "onTap": { _ in ended?(()) }])
    }
}

public struct DragGesture: Gesture {
    public struct Value: Equatable, Sendable {
        public var location: CGPoint
        public var startLocation: CGPoint
        public var translation: CGSize { CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y) }
    }
    let minimumDistance: CGFloat
    public init(minimumDistance: CGFloat = 10) { self.minimumDistance = minimumDistance }
    public func _handlers(_ changed: ((Value) -> Void)?, _ ended: ((Value) -> Void)?) -> _GestureHandlers {
        // One without a distance begins with the touch itself.
        let isTouch = minimumDistance <= 0
        return _GestureHandlers(handlers: [isTouch ? "onTouch" : "onDrag": { event in
            let location = event.location
            let start = isTouch ? DragStart.start(event) : CGPoint(x: location.x - event.number("deltaX"), y: location.y - event.number("deltaY"))
            let value = Value(location: location, startLocation: start)
            if event.state == 2 { ended?(value) } else { changed?(value) }
        }])
    }
}
@MainActor private enum DragStart {
    private static var point = CGPoint.zero
    /// There is one touch at a time: where it began is where the last one that started did.
    static func start(_ event: ElementEvent) -> CGPoint {
        if event.state == 0 { point = event.location }
        return point
    }
}

/// How much larger two fingers made what they are on.
public struct MagnificationGesture: Gesture {
    public typealias Value = CGFloat
    private let minimumScaleDelta: CGFloat
    public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }
    public func _handlers(_ changed: ((Value) -> Void)?, _ ended: ((Value) -> Void)?) -> _GestureHandlers {
        let least = minimumScaleDelta
        return _GestureHandlers(handlers: ["onPinch": { event in
            let scale = CGFloat(event.number("scale"))
            if event.state == 2 { ended?(scale) } else if abs(scale - 1) >= least { changed?(scale) }
        }])
    }
}

struct GestureModifier: PrimitiveModifier {
    let handlers: @MainActor () -> [String: Element.Handler]
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { GestureItem(self, inner, node) }
}
@MainActor private final class GestureItem: ModifierItem<GestureModifier> {
    /// What is out of use does nothing, but still keeps a touch from what lies behind it. What it is in still hears a tap.
    private static let outOfUse: Element.Handler = { _ in }
    /// The gestures that last, and those of them that have begun: they hear their end also when the view went out of use meanwhile.
    private static let lasting: Set = ["onTouch", "onDrag", "onPinch"]
    private var begun: Set<String> = []
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let isEnabled = node.environment.isEnabled, all = modifier.handlers()
        var handlers: [String: Element.Handler] = [:]
        for (name, handler) in all where isEnabled || begun.contains(name) {
            handlers[name] = { [weak self] event in
                if Self.lasting.contains(name), let self {
                    let wasOn = event.state == 2 ? begun.remove(name) != nil : begun.contains(name)
                    if isEnabled { if event.state != 2 { begun.insert(name) } } else if event.state != 2 || !wasOn { return }
                }
                var event = event
                event.size = frame.size
                ElementEvent.handled = event
                defer { ElementEvent.handled = nil }
                handler(event)
            }
        }
        if !isEnabled, !all.isEmpty, handlers["onTouch"] == nil { handlers["onTouch"] = Self.outOfUse }
        wrap(frame, proposal, &pass, [:], handlers: handlers)
    }
}

extension View {
    nonisolated public func gesture<T: Gesture>(_ gesture: T) -> some View {
        let gesture = UncheckedBox(gesture)
        return modifier(GestureModifier { gesture.value._handlers(nil, nil).handlers })
    }
    nonisolated public func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> some View {
        modifier(GestureModifier { [count > 1 ? "onDoubleTap" : "onTap": { _ in action() }] })
    }
    nonisolated public func onLongPressGesture(perform action: @escaping () -> Void) -> some View {
        modifier(GestureModifier { ["onLongPress": { event in if event.state == 0 { action() } }] })
    }
}
