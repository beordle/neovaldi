import Foundation

/// A shape that can be drawn smaller, so that its line lies wholly inside its frame.
public protocol InsettableShape: Shape {
    associatedtype InsetShape: InsettableShape
    nonisolated func inset(by amount: CGFloat) -> InsetShape
}

/// One whose smaller self is itself in a smaller box, with corners that are smaller too.
protocol BoxShape: InsettableShape { nonisolated func cornersInset(by amount: CGFloat) -> Self }
struct InsetBox<S: BoxShape>: InsettableShape {
    var shape: S
    var amount: CGFloat
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
    nonisolated func path(in rect: CGRect) -> Path {
        // No further than to its middle.
        let amount = min(amount, min(rect.width, rect.height) / 2)
        return shape.cornersInset(by: amount).path(in: rect.insetBy(dx: amount, dy: amount))
    }
    nonisolated func inset(by amount: CGFloat) -> InsetBox<S> { InsetBox(shape: shape, amount: self.amount + amount) }
}

public enum RoundedCornerStyle: Sendable { case circular, continuous }

public struct Rectangle: InsettableShape, BoxShape {
    nonisolated public init() {}
    nonisolated public func path(in rect: CGRect) -> Path { Path(rect) }
    nonisolated func cornersInset(by amount: CGFloat) -> Rectangle { self }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
}
public struct RoundedRectangle: InsettableShape, BoxShape {
    public var cornerSize: CGSize
    public var style: RoundedCornerStyle
    nonisolated public init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {
        self.cornerSize = cornerSize
        self.style = style
    }
    nonisolated public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) { self.init(cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: style) }
    nonisolated public func path(in rect: CGRect) -> Path { Path(roundedRect: rect, cornerSize: cornerSize, style: style) }
    nonisolated func cornersInset(by amount: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerSize: CGSize(width: max(cornerSize.width - amount, 0), height: max(cornerSize.height - amount, 0)), style: style)
    }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
}
public struct UnevenRoundedRectangle: InsettableShape, BoxShape {
    public var cornerRadii: RectangleCornerRadii
    public var style: RoundedCornerStyle
    nonisolated public init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) {
        self.cornerRadii = cornerRadii
        self.style = style
    }
    nonisolated public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {
        self.init(cornerRadii: RectangleCornerRadii(topLeading: topLeadingRadius, bottomLeading: bottomLeadingRadius, bottomTrailing: bottomTrailingRadius, topTrailing: topTrailingRadius), style: style)
    }
    nonisolated public func path(in rect: CGRect) -> Path { Path(roundedRect: rect, cornerRadii: cornerRadii, style: style) }
    nonisolated func cornersInset(by amount: CGFloat) -> UnevenRoundedRectangle { UnevenRoundedRectangle(cornerRadii: cornerRadii.inset(by: amount), style: style) }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
}
public struct Capsule: InsettableShape, BoxShape {
    public var style: RoundedCornerStyle
    nonisolated public init(style: RoundedCornerStyle = .continuous) { self.style = style }
    nonisolated public func path(in rect: CGRect) -> Path { Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2, style: style) }
    nonisolated func cornersInset(by amount: CGFloat) -> Capsule { self }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
}
public struct Ellipse: InsettableShape, BoxShape {
    nonisolated public init() {}
    nonisolated public func path(in rect: CGRect) -> Path { Path(ellipseIn: rect) }
    nonisolated func cornersInset(by amount: CGFloat) -> Ellipse { self }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
}
public struct Circle: InsettableShape, BoxShape {
    nonisolated public init() {}
    nonisolated public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let size = proposal.replacingUnspecifiedDimensions()
        let side = min(size.width, size.height)
        return CGSize(width: side, height: side)
    }
    nonisolated public func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        return Path(ellipseIn: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side))
    }
    nonisolated func cornersInset(by amount: CGFloat) -> Circle { self }
    nonisolated public func inset(by amount: CGFloat) -> some InsettableShape { InsetBox(shape: self, amount: amount) }
}

extension Rectangle: RoundedRectangularShape { nonisolated public func corners(in size: CGSize?) -> Corners? { .fixed(0) } }
extension RoundedRectangle: RoundedRectangularShape { nonisolated public func corners(in size: CGSize?) -> Corners? { .fixed(min(cornerSize.width, cornerSize.height)) } }
extension UnevenRoundedRectangle: RoundedRectangularShape {
    nonisolated public func corners(in size: CGSize?) -> Corners? {
        let radii = size.map(cornerRadii.fitting) ?? cornerRadii
        return Corners(topLeading: .fixed(radii.topLeading), topTrailing: .fixed(radii.topTrailing), bottomLeading: .fixed(radii.bottomLeading), bottomTrailing: .fixed(radii.bottomTrailing))
    }
}
// Theirs depend on the size.
extension Capsule: RoundedRectangularShape { nonisolated public func corners(in size: CGSize?) -> Corners? { size.map { .fixed(min($0.width, $0.height) / 2) } } }
extension Circle: RoundedRectangularShape { nonisolated public func corners(in size: CGSize?) -> Corners? { size.map { .fixed(min($0.width, $0.height) / 2) } } }

extension Shape where Self == Rectangle { public static var rect: Rectangle { Rectangle() } }
extension Shape where Self == Capsule {
    public static var capsule: Capsule { Capsule() }
    public static func capsule(style: RoundedCornerStyle) -> Self { Capsule(style: style) }
}
extension Shape where Self == Circle { public static var circle: Circle { Circle() } }
extension Shape where Self == Ellipse { public static var ellipse: Ellipse { Ellipse() } }
extension Shape where Self == RoundedRectangle {
    public static func rect(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) -> Self { RoundedRectangle(cornerSize: cornerSize, style: style) }
    public static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> Self { RoundedRectangle(cornerRadius: cornerRadius, style: style) }
}
extension Shape where Self == UnevenRoundedRectangle {
    public static func rect(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) -> Self { UnevenRoundedRectangle(cornerRadii: cornerRadii, style: style) }
    public static func rect(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0,
                            style: RoundedCornerStyle = .continuous) -> Self {
        UnevenRoundedRectangle(topLeadingRadius: topLeadingRadius, bottomLeadingRadius: bottomLeadingRadius, bottomTrailingRadius: bottomTrailingRadius, topTrailingRadius: topTrailingRadius, style: style)
    }
}
