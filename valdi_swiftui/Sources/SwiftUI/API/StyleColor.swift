/// For modules that hand what they draw to something that knows colors and nothing else.
extension _ResolvedStyle {
    /// The one color that it is: red, green, blue and opacity from 0 to 1, in sRGB. Nil for what is more than that: a gradient, a picture, or one with shadows.
    package var onlyColor: [Double]? {
        guard case .color(let color) = paint, shadows.isEmpty, blend == .normal else { return nil }
        return [color.red, color.green, color.blue, color.opacity].map { min(max($0, 0), 1) }
    }
}
