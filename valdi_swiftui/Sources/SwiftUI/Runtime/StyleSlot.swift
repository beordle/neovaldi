/// Holds a style and nothing else, so that what the style has of properties is bound like those of a view:
/// a style reads the environment of the control that it draws.
protocol StyleHolder: DynamicProperty { static var styleType: Any.Type { get } }
struct StyleSlot<Style>: StyleHolder {
    var style: Style
    static var styleType: Any.Type { Style.self }
}
/// What a style makes of a control.
struct StyledControl<Style, Made: View>: View {
    var slot: StyleSlot<Style>
    let make: @MainActor (Style) -> Made
    var body: some View { make(slot.style) }
    static func erased(_ style: Style, @ViewBuilder _ make: @escaping @MainActor (Style) -> Made) -> AnyView {
        AnyView(StyledControl(slot: StyleSlot(style: style), make: make))
    }
}

/// The styles set for one kind of control, the innermost first. A style that draws the control itself again, only a little
/// different, gets it in the style that was set outside of it.
final class StyleChain<Style>: @unchecked Sendable {
    let style: Style
    let outer: StyleChain?
    init(_ style: Style, _ outer: StyleChain? = nil) { (self.style, self.outer) = (style, outer) }
}
protocol StyleKey<Style>: EnvironmentKey where Value == StyleChain<Style> { associatedtype Style }
extension View {
    nonisolated func styled<K: StyleKey>(_ key: K.Type, _ style: K.Style) -> some View {
        modifier(EnvironmentModifier(value: style) { $0[key] = StyleChain($1, $0[key]) })
    }
    /// For what a style made: a control of the same kind in it is drawn as outside of the style.
    nonisolated func outside<K: StyleKey>(_ key: K.Type) -> some View {
        modifier(EnvironmentModifier(value: ()) { values, _ in values[key] = values[key].outer ?? K.defaultValue })
    }
    /// For what the app put into a control, which a style only places: it has the styles of its place again.
    nonisolated func inside<K: StyleKey>(_ key: K.Type, _ chain: StyleChain<K.Style>) -> some View { modifier(EnvironmentModifier(value: chain) { $0[key] = $1 }) }
}
