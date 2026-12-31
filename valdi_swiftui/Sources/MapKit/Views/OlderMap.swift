import CoreLocation
import SwiftUI

/// How a map goes with the user.
public enum MapUserTrackingMode: Sendable { case none, follow, followWithHeading }

/// What the older initializers of `Map` put on it.
public protocol MapAnnotationProtocol {}
protocol MapAnnotationSource: MapAnnotationProtocol { var item: MapItem.Content { get } }

public struct MapMarker: MapAnnotationProtocol, MapAnnotationSource {
    let item: MapItem.Content, color: Color?
    public init(coordinate: CLLocationCoordinate2D, tint: Color? = nil) {
        color = tint
        item = .place(MapPlace(coordinate: coordinate, anchor: .bottom, isMarker: true, content: nil, title: AnyView(EmptyView()), isNamed: false))
    }
}
/// A pin, whose point is at the place.
public struct MapPin: MapAnnotationProtocol, MapAnnotationSource {
    let item: MapItem.Content
    public init(coordinate: CLLocationCoordinate2D, tint: Color? = nil) {
        item = .place(MapPlace(coordinate: coordinate, anchor: .bottom, isMarker: false, content: AnyView(PinShape(color: tint ?? .red)), title: AnyView(EmptyView()), isNamed: false))
    }
}
struct PinShape: View {
    let color: Color
    var body: some View {
        VStack(spacing: -1) {
            Circle().fill(color).frame(width: 16, height: 16).overlay(alignment: .topLeading) { Circle().fill(.white.opacity(0.5)).frame(width: 5, height: 5).offset(x: 3, y: 3) }
            Capsule().fill(.gray).frame(width: 2, height: 18)
        }
    }
}
public struct MapAnnotation<Content: View>: MapAnnotationProtocol, MapAnnotationSource {
    let item: MapItem.Content
    public init(coordinate: CLLocationCoordinate2D, anchorPoint: CGPoint = CGPoint(x: 0.5, y: 0.5), @ViewBuilder content: () -> Content) {
        item = .place(MapPlace(coordinate: coordinate, anchor: UnitPoint(x: anchorPoint.x, y: anchorPoint.y), isMarker: false, content: AnyView(content()), title: AnyView(EmptyView()), isNamed: false))
    }
}

@MainActor @preconcurrency public struct _DefaultMapContent: View {
    let settings: MapSettings
    public var body: some View { MapScreen(settings: settings) { [] } }
}
@MainActor @preconcurrency public struct _DefaultAnnotatedMapContent<Items: RandomAccessCollection>: View where Items.Element: Identifiable {
    let settings: MapSettings, items: Items, content: (Items.Element) -> any MapAnnotationProtocol
    public var body: some View {
        MapScreen(settings: settings) { [items, content] in
            items.compactMap { element in
                guard let source = content(element) as? any MapAnnotationSource else { return nil }
                var item = MapItem(id: MapIdentity(steps: [AnyHashable(element.id)]), content: source.item)
                item.look.tint = (source as? MapMarker)?.color.map { AnyShapeStyle($0) }
                return item
            }
        }
    }
}
extension Map {
    private static func settings(_ holder: MapSettings.Holder, _ modes: MapInteractionModes, _ showsUser: Bool, _ tracking: Binding<MapUserTrackingMode>?) -> MapSettings {
        var settings = MapSettings()
        (settings.holder, settings.modes, settings.showsUser, settings.tracking) = (holder, modes, showsUser, tracking)
        return settings
    }
    @available(*, deprecated, message: "Use Map initializers that take a MapContentBuilder instead")
    public init(coordinateRegion: Binding<MKCoordinateRegion>, interactionModes: MapInteractionModes = .all, showsUserLocation: Bool = false, userTrackingMode: Binding<MapUserTrackingMode>? = nil) where Content == _DefaultMapContent {
        self.init(showing: _DefaultMapContent(settings: Self.settings(.region(coordinateRegion), interactionModes, showsUserLocation, userTrackingMode)))
    }
    @available(*, deprecated, message: "Use Map initializers that take a MapContentBuilder instead")
    public init(mapRect: Binding<MKMapRect>, interactionModes: MapInteractionModes = .all, showsUserLocation: Bool = false, userTrackingMode: Binding<MapUserTrackingMode>? = nil) where Content == _DefaultMapContent {
        self.init(showing: _DefaultMapContent(settings: Self.settings(.rect(mapRect), interactionModes, showsUserLocation, userTrackingMode)))
    }
    @available(*, deprecated, message: "Use Map initializers that take a MapContentBuilder instead")
    public init<Items: RandomAccessCollection, Annotation: MapAnnotationProtocol>(coordinateRegion: Binding<MKCoordinateRegion>, interactionModes: MapInteractionModes = .all, showsUserLocation: Bool = false,
                                                                                 userTrackingMode: Binding<MapUserTrackingMode>? = nil, annotationItems: Items, annotationContent: @escaping (Items.Element) -> Annotation)
        where Content == _DefaultAnnotatedMapContent<Items>, Items.Element: Identifiable {
        self.init(showing: _DefaultAnnotatedMapContent(settings: Self.settings(.region(coordinateRegion), interactionModes, showsUserLocation, userTrackingMode), items: annotationItems, content: annotationContent))
    }
    @available(*, deprecated, message: "Use Map initializers that take a MapContentBuilder instead")
    public init<Items: RandomAccessCollection, Annotation: MapAnnotationProtocol>(mapRect: Binding<MKMapRect>, interactionModes: MapInteractionModes = .all, showsUserLocation: Bool = false,
                                                                                 userTrackingMode: Binding<MapUserTrackingMode>? = nil, annotationItems: Items, annotationContent: @escaping (Items.Element) -> Annotation)
        where Content == _DefaultAnnotatedMapContent<Items>, Items.Element: Identifiable {
        self.init(showing: _DefaultAnnotatedMapContent(settings: Self.settings(.rect(mapRect), interactionModes, showsUserLocation, userTrackingMode), items: annotationItems, content: annotationContent))
    }
}
