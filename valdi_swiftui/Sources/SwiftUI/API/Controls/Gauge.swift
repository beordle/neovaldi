import Foundation

/// A value within its bounds.
public struct Gauge<Label: View, CurrentValueLabel: View, BoundsLabel: View, MarkedValueLabels: View>: View {
    private nonisolated(unsafe) let configuration: GaugeStyleConfiguration
    @Environment(\.gaugeStyle) private var style

    nonisolated private init<V: BinaryFloatingPoint>(_ value: V, _ bounds: ClosedRange<V>, _ label: Label, _ current: CurrentValueLabel, _ least: BoundsLabel?, _ most: BoundsLabel?) {
        let span = bounds.upperBound - bounds.lowerBound, fraction = span > 0 ? pinned(Double((value - bounds.lowerBound) / span)) : 0
        configuration = GaugeStyleConfiguration(value: fraction, label: .init(view: AnyView(label)), currentValueLabel: current is EmptyView ? nil : .init(view: AnyView(current)),
                                                minimumValueLabel: least.map { .init(view: AnyView($0)) }, maximumValueLabel: most.map { .init(view: AnyView($0)) })
    }
    @MainActor @preconcurrency public var body: some View {
        Named(configuration.label) { name in
            Named(configuration.currentValueLabel ?? .init(view: AnyView(EmptyView()))) { value in styled(style, name ?? "", value ?? "\(Int((configuration.value * 100).rounded()))%") }
        }
    }
    private func styled<S: GaugeStyle>(_ style: S, _ name: String, _ spoken: String) -> AnyView {
        AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(GaugeStyleKey.self)
            .accessibilityElement(children: .ignore).accessibility(["accessibilityCategory": .string("view"), "accessibilityLabel": .string(name), "accessibilityValue": .string(spoken)]))
    }
}
extension Gauge {
    nonisolated public init<V: BinaryFloatingPoint>(value: V, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label)
    where CurrentValueLabel == EmptyView, BoundsLabel == EmptyView, MarkedValueLabels == EmptyView { self.init(value, bounds, label(), EmptyView(), nil, nil) }
    nonisolated public init<V: BinaryFloatingPoint>(value: V, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> CurrentValueLabel)
    where BoundsLabel == EmptyView, MarkedValueLabels == EmptyView { self.init(value, bounds, label(), currentValueLabel(), nil, nil) }
    nonisolated public init<V: BinaryFloatingPoint>(value: V, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> CurrentValueLabel,
                                                    @ViewBuilder minimumValueLabel: () -> BoundsLabel, @ViewBuilder maximumValueLabel: () -> BoundsLabel) where MarkedValueLabels == EmptyView {
        self.init(value, bounds, label(), currentValueLabel(), minimumValueLabel(), maximumValueLabel())
    }
}

@MainActor @preconcurrency public protocol GaugeStyle {
    associatedtype Body: View
    typealias Configuration = GaugeStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct GaugeStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct CurrentValueLabel: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct MinimumValueLabel: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct MaximumValueLabel: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    /// From 0 to 1.
    public var value: Double
    public var label: Label
    public var currentValueLabel: CurrentValueLabel?
    public var minimumValueLabel: MinimumValueLabel?
    public var maximumValueLabel: MaximumValueLabel?
}
private enum GaugeStyleKey: StyleKey { typealias Style = any GaugeStyle; static var defaultValue: StyleChain<any GaugeStyle> { StyleChain(DefaultGaugeStyle()) } }
extension EnvironmentValues { fileprivate var gaugeStyle: any GaugeStyle { self[GaugeStyleKey.self].style } }
extension View { nonisolated public func gaugeStyle<S: GaugeStyle>(_ style: S) -> some View { styled(GaugeStyleKey.self, style) } }

@MainActor @preconcurrency public struct DefaultGaugeStyle: GaugeStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { FilledLine(configuration: configuration) }
}
/// A line that is filled up to the value.
@MainActor @preconcurrency public struct LinearCapacityGaugeStyle: GaugeStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { FilledLine(configuration: configuration) }
}
@MainActor @preconcurrency public struct AccessoryLinearCapacityGaugeStyle: GaugeStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { FilledLine(configuration: configuration, alignment: .leading) }
}
/// A line with a marker at the value.
@MainActor @preconcurrency public struct AccessoryLinearGaugeStyle: GaugeStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { MarkedLine(configuration: configuration) }
}
/// An open ring with a marker at the value.
@MainActor @preconcurrency public struct AccessoryCircularGaugeStyle: GaugeStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { MarkedDial(configuration: configuration) }
}
/// A ring that is filled up to the value.
@MainActor @preconcurrency public struct AccessoryCircularCapacityGaugeStyle: GaugeStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { FilledRing(configuration: configuration) }
}
extension GaugeStyle where Self == DefaultGaugeStyle { @MainActor @preconcurrency public static var automatic: DefaultGaugeStyle { DefaultGaugeStyle() } }
extension GaugeStyle where Self == LinearCapacityGaugeStyle { @MainActor @preconcurrency public static var linearCapacity: LinearCapacityGaugeStyle { LinearCapacityGaugeStyle() } }
extension GaugeStyle where Self == AccessoryLinearCapacityGaugeStyle { @MainActor @preconcurrency public static var accessoryLinearCapacity: AccessoryLinearCapacityGaugeStyle { AccessoryLinearCapacityGaugeStyle() } }
extension GaugeStyle where Self == AccessoryLinearGaugeStyle { @MainActor @preconcurrency public static var accessoryLinear: AccessoryLinearGaugeStyle { AccessoryLinearGaugeStyle() } }
extension GaugeStyle where Self == AccessoryCircularGaugeStyle { @MainActor @preconcurrency public static var accessoryCircular: AccessoryCircularGaugeStyle { AccessoryCircularGaugeStyle() } }
extension GaugeStyle where Self == AccessoryCircularCapacityGaugeStyle { @MainActor @preconcurrency public static var accessoryCircularCapacity: AccessoryCircularCapacityGaugeStyle { AccessoryCircularCapacityGaugeStyle() } }

// MARK: Looks

/// A track, filled from its start to a fraction of it.
struct CapacityBar: View {
    let fraction: Double
    var height: CGFloat = 4
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.fill)
                Capsule().fill(.tint).frame(width: proxy.size.width * CGFloat(fraction))
            }
        }.frame(height: height)
    }
}
private struct FilledLine: View {
    let configuration: GaugeStyleConfiguration
    var alignment = HorizontalAlignment.center
    @Environment(\.labelsAreHidden) private var labelsAreHidden
    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            if !labelsAreHidden { configuration.label }
            HStack(spacing: 8) { configuration.minimumValueLabel; CapacityBar(fraction: configuration.value, height: 6); configuration.maximumValueLabel }
            configuration.currentValueLabel
        }
    }
}

/// The colors along a gauge: one, or those of a gradient.
private struct Scale {
    let stops: [GradientPaint.Stop]
    init(_ environment: EnvironmentValues) {
        let paint = TintShapeStyle()._resolve(in: environment).paint
        if case .gradient(let gradient) = paint { stops = gradient.stops } else { stops = [GradientPaint.Stop(color: paint.color, location: 0)] }
    }
    var isPlain: Bool { stops.count < 2 }
    func color(_ place: Double) -> Color {
        let after = stops.firstIndex { Double($0.location) >= place } ?? stops.count - 1, before = max(after - 1, 0), a = stops[before], b = stops[after]
        let span = Double(b.location - a.location), part = span > 0 ? min(max((place - Double(a.location)) / span, 0), 1) : 0
        func mix(_ from: Double, _ to: Double) -> Double { from + (to - from) * part }
        return Color(.sRGB, red: mix(a.color.red, b.color.red), green: mix(a.color.green, b.color.green), blue: mix(a.color.blue, b.color.blue), opacity: mix(a.color.opacity, b.color.opacity))
    }
    /// The colors of one part of it.
    func gradient(_ from: Double, _ to: Double) -> LinearGradient {
        LinearGradient(stops: (0...8).map { Gradient.Stop(color: color(from + (to - from) * Double($0) / 8), location: CGFloat($0) / 8) }, startPoint: .leading, endPoint: .trailing)
    }
}
private struct MarkedLine: View {
    let configuration: GaugeStyleConfiguration
    @Environment(\.self) private var environment
    var body: some View {
        let scale = Scale(environment), value = configuration.value, line: CGFloat = 6, gap: CGFloat = 1.5
        HStack(spacing: 6) {
            configuration.minimumValueLabel
            GeometryReader { proxy in
                // The marker is cut out of the line, so it is seen on any color.
                let room = max(proxy.size.width - line, 1), x = room * CGFloat(value), left = max(x - gap, 0), right = min(x + line + gap, proxy.size.width)
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(scale.gradient(0, value)).frame(width: left, height: line)
                    Rectangle().fill(scale.gradient(value, 1)).frame(width: proxy.size.width - right, height: line).offset(x: right)
                    Circle().fill(scale.color(value)).frame(width: line, height: line).offset(x: x)
                }.frame(width: proxy.size.width, height: line, alignment: .topLeading).clipShape(Capsule())
            }.frame(height: line)
            configuration.maximumValueLabel
        }.font(environment.font ?? .subheadline)
    }
}
/// Part of a ring, clockwise from its lower left end over the top.
private struct DialArc: Shape {
    let from, to: Double
    nonisolated static let start = 135.0, sweep = 270.0
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2, startAngle: .degrees(Self.start + Self.sweep * from), endAngle: .degrees(Self.start + Self.sweep * to), clockwise: false)
        return path
    }
}
private struct MarkedDial: View {
    let configuration: GaugeStyleConfiguration
    @Environment(\.self) private var environment
    private let side: CGFloat = 58, line: CGFloat = 6
    var body: some View {
        let scale = Scale(environment), value = configuration.value, radius = (side - line) / 2
        // Round ends reach half a line further, and a little is left free around the marker.
        let gap = Double((line + 1.5) / radius) * 180 / .pi / DialArc.sweep
        // One line has one color: a gradient is many short ones.
        let count = scale.isPlain ? 1 : 36
        let parts = (0..<count).flatMap { (index: Int) -> [(from: Double, to: Double)] in
            let from = Double(index) / Double(count), to = Double(index + 1) / Double(count)
            return [(from, min(to, value - gap)), (max(from, value + gap), to)].filter { $0.0 < $0.1 }
        }
        let angle = (DialArc.start + DialArc.sweep * value) * .pi / 180
        ZStack {
            ForEach(parts.indices, id: \.self) { index in
                let part = parts[index]
                DialArc(from: part.from, to: part.to).stroke(scale.color((part.from + part.to) / 2), style: StrokeStyle(lineWidth: line, lineCap: .round)).padding(line / 2)
            }
            Circle().fill(scale.color(value)).frame(width: line, height: line).offset(x: radius * CGFloat(cos(angle)), y: radius * CGFloat(sin(angle)))
            configuration.currentValueLabel.font(.system(size: 20, weight: .medium)).lineLimit(1).minimumScaleFactor(0.5).frame(width: side - 2 * line - 8)
            // Between the ends of the ring there is room for its bounds, or else for its name.
            Group {
                if configuration.minimumValueLabel != nil || configuration.maximumValueLabel != nil {
                    HStack(spacing: 4) { configuration.minimumValueLabel; configuration.maximumValueLabel }
                } else { configuration.label }
            }.font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.5).frame(width: side * 0.62).offset(y: radius - 2)
        }.frame(width: side, height: side)
    }
}
private struct FilledRing: View {
    let configuration: GaugeStyleConfiguration
    @Environment(\.self) private var environment
    private let side: CGFloat = 58, line: CGFloat = 6
    var body: some View {
        let color = Scale(environment).color(configuration.value)
        ZStack {
            Circle().inset(by: line / 2).stroke(color.opacity(0.3), lineWidth: line)
            Circle().inset(by: line / 2).trim(from: 0, to: CGFloat(configuration.value)).stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
            Group { if let current = configuration.currentValueLabel { current } else { configuration.label } }
                .font(.system(size: 20, weight: .medium)).lineLimit(1).minimumScaleFactor(0.5).frame(width: side - 2 * line - 8)
        }.frame(width: side, height: side)
    }
}
