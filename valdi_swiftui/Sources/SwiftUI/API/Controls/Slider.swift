import Foundation

public struct Slider<Label: View, ValueLabel: View>: View {
    private let fraction: Binding<Double>
    private let scale: SliderScale
    private nonisolated(unsafe) let onEditingChanged: (Bool) -> Void
    private nonisolated(unsafe) let label: Label
    private let current: AnyView
    private nonisolated(unsafe) let least: ValueLabel?
    private nonisolated(unsafe) let most: ValueLabel?
    /// The value at which a finger took hold of the thumb.
    @State private var grip: Double?
    @State private var isEditing = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.sliderThumbVisibility) private var thumb

    nonisolated private init<V: BinaryFloatingPoint>(_ value: Binding<V>, _ bounds: ClosedRange<V>, step: V.Stride? = nil, _ label: Label, _ least: ValueLabel?, _ most: ValueLabel?, current: AnyView = AnyView(EmptyView()),
                                                     neutral: V? = nil, enabled: ClosedRange<V>? = nil, ticks: [SliderTick<V>]? = nil, _ onEditingChanged: @escaping (Bool) -> Void) where V.Stride: BinaryFloatingPoint {
        let low = Double(bounds.lowerBound), span = Double(bounds.upperBound) - low, step = step.map { Double($0) } ?? 0
        func place(_ value: V) -> Double { span > 0 ? pinned((Double(value) - low) / span) : 0 }
        (self.label, self.least, self.most, self.current, self.onEditingChanged) = (label, least, most, current, onEditingChanged)
        // A slider with steps marks them, unless it is told what to mark.
        let count = step > 0 && span > 0 ? (span / step).rounded(.down) : 0
        let marks = ticks.map { $0.map { SliderScale.Mark(place: place($0.value), label: $0.label) } } ?? (1...100 ~= count ? (0...Int(count)).map { SliderScale.Mark(place: Double($0) * step / span, label: nil) } : [])
        scale = SliderScale(neutral: neutral.map(place) ?? 0, enabled: enabled.map { place($0.lowerBound)...place($0.upperBound) } ?? 0...1, marks: marks, areGiven: ticks != nil, step: step > 0 && span > 0 ? step / span : 0.1)
        fraction = Binding(get: { place(value.wrappedValue) }, set: { new in
            var result = low + min(max(new, 0), 1) * span
            if step > 0 { result = min(low + ((result - low) / step).rounded() * step, low + span) }
            var allowed = V(result)
            if let enabled { allowed = min(max(allowed, enabled.lowerBound), enabled.upperBound) }
            value.wrappedValue = allowed
        })
    }

    @MainActor @preconcurrency public var body: some View {
        Named(label) { name in
            Named(current) { value in HStack(spacing: 12) { least; track(name ?? "", value); most }.foregroundStyle(isEnabled ? Color.primary : .tertiary) }
        }
    }
    private static var thumbSize: CGSize { CGSize(width: 38, height: 24) }
    private static var line: CGFloat { 6 }
    private func track(_ name: String, _ spokenValue: String?) -> some View {
        let knob = thumb == .hidden ? CGSize(width: Self.line, height: Self.line) : Self.thumbSize, height: CGFloat = 28, areLabeled = scale.marks.contains { $0.label != nil }
        return GeometryReader { proxy in
            let room = max(proxy.size.width - knob.width, 1), value = CGFloat(fraction.wrappedValue)
            let x = room * value, from = scale.neutral == 0 ? 0 : knob.width / 2 + room * CGFloat(scale.neutral), to = scale.neutral == 0 && value == 0 && thumb == .hidden ? 0 : x + knob.width / 2
            ZStack(alignment: .topLeading) {
                Capsule().fill(Color.fill).frame(height: Self.line).offset(y: (height - Self.line) / 2)
                Capsule().fill(.tint).frame(width: abs(to - from), height: Self.line).offset(x: min(from, to), y: (height - Self.line) / 2)
                // More marks than there is room for would only be a line.
                if scale.areGiven || room / CGFloat(max(scale.marks.count - 1, 1)) >= 8 {
                    ForEach(scale.marks.indices, id: \.self) { index in
                        let mark = scale.marks[index], place = knob.width / 2 + room * CGFloat(mark.place)
                        Circle().fill(Color.tertiary).frame(width: 4, height: 4).offset(x: place - 2, y: height + 1)
                        if let label = mark.label { label.font(.caption).foregroundStyle(Color.secondary).lineLimit(1).fixedSize().frame(width: 0).offset(x: place, y: height + 8) }
                    }
                }
                if thumb != .hidden {
                    Capsule().fill(Color.white).frame(width: knob.width, height: knob.height)
                        .shadow(color: Color(white: 0, opacity: grip != nil ? 0.22 : 0.12), radius: grip != nil ? 10 : 5, y: grip != nil ? 2 : 1).scaleEffect(grip != nil ? 1.2 : 1).offset(x: x, y: (height - knob.height) / 2)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let moved = value.translation
                if !isEditing, moved == .zero {
                    // Only the thumb is taken hold of: a finger elsewhere on the track may be about to scroll what it is in.
                    let isOnThumb = thumb == .hidden || abs(value.startLocation.x - x - knob.width / 2) <= max(knob.width, 44) / 2
                    withAnimation(.snappy(duration: 0.2)) { grip = isOnThumb ? fraction.wrappedValue : nil }
                    return
                }
                guard let grip else { return }
                if !isEditing {
                    guard abs(moved.width) >= 2, abs(moved.width) >= abs(moved.height) else { return }
                    isEditing = true
                    onEditingChanged(true)
                }
                fraction.wrappedValue = grip + Double(moved.width / room)
            }.onEnded { _ in
                withAnimation(.snappy(duration: 0.2)) { grip = nil }
                guard isEditing else { return }
                isEditing = false
                onEditingChanged(false)
            })
            // To the engine an input that edits no text is a slider.
            .accessibility(["accessibilityCategory": .string("input"), "accessibilityLabel": .string(name), "accessibilityStateDisabled": .bool(!isEnabled),
                            "accessibilityValue": .string(spokenValue ?? "\(Int((fraction.wrappedValue * 100).rounded()))%")])
            .accessibilityAdjustableAction { direction in
                onEditingChanged(true)
                fraction.wrappedValue += direction == .increment ? scale.step : -scale.step
                onEditingChanged(false)
            }
            .focusableControl()
        }
        .frame(height: areLabeled ? height + 24 : height).padding(.bottom, scale.marks.isEmpty || areLabeled ? 0 : 6).opacity(isEnabled ? 1 : 0.5)
    }
}
/// Where the things along a slider stand, from its start to its end.
private struct SliderScale: @unchecked Sendable {
    struct Mark { let place: Double; let label: AnyView? }
    let neutral: Double
    let enabled: ClosedRange<Double>
    let marks: [Mark]
    let areGiven: Bool
    /// How far it goes at once without a finger.
    let step: Double
}
private enum SliderThumbKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
extension EnvironmentValues { fileprivate var sliderThumbVisibility: Visibility { get { self[SliderThumbKey.self] } set { self[SliderThumbKey.self] = newValue } } }
extension View { nonisolated public func sliderThumbVisibility(_ visibility: Visibility) -> some View { environment(\.sliderThumbVisibility, visibility) } }

/// The label does not show, as on iOS: it is what a screen reader calls the slider.
extension Slider {
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, Label == EmptyView, ValueLabel == EmptyView {
        self.init(value, bounds, EmptyView(), nil, nil, onEditingChanged)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value, bounds, label(), nil, nil, onEditingChanged)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                                     @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, label(), minimumValueLabel(), maximumValueLabel(), onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                                     @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value, bounds, label(), nil, nil, onEditingChanged)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                                     minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel, @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, label(), minimumValueLabel, maximumValueLabel, onEditingChanged)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, Label == EmptyView, ValueLabel == EmptyView {
        self.init(value, bounds, step: step, EmptyView(), nil, nil, onEditingChanged)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label,
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value, bounds, step: step, label(), nil, nil, onEditingChanged)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label,
                                                     @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, step: step, label(), minimumValueLabel(), maximumValueLabel(), onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                                     @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value, bounds, step: step, label(), nil, nil, onEditingChanged)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                                     minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel, @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, step: step, label(), minimumValueLabel, maximumValueLabel, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label,
                                                     @ViewBuilder currentValueLabel: () -> some View = { EmptyView() },
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value, bounds, label(), nil, nil, current: AnyView(currentValueLabel()), neutral: neutralValue, enabled: enabledBounds, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label,
                                                     @ViewBuilder currentValueLabel: () -> some View = { EmptyView() }, @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, label(), minimumValueLabel(), maximumValueLabel(), current: AnyView(currentValueLabel()), neutral: neutralValue, enabled: enabledBounds, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label,
                                                     @ViewBuilder currentValueLabel: () -> some View = { EmptyView() },
                                                     @SliderTickBuilder<V> ticks: () -> some SliderTickContent<V>,
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value, bounds, label(), nil, nil, current: AnyView(currentValueLabel()), neutral: neutralValue, enabled: enabledBounds, ticks: Array(ticks().body), onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label,
                                                     @ViewBuilder currentValueLabel: () -> some View = { EmptyView() }, @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                                     @SliderTickBuilder<V> ticks: () -> some SliderTickContent<V>,
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, label(), minimumValueLabel(), maximumValueLabel(), current: AnyView(currentValueLabel()), neutral: neutralValue, enabled: enabledBounds, ticks: Array(ticks().body), onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label,
                                                     @ViewBuilder currentValueLabel: () -> some View = { EmptyView() },
                                                     tick: (V) -> SliderTick<V>? = { _ in nil },
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value, bounds, step: step, label(), nil, nil, current: AnyView(currentValueLabel()), neutral: neutralValue, enabled: enabledBounds, ticks: Self.steps(bounds, step).compactMap(tick), onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label,
                                                     @ViewBuilder currentValueLabel: () -> some View = { EmptyView() }, @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                                     tick: (V) -> SliderTick<V>? = { _ in nil },
                                                     onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value, bounds, step: step, label(), minimumValueLabel(), maximumValueLabel(), current: AnyView(currentValueLabel()), neutral: neutralValue, enabled: enabledBounds, ticks: Self.steps(bounds, step).compactMap(tick), onEditingChanged)
    }
    nonisolated private static func steps<V: BinaryFloatingPoint>(_ bounds: ClosedRange<V>, _ step: V.Stride) -> [V] where V.Stride: BinaryFloatingPoint {
        step > 0 ? Array(stride(from: bounds.lowerBound, through: bounds.upperBound, by: step)) : []
    }
}
