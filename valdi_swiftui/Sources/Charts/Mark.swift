import SwiftUI

/// A mark as the chart's content describes it, before anything is known of scales or sizes.
struct Mark {
    enum Kind { case bar, line, area, point, rule, rectangle, sector, surface }
    /// Where it lies along one of the two dimensions.
    enum Place {
        /// Points from the start of the plot; nil for the middle of it.
        case fixed(CGFloat?)
        /// Points from the start of the plot; nil for the start and the end of it.
        case fixedSpan(CGFloat?, CGFloat?)
        case value(Encoded)
        case span(Encoded, Encoded)
        var first: Encoded? {
            switch self {
            case .fixed, .fixedSpan: nil
            case .value(let value), .span(let value, _): value
            }
        }
        var second: Encoded? { if case .span(_, let value) = self { value } else { nil } }
    }
    /// A look that comes from a value: what the value is, and the look once the scales are known.
    struct Dodge { var value: Encoded; var axis: Axis?; var span: MarkDimension }
    struct Note {
        var position: AnnotationPosition, alignment: Alignment, spacing: CGFloat?, overflow: AnnotationOverflowResolution
        /// Whether it asks how large its mark is.
        var isMeasuring = false
        var content: @MainActor (AnnotationContext) -> AnyView
    }
    enum SymbolSize { case area(CGFloat), box(CGSize) }
    enum Symbol { case shape(any ChartSymbolShape), view(AnyView) }

    var kind: Kind
    var x: Place, y: Place
    /// In a chart in space: how near it is.
    var z = Place.fixed(nil)
    var width = MarkDimension.automatic, height = MarkDimension.automatic
    var stacking = MarkStackingMethod.unstacked
    var series: Encoded?
    /// For a function: where it is defined. It is sampled once the scale of x is known.
    var function: PlotFunction?
    /// How high it is above two values, in a chart in space.
    var surface: SurfaceFunction?
    var angle: Encoded?
    var innerRadius = MarkDimension.automatic, outerRadius = MarkDimension.automatic, angularInset: CGFloat = 0

    // How it looks. What is nil was not said by anything around it so far: what is said next to a mark counts before what is said around it.
    var style: StyleBox?, styleValue: Encoded?
    var symbol: Symbol?, symbolValue: Encoded?
    var symbolSize: SymbolSize?, symbolSizeValue: Encoded?
    var line: StrokeStyle?, lineValue: Encoded?
    var interpolation: InterpolationMethod?
    /// In space: a style that goes by the shape, how light comes back from it, and what stands at a point.
    var solid = Solid()
    struct Solid { var style: BasicChart3DSurfaceStyle?, metalness: Double?, roughness: Double?, symbol: BasicChart3DSymbolShape?, rotation: Rotation3D?, size: CGFloat? }
    var opacity = 1.0
    var corner: (radius: CGFloat, style: RoundedCornerStyle)?
    var offsetStart = CGSize.zero, offsetEnd = CGSize.zero
    var dodge: Dodge?
    var notes: [Note] = []
    var zIndex: Double?
    var clip: (any Shape)?
    var alignsWithPlot: Bool?
    var accessibilityLabel: Text?, accessibilityValue: Text?, accessibilityIdentifier: String?, isAccessibilityHidden: Bool?
    /// The effects around it, the outermost last.
    var layers: [Int] = []

    init(_ kind: Kind, x: Place = .fixed(nil), y: Place = .fixed(nil)) { (self.kind, self.x, self.y) = (kind, x, y) }
}
/// A style that several marks were given at once.
final class StyleBox: @unchecked Sendable {
    let style: any ShapeStyle
    init(_ style: any ShapeStyle) { self.style = style }
    var shown: AnyShapeStyle { func any(_ style: some ShapeStyle) -> AnyShapeStyle { AnyShapeStyle(style) }; return any(style) }
    /// Whether two are drawn alike, and a mark of it looks like another, wherever it lies.
    lazy var plain: AnyHashable? = switch style {
    case let color as Color: AnyHashable(color)
    case let color as Color.Resolved: AnyHashable(color)
    case is TintShapeStyle, is ForegroundStyle, is BackgroundStyle, is SeparatorShapeStyle: AnyHashable(ObjectIdentifier(type(of: style)))
    default: nil
    }
    /// Whether nothing shines through it, for sure.
    lazy var isOpaque: Bool = switch style {
    case let color as Color: color.resolve(in: EnvironmentValues()).opacity >= 1
    case let color as Color.Resolved: color.opacity >= 1
    default: false
    }
}
/// What a line or an area shows that is a function.
struct PlotFunction: Sendable {
    enum Values: Sendable {
        case y(@Sendable (Double) -> Double)
        case span(@Sendable (Double) -> (yStart: Double, yEnd: Double))
        case point(@Sendable (Double) -> (x: Double, y: Double))
    }
    var domain: ClosedRange<Double>?
    var values: Values
    var labels: [PlotLabel]
}
struct SurfaceFunction: Sendable {
    var labels: (x: PlotLabel, y: PlotLabel, z: PlotLabel)
    var height: @Sendable (Double, Double) -> Double
}
/// Something done to several marks as to one picture.
struct Layer {
    enum Effect {
        case around(@MainActor (AnyView) -> AnyView)
        /// Leaves only what these marks cover.
        case mask([Mark])
    }
    var effect: Effect
}

/// Gathers the marks of a chart's content in their order.
public final class _MarkCollector {
    var marks: [Mark] = []
    var layers: [Layer] = []
    init() {}
    /// Does something to all marks that some content adds.
    @MainActor func change(_ content: some ChartContent, _ change: (inout Mark) -> Void) {
        let start = marks.count
        content._collect(into: self)
        for index in start..<marks.count { change(&marks[index]) }
    }
    /// Puts an effect around all that some content adds.
    @MainActor func surround(_ content: some ChartContent, _ effect: (_MarkCollector) -> Layer.Effect) {
        let start = marks.count
        content._collect(into: self)
        guard marks.count > start else { return }
        layers.append(Layer(effect: effect(self)))
        for index in start..<marks.count { marks[index].layers.append(layers.count - 1) }
    }
}
