import Foundation

/// How glass comes into a container.
public struct GlassEffectTransition: Equatable, Sendable {
    private let number: Int
    public static var identity: GlassEffectTransition { GlassEffectTransition(number: 0) }
    /// Out of the glass that is nearest, where that is near enough to flow together with it.
    public static var matchedGeometry: GlassEffectTransition { GlassEffectTransition(number: 1) }
    /// It gets from nothing to glass where it is.
    public static var materialize: GlassEffectTransition { GlassEffectTransition(number: 2) }
}
/// What a container knows of a glass.
struct GlassTag: Equatable {
    struct Name: Hashable { let id: AnyHashable, namespace: Namespace.ID }
    var name: Name?
    /// Those of one union are one glass around them all.
    var union: Name?
    var transition: GlassEffectTransition?
}
private enum GlassTagKey: EnvironmentKey { static let defaultValue = GlassTag() }
extension EnvironmentValues { fileprivate var glassTag: GlassTag { get { self[GlassTagKey.self] } set { self[GlassTagKey.self] = newValue } } }

public struct DefaultGlassEffectShape: Shape {
    nonisolated public init() {}
    nonisolated public func path(in rect: CGRect) -> Path { Capsule().path(in: rect) }
}

private struct GlassEffectModifier<S: Shape>: PrimitiveModifier {
    let glass: Glass
    let shape: S
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { GlassEffectItem(self, inner, node) }
}
@MainActor private final class GlassEffectItem<S: Shape>: ModifierItem<GlassEffectModifier<S>> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        // The glass of a menu that has opened out of a control is that of the control.
        guard !inner.isOpenMenu else { return }
        if !modifier.glass.isIdentity {
            let first = pass.elements.count
            draw(modifier.shape.path(of: frame, pass), GlassStyle(glass: modifier.glass)._resolve(in: node.environment), frame, &pass, purpose: "effect")
            if first < pass.elements.count, pass.elements[first].elementClass == "LiquidGlassView" { pass.elements[first].glass = node.environment.glassTag }
        }
        inner.render(frame, proposal, &pass)
    }
}
extension View {
    nonisolated public func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View { modifier(GlassEffectModifier(glass: glass, shape: shape)) }
    /// The glass with this name stays the same one, wherever and in whatever view it is.
    nonisolated public func glassEffectID(_ id: (some Hashable & Sendable)?, in namespace: Namespace.ID) -> some View {
        tagged { $0.name = id.map { GlassTag.Name(id: AnyHashable($0), namespace: namespace) } }
    }
    @MainActor @preconcurrency public func glassEffectUnion(id: (some Hashable & Sendable)?, namespace: Namespace.ID) -> some View {
        tagged { $0.union = id.map { GlassTag.Name(id: AnyHashable($0), namespace: namespace) } }
    }
    @MainActor @preconcurrency public func glassEffectTransition(_ transition: GlassEffectTransition) -> some View { tagged { $0.transition = transition } }
    nonisolated private func tagged(_ change: @escaping (inout GlassTag) -> Void) -> some View { modifier(EnvironmentModifier(value: 0) { values, _ in change(&values.glassTag) }) }
}

/// Glass that flows together where it comes near other glass in here.
@MainActor @preconcurrency public struct GlassEffectContainer<Content: View>: View {
    nonisolated(unsafe) let content: Content
    let spacing: CGFloat?
    public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) { (self.spacing, self.content) = (spacing, content()) }
    public var body: some View { content.modifier(GlassContainerModifier(spacing: spacing ?? 8)) }
}
private struct GlassContainerModifier: PrimitiveModifier, Equatable {
    let spacing: CGFloat
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { GlassContainerItem(self, inner, node) }
}
/// The engine lets glass flow together that lies side by side in one element. So the container takes it out of the views that stand
/// on it, and puts it beneath the first of them.
@MainActor final class GlassFlow {
    /// How near glass comes to other glass before the two begin to reach for each other.
    var spacing: CGFloat = 0
    private struct Piece { var element: Element; var frame: CGRect; var tag: GlassTag }
    /// Where each glass was in the last layout.
    private var places: [UInt32: CGRect] = [:], named: [GlassTag.Name: CGRect] = [:]

    /// What is in the container.
    func gather(_ elements: inout [Element]) {
        var pieces: [Piece] = []
        guard let first = elements.indices.first(where: { index in
            take(from: &elements[index], .zero, &pieces)
            return !pieces.isEmpty
        }) else { return }
        for index in elements.indices.dropFirst(first + 1) { take(from: &elements[index], .zero, &pieces) }
        // A glass that stood there itself has gone from there, and left an empty place.
        let glass = flowing(united(pieces))
        elements.insert(contentsOf: glass, at: first)
        elements.removeAll { $0.elementClass == Self.taken }
    }
    private static let taken = ""
    private func number(_ element: Element, _ name: String) -> CGFloat { if case .number(let value)? = element.attributes[name] { CGFloat(value) } else { 0 } }

    private func take(from element: inout Element, _ origin: CGPoint, _ pieces: inout [Piece]) {
        let frame = CGRect(x: number(element, "left"), y: number(element, "top"), width: number(element, "width"), height: number(element, "height")).offsetBy(dx: origin.x, dy: origin.y)
        if let tag = element.glass {
            pieces.append(Piece(element: element, frame: frame, tag: tag))
            element = Element(id: element.id, elementClass: Self.taken, attributes: [:], handlers: [:], children: [])
            return
        }
        // What is done to a view as a whole is done to its glass, too, which then stays in it.
        let effects = ["opacity", "scaleX", "scaleY", "rotation", "translationX", "translationY", "tiltX", "tiltY", "contentBlur", "blendMode", "isolated", "colorMatrix", "slowClipping"]
        guard element.elementClass == "view", !effects.contains(where: { name in
            switch element.attributes[name] {
            case nil: false
            case .number(let value)?: value != (["opacity", "scaleX", "scaleY"].contains(name) ? 1 : 0)
            case .bool(let value)?: value
            default: true
            }
        }) else { return }
        let count = pieces.count
        for index in element.children.indices { take(from: &element.children[index], frame.origin, &pieces) }
        if pieces.count > count { element.children.removeAll { $0.elementClass == Self.taken } }
    }

    private func united(_ pieces: [Piece]) -> [Piece] {
        var result: [Piece] = []
        for piece in pieces {
            guard let union = piece.tag.union, let index = result.firstIndex(where: { $0.tag.union == union }) else { result.append(piece); continue }
            result[index].frame = result[index].frame.union(piece.frame)
        }
        return result
    }
    /// How far two are from each other.
    private func gap(_ a: CGRect, _ b: CGRect) -> CGFloat { hypot(max(a.minX - b.maxX, b.minX - a.maxX, 0), max(a.minY - b.maxY, b.minY - a.maxY, 0)) }

    /// The radius of the neck between two glasses, of the container's spacing, and so how near they begin to reach for each other.
    /// Measured of one container on iOS 26, with a spacing of 30, whose necks are round to a fifth of a point.
    private static let shareOfSpacing: CGFloat = 0.8
    private var reach: CGFloat { max(spacing, 0) * Self.shareOfSpacing }

    /// Those that are within reach of each other are one group for the engine.
    private func flowing(_ pieces: [Piece]) -> [Element] {
        var groups: [[Piece]] = []
        for piece in pieces {
            let near = groups.indices.filter { groups[$0].contains { gap($0.frame, piece.frame) < reach } }
            let joined = near.flatMap { groups[$0] } + [piece]
            for index in near.reversed() { groups.remove(at: index) }
            groups.append(joined)
        }
        let before = places, known = named
        places = [:]
        named = [:]
        for piece in pieces {
            places[piece.element.id] = piece.frame
            if let name = piece.tag.name { named[name] = piece.frame }
        }
        return groups.enumerated().flatMap { index, group in
            group.map { piece in
                var glass = piece.element
                glass.glass = nil
                func lie(_ frame: CGRect, _ attributes: inout [String: AttributeValue]) {
                    for (name, value) in [("left", frame.minX), ("top", frame.minY), ("width", frame.width), ("height", frame.height)] { attributes[name] = .number(Double(value)) }
                }
                lie(piece.frame, &glass.attributes)
                if group.count > 1 {
                    glass.attributes["mergeGroup"] = .number(Double(index + 1))
                    glass.attributes["mergeRadius"] = .number(Double(reach))
                    // What flows together casts no shadow that would set it off in light colors, but can have a line along its edge.
                    if glass.attributes["shadowBlur"] != nil { glass.attributes["outerStrokeAlpha"] = .number(0.2) }
                }
                if before[piece.element.id] == nil, !before.isEmpty {
                    let nearest = before.values.min { gap($0, piece.frame) < gap($1, piece.frame) }!, same = piece.tag.name.flatMap { known[$0] }
                    let transition = piece.tag.transition ?? .matchedGeometry
                    if transition != .identity, let same { lie(same, &glass.entering) }
                    else if transition == .matchedGeometry, gap(nearest, piece.frame) < max(spacing, 1) { lie(nearest, &glass.entering) }
                    else if transition != .identity { glass.entering["opacity"] = .number(0) }
                }
                return glass
            }
        }
    }
}

@MainActor private final class GlassContainerItem: ModifierItem<GlassContainerModifier> {
    private let flow = GlassFlow()
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        flow.spacing = modifier.spacing
        pass.add(elementID("container"), "view", frame) { inside in
            inner.render(CGRect(origin: .zero, size: frame.size), proposal, &inside)
            flow.gather(&inside.elements)
        }
    }
}

// MARK: Beside the safe area

/// The view goes on beside the safe area as its own mirror image, out of focus.
private struct BackgroundExtensionModifier: PrimitiveModifier {
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { BackgroundExtensionItem(self, inner, node) }
}
@MainActor private final class BackgroundExtensionItem: ModifierItem<BackgroundExtensionModifier> {
    private lazy var copies = (0..<8).map { _ in ElementCopies(graph) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        // It ends where its frame does, so that nothing of it lies on its mirror images.
        let first = pass.elements.count
        wrap(frame, proposal, &pass, ["slowClipping": .bool(true)])
        let shown = pass.elements[first]
        if let safe = pass.safeArea {
            // Only where the view touches the edge of the safe area: how far it is from there to that of the window.
            let above = frame.minY <= safe.inner.minY + 0.5 ? frame.minY - safe.outer.minY : 0, below = frame.maxY >= safe.inner.maxY - 0.5 ? safe.outer.maxY - frame.maxY : 0
            let left = frame.minX <= safe.inner.minX + 0.5 ? frame.minX - safe.outer.minX : 0, right = frame.maxX >= safe.inner.maxX - 0.5 ? safe.outer.maxX - frame.maxX : 0
            let places = [CGRect(x: frame.minX, y: frame.minY - above, width: frame.width, height: above), CGRect(x: frame.minX, y: frame.maxY, width: frame.width, height: below),
                          CGRect(x: frame.minX - left, y: frame.minY, width: left, height: frame.height), CGRect(x: frame.maxX, y: frame.minY, width: right, height: frame.height)]
            for (index, place) in places.enumerated() where place.width > 0.5 && place.height > 0.5 {
                let isVertical = index < 2
                pass.add(elementID("side \(index)"), "view", place, ["slowClipping": .bool(true), "touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored")]) { side in
                    // Mirrored at the edge that it goes on from. Out of focus together with what is on the other side of that edge, or it would fade out there.
                    let own = CGRect(x: frame.minX - place.minX, y: frame.minY - place.minY, width: frame.width, height: frame.height)
                    let mirrored = CGRect(x: index == 2 ? place.width - frame.width : 0, y: index == 0 ? place.height - frame.height : 0, width: frame.width, height: frame.height)
                    let both = own.union(mirrored)
                    side.add(elementID("soft \(index)"), "view", both, ["contentBlur": .number(24)]) { soft in
                        soft.add(elementID("mirrored \(index)"), "view", mirrored.offsetBy(dx: -both.minX, dy: -both.minY), ["scaleX": .number(isVertical ? 1 : -1), "scaleY": .number(isVertical ? -1 : 1)]) {
                            copies[index].begin()
                            $0.elements.append(copies[index].copy(shown, at: .zero))
                        }
                        copies[index + 4].begin()
                        var there = copies[index + 4].copy(shown, at: CGPoint(x: own.minX - both.minX, y: own.minY - both.minY))
                        // Nothing of it is seen itself.
                        there.attributes["ignoreParentViewport"] = .bool(true)
                        soft.elements.append(there)
                    }
                }
            }
        }
    }
}
extension View {
    @MainActor @preconcurrency public func backgroundExtensionEffect() -> some View { modifier(BackgroundExtensionModifier()) }
    @ViewBuilder @MainActor @preconcurrency public func backgroundExtensionEffect(isEnabled: Bool) -> some View { if isEnabled { backgroundExtensionEffect() } else { self } }
}
