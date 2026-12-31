import CoreLocation
import SwiftUI

/// Gives its content a way to ask the map in it where places are on the screen.
@MainActor @preconcurrency public struct MapReader<Content: View>: View {
    private let content: (MapProxy) -> Content
    @State private var scope = MapScope()
    public init(@ViewBuilder content: @escaping (MapProxy) -> Content) { self.content = content }
    public var body: some View { content(MapProxy(scope: scope)).onPreferenceChange(MapFound.Key.self) { [scope] in scope.take($0?.model) } }
}

/// Between places on Earth and points on the screen, as the map was last drawn. Nil without a map, and for what it does not show.
public struct MapProxy {
    let scope: MapScope
    /// The camera that would show all of it in a map of this size.
    public func camera(framing region: MKCoordinateRegion) -> MapCamera { camera(.region(region)) }
    public func camera(framing rect: MKMapRect) -> MapCamera { camera(.rect(rect)) }
    public func camera(framing item: MKMapItem, allowPitch: Bool = true) -> MapCamera { camera(.item(item, allowsAutomaticPitch: allowPitch)) }
    private func camera(_ position: MapCameraPosition) -> MapCamera {
        MainActor.assumeIsolated {
            // One that is nowhere is framed by the camera as it is.
            if let model = scope.model, model.view.size.width > 0 { return model.camera(for: position) ?? model.view.camera(at: model.middle) }
            // Before there is a map, as in one of the size of a phone.
            let model = MapModel()
            _ = model.take(MapSettings(), size: CGSize(width: 390, height: 844), insets: EdgeInsets())
            return model.camera(for: position) ?? model.view.camera(at: model.middle)
        }
    }

    public func convert(_ coordinate: CLLocationCoordinate2D, to space: some CoordinateSpaceProtocol) -> CGPoint? {
        MainActor.assumeIsolated {
            guard let (model, origin) = place(in: space), let point = model.view.project(MKMapPoint(coordinate)), CGRect(origin: .zero, size: model.view.size).contains(point) else { return nil }
            return CGPoint(x: point.x + origin.x, y: point.y + origin.y)
        }
    }
    public func convert(_ point: CGPoint, from space: some CoordinateSpaceProtocol) -> CLLocationCoordinate2D? {
        MainActor.assumeIsolated {
            guard let (model, origin) = place(in: space) else { return nil }
            let there = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
            guard CGRect(origin: .zero, size: model.view.size).contains(there), let place = model.view.unproject(there), place.y >= 0, place.y <= World.width else { return nil }
            return MKMapPoint(x: World.wrapped(place.x), y: place.y).coordinate
        }
    }
    /// The map, and where its picture begins in the space: a part of it lies under the bars.
    @MainActor private func place(in space: some CoordinateSpaceProtocol) -> (MapModel, CGPoint)? {
        guard let model = scope.model, let geometry = model.geometry, model.view.size.width > 0 else { return nil }
        let frame = geometry.frame(in: space)
        return (model, CGPoint(x: frame.minX - model.room.minX, y: frame.minY - model.room.minY))
    }
}
