import CoreLocation
import SwiftUI

/// A map with the app's content on it. The page draws the ground from open map data; without a place to show, all content is in view.
@MainActor @preconcurrency public struct Map<Content: View>: View {
    private let content: Content
    public var body: some View { content }
    init(showing content: Content) { self.content = content }
}
/// What a `Map` shows whose selection has a type of the app's.
@MainActor @preconcurrency public struct MapContentView<SelectionValue: Hashable, Content: MapContent>: View {
    let settings: MapSettings, content: Content
    public var body: some View { MapScreen(settings: settings) { [content] in _MapCollector.items(of: content) } }
}
/// The same where features of the map can be selected as well.
@MainActor @preconcurrency public struct MapSelectableContentView<SelectionValue: MapSelectable, Content: MapContent>: View {
    let settings: MapSettings, content: Content
    public var body: some View { MapScreen(settings: settings) { [content] in _MapCollector.items(of: content) } }
}
private extension MapSettings {
    init(_ holder: Holder, _ bounds: MapCameraBounds?, _ modes: MapInteractionModes, _ scope: Namespace.ID?, _ selection: SelectionAccess? = nil) {
        self.init()
        (self.holder, self.bounds, self.modes, self.scope, self.selection) = (holder, bounds, modes, scope, selection)
    }
}

extension Map {
    public init(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, scope: Namespace.ID? = nil) where Content == MapContentView<Never, EmptyMapContent> {
        self.init(showing: MapContentView(settings: MapSettings(.own(.automatic), bounds, interactionModes, scope), content: EmptyMapContent()))
    }
    public init<C: MapContent>(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<Never, C> {
        self.init(showing: MapContentView(settings: MapSettings(.own(.automatic), bounds, interactionModes, scope), content: content()))
    }
    public init(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<MapFeature?>, scope: Namespace.ID? = nil) where Content == MapContentView<MapFeature, EmptyMapContent> {
        self.init(showing: MapContentView(settings: MapSettings(.own(.automatic), bounds, interactionModes, scope, SelectionAccess(selection)), content: EmptyMapContent()))
    }
    public init<C: MapContent>(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<MapFeature?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<MapFeature, C> {
        self.init(showing: MapContentView(settings: MapSettings(.own(.automatic), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
    @_disfavoredOverload public init<SelectedValue: Hashable>(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>, scope: Namespace.ID? = nil) where Content == MapContentView<SelectedValue, EmptyMapContent> {
        self.init(showing: MapContentView(settings: MapSettings(.own(.automatic), bounds, interactionModes, scope, SelectionAccess(selection)), content: EmptyMapContent()))
    }
    @_disfavoredOverload public init<SelectedValue: Hashable, C: MapContent>(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<SelectedValue, C> {
        self.init(showing: MapContentView(settings: MapSettings(.own(.automatic), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
    public init<SelectedValue: MapSelectable, C: MapContent>(bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapSelectableContentView<SelectedValue, C> {
        self.init(showing: MapSelectableContentView(settings: MapSettings(.own(.automatic), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
    public init(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, scope: Namespace.ID? = nil) where Content == MapContentView<Never, EmptyMapContent> {
        self.init(showing: MapContentView(settings: MapSettings(.position(position), bounds, interactionModes, scope), content: EmptyMapContent()))
    }
    public init<C: MapContent>(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<Never, C> {
        self.init(showing: MapContentView(settings: MapSettings(.position(position), bounds, interactionModes, scope), content: content()))
    }
    public init(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<MapFeature?>, scope: Namespace.ID? = nil) where Content == MapContentView<MapFeature, EmptyMapContent> {
        self.init(showing: MapContentView(settings: MapSettings(.position(position), bounds, interactionModes, scope, SelectionAccess(selection)), content: EmptyMapContent()))
    }
    public init<C: MapContent>(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<MapFeature?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<MapFeature, C> {
        self.init(showing: MapContentView(settings: MapSettings(.position(position), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
    @_disfavoredOverload public init<SelectedValue: Hashable, C: MapContent>(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<SelectedValue, C> {
        self.init(showing: MapContentView(settings: MapSettings(.position(position), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
    public init<SelectedValue: MapSelectable, C: MapContent>(position: Binding<MapCameraPosition>, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapSelectableContentView<SelectedValue, C> {
        self.init(showing: MapSelectableContentView(settings: MapSettings(.position(position), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
    public init(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, scope: Namespace.ID? = nil) where Content == MapContentView<Never, EmptyMapContent> {
        self.init(showing: MapContentView(settings: MapSettings(.own(initialPosition), bounds, interactionModes, scope), content: EmptyMapContent()))
    }
    public init<C: MapContent>(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<Never, C> {
        self.init(showing: MapContentView(settings: MapSettings(.own(initialPosition), bounds, interactionModes, scope), content: content()))
    }
    public init(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<MapFeature?>, scope: Namespace.ID? = nil) where Content == MapContentView<MapFeature, EmptyMapContent> {
        self.init(showing: MapContentView(settings: MapSettings(.own(initialPosition), bounds, interactionModes, scope, SelectionAccess(selection)), content: EmptyMapContent()))
    }
    public init<C: MapContent>(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<MapFeature?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<MapFeature, C> {
        self.init(showing: MapContentView(settings: MapSettings(.own(initialPosition), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
    @_disfavoredOverload public init<SelectedValue: Hashable, C: MapContent>(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapContentView<SelectedValue, C> {
        self.init(showing: MapContentView(settings: MapSettings(.own(initialPosition), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
    public init<SelectedValue: MapSelectable, C: MapContent>(initialPosition: MapCameraPosition, bounds: MapCameraBounds? = nil, interactionModes: MapInteractionModes = .all, selection: Binding<SelectedValue?>, scope: Namespace.ID? = nil, @MapContentBuilder content: () -> C) where Content == MapSelectableContentView<SelectedValue, C> {
        self.init(showing: MapSelectableContentView(settings: MapSettings(.own(initialPosition), bounds, interactionModes, scope, SelectionAccess(selection)), content: content()))
    }
}
