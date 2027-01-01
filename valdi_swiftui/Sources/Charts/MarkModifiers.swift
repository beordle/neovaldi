import SwiftUI

// What is said next to a mark counts before what is said around it: each change only fills in what is not known yet.
extension ChartContent {
    nonisolated private func changed(_ change: @escaping (inout Mark) -> Void) -> ChangedContent<Self> { ChangedContent(self, change) }

    nonisolated public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some ChartContent {
        let box = StyleBox(style)
        return changed { if $0.style == nil { $0.style = box } }
    }
    nonisolated public func foregroundStyle<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent { changed { $0.styleValue = $0.styleValue ?? value.encoded } }
    nonisolated public func symbol<S: ChartSymbolShape>(_ symbol: S) -> some ChartContent { changed { $0.symbol = $0.symbol ?? .shape(symbol) } }
    nonisolated public func symbol<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent { changed { $0.symbolValue = $0.symbolValue ?? value.encoded } }
    /// A view of its own at each point.
    nonisolated public func symbol<V: View>(@ViewBuilder symbol: () -> V) -> some ChartContent {
        let view = AnyView(symbol())
        return changed { $0.symbol = $0.symbol ?? .view(view) }
    }
    nonisolated public func symbolSize(_ size: CGSize) -> some ChartContent { changed { $0.symbolSize = $0.symbolSize ?? .box(size) } }
    nonisolated public func symbolSize(_ area: CGFloat) -> some ChartContent { changed { $0.symbolSize = $0.symbolSize ?? .area(area) } }
    nonisolated public func symbolSize<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent { changed { $0.symbolSizeValue = $0.symbolSizeValue ?? value.encoded } }
    nonisolated public func lineStyle(_ style: StrokeStyle) -> some ChartContent { changed { $0.line = $0.line ?? style } }
    nonisolated public func lineStyle<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent { changed { $0.lineValue = $0.lineValue ?? value.encoded } }
    nonisolated public func interpolationMethod(_ method: InterpolationMethod) -> some ChartContent { changed { $0.interpolation = $0.interpolation ?? method } }
    nonisolated public func opacity(_ value: Double) -> some ChartContent { changed { $0.opacity *= value } }
    nonisolated public func cornerRadius(_ radius: CGFloat, style: RoundedCornerStyle = .continuous) -> some ChartContent { changed { $0.corner = $0.corner ?? (radius, style) } }
    /// The shape fills the frame of each mark.
    nonisolated public func clipShape(_ shape: some Shape, style: FillStyle = FillStyle()) -> some ChartContent { changed { $0.clip = $0.clip ?? shape } }
    nonisolated public func zIndex(_ value: Double) -> some ChartContent { changed { $0.zIndex = $0.zIndex ?? value } }
    /// Points of a gradient are counted in the plot, not in each mark.
    nonisolated public func alignsMarkStylesWithPlotArea(_ aligns: Bool = true) -> some ChartContent { changed { $0.alignsWithPlot = $0.alignsWithPlot ?? aligns } }

    // MARK: Place

    nonisolated public func offset(_ value: CGSize) -> some ChartContent { offset(xStart: value.width, xEnd: value.width, yStart: value.height, yEnd: value.height) }
    nonisolated public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some ChartContent { offset(xStart: x, xEnd: x, yStart: y, yEnd: y) }
    @_disfavoredOverload nonisolated public func offset(x: CGFloat = 0, yStart: CGFloat = 0, yEnd: CGFloat = 0) -> some ChartContent { offset(xStart: x, xEnd: x, yStart: yStart, yEnd: yEnd) }
    @_disfavoredOverload nonisolated public func offset(xStart: CGFloat = 0, xEnd: CGFloat = 0, y: CGFloat = 0) -> some ChartContent { offset(xStart: xStart, xEnd: xEnd, yStart: y, yEnd: y) }
    @_disfavoredOverload nonisolated public func offset(xStart: CGFloat = 0, xEnd: CGFloat = 0, yStart: CGFloat = 0, yEnd: CGFloat = 0) -> some ChartContent {
        changed {
            $0.offsetStart = CGSize(width: $0.offsetStart.width + xStart, height: $0.offsetStart.height + yStart)
            $0.offsetEnd = CGSize(width: $0.offsetEnd.width + xEnd, height: $0.offsetEnd.height + yEnd)
        }
    }
    /// Beside each other instead of at one place, one for each of the values.
    nonisolated public func position<P: Plottable>(by value: PlottableValue<P>, axis: Axis? = nil, span: MarkDimension = .automatic) -> some ChartContent {
        changed { $0.dodge = $0.dodge ?? Mark.Dodge(value: value.encoded, axis: axis, span: span) }
    }

    // MARK: Annotations

    nonisolated private func annotated(_ position: AnnotationPosition, _ alignment: Alignment, _ spacing: CGFloat?, _ overflow: AnnotationOverflowResolution, isMeasuring: Bool,
                                       _ content: @escaping @MainActor (AnnotationContext) -> AnyView) -> some ChartContent {
        changed { $0.notes.append(.init(position: position, alignment: alignment, spacing: spacing, overflow: overflow, isMeasuring: isMeasuring, content: content)) }
    }
    nonisolated public func annotation<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) -> some ChartContent {
        let view = AnyView(content())
        return annotated(position, alignment, spacing, .automatic, isMeasuring: false) { _ in view }
    }
    nonisolated public func annotation<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: @escaping (AnnotationContext) -> C) -> some ChartContent {
        nonisolated(unsafe) let content = content
        return annotated(position, alignment, spacing, .automatic, isMeasuring: true) { AnyView(content($0)) }
    }
    nonisolated public func annotation<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil, overflowResolution: AnnotationOverflowResolution, @ViewBuilder content: () -> C) -> some ChartContent {
        let view = AnyView(content())
        return annotated(position, alignment, spacing, overflowResolution, isMeasuring: false) { _ in view }
    }
    nonisolated public func annotation<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil, overflowResolution: AnnotationOverflowResolution,
                                                @ViewBuilder content: @escaping (AnnotationContext) -> C) -> some ChartContent {
        nonisolated(unsafe) let content = content
        return annotated(position, alignment, spacing, overflowResolution, isMeasuring: true) { AnyView(content($0)) }
    }

    // MARK: Effects on several marks as on one picture

    nonisolated private func surrounded<V: View>(@ViewBuilder _ effect: @escaping @MainActor (AnyView) -> V) -> some ChartContent { LayeredContent(self) { _ in .around { AnyView(effect($0)) } } }
    nonisolated public func blur(radius: CGFloat) -> some ChartContent { surrounded { $0.blur(radius: radius) } }
    nonisolated public func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some ChartContent {
        surrounded { $0.compositingGroup().shadow(color: color, radius: radius, x: x, y: y) }
    }
    nonisolated public func compositingLayer() -> some ChartContent { surrounded { $0.compositingGroup() } }
    nonisolated public func compositingLayer<V: View>(style: (PlaceholderContentView<Self>) -> V) -> some ChartContent {
        let styled = style(PlaceholderContentView(standingFor: LayerPicture()))
        return surrounded { styled.environment(\.layerPicture, LayerPicture.Box(view: AnyView($0.compositingGroup()))) }
    }
    /// Shows of these marks only what others cover.
    nonisolated public func mask<C: ChartContent>(@ChartContentBuilder content: () -> C) -> some ChartContent {
        nonisolated(unsafe) let mask = content()
        return LayeredContent(self) { marks in
            let others = _MarkCollector()
            mask._collect(into: others)
            return .mask(others.marks)
        }
    }

    // MARK: Accessibility

    nonisolated public func accessibilityLabel(_ label: Text) -> some ChartContent { changed { $0.accessibilityLabel = $0.accessibilityLabel ?? label } }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> some ChartContent { accessibilityLabel(Text(labelKey)) }
    @_disfavoredOverload nonisolated public func accessibilityLabel(_ labelResource: LocalizedStringResource) -> some ChartContent { accessibilityLabel(Text(labelResource)) }
    @_disfavoredOverload nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S) -> some ChartContent { accessibilityLabel(Text(label)) }
    nonisolated public func accessibilityValue(_ valueDescription: Text) -> some ChartContent { changed { $0.accessibilityValue = $0.accessibilityValue ?? valueDescription } }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey) -> some ChartContent { accessibilityValue(Text(valueKey)) }
    @_disfavoredOverload nonisolated public func accessibilityValue(_ valueResource: LocalizedStringResource) -> some ChartContent { accessibilityValue(Text(valueResource)) }
    @_disfavoredOverload nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S) -> some ChartContent { accessibilityValue(Text(value)) }
    nonisolated public func accessibilityHidden(_ hidden: Bool) -> some ChartContent { changed { $0.isAccessibilityHidden = $0.isAccessibilityHidden ?? hidden } }
    nonisolated public func accessibilityIdentifier(_ identifier: String) -> some ChartContent { changed { $0.accessibilityIdentifier = $0.accessibilityIdentifier ?? identifier } }
}
/// Shows the picture of the marks where a style of a layer put it.
struct LayerPicture: View {
    struct Box { var view: AnyView }
    @Environment(\.layerPicture) private var picture
    nonisolated init() {}
    var body: some View { picture?.view }
}
private enum LayerPictureKey: EnvironmentKey { static var defaultValue: LayerPicture.Box? { nil } }
extension EnvironmentValues { var layerPicture: LayerPicture.Box? { get { self[LayerPictureKey.self] } set { self[LayerPictureKey.self] = newValue } } }

/// Where an annotation goes.
public struct AnnotationPosition: Hashable, Sendable {
    enum Place { case automatic, overlay, top, bottom, leading, trailing, topLeading, topTrailing, bottomLeading, bottomTrailing }
    let place: Place
    public static let automatic = Self(place: .automatic), overlay = Self(place: .overlay), top = Self(place: .top), bottom = Self(place: .bottom)
    public static let leading = Self(place: .leading), trailing = Self(place: .trailing)
    public static let topLeading = Self(place: .topLeading), topTrailing = Self(place: .topTrailing), bottomLeading = Self(place: .bottomLeading), bottomTrailing = Self(place: .bottomTrailing)
}
public struct AnnotationContext: Sendable {
    /// Of the box around what is annotated.
    public let targetSize: CGSize
}
/// What is done where an annotation has no room.
public struct AnnotationOverflowResolution: Hashable, Sendable {
    public struct Boundary: Hashable, Sendable {
        enum Box { case automatic, plot, chart }
        let box: Box
        public static let automatic = Self(box: .automatic), plot = Self(box: .plot), chart = Self(box: .chart)
    }
    public struct Strategy: Hashable, Sendable {
        enum Way: Hashable { case automatic, fit(Boundary), padScale, disabled }
        let way: Way
        public static let automatic = Self(way: .automatic), fit = Self(way: .fit(.automatic)), padScale = Self(way: .padScale), disabled = Self(way: .disabled)
        public static func fit(to boundary: Boundary) -> Strategy { Self(way: .fit(boundary)) }
    }
    let x, y: Strategy
    public init(x: Strategy = .automatic, y: Strategy = .automatic) { (self.x, self.y) = (x, y) }
    public static let automatic = Self()
}
