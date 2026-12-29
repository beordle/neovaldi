import Foundation

extension Edge {
    /// Where two edges meet.
    public enum Corner: Int8, CaseIterable, Hashable, Sendable {
        case topLeading, topTrailing, bottomLeading, bottomTrailing

        public struct Set: OptionSet, Sendable {
            public let rawValue: Int8
            public init(rawValue: Int8) { self.rawValue = rawValue }
            public init(_ corner: Edge.Corner) { rawValue = 1 << corner.rawValue }
            public static let topLeading = Set(.topLeading), topTrailing = Set(.topTrailing), bottomLeading = Set(.bottomLeading), bottomTrailing = Set(.bottomTrailing)
            public static let top: Set = [.topLeading, .topTrailing], bottom: Set = [.bottomLeading, .bottomTrailing]
            public static let leading: Set = [.topLeading, .bottomLeading], trailing: Set = [.topTrailing, .bottomTrailing]
            public static let all: Set = [.top, .bottom]
        }

        /// How round a corner is: by itself, or for what it is in.
        public struct Style: Hashable, Sendable, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
            /// Whether it has the middle of the corner that it is in.
            let isConcentric: Bool
            /// The radius that it has, or at least has.
            let radius: CGFloat
            private init(_ isConcentric: Bool, _ radius: CGFloat) {
                self.isConcentric = isConcentric
                self.radius = radius
            }
            public init(floatLiteral value: Double) { self.init(false, CGFloat(value)) }
            public init(integerLiteral value: Int) { self.init(false, CGFloat(value)) }
            public static func fixed(_ radius: CGFloat) -> Style { Style(false, radius) }
            public static var concentric: Style { Style(true, 0) }
            public static func concentric(minimum: Style? = nil) -> Style { Style(true, minimum.map { $0.isConcentric ? 0 : $0.radius } ?? 0) }
        }
    }
}

public struct RectangleCornerRadii: Equatable, Sendable {
    public var topLeading, bottomLeading, bottomTrailing, topTrailing: CGFloat
    public init(topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0) {
        (self.topLeading, self.bottomLeading, self.bottomTrailing, self.topTrailing) = (topLeading, bottomLeading, bottomTrailing, topTrailing)
    }
    public subscript(corner: Edge.Corner) -> CGFloat {
        get {
            switch corner {
            case .topLeading: topLeading
            case .topTrailing: topTrailing
            case .bottomLeading: bottomLeading
            case .bottomTrailing: bottomTrailing
            }
        }
        set {
            switch corner {
            case .topLeading: topLeading = newValue
            case .topTrailing: topTrailing = newValue
            case .bottomLeading: bottomLeading = newValue
            case .bottomTrailing: bottomTrailing = newValue
            }
        }
    }
    init(_ radius: (Edge.Corner) -> CGFloat) {
        self.init(topLeading: radius(.topLeading), bottomLeading: radius(.bottomLeading), bottomTrailing: radius(.bottomTrailing), topTrailing: radius(.topTrailing))
    }
    func scaled(by scale: CGFloat) -> RectangleCornerRadii { RectangleCornerRadii { self[$0] * scale } }
    func inset(by amount: CGFloat) -> RectangleCornerRadii { RectangleCornerRadii { self[$0] > 0 ? max(self[$0] - amount, 0) : 0 } }
    /// None negative, and all smaller together where two would share more than their side.
    func fitting(_ size: CGSize) -> RectangleCornerRadii {
        let radii = RectangleCornerRadii { max(self[$0], 0) }
        let shares = [(radii.topLeading + radii.topTrailing, size.width), (radii.bottomLeading + radii.bottomTrailing, size.width),
                      (radii.topLeading + radii.bottomLeading, size.height), (radii.topTrailing + radii.bottomTrailing, size.height)]
        let scale = shares.map { $0.0 > $0.1 ? max($0.1, 0) / $0.0 : 1 }.min()!
        return scale < 1 ? radii.scaled(by: scale) : radii
    }
}

/// Its corners are what a `ConcentricRectangle` in it goes by.
public protocol RoundedRectangularShape: InsettableShape {
    typealias Corners = RoundedRectangularShapeCorners
    nonisolated func corners(in size: CGSize?) -> Corners?
}
public struct RoundedRectangularShapeCorners: Hashable, Sendable {
    public var topLeading, topTrailing, bottomLeading, bottomTrailing: Edge.Corner.Style
    public init(topLeading: Edge.Corner.Style = 0, topTrailing: Edge.Corner.Style = 0, bottomLeading: Edge.Corner.Style = 0, bottomTrailing: Edge.Corner.Style = 0) {
        (self.topLeading, self.topTrailing, self.bottomLeading, self.bottomTrailing) = (topLeading, topTrailing, bottomLeading, bottomTrailing)
    }
    public init(all style: Edge.Corner.Style) { self.init(topLeading: style, topTrailing: style, bottomLeading: style, bottomTrailing: style) }
    public static var concentric: RoundedRectangularShapeCorners { RoundedRectangularShapeCorners(all: .concentric) }
    public static func concentric(minimum: Edge.Corner.Style? = nil) -> RoundedRectangularShapeCorners { RoundedRectangularShapeCorners(all: .concentric(minimum: minimum)) }
    public static func fixed(_ radius: CGFloat) -> RoundedRectangularShapeCorners { RoundedRectangularShapeCorners(all: .fixed(radius)) }
    public subscript(corner: Edge.Corner) -> Edge.Corner.Style {
        switch corner {
        case .topLeading: topLeading
        case .topTrailing: topTrailing
        case .bottomLeading: bottomLeading
        case .bottomTrailing: bottomTrailing
        }
    }
}

/// The shape that a view is in, and where that lies: what is concentric to it is so to this.
struct ContainerShape {
    let shape: any InsettableShape
    var frame: CGRect
    /// While a shape is asked for its path; the frame is in the coordinates of the rectangle it is asked for. Everything is drawn one after another.
    nonisolated(unsafe) private(set) static var current: ContainerShape?
    static func during<T>(_ container: ContainerShape?, _ body: () -> T) -> T {
        let before = current
        current = container
        defer { current = before }
        return body()
    }

    /// The shape of the container, as much smaller as `rect` is away from its nearest side.
    func path(in rect: CGRect) -> Path {
        let inset = max(min(rect.minX - frame.minX, rect.minY - frame.minY, frame.maxX - rect.maxX, frame.maxY - rect.maxY), 0)
        return Self.inset(shape, inset, rect.insetBy(dx: -inset, dy: -inset))
    }
    private static func inset<S: InsettableShape>(_ shape: S, _ amount: CGFloat, _ rect: CGRect) -> Path { shape.inset(by: amount).path(in: rect) }

    /// The radius of a corner of `rect` that has the middle of this container's; nil when the container has no such corners.
    func radius(of corner: Edge.Corner, _ rect: CGRect) -> CGFloat? {
        guard let corners = (shape as? any RoundedRectangularShape)?.corners(in: frame.size) else { return nil }
        let isLeft = corner == .topLeading || corner == .bottomLeading, isTop = corner == .topLeading || corner == .topTrailing
        let x = isLeft ? rect.minX - frame.minX : frame.maxX - rect.maxX, y = isTop ? rect.minY - frame.minY : frame.maxY - rect.maxY
        let own = RectangleCornerRadii { corners[$0].radius }.fitting(frame.size)[corner]
        return max(own - max(x, y, 0), 0)
    }
}
private struct ContainerShapeModifier: PrimitiveModifier {
    let shape: any InsettableShape
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ContainerShapeItem(self, inner, node) }
}
@MainActor private final class ContainerShapeItem: ModifierItem<ContainerShapeModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let outer = pass.container
        pass.container = ContainerShape(shape: modifier.shape, frame: frame)
        inner.render(frame, proposal, &pass)
        pass.container = outer
    }
}
extension View {
    @_disfavoredOverload
    nonisolated public func containerShape<T: InsettableShape>(_ shape: T) -> some View { modifier(ContainerShapeModifier(shape: shape)) }
    nonisolated public func containerShape(_ shape: some RoundedRectangularShape) -> some View { modifier(ContainerShapeModifier(shape: shape)) }
}

public struct ContainerRelativeShape: InsettableShape {
    nonisolated public init() {}
    nonisolated public func path(in rect: CGRect) -> Path { ContainerShape.current?.path(in: rect) ?? Path(rect) }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
}
extension ContainerRelativeShape: BoxShape { nonisolated func cornersInset(by amount: CGFloat) -> ContainerRelativeShape { self } }

public struct ConcentricRectangle: RoundedRectangularShape, BoxShape {
    private var styles: RoundedRectangularShapeCorners
    /// Corners that take the largest radius of them.
    private var alike: [Edge.Corner.Set] = []
    /// How far it lies inside of what it was asked for.
    private var taken: CGFloat = 0
    nonisolated public init() { styles = .concentric }
    nonisolated public init(corners: Edge.Corner.Style, isUniform: Bool = false) {
        styles = RoundedRectangularShapeCorners(all: corners)
        if isUniform { alike = [.all] }
    }
    nonisolated public init(topLeadingCorner: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric,
                            bottomLeadingCorner: Edge.Corner.Style = .concentric, bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        styles = RoundedRectangularShapeCorners(topLeading: topLeadingCorner, topTrailing: topTrailingCorner, bottomLeading: bottomLeadingCorner, bottomTrailing: bottomTrailingCorner)
    }
    nonisolated private init(_ topLeading: Edge.Corner.Style, _ topTrailing: Edge.Corner.Style, _ bottomLeading: Edge.Corner.Style, _ bottomTrailing: Edge.Corner.Style, _ alike: [Edge.Corner.Set]) {
        self.init(topLeadingCorner: topLeading, topTrailingCorner: topTrailing, bottomLeadingCorner: bottomLeading, bottomTrailingCorner: bottomTrailing)
        self.alike = alike
    }
    nonisolated public init(uniformTopCorners: Edge.Corner.Style = .concentric, uniformBottomCorners: Edge.Corner.Style = .concentric) {
        self.init(uniformTopCorners, uniformTopCorners, uniformBottomCorners, uniformBottomCorners, [.top, .bottom])
    }
    nonisolated public init(uniformTopCorners: Edge.Corner.Style = .concentric, bottomLeadingCorner: Edge.Corner.Style = .concentric, bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(uniformTopCorners, uniformTopCorners, bottomLeadingCorner, bottomTrailingCorner, [.top])
    }
    nonisolated public init(uniformBottomCorners: Edge.Corner.Style = .concentric, topLeadingCorner: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner, topTrailingCorner, uniformBottomCorners, uniformBottomCorners, [.bottom])
    }
    nonisolated public init(uniformLeadingCorners: Edge.Corner.Style = .concentric, uniformTrailingCorners: Edge.Corner.Style = .concentric) {
        self.init(uniformLeadingCorners, uniformTrailingCorners, uniformLeadingCorners, uniformTrailingCorners, [.leading, .trailing])
    }
    nonisolated public init(uniformLeadingCorners: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric, bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(uniformLeadingCorners, topTrailingCorner, uniformLeadingCorners, bottomTrailingCorner, [.leading])
    }
    nonisolated public init(uniformTrailingCorners: Edge.Corner.Style = .concentric, topLeadingCorner: Edge.Corner.Style = .concentric, bottomLeadingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner, uniformTrailingCorners, bottomLeadingCorner, uniformTrailingCorners, [.trailing])
    }

    nonisolated public func corners(in size: CGSize?) -> Corners? {
        guard let size else { return styles }
        let radii = radii(in: CGRect(origin: .zero, size: size))
        return Corners(topLeading: .fixed(radii.topLeading), topTrailing: .fixed(radii.topTrailing), bottomLeading: .fixed(radii.bottomLeading), bottomTrailing: .fixed(radii.bottomTrailing))
    }
    nonisolated private func radii(in rect: CGRect) -> RectangleCornerRadii {
        let outer = rect.insetBy(dx: -taken, dy: -taken)
        var radii = RectangleCornerRadii { corner in
            let style = styles[corner]
            return style.isConcentric ? max(ContainerShape.current?.radius(of: corner, outer) ?? 0, style.radius) : style.radius
        }
        for set in alike {
            let corners = Edge.Corner.allCases.filter { set.contains(Edge.Corner.Set($0)) }, most = corners.map { radii[$0] }.max() ?? 0
            corners.forEach { radii[$0] = most }
        }
        return radii.inset(by: taken)
    }
    nonisolated public func path(in rect: CGRect) -> Path {
        // A container without corners to go by: as much smaller as it is itself.
        if let container = ContainerShape.current, !(container.shape is any RoundedRectangularShape), styles == .concentric { return container.path(in: rect) }
        return Path(roundedRect: rect, cornerRadii: radii(in: rect).fitting(rect.size))
    }
    nonisolated func cornersInset(by amount: CGFloat) -> ConcentricRectangle { var shape = self; shape.taken += amount; return shape }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
}
extension Shape where Self == ContainerRelativeShape { public static var containerRelative: ContainerRelativeShape { ContainerRelativeShape() } }
extension Shape where Self == ConcentricRectangle {
    public static func rect(corners: Edge.Corner.Style, isUniform: Bool = false) -> Self { Self(corners: corners, isUniform: isUniform) }
    public static func rect(topLeadingCorner: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style, bottomTrailingCorner: Edge.Corner.Style) -> Self {
        Self(topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner, bottomLeadingCorner: bottomLeadingCorner, bottomTrailingCorner: bottomTrailingCorner)
    }
    public static func rect(uniformTopCorners: Edge.Corner.Style, uniformBottomCorners: Edge.Corner.Style) -> Self { Self(uniformTopCorners: uniformTopCorners, uniformBottomCorners: uniformBottomCorners) }
    public static func rect(uniformTopCorners: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style, bottomTrailingCorner: Edge.Corner.Style) -> Self {
        Self(uniformTopCorners: uniformTopCorners, bottomLeadingCorner: bottomLeadingCorner, bottomTrailingCorner: bottomTrailingCorner)
    }
    public static func rect(uniformBottomCorners: Edge.Corner.Style, topLeadingCorner: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style) -> Self {
        Self(uniformBottomCorners: uniformBottomCorners, topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner)
    }
    public static func rect(uniformLeadingCorners: Edge.Corner.Style, uniformTrailingCorners: Edge.Corner.Style) -> Self {
        Self(uniformLeadingCorners: uniformLeadingCorners, uniformTrailingCorners: uniformTrailingCorners)
    }
    public static func rect(uniformLeadingCorners: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style, bottomTrailingCorner: Edge.Corner.Style) -> Self {
        Self(uniformLeadingCorners: uniformLeadingCorners, topTrailingCorner: topTrailingCorner, bottomTrailingCorner: bottomTrailingCorner)
    }
    public static func rect(uniformTrailingCorners: Edge.Corner.Style, topLeadingCorner: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style) -> Self {
        Self(uniformTrailingCorners: uniformTrailingCorners, topLeadingCorner: topLeadingCorner, bottomLeadingCorner: bottomLeadingCorner)
    }
}
