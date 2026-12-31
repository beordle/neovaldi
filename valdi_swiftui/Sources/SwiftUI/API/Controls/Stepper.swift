import Foundation

public struct Stepper<Label: View>: View {
    private nonisolated(unsafe) let label: Label
    private nonisolated(unsafe) let increment: (() -> Void)?
    private nonisolated(unsafe) let decrement: (() -> Void)?
    private nonisolated(unsafe) let onEditingChanged: (Bool) -> Void
    private nonisolated(unsafe) let value: ((Locale) -> String)?
    /// Whether a button is held and steps on: all of that is one editing.
    @State private var isHeld = false
    @Environment(\.locale) private var locale

    nonisolated private init(_ label: Label, value: ((Locale) -> String)? = nil, _ increment: (() -> Void)?, _ decrement: (() -> Void)?, _ onEditingChanged: @escaping (Bool) -> Void) {
        (self.label, self.value, self.increment, self.decrement, self.onEditingChanged) = (label, value, increment, decrement, onEditingChanged)
    }
    nonisolated private init<V: Strideable>(_ label: Label, _ value: Binding<V>, _ bounds: ClosedRange<V>?, _ step: V.Stride, spoken: ((Locale) -> String)? = nil, _ onEditingChanged: @escaping (Bool) -> Void) {
        let now = value.wrappedValue
        func go(_ step: V.Stride) -> () -> Void { { let new = value.wrappedValue.advanced(by: step); value.wrappedValue = bounds.map { min(max(new, $0.lowerBound), $0.upperBound) } ?? new } }
        self.init(label, value: spoken, bounds.map { now < $0.upperBound } ?? true ? go(step) : nil, bounds.map { now > $0.lowerBound } ?? true ? go(-step) : nil, onEditingChanged)
    }
    @MainActor @preconcurrency public var body: some View { Named(label) { name in LabeledControl(label: label) { buttons(name) } } }
    private func buttons(_ name: String?) -> some View {
        let isChinese = locale.identifier.hasPrefix("zh")
        func called(_ action: String) -> String { [name, action].compactMap { $0 }.joined(separator: ", ") }
        return HStack(spacing: 0) {
            button("minus", called(isChinese ? "减少" : "Decrement"), decrement)
            Rectangle().fill(Color.separator).frame(width: 1, height: 18)
            button("plus", called(isChinese ? "增加" : "Increment"), increment)
        }
        // A step does not close the menu that it is in.
        .buttonStyle(StepStyle()).environment(\.isInMenu, false).environment(\.afterButton, {}).buttonRepeatBehavior(.enabled)
        .environment(\.repeatingChanged, { isRepeating in
            isHeld = isRepeating
            onEditingChanged(isRepeating)
        }).background(Color.fill, in: Capsule())
    }
    private func button(_ symbol: String, _ name: String, _ action: (() -> Void)?) -> some View {
        Button {
            if !isHeld { onEditingChanged(true) }
            action?()
            if !isHeld { onEditingChanged(false) }
        } label: { Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(width: 46, height: 32) }
            .disabled(action == nil).accessibilityLabel(name).accessibility(value.map { ["accessibilityValue": .string($0(locale))] } ?? [:])
    }
}
private struct StepStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(isEnabled ? Color.primary : .tertiary).background(Color.fill.opacity(configuration.isPressed ? 1 : 0), in: Capsule())
    }
}
extension Stepper {
    nonisolated public init<V: Strideable>(value: Binding<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.init(label(), value, nil, step, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: Strideable>(value: Binding<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) {
        self.init(label(), value, nil, step, onEditingChanged)
    }
    nonisolated public init<F: ParseableFormatStyle>(value: Binding<F.FormatInput>, step: F.FormatInput.Stride = 1, format: F, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where F.FormatInput: BinaryFloatingPoint, F.FormatOutput == String {
        self.init(label(), value, nil, step, spoken: { format.read(in: $0).format(value.wrappedValue) }, onEditingChanged)
    }
    nonisolated public init<V: Strideable>(_ titleKey: LocalizedStringKey, value: Binding<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text {
        self.init(Text(titleKey), value, nil, step, onEditingChanged)
    }
    nonisolated public init<F: ParseableFormatStyle>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput>, step: F.FormatInput.Stride = 1, format: F, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text, F.FormatInput: BinaryFloatingPoint, F.FormatOutput == String {
        self.init(Text(titleKey), value, nil, step, spoken: { format.read(in: $0).format(value.wrappedValue) }, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: Strideable>(_ title: S, value: Binding<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text {
        self.init(Text(title), value, nil, step, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, F: ParseableFormatStyle>(_ title: S, value: Binding<F.FormatInput>, step: F.FormatInput.Stride = 1, format: F, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text, F.FormatInput: BinaryFloatingPoint, F.FormatOutput == String {
        self.init(Text(title), value, nil, step, spoken: { format.read(in: $0).format(value.wrappedValue) }, onEditingChanged)
    }
    nonisolated public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.init(label(), value, bounds, step, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) {
        self.init(label(), value, bounds, step, onEditingChanged)
    }
    nonisolated public init<F: ParseableFormatStyle>(value: Binding<F.FormatInput>, in bounds: ClosedRange<F.FormatInput>, step: F.FormatInput.Stride = 1, format: F, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where F.FormatInput: BinaryFloatingPoint, F.FormatOutput == String {
        self.init(label(), value, bounds, step, spoken: { format.read(in: $0).format(value.wrappedValue) }, onEditingChanged)
    }
    nonisolated public init<V: Strideable>(_ titleKey: LocalizedStringKey, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text {
        self.init(Text(titleKey), value, bounds, step, onEditingChanged)
    }
    nonisolated public init<F: ParseableFormatStyle>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput>, in bounds: ClosedRange<F.FormatInput>, step: F.FormatInput.Stride = 1, format: F, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text, F.FormatInput: BinaryFloatingPoint, F.FormatOutput == String {
        self.init(Text(titleKey), value, bounds, step, spoken: { format.read(in: $0).format(value.wrappedValue) }, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: Strideable>(_ title: S, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text {
        self.init(Text(title), value, bounds, step, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, F: ParseableFormatStyle>(_ title: S, value: Binding<F.FormatInput>, in bounds: ClosedRange<F.FormatInput>, step: F.FormatInput.Stride = 1, format: F, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text, F.FormatInput: BinaryFloatingPoint, F.FormatOutput == String {
        self.init(Text(title), value, bounds, step, spoken: { format.read(in: $0).format(value.wrappedValue) }, onEditingChanged)
    }
    nonisolated public init(@ViewBuilder label: () -> Label, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.init(label(), onIncrement, onDecrement, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init(onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) {
        self.init(label(), onIncrement, onDecrement, onEditingChanged)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text {
        self.init(Text(titleKey), onIncrement, onDecrement, onEditingChanged)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == Text {
        self.init(Text(title), onIncrement, onDecrement, onEditingChanged)
    }
}
