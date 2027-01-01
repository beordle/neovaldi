import CoreGraphics

/// A method that is called by its name in Objective-C. There is none here, so it holds the method itself:
/// `Selector(Coordinator.handleTap(_:))` in place of `#selector`.
public struct Selector {
    let call: @MainActor (Any, [Any?]) -> Void
    public init<Target, Sender>(_ method: @escaping @MainActor (Target) -> (Sender) -> Void) {
        call = { target, given in
            guard let target = target as? Target, let sender = given[0] as? Sender else { return }
            method(target)(sender)
        }
    }
    /// One that is told what came of something, such as `image(_:didFinishSavingWithError:contextInfo:)`.
    public init<Target, Thing, Failure, Context>(_ method: @escaping @MainActor (Target) -> (Thing, Failure, Context) -> Void) {
        call = { target, given in
            // Either kind of pointer is the same thing for Objective-C, which also gives none where a method does not expect that: here that is one to nowhere.
            let pointer = given[2] as? UnsafeMutableRawPointer
            let context = given[2] as? Context ?? UnsafeRawPointer(pointer) as? Context ?? UnsafeRawPointer(bitPattern: 1) as? Context ?? UnsafeMutableRawPointer(bitPattern: 1) as? Context
            guard let target = target as? Target, let thing = given[0] as? Thing, let failure = given[1] as? Failure, let context else { return }
            method(target)(thing, failure, context)
        }
    }
}

@MainActor public protocol UIGestureRecognizerDelegate: AnyObject {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool
}
// Both are optional in Objective-C.
extension UIGestureRecognizerDelegate {
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { true }
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { false }
}

/// The fingers on a view, in its coordinates, and when they were there.
public struct _Touches {
    public enum Phase { case began, changed, ended, cancelled }
    public var phase: Phase
    public var points: [CGPoint]
    public var time: Double
    public init(_ phase: Phase, _ points: [CGPoint], time: Double) {
        self.phase = phase
        self.points = points
        self.time = time
    }
}

@preconcurrency @MainActor open class UIGestureRecognizer: NSObject {
    public enum State: Int, Sendable {
        case possible, began, changed, ended, cancelled, failed
        public static let recognized: State = .ended
    }
    private weak var target: AnyObject?
    private let action: Selector?
    public init(target: Any?, action: Selector?) {
        self.target = target as AnyObject?
        self.action = action
    }
    open internal(set) var state = State.possible
    public weak var delegate: (any UIGestureRecognizerDelegate)?
    public var isEnabled = true
    public internal(set) weak var view: UIView?
    private var others: [ObjectIdentifier: () -> UIGestureRecognizer?] = [:]
    /// Waits with beginning until the other one is out.
    public func require(toFail otherGestureRecognizer: UIGestureRecognizer) {
        others[ObjectIdentifier(otherGestureRecognizer)] = { [weak otherGestureRecognizer] in otherGestureRecognizer }
    }
    /// In `view`, which is this recognizer's own or a view above it, or in the window.
    open func location(in view: UIView?) -> CGPoint {
        var point = middle, place = self.view
        if view == nil, let corner = place?._windowCorner { return CGPoint(x: point.x + corner.x, y: point.y + corner.y) }
        while let here = place, here !== view, here.superview != nil {
            point = CGPoint(x: point.x + here.frame.minX, y: point.y + here.frame.minY)
            place = here.superview
        }
        return point
    }

    /// Where the fingers are, or were last.
    private(set) var points: [CGPoint] = []
    private(set) var startPoints: [CGPoint] = []
    private(set) var time = 0.0
    var middle: CGPoint { Self.middle(points) }
    static func middle(_ points: [CGPoint]) -> CGPoint {
        guard !points.isEmpty else { return .zero }
        return CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count), y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
    }

    /// What a recognizer makes of the touches: called with every change until it is out.
    func follow(_ touches: _Touches) {}
    /// Everything about the touches that were.
    open func reset() {}

    final func take(_ touches: _Touches) {
        if touches.phase == .began {
            startPoints = touches.points
            state = .possible
            reset()
        }
        time = touches.time
        // The last finger is said to be where it left.
        if !touches.points.isEmpty { points = touches.points }
        guard isEnabled, !isOut else { return }
        if touches.phase == .cancelled { finish(.cancelled) } else { follow(touches) }
    }

    /// Whether it has what it looks for, and waits for its turn.
    private(set) var isReady = false
    final func want() { isReady = true }
    final func become(_ state: State) {
        self.state = state
        if let target, let action { action.call(target, [self]) }
        _changed()
    }
    /// For a recognizer that acts by itself.
    open func _changed() {}
    /// The end of one that began; one that did not is out without a word.
    final func finish(_ state: State) {
        isReady = false
        if self.state == .began || self.state == .changed { become(state) } else { self.state = .failed }
    }
    final var isOut: Bool { state == .failed || state == .cancelled || state == .ended }
    final var isUnderway: Bool { state == .began || state == .changed }
    /// Begins if nothing it waits for may still come. Returns whether anything came of it.
    final func beginIfFree(among all: [UIGestureRecognizer]) -> Bool {
        guard isReady, !isOut else { return false }
        for other in others.values.compactMap({ $0() }) where other.isEnabled && other.view != nil {
            if other.isUnderway { finish(.failed); return true }
            if !other.isOut { return false }
        }
        isReady = false
        let rivals = all.filter { $0 !== self && $0.isUnderway && !goesTogether(with: $0) }
        guard rivals.isEmpty, delegate?.gestureRecognizerShouldBegin(self) ?? true else {
            state = .failed
            return true
        }
        begin()
        return true
    }
    func begin() { become(.began) }
    final func goesTogether(with other: UIGestureRecognizer) -> Bool {
        delegate?.gestureRecognizer(self, shouldRecognizeSimultaneouslyWith: other) ?? false
            || other.delegate?.gestureRecognizer(other, shouldRecognizeSimultaneouslyWith: self) ?? false
    }
}

open class UITapGestureRecognizer: UIGestureRecognizer {
    public var numberOfTapsRequired = 1
    private var taps = 0, last = (time: 0.0, point: CGPoint.zero), start = 0.0
    override func follow(_ touches: _Touches) {
        let point = middle
        if touches.phase == .began {
            start = touches.time
            // A tap elsewhere, or long after the one before, is a first one.
            if touches.time - last.time > 0.35 || hypot(point.x - last.point.x, point.y - last.point.y) > 45 { taps = 0 }
        }
        if touches.points.count > 1 || hypot(point.x - startPoints[0].x, point.y - startPoints[0].y) > 10 || touches.time - start > 0.75 {
            taps = 0
            return finish(.failed)
        }
        guard touches.phase == .ended else { return }
        taps += 1
        last = (touches.time, point)
        guard taps >= numberOfTapsRequired else { return finish(.failed) }
        taps = 0
        want()
    }
    override func begin() { become(.ended) }
}

open class UIPanGestureRecognizer: UIGestureRecognizer {
    public var minimumNumberOfTouches = 1, maximumNumberOfTouches = Int.max
    /// Where the fingers would have been at the start, had there been as many as there are now.
    private var origin = CGPoint.zero
    private var count = 0
    private var track: [(time: Double, point: CGPoint)] = []

    public func translation(in view: UIView?) -> CGPoint { CGPoint(x: middle.x - origin.x, y: middle.y - origin.y) }
    /// In points per second.
    public func velocity(in view: UIView?) -> CGPoint {
        guard let first = track.first, let last = track.last, last.time - first.time > 0.001 else { return .zero }
        let seconds = CGFloat(last.time - first.time)
        return CGPoint(x: (last.point.x - first.point.x) / seconds, y: (last.point.y - first.point.y) / seconds)
    }

    override func follow(_ touches: _Touches) {
        let before = translationBefore
        if touches.phase == .began || touches.points.count != count, !touches.points.isEmpty {
            // Another finger does not move what is dragged.
            origin = touches.phase == .began ? middle : CGPoint(x: middle.x - before.x, y: middle.y - before.y)
            count = touches.points.count
            track = []
        }
        track = track.filter { touches.time - $0.time < 0.1 } + [(touches.time, middle)]
        translationBefore = translation(in: nil)
        if touches.phase == .ended { return finish(.ended) }
        if count > maximumNumberOfTouches { return finish(isUnderway ? .ended : .failed) }
        if isUnderway { return become(.changed) }
        let moved = translation(in: nil)
        if count >= minimumNumberOfTouches, hypot(moved.x, moved.y) > 10 || (count > 1 && touches.phase == .changed) { want() }
    }
    private var translationBefore = CGPoint.zero
    open override func reset() {
        count = 0
        track = []
        translationBefore = .zero
    }
    /// How far the first two fingers are apart; nil with one.
    public var _spread: CGFloat? { points.count > 1 ? hypot(points[0].x - points[1].x, points[0].y - points[1].y) : nil }
    public var _numberOfTouches: Int { points.count }
}

/// Hands the touches on a view to its recognizers, and to those of the views above it.
@preconcurrency @MainActor public final class _TouchDispatcher {
    private var recognizers: [UIGestureRecognizer] = []
    /// The recognizers with where their view lies in the one that the touches are in.
    private var offsets: [ObjectIdentifier: CGPoint] = [:]
    public init() {}

    public func dispatch(_ touches: _Touches, in root: UIView) {
        if touches.phase == .began {
            recognizers = []
            offsets = [:]
            if let point = touches.points.first { collect(root, point, .zero) }
        }
        for recognizer in recognizers {
            let offset = offsets[ObjectIdentifier(recognizer)]!
            recognizer.take(_Touches(touches.phase, touches.points.map { CGPoint(x: $0.x - offset.x, y: $0.y - offset.y) }, time: touches.time))
        }
        // Whether one begins may hang on another that goes out in the same turn.
        while let next = recognizers.first(where: { $0.beginIfFree(among: recognizers) }) {
            guard next.state != .failed else { continue }
            for other in recognizers where other !== next && !other.isOut && !other.isUnderway && !next.goesTogether(with: other) && next.state == .began { other.finish(.failed) }
        }
    }

    /// The view that is hit comes first, then the ones that it is in.
    @discardableResult private func collect(_ view: UIView, _ point: CGPoint, _ offset: CGPoint) -> Bool {
        guard view.isUserInteractionEnabled, !view.isHidden, view.alpha > 0.01, view.bounds.contains(point) else { return false }
        for child in view.subviews.reversed()
        where collect(child, CGPoint(x: point.x - child.frame.minX, y: point.y - child.frame.minY), CGPoint(x: offset.x + child.frame.minX, y: offset.y + child.frame.minY)) { break }
        for recognizer in view.gestureRecognizers ?? [] {
            recognizers.append(recognizer)
            offsets[ObjectIdentifier(recognizer)] = offset
        }
        return true
    }
}
