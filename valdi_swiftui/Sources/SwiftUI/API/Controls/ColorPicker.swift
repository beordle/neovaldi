import Foundation

/// A swatch that opens a sheet with the color's parts.
public struct ColorPicker<Label: View>: View {
    let selection: Binding<Color>
    let supportsOpacity: Bool
    nonisolated(unsafe) let label: Label
    @State private var isOpen = false
    @Environment(\.isEnabled) private var isEnabled
    nonisolated public init(selection: Binding<Color>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) {
        self.selection = selection
        self.supportsOpacity = supportsOpacity
        self.label = label()
    }
    @MainActor @preconcurrency public var body: some View { Named(label) { name in LabeledControl(label: label) { swatch(name ?? "") } } }
    private func swatch(_ name: String) -> some View {
        Button { isOpen = true } label: {
            Circle().fill(selection.wrappedValue).padding(4).overlay { Ring().fill(.conicGradient(Gradient(colors: Hue.colors).colorSpace(.device), center: .center), style: FillStyle(eoFill: true)) }.frame(width: 28, height: 28)
        }
        .buttonStyle(.plain).opacity(isEnabled ? 1 : 0.4).accessibility(["accessibilityLabel": .string(name)])
        .sheet(isPresented: $isOpen) { ColorSheet(selection: selection, supportsOpacity: supportsOpacity).presentationDetents([.height(supportsOpacity ? 380 : 320)]) }
    }
}
extension ColorPicker {
    nonisolated public init(selection: Binding<CGColor>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) {
        self.init(selection: Binding<Color>(get: {
            let parts = selection.wrappedValue.components ?? [0, 0, 0, 1]
            return Color(.sRGB, red: Double(parts[0]), green: Double(parts[1]), blue: Double(parts[2]), opacity: Double(parts[3]))
        }, set: {
            let color = $0.resolved(in: EnvironmentValues())
            selection.wrappedValue = CGColor(red: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: CGFloat(color.opacity))
        }), supportsOpacity: supportsOpacity, label: label)
    }
}
extension ColorPicker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<CGColor>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<CGColor>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(title) }
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Color>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Color>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(title) }
    }
}
/// Two circles, of which the space between is filled: a line has only one color.
private struct Ring: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path(ellipseIn: rect)
        path.addEllipse(in: rect.insetBy(dx: 3, dy: 3))
        return path
    }
}
private enum Hue { static let colors = (0...6).map { Color(hue: Double($0) / 6, saturation: 1, brightness: 1) } }

private struct ColorSheet: View {
    let selection: Binding<Color>
    let supportsOpacity: Bool
    /// What the sliders say: a grey has no hue to read back from it, and black no saturation.
    struct Parts: Equatable { var hue = 0.0, saturation = 0.0, brightness = 0.0, opacity = 1.0; var color: Color { Color(hue: hue, saturation: saturation, brightness: brightness, opacity: opacity) } }
    @State private var parts: Parts?
    @Environment(\.self) private var environment
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let isChinese = environment.locale.identifier.hasPrefix("zh")
        let current = parts ?? { let parts = selection.wrappedValue.components(in: environment); return Parts(hue: parts.hue, saturation: parts.saturation, brightness: parts.brightness, opacity: parts.opacity) }()
        let binding = Binding(get: { current }, set: { parts = $0; selection.wrappedValue = $0.color })
        func at(hue: Double? = nil, saturation: Double? = nil, brightness: Double? = nil, opacity: Double = 1) -> Color {
            Parts(hue: hue ?? current.hue, saturation: saturation ?? current.saturation, brightness: brightness ?? current.brightness, opacity: opacity).color
        }
        return VStack(spacing: 18) {
            HStack {
                RoundedRectangle(cornerRadius: 10).fill(selection.wrappedValue).frame(width: 64, height: 44)
                Spacer()
                Button(isChinese ? "完成" : "Done") { dismiss() }.fontWeight(.semibold)
            }
            Track(value: binding.hue, name: isChinese ? "色相" : "Hue", colors: Hue.colors, thumb: at(saturation: 1, brightness: 1))
            Track(value: binding.saturation, name: isChinese ? "饱和度" : "Saturation", colors: [at(saturation: 0), at(saturation: 1)], thumb: at())
            Track(value: binding.brightness, name: isChinese ? "亮度" : "Brightness", colors: [.black, at(brightness: 1)], thumb: at())
            if supportsOpacity { Track(value: binding.opacity, name: isChinese ? "不透明度" : "Opacity", colors: [at(opacity: 0), at()], thumb: at()) }
        }.padding(20)
    }
}
/// A slider whose line shows what every place on it would give: a part of a color goes evenly in the numbers of a display, not for the eye.
private struct Track: View {
    let value: Binding<Double>
    let name: String
    let colors: [Color]
    let thumb: Color
    var body: some View {
        GeometryReader { proxy in
            let room = proxy.size.width - 32
            ZStack(alignment: .leading) {
                Capsule().fill(.linearGradient(Gradient(colors: colors).colorSpace(.device), startPoint: .leading, endPoint: .trailing)).overlay { Capsule().strokeBorder(Color.separator, lineWidth: 0.5) }
                Circle().fill(thumb).padding(3).background(Color.white, in: Circle()).frame(width: 32, height: 32).offset(x: room * CGFloat(value.wrappedValue))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value.wrappedValue = min(max(Double(($0.location.x - 16) / room), 0), 1) })
            .accessibility(["accessibilityLabel": .string(name), "accessibilityValue": .string("\(Int((value.wrappedValue * 100).rounded()))%")])
        }.frame(height: 32)
    }
}
