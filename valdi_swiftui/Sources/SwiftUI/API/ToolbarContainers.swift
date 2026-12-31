/// Which container shows a toolbar. Here each stack and each column always shows its own, as `local` asks for: nothing is handed up to one around it.
public struct ToolbarContainerBehavior: Equatable, Hashable, Sendable {
    private let isLocal: Bool
    public static let automatic = Self(isLocal: false), local = Self(isLocal: true)
}
/// Whether bars may stand at the side of the window. The system says on which devices they do; no browser's window is such a place, so they never do here, and
/// what is said about them stays without a use.
public struct ToolbarVerticalBehavior: Equatable, Hashable, Sendable {
    private let isDisabled: Bool
    public static let automatic = Self(isDisabled: false), disabled = Self(isDisabled: true)
}
/// What of a bar at the side gives way to the rest.
public struct ToolbarVerticalCompressionBehavior: Equatable, Hashable, Sendable {
    private let preferred: String?
    public static let automatic = Self(preferred: nil), prefersTabBar = Self(preferred: "tabs"), prefersToolbarItems = Self(preferred: "items")
}
extension View {
    nonisolated public func toolbarContainerBehavior(_ behavior: ToolbarContainerBehavior) -> some View { self }
    nonisolated public func toolbarVerticalBehavior(_ behavior: ToolbarVerticalBehavior) -> some View { self }
    nonisolated public func toolbarVerticalCompressionBehavior(_ behavior: ToolbarVerticalCompressionBehavior) -> some View { self }
}
extension EnvironmentValues {
    /// At which side the bar stands: at none.
    public var toolbarVerticalEdge: HorizontalEdge? { nil }
}
