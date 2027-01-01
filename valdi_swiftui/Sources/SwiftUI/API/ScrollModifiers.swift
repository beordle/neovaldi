import CoreGraphics
import Foundation

/// Where a scroll view was told to be.
enum ScrollRequest: Equatable { case id(AnyHashable, UnitPoint?), edge(Edge), point(x: CGFloat?, y: CGFloat?) }

/// What views around a scroll view say about it.
struct ScrollSettings {
    struct Position {
        let request: ScrollRequest?
        let anchor: UnitPoint?
        /// The user took hold of it, and which view lies at the anchor as it moves.
        let moved: (() -> Void)?
        let report: ((AnyHashable?) -> Void)?
    }
    struct Listener {
        var geometry: ((ScrollGeometry) -> Void)?
        var phase: ((ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void)?
        var visible: (([(id: AnyHashable, share: Double)]) -> Void)?
    }
    enum EdgeEffect { case automatic, soft, hard, hidden }
    var isEnabled = true, isClipDisabled = false
    var verticalIndicators = ScrollIndicatorVisibility.automatic, horizontalIndicators = ScrollIndicatorVisibility.automatic
    var verticalBounce = ScrollBounceBehavior.automatic, horizontalBounce = ScrollBounceBehavior.automatic
    var background = Visibility.automatic
    var keyboard = ScrollDismissesKeyboardMode.automatic
    var edgeEffects: [Edge: EdgeEffect] = [:]
    var anchors: [ScrollAnchorRole: UnitPoint] = [:]
    var behavior: (any ScrollTargetBehavior)?
    var position: Position?
    var listeners: [Listener] = []
    /// Whether the bars light up as it appears, and what they do so for when it changes.
    var flashesOnAppear = false, flashes: [UncheckedBox<any Equatable>] = []

    var paged: Bool { ((behavior as? AnyScrollTargetBehavior)?.base ?? behavior) is PagingScrollTargetBehavior }
    /// For the scroll views in the content of one.
    var inside: ScrollSettings {
        var settings = self
        (settings.anchors, settings.behavior, settings.position, settings.listeners) = ([:], nil, nil, [])
        return settings
    }
}
private enum ScrollKey: EnvironmentKey { static var defaultValue: ScrollSettings { ScrollSettings() } }
private enum RefreshKey: EnvironmentKey { static var defaultValue: RefreshAction? { nil } }
extension EnvironmentValues {
    var scroll: ScrollSettings { get { self[ScrollKey.self] } set { self[ScrollKey.self] = newValue } }
    public var isScrollEnabled: Bool { get { scroll.isEnabled } set { scroll.isEnabled = newValue } }
    public var verticalScrollIndicatorVisibility: ScrollIndicatorVisibility { get { scroll.verticalIndicators } set { scroll.verticalIndicators = newValue } }
    public var horizontalScrollIndicatorVisibility: ScrollIndicatorVisibility { get { scroll.horizontalIndicators } set { scroll.horizontalIndicators = newValue } }
    public var verticalScrollBounceBehavior: ScrollBounceBehavior { get { scroll.verticalBounce } set { scroll.verticalBounce = newValue } }
    public var horizontalScrollBounceBehavior: ScrollBounceBehavior { get { scroll.horizontalBounce } set { scroll.horizontalBounce = newValue } }
    public var scrollDismissesKeyboardMode: ScrollDismissesKeyboardMode { get { scroll.keyboard } set { scroll.keyboard = newValue } }
    /// What brings the content of a view up to date, where that can be asked for.
    public internal(set) var refresh: RefreshAction? { get { self[RefreshKey.self] } set { self[RefreshKey.self] = newValue } }
}
public struct RefreshAction: Sendable {
    let action: @Sendable () async -> Void
    public func callAsFunction() async { await action() }
}

public struct ScrollIndicatorVisibility: Hashable, Sendable {
    let name: String
    var shows: Bool { self == .automatic || self == .visible }
    public static let automatic = Self(name: "automatic"), visible = Self(name: "visible"), hidden = Self(name: "hidden"), never = Self(name: "never")
}
public struct ScrollBounceBehavior: Hashable, Sendable {
    let name: String
    public static let automatic = Self(name: "automatic"), always = Self(name: "always"), basedOnSize = Self(name: "basedOnSize")
}
public struct ScrollDismissesKeyboardMode: Hashable, Sendable {
    let name: String
    public static let automatic = Self(name: "automatic"), immediately = Self(name: "immediately"), interactively = Self(name: "interactively"), never = Self(name: "never")
}
public struct ScrollAnchorRole: Hashable, Sendable {
    let name: String
    public static let initialOffset = Self(name: "initialOffset"), sizeChanges = Self(name: "sizeChanges"), alignment = Self(name: "alignment")
}
public struct ScrollEdgeEffectStyle: Hashable, Sendable {
    let effect: ScrollSettings.EdgeEffect
    public static let automatic = Self(effect: .automatic), soft = Self(effect: .soft), hard = Self(effect: .hard)
}
public enum ScrollPhase: Equatable, Hashable, Sendable {
    case idle, tracking, interacting, decelerating, animating
    public var isScrolling: Bool { self != .idle }
}
public struct ScrollPhaseChangeContext {
    public let geometry: ScrollGeometry
    public let velocity: CGVector?
}

extension View {
    nonisolated private func scroll(_ change: @escaping (inout ScrollSettings) -> Void) -> some View { modifier(EnvironmentModifier(value: change) { $1(&$0.scroll) }) }

    nonisolated public func scrollDisabled(_ disabled: Bool) -> some View { modifier(EnvironmentModifier(value: disabled) { if $1 { $0.scroll.isEnabled = false } }) }
    nonisolated public func scrollIndicators(_ visibility: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View {
        scroll {
            if axes.contains(.vertical) { $0.verticalIndicators = visibility }
            if axes.contains(.horizontal) { $0.horizontalIndicators = visibility }
        }
    }
    /// The bars that can be seen light up for a moment.
    nonisolated public func scrollIndicatorsFlash(onAppear: Bool) -> some View { scroll { $0.flashesOnAppear = onAppear } }
    nonisolated public func scrollIndicatorsFlash(trigger value: some Equatable) -> some View {
        let value = UncheckedBox<any Equatable>(value)
        return scroll { $0.flashes.append(value) }
    }
    nonisolated public func scrollBounceBehavior(_ behavior: ScrollBounceBehavior, axes: Axis.Set = [.vertical]) -> some View {
        scroll {
            if axes.contains(.vertical) { $0.verticalBounce = behavior }
            if axes.contains(.horizontal) { $0.horizontalBounce = behavior }
        }
    }
    /// What scrolls may be seen beside the scroll view.
    nonisolated public func scrollClipDisabled(_ disabled: Bool = true) -> some View { scroll { $0.isClipDisabled = disabled } }
    /// Whether a list or a form draws its background.
    nonisolated public func scrollContentBackground(_ visibility: Visibility) -> some View { scroll { $0.background = visibility } }
    nonisolated public func scrollDismissesKeyboard(_ mode: ScrollDismissesKeyboardMode) -> some View { scroll { $0.keyboard = mode } }
    nonisolated public func scrollEdgeEffectStyle(_ style: ScrollEdgeEffectStyle?, for edges: Edge.Set) -> some View {
        scroll { for edge in Edge.allCases where edges.contains(Edge.Set(edge)) { $0.edgeEffects[edge] = style?.effect } }
    }
    nonisolated public func scrollEdgeEffectHidden(_ hidden: Bool = true, for edges: Edge.Set = .all) -> some View {
        scroll { for edge in Edge.allCases where edges.contains(Edge.Set(edge)) { $0.edgeEffects[edge] = hidden ? .hidden : nil } }
    }
    /// Which part of its content a scroll view shows first, keeps in sight as the content grows, and where it puts less than it has room for.
    nonisolated public func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View {
        scroll { for role in [ScrollAnchorRole.initialOffset, .sizeChanges, .alignment] { $0.anchors[role] = anchor } }
    }
    nonisolated public func defaultScrollAnchor(_ anchor: UnitPoint?, for role: ScrollAnchorRole) -> some View { scroll { $0.anchors[role] = anchor } }
    nonisolated public func scrollTargetBehavior(_ behavior: some ScrollTargetBehavior) -> some View { scroll { $0.behavior = behavior } }
    /// The views in this layout are where scrolling comes to rest.
    nonisolated public func scrollTargetLayout(isEnabled: Bool = true) -> some View { modifier(TargetLayoutModifier(isEnabled: isEnabled)) }

    /// Pulled down past its start, the scroll view waits for the action.
    nonisolated public func refreshable(@_inheritActorContext action: @escaping @Sendable () async -> Void) -> some View { modifier(EnvironmentModifier(value: RefreshAction(action: action)) { $0.refresh = $1 }) }

    nonisolated public func onScrollGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void) -> some View {
        modifier(GeometryListener(transform: transform, action: action))
    }
    nonisolated public func onScrollPhaseChange(_ action: @escaping (ScrollPhase, ScrollPhase) -> Void) -> some View { onScrollPhaseChange { old, new, _ in action(old, new) } }
    nonisolated public func onScrollPhaseChange(_ action: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void) -> some View { scroll { $0.listeners.append(.init(phase: action)) } }
    /// Whether at least `threshold` of the view can be seen in the scroll view that it is in.
    nonisolated public func onScrollVisibilityChange(threshold: Double = 0.5, _ action: @escaping (Bool) -> Void) -> some View { modifier(VisibilityListener(threshold: threshold, action: action)) }
    nonisolated public func onScrollTargetVisibilityChange<ID: Hashable>(idType: ID.Type, threshold: Double = 0.5, _ action: @escaping ([ID]) -> Void) -> some View {
        modifier(TargetListener(threshold: threshold, action: action))
    }
}

private struct GeometryListener<T: Equatable>: ViewModifier {
    nonisolated(unsafe) let transform: (ScrollGeometry) -> T
    nonisolated(unsafe) let action: (T, T) -> Void
    @State private var last = Last<T>()
    nonisolated init(transform: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void) { (self.transform, self.action) = (transform, action) }
    func body(content: Content) -> some View {
        content.modifier(EnvironmentModifier(value: ScrollSettings.Listener(geometry: { geometry in
            let value = transform(geometry), old = last.value
            guard value != old else { return }
            last.value = value
            // There is no change before the first value.
            if let old { action(old, value) }
        })) { $0.scroll.listeners.append($1) })
    }
}
private final class Last<T> { var value: T?; nonisolated init() {} }
private struct TargetListener<ID: Hashable>: ViewModifier {
    let threshold: Double
    nonisolated(unsafe) let action: ([ID]) -> Void
    @State private var last = Last<[ID]>()
    nonisolated init(threshold: Double, action: @escaping ([ID]) -> Void) { (self.threshold, self.action) = (threshold, action) }
    func body(content: Content) -> some View {
        content.modifier(EnvironmentModifier(value: ScrollSettings.Listener(visible: { shares in
            let seen = shares.filter { $0.share >= threshold && $0.share > 0 }.compactMap { $0.id.base as? ID }
            guard seen != last.value else { return }
            last.value = seen
            action(seen)
        })) { $0.scroll.listeners.append($1) })
    }
}
private struct VisibilityListener: PrimitiveModifier {
    let threshold: Double
    nonisolated(unsafe) let action: (Bool) -> Void
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { VisibilityItem(self, inner, node) }
}
@MainActor private final class VisibilityItem: ModifierItem<VisibilityListener> {
    private var isSeen = false
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        if let scroll = pass.scroll {
            scroll.places.visibilities.append((self, scroll.coordinates.outside(frame), { [weak self] share in
                guard let self, node.isMounted else { return }
                let isSeen = share > 0 && share >= modifier.threshold
                guard isSeen != self.isSeen else { return }
                self.isSeen = isSeen
                modifier.action(isSeen)
            }))
        }
        inner.render(frame, proposal, &pass)
    }
}
private struct TargetLayoutModifier: PrimitiveModifier, Equatable {
    let isEnabled: Bool
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { TargetLayoutItem(self, inner, node) }
}
@MainActor private final class TargetLayoutItem: ModifierItem<TargetLayoutModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard modifier.isEnabled, let scroll = pass.scroll else { return inner.render(frame, proposal, &pass) }
        scroll.places.collectTargets { inner.render(frame, proposal, &pass) }
    }
}

// MARK: Geometry and position

public struct ScrollGeometry: Equatable, Sendable {
    /// Of the corner of the scroll view, counted from that of the content: less than nothing while the insets show.
    public var contentOffset: CGPoint
    public var contentSize: CGSize
    public var contentInsets: EdgeInsets
    /// With what the insets take.
    public var containerSize: CGSize
    public init(contentOffset: CGPoint, contentSize: CGSize, contentInsets: EdgeInsets, containerSize: CGSize) {
        (self.contentOffset, self.contentSize, self.contentInsets, self.containerSize) = (contentOffset, contentSize, contentInsets, containerSize)
    }
    public var bounds: CGRect { CGRect(origin: contentOffset, size: containerSize) }
    /// What of the content lies between the insets.
    public var visibleRect: CGRect {
        CGRect(x: contentOffset.x + contentInsets.leading, y: contentOffset.y + contentInsets.top, width: max(containerSize.width - contentInsets.leading - contentInsets.trailing, 0),
               height: max(containerSize.height - contentInsets.top - contentInsets.bottom, 0))
    }
}

/// Where a scroll view is, or is to go: at a view, an edge or a point; and once the user has moved it, wherever that is.
public struct ScrollPosition: Equatable, Sendable {
    enum Goal: Equatable, @unchecked Sendable { case none, id(AnyHashable, UnitPoint?), edge(Edge), point(x: CGFloat?, y: CGFloat?) }
    var goal = Goal.none
    /// The view that the user has brought to the start.
    nonisolated(unsafe) var seen: AnyHashable?
    public var isPositionedByUser = false
    public init(idType: (some Hashable & Sendable).Type = Never.self) {}
    public init(id: some Hashable & Sendable, anchor: UnitPoint? = nil) { goal = .id(AnyHashable(id), anchor) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, edge: Edge) { goal = .edge(edge) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, point: CGPoint) { goal = .point(x: point.x, y: point.y) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, x: CGFloat, y: CGFloat) { goal = .point(x: x, y: y) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, x: CGFloat) { goal = .point(x: x, y: nil) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, y: CGFloat) { goal = .point(x: nil, y: y) }

    private mutating func go(_ goal: Goal) { (self.goal, isPositionedByUser, seen) = (goal, false, nil) }
    public mutating func scrollTo(id: some Hashable & Sendable, anchor: UnitPoint? = nil) { go(.id(AnyHashable(id), anchor)) }
    public mutating func scrollTo(edge: Edge) { go(.edge(edge)) }
    public mutating func scrollTo(point: CGPoint) { go(.point(x: point.x, y: point.y)) }
    public mutating func scrollTo(x: CGFloat, y: CGFloat) { go(.point(x: x, y: y)) }
    public mutating func scrollTo(x: CGFloat) { go(.point(x: x, y: nil)) }
    public mutating func scrollTo(y: CGFloat) { go(.point(x: nil, y: y)) }

    public var edge: Edge? { if case .edge(let edge) = goal { edge } else { nil } }
    public var point: CGPoint? { if case .point(let x?, let y?) = goal { CGPoint(x: x, y: y) } else { nil } }
    public var x: CGFloat? { if case .point(let x, _) = goal { x } else { nil } }
    public var y: CGFloat? { if case .point(_, let y) = goal { y } else { nil } }
    /// The view that it was sent to, or that the user has brought to the start.
    public var viewID: (any Hashable & Sendable)? {
        // Whatever is put in here can be sent, which no cast can tell.
        (currentID?.base as? any Hashable).map { unsafeBitCast($0, to: (any Hashable & Sendable).self) }
    }
    public func viewID<T: Hashable & Sendable>(type: T.Type) -> T? { currentID?.base as? T }
    private var currentID: AnyHashable? { if case .id(let id, _) = goal { id } else { seen } }

    var request: ScrollRequest? {
        switch goal {
        case .none: nil
        case .id(let id, let anchor): .id(id, anchor)
        case .edge(let edge): .edge(edge)
        case .point(let x, let y): .point(x: x, y: y)
        }
    }
}
extension View {
    nonisolated public func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        modifier(EnvironmentModifier(value: ScrollSettings.Position(request: position.wrappedValue.request.map { if case .id(let id, nil) = $0 { .id(id, anchor) } else { $0 } }, anchor: anchor, moved: {
            if !position.wrappedValue.isPositionedByUser || position.wrappedValue.goal != .none { (position.wrappedValue.goal, position.wrappedValue.isPositionedByUser) = (.none, true) }
        }, report: { if position.wrappedValue.seen != $0 { position.wrappedValue.seen = $0 } })) { $0.scroll.position = $1 })
    }
    /// The identity of the view that lies at the anchor; another one scrolls there.
    nonisolated public func scrollPosition(id: Binding<(some Hashable)?>, anchor: UnitPoint? = nil) -> some View {
        modifier(ScrolledIdentity(id: id, anchor: anchor))
    }
}
private struct ScrolledIdentity<ID: Hashable>: ViewModifier {
    let id: Binding<ID?>
    let anchor: UnitPoint?
    func body(content: Content) -> some View {
        content.modifier(EnvironmentModifier(value: ScrollSettings.Position(request: id.wrappedValue.map { .id(AnyHashable($0), anchor) }, anchor: anchor, moved: nil, report: { seen in
            let seen = seen?.base as? ID
            if seen != id.wrappedValue { id.wrappedValue = seen }
        })) { $0.scroll.position = $1 })
    }
}

// MARK: Where scrolling comes to rest

public struct ScrollTarget {
    public var rect: CGRect
    public var anchor: UnitPoint?
}
@dynamicMemberLookup public struct ScrollTargetBehaviorContext {
    public let originalTarget: ScrollTarget
    public let velocity: CGVector
    public let contentSize: CGSize
    public let containerSize: CGSize
    public let axes: Axis.Set
    let environment: EnvironmentValues
    /// The views of the target layout.
    let places: [CGRect]
    public subscript<T>(dynamicMember keyPath: KeyPath<EnvironmentValues, T>) -> T { environment[keyPath: keyPath] }
}
public protocol ScrollTargetBehavior {
    typealias TargetContext = ScrollTargetBehaviorContext
    typealias Properties = ScrollTargetBehaviorProperties
    typealias PropertiesContext = ScrollTargetBehaviorPropertiesContext
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext)
    func properties(context: PropertiesContext) -> Properties
}
extension ScrollTargetBehavior { public func properties(context: PropertiesContext) -> Properties { Properties() } }
public struct ScrollTargetBehaviorProperties: Sendable {
    /// Whether it prefers to come to rest sooner.
    public var limitsScrolls = false
    public init() {}
}
public struct ScrollTargetBehaviorPropertiesContext {
    public let axes: Axis.Set
    public let environment: EnvironmentValues
}
extension ScrollTargetBehavior {
    /// Whether it says where to come to rest even where scrolling would by itself.
    var alwaysRests: Bool {
        let base: any ScrollTargetBehavior = (self as? AnyScrollTargetBehavior)?.base ?? self
        return base is ViewAlignedScrollTargetBehavior || base is PagingScrollTargetBehavior
    }
}
public struct AnyScrollTargetBehavior: ScrollTargetBehavior {
    public var base: any ScrollTargetBehavior
    public init(_ base: some ScrollTargetBehavior) { self.base = (base as? AnyScrollTargetBehavior)?.base ?? base }
    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) { base.updateTarget(&target, context: context) }
    public func properties(context: PropertiesContext) -> Properties { base.properties(context: context) }
}
public struct PagingScrollTargetBehavior: ScrollTargetBehavior {
    public init() {}
    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        func page(_ from: CGFloat, _ to: CGFloat, _ speed: CGFloat, _ length: CGFloat) -> CGFloat {
            guard length > 0 else { return to }
            let start = (from / length).rounded()
            // One page further at most, as soon as the finger is quick enough.
            return min(max(abs(speed) > 300 ? start + (speed > 0 ? 1 : -1) : (to / length).rounded(), start - 1), start + 1) * length
        }
        if context.axes.contains(.vertical) { target.rect.origin.y = page(context.originalTarget.rect.minY, target.rect.minY, context.velocity.dy, context.containerSize.height) }
        if context.axes.contains(.horizontal) { target.rect.origin.x = page(context.originalTarget.rect.minX, target.rect.minX, context.velocity.dx, context.containerSize.width) }
    }
}
public struct ViewAlignedScrollTargetBehavior: ScrollTargetBehavior {
    public struct LimitBehavior: Hashable, Sendable {
        /// How many views one movement passes at most.
        let most: Int?
        let isAutomatic: Bool
        public static let automatic = Self(most: 3, isAutomatic: true), always = Self(most: 3, isAutomatic: false), never = Self(most: nil, isAutomatic: false)
        public static let alwaysByOne = Self(most: 1, isAutomatic: false), alwaysByFew = Self(most: 3, isAutomatic: false)
    }
    let limit: LimitBehavior
    let anchor: UnitPoint?
    public init(limitBehavior: LimitBehavior = .automatic) { (limit, anchor) = (limitBehavior, nil) }
    public init(limitBehavior: LimitBehavior, anchor: UnitPoint?) { (limit, self.anchor) = (limitBehavior, anchor) }
    public init(anchor: UnitPoint?) { (limit, self.anchor) = (.automatic, anchor) }
    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let isDown = context.axes.contains(.vertical), room = isDown ? context.containerSize.height : context.containerSize.width, share = (isDown ? anchor?.y : anchor?.x) ?? 0
        let stops = context.places.map { isDown ? $0.minY + share * ($0.height - room) : $0.minX + share * ($0.width - room) }
        func nearest(_ offset: CGFloat) -> Int? { stops.indices.min { abs(stops[$0] - offset) < abs(stops[$1] - offset) } }
        let from = isDown ? context.originalTarget.rect.minY : context.originalTarget.rect.minX, speed = isDown ? context.velocity.dy : context.velocity.dx
        guard let start = nearest(from), var end = nearest(isDown ? target.rect.minY : target.rect.minX) else { return }
        if end == start, abs(speed) > 100 { end = min(max(end + (speed > 0 ? 1 : -1), 0), stops.count - 1) }
        // By itself only in a narrow window, to the sides.
        if let most = limit.most, !limit.isAutomatic || !isDown && context.environment.horizontalSizeClass == .compact { end = min(max(end, start - most), start + most) }
        if isDown { target.rect.origin.y = stops[end] } else { target.rect.origin.x = stops[end] }
    }
}
extension ScrollTargetBehavior where Self == PagingScrollTargetBehavior { public static var paging: PagingScrollTargetBehavior { PagingScrollTargetBehavior() } }
extension ScrollTargetBehavior where Self == ViewAlignedScrollTargetBehavior {
    public static var viewAligned: ViewAlignedScrollTargetBehavior { ViewAlignedScrollTargetBehavior() }
    public static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior) -> Self { Self(limitBehavior: limitBehavior) }
    public static func viewAligned(anchor: UnitPoint?) -> Self { Self(anchor: anchor) }
    public static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior, anchor: UnitPoint?) -> Self { Self(limitBehavior: limitBehavior, anchor: anchor) }
}
