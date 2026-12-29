import Foundation

public enum LayoutDirection: CaseIterable, Hashable, Sendable { case leftToRight, rightToLeft }

public enum DynamicTypeSize: CaseIterable, Comparable, Hashable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5
    public var isAccessibilitySize: Bool { self >= .accessibility1 }
}
private enum LayoutDirectionKey: EnvironmentKey { static let defaultValue = LayoutDirection.leftToRight }
private enum DynamicTypeSizeKey: EnvironmentKey { static let defaultValue = DynamicTypeSize.large }
extension EnvironmentValues {
    public var layoutDirection: LayoutDirection { get { self[LayoutDirectionKey.self] } set { self[LayoutDirectionKey.self] = newValue } }
    public var dynamicTypeSize: DynamicTypeSize { get { self[DynamicTypeSizeKey.self] } set { self[DynamicTypeSizeKey.self] = newValue } }
}

extension Font.TextStyle {
    /// How large it is in points, for each size of text that a user can choose.
    func size(_ size: DynamicTypeSize) -> CGFloat {
        let sizes: [CGFloat] = switch self {
        case .largeTitle: [31, 32, 33, 34, 36, 38, 40, 44, 48, 52, 56, 60]
        case .title: [25, 26, 27, 28, 30, 32, 34, 38, 43, 48, 53, 58]
        case .title2: [19, 20, 21, 22, 24, 26, 28, 34, 39, 44, 50, 56]
        case .title3: [17, 18, 19, 20, 22, 24, 26, 31, 37, 43, 49, 55]
        case .headline, .body: [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53]
        case .callout: [13, 14, 15, 16, 18, 20, 22, 26, 32, 38, 44, 51]
        case .subheadline: [12, 13, 14, 15, 17, 19, 21, 25, 30, 36, 42, 49]
        case .footnote: [12, 12, 12, 13, 15, 17, 19, 23, 27, 33, 38, 44]
        case .caption: [11, 11, 11, 12, 14, 16, 18, 22, 26, 32, 37, 43]
        case .caption2: [11, 11, 11, 11, 13, 15, 17, 20, 24, 29, 34, 40]
        }
        return sizes[DynamicTypeSize.allCases.firstIndex(of: size)!]
    }
}

/// A number that grows with the user's text as a style of text does.
@propertyWrapper public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    private let base: Value
    private let style: Font.TextStyle
    @Environment(\.dynamicTypeSize) private var size
    public init(wrappedValue: Value, relativeTo textStyle: Font.TextStyle) {
        base = wrappedValue
        style = textStyle
    }
    public init(wrappedValue: Value) { self.init(wrappedValue: wrappedValue, relativeTo: .body) }
    public var wrappedValue: Value { size == .large ? base : base * Value(Double(style.size(size) / style.size(.large))) }
}
extension ScaledMetric: Sendable where Value: Sendable {}

private struct EnvironmentChange<Value>: PrimitiveModifier {
    var hasItem: Bool { false }
    let keyPath: WritableKeyPath<EnvironmentValues, Value>
    nonisolated(unsafe) let change: (inout Value) -> Void
    func environment(_ outer: EnvironmentValues) -> EnvironmentValues {
        var values = outer
        change(&values[keyPath: keyPath])
        return values
    }
}
extension View {
    nonisolated public func transformEnvironment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, transform: @escaping (inout V) -> Void) -> some View {
        modifier(EnvironmentChange(keyPath: keyPath, change: transform))
    }
    nonisolated public func dynamicTypeSize(_ size: DynamicTypeSize) -> some View { environment(\.dynamicTypeSize, size) }
    /// The size around it, or the nearest that is in the range.
    nonisolated public func dynamicTypeSize<T: RangeExpression>(_ range: T) -> some View where T.Bound == DynamicTypeSize {
        transformEnvironment(\.dynamicTypeSize) { size in
            let allowed = DynamicTypeSize.allCases.filter(range.contains)
            if !range.contains(size), let first = allowed.first, let last = allowed.last { size = size < first ? first : last }
        }
    }
}

// MARK: Mirroring

/// Whether a view is mirrored where text runs the other way. How it is laid out follows the direction in any case.
public struct LayoutDirectionBehavior: Hashable, Sendable {
    let mirrored: LayoutDirection?
    public static let fixed = LayoutDirectionBehavior(mirrored: nil)
    public static let mirrors = mirrors(in: .rightToLeft)
    public static func mirrors(in direction: LayoutDirection) -> LayoutDirectionBehavior { LayoutDirectionBehavior(mirrored: direction) }
}
private struct MirrorModifier: PrimitiveModifier, Equatable {
    let behavior: LayoutDirectionBehavior
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { MirrorItem(self, inner, node) }
}
@MainActor private final class MirrorItem: ModifierItem<MirrorModifier> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard modifier.behavior.mirrored == node.environment.layoutDirection else { return inner.render(frame, proposal, &pass) }
        wrap(frame, proposal, &pass, ["scaleX": .number(-1)])
    }
}
extension View {
    nonisolated public func flipsForRightToLeftLayoutDirection(_ enabled: Bool) -> some View { layoutDirectionBehavior(enabled ? .mirrors : .fixed) }
    nonisolated public func layoutDirectionBehavior(_ behavior: LayoutDirectionBehavior) -> some View { modifier(MirrorModifier(behavior: behavior)) }
}

// MARK: Modifiers of modifiers

/// A modifier that becomes another one by what is around it.
@MainActor @preconcurrency public protocol EnvironmentalModifier: ViewModifier where Body == Never {
    associatedtype ResolvedModifier: ViewModifier
    func resolve(in environment: EnvironmentValues) -> ResolvedModifier
}
extension EnvironmentalModifier {
    public static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> {
        ResolvedNode(view, context)
    }
}
private final class ResolvedNode<V: View, M: EnvironmentalModifier>: _TypedNode<ModifiedContent<V, M>> {
    private var content: _TypedNode<ModifiedContent<V, M.ResolvedModifier>>!
    override init(_ view: ModifiedContent<V, M>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { content.items }
    override var pieces: [Piece] { own(content.pieces) }
    override var children: [_ViewNode] { [content] }
    override func evaluate() {
        let resolved = ModifiedContent(content: view.content, modifier: view.modifier.resolve(in: environment))
        if let content { content.update(resolved, environment) } else {
            content = ModifiedContent._makeNode(resolved, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
}

@frozen public struct EmptyModifier: ViewModifier {
    public static let identity = EmptyModifier()
    nonisolated public init() {}
    public typealias Body = Never
    public static func _makeNode<V: View>(_ view: ModifiedContent<V, Self>, _ context: _NodeContext) -> _TypedNode<ModifiedContent<V, Self>> {
        SlotsNode(view, context) { [(key: 0, view: $0.content)] }
    }
}
