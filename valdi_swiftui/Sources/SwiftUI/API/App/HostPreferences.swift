import Foundation

/// What the user asked of the whole system, as far as the engine's host can tell.
public struct HostPreferences: Hashable, Sendable {
    public var reducesMotion = false, reducesTransparency = false, increasesContrast = false, invertsColors = false
    /// Whether the screen shows no colors, or only a few of the user's, and whether something else than a hand or a keyboard was seen to use the app.
    public var lacksColors = false, isAssisted = false
    /// Whether the keyboard has no Command key: Control is what that is, and Control as well.
    public var lacksCommandKey = false
    public init() {}
}
private enum HostPreferencesKey: EnvironmentKey { static let defaultValue = HostPreferences() }

private enum AssistedKey: EnvironmentKey { static let defaultValue: Bool? = nil }

public enum ColorSchemeContrast: Hashable, CaseIterable, Sendable { case standard, increased }

extension EnvironmentValues {
    var preferences: HostPreferences { get { self[HostPreferencesKey.self] } set { self[HostPreferencesKey.self] = newValue } }
    /// Whether to do without large movements.
    public var accessibilityReduceMotion: Bool { preferences.reducesMotion }
    /// Whether what stands behind something is to be hidden instead of shining through.
    public var accessibilityReduceTransparency: Bool { preferences.reducesTransparency }
    /// Whether the system turns the colors of the screen around: a picture may turn its own back.
    public var accessibilityInvertColors: Bool { preferences.invertsColors }
    /// Whether nothing is to be told by its color alone.
    public var accessibilityDifferentiateWithoutColor: Bool { preferences.lacksColors }
    /// Whether a picture that moves may do so by itself.
    public var accessibilityPlayAnimatedImages: Bool { !preferences.reducesMotion }
    /// Whether something reads or uses the app for the user. A page is not told of it: it notices when the first control is pressed that way.
    public var accessibilityEnabled: Bool {
        get { self[AssistedKey.self] ?? preferences.isAssisted }
        set { self[AssistedKey.self] = newValue }
    }
    public var accessibilityVoiceOverEnabled: Bool { preferences.isAssisted }
    public var colorSchemeContrast: ColorSchemeContrast { preferences.increasesContrast ? .increased : .standard }
}
