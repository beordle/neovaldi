import Foundation

/// What the user asked of the whole system, as far as the engine's host can tell.
public struct HostPreferences: Hashable, Sendable {
    public var reducesMotion = false, reducesTransparency = false, increasesContrast = false, invertsColors = false
    public init() {}
}
private enum HostPreferencesKey: EnvironmentKey { static let defaultValue = HostPreferences() }

public enum ColorSchemeContrast: Hashable, CaseIterable, Sendable { case standard, increased }

extension EnvironmentValues {
    var preferences: HostPreferences { get { self[HostPreferencesKey.self] } set { self[HostPreferencesKey.self] = newValue } }
    /// Whether to do without large movements.
    public var accessibilityReduceMotion: Bool { preferences.reducesMotion }
    /// Whether what stands behind something is to be hidden instead of shining through.
    public var accessibilityReduceTransparency: Bool { preferences.reducesTransparency }
    /// Whether the system turns the colors of the screen around: a picture may turn its own back.
    public var accessibilityInvertColors: Bool { preferences.invertsColors }
    public var colorSchemeContrast: ColorSchemeContrast { preferences.increasesContrast ? .increased : .standard }
}
