import CoreLocation
import SwiftUI

/// What an app says of a map, by its initializer and by the modifiers around it.
@MainActor struct MapSettings {
    /// Who keeps what the camera shows.
    enum Holder {
        case own(MapCameraPosition), position(Binding<MapCameraPosition>), region(Binding<MKCoordinateRegion>), rect(Binding<MKMapRect>)
    }
    var holder = Holder.own(.automatic)
    var bounds: MapCameraBounds?
    var modes = MapInteractionModes.all
    var scope: Namespace.ID?
    var selection: SelectionAccess?
    /// Of the older maps.
    var tracking: Binding<MapUserTrackingMode>?
    var showsUser = false
    /// Told of the model that shows it, for a view of UIKit's.
    var owner: MapModel?

    var style = MapStyle.standard
    var changes: [CameraListener] = []
    var keyframes: CameraKeyframes?
    var isFeatureDisabled: (MapFeature) -> Bool = { _ in false }
    var featureContent: ((MapFeature) -> [MapItem])?
    var language = "en"
    var isDark = false, isStill = false
    var pixels: CGFloat = 1
}

/// What is selected, whatever type the app has for it.
@MainActor struct SelectionAccess {
    let get: () -> AnyHashable?
    let set: (AnyHashable?) -> Void
    /// Whether something with this tag can be selected.
    let accepts: (AnyHashable) -> Bool
    /// What selects a feature of the map itself; nil where none can be selected.
    let value: ((MapFeature) -> AnyHashable)?
    /// The feature that is selected.
    let feature: () -> MapFeature?
    /// What selects an item: its tag, or the identity that it has in a `ForEach`.
    func tag(of item: MapItem) -> AnyHashable? { ([item.look.tag].compactMap { $0 } + item.look.identities).first(where: accepts) }
}
extension SelectionAccess {
    init<Value: Hashable>(_ selection: Binding<Value?>) {
        var value: ((MapFeature) -> AnyHashable)?, feature: () -> MapFeature? = { nil }
        if let kind = Value.self as? any MapSelectable.Type {
            func make<S: MapSelectable>(_ kind: S.Type) -> (MapFeature) -> AnyHashable { { AnyHashable(S($0)) } }
            value = make(kind)
            feature = { (selection.wrappedValue as? any MapSelectable)?.feature }
        } else if Value.self == MapFeature.self {
            value = { AnyHashable($0) }
            feature = { selection.wrappedValue as? MapFeature }
        }
        self.init(get: { selection.wrappedValue.map { AnyHashable($0) } }, set: { selection.wrappedValue = $0?.base as? Value }, accepts: { $0.base is Value }, value: value, feature: feature)
    }
}

struct CameraListener {
    let frequency: MapCameraUpdateFrequency
    let action: (MapCameraUpdateContext) -> Void
}
/// Moves the camera by keyframes each time that a value changes.
struct CameraKeyframes {
    let trigger: Any
    let isSame: (Any) -> Bool
    let make: (MapCamera) -> (duration: Double, camera: (Double) -> MapCamera)
}

// MARK: Around the map

private enum StyleKey: EnvironmentKey { static let defaultValue = MapStyle.standard }
private enum ListenersKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: [CameraListener] = [] }
private enum KeyframesKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: CameraKeyframes? = nil }
private enum DisabledKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: (MapFeature) -> Bool = { _ in false } }
private enum FeatureContentKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: ((MapFeature) -> [MapItem])? = nil }
private enum ControlsKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: AnyView? = nil }
private enum VisibilityKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
private enum ScopesKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: [Namespace.ID: MapScope] = [:] }
private enum ModelKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: MapModel? = nil }
extension EnvironmentValues {
    var mapStyle: MapStyle { get { self[StyleKey.self] } set { self[StyleKey.self] = newValue } }
    var mapListeners: [CameraListener] { get { self[ListenersKey.self] } set { self[ListenersKey.self] = newValue } }
    var mapKeyframes: CameraKeyframes? { get { self[KeyframesKey.self] } set { self[KeyframesKey.self] = newValue } }
    var isMapFeatureDisabled: (MapFeature) -> Bool { get { self[DisabledKey.self] } set { self[DisabledKey.self] = newValue } }
    var mapFeatureContent: ((MapFeature) -> [MapItem])? { get { self[FeatureContentKey.self] } set { self[FeatureContentKey.self] = newValue } }
    /// Nil for those that every map has.
    var mapControls: AnyView? { get { self[ControlsKey.self] } set { self[ControlsKey.self] = newValue } }
    var mapControlVisibility: Visibility { get { self[VisibilityKey.self] } set { self[VisibilityKey.self] = newValue } }
    var mapScopes: [Namespace.ID: MapScope] { get { self[ScopesKey.self] } set { self[ScopesKey.self] = newValue } }
    var mapModel: MapModel? { get { self[ModelKey.self] } set { self[ModelKey.self] = newValue } }
}
/// Where a map says that it is there, for the controls beside it and for a `MapReader`.
@MainActor @Observable final class MapScope {
    private(set) weak var model: MapModel?
    func take(_ model: MapModel?) { if self.model !== model { self.model = model } }
}
/// A map says that it is there to the `MapReader` around it. Of several it is the first that counts.
struct MapFound: Equatable {
    weak var model: MapModel?
    static func == (a: Self, b: Self) -> Bool { a.model === b.model }
    enum Key: PreferenceKey {
        nonisolated(unsafe) static let defaultValue: MapFound? = nil
        static func reduce(value: inout MapFound?, nextValue: () -> MapFound?) { if value?.model == nil { value = nextValue() } }
    }
}

extension View {
    @MainActor @preconcurrency public func mapStyle(_ value: MapStyle) -> some View { environment(\.mapStyle, value) }
    /// Told when the camera has come to rest, or with each frame while it moves.
    @MainActor @preconcurrency public func onMapCameraChange(frequency: MapCameraUpdateFrequency = .onEnd, _ action: @escaping () -> Void) -> some View { onMapCameraChange(frequency: frequency) { (_: MapCameraUpdateContext) in action() } }
    @MainActor @preconcurrency public func onMapCameraChange(frequency: MapCameraUpdateFrequency = .onEnd, _ action: @escaping (MapCameraUpdateContext) -> Void) -> some View {
        transformEnvironment(\.mapListeners) { $0.append(CameraListener(frequency: frequency, action: action)) }
    }
    /// Moves the camera by keyframes when the trigger changes, until the user takes hold of the map.
    @MainActor @preconcurrency public func mapCameraKeyframeAnimator<Trigger: Equatable, Frames: Keyframes<MapCamera>>(trigger: Trigger, @KeyframesBuilder<MapCamera> keyframes: @escaping (MapCamera) -> Frames) -> some View {
        environment(\.mapKeyframes, CameraKeyframes(trigger: trigger, isSame: { $0 as? Trigger == trigger }) { camera in
            let line = KeyframeTimeline(initialValue: camera) { keyframes(camera) }
            return (line.duration, { line.value(time: $0) })
        })
    }
    @MainActor @preconcurrency public func mapFeatureSelectionDisabled(_ selectionDisabled: @escaping (MapFeature) -> Bool) -> some View { environment(\.isMapFeatureDisabled, selectionDisabled) }
    /// How the feature that is selected looks, by a `Marker` or an `Annotation`.
    @MainActor @preconcurrency public func mapFeatureSelectionContent(@MapContentBuilder content: @escaping (MapFeature) -> some MapContent) -> some View {
        environment(\.mapFeatureContent) { feature in
            _MapCollector.items(of: content(feature)).filter { if case .place = $0.content { true } else { false } }
        }
    }
    /// The controls that lie on the maps in here.
    @MainActor @preconcurrency public func mapControls(@ViewBuilder _ content: () -> some View) -> some View { environment(\.mapControls, AnyView(content())) }
    @MainActor @preconcurrency public func mapControlVisibility(_ visibility: Visibility) -> some View { environment(\.mapControlVisibility, visibility) }
    /// Ties the controls and the map in here that have this scope to each other.
    @MainActor @preconcurrency public func mapScope(_ scope: Namespace.ID) -> some View { modifier(ScopeModifier(id: scope)) }
}
private struct ScopeModifier: ViewModifier {
    let id: Namespace.ID
    @State private var scope = MapScope()
    func body(content: Content) -> some View { content.transformEnvironment(\.mapScopes) { [scope] in $0[id] = scope } }
}
