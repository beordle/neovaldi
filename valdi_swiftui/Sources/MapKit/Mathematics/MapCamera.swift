import CoreLocation
import SwiftUI

/// From where a map is seen.
public struct MapCamera: Equatable, Sendable {
    public var centerCoordinate: CLLocationCoordinate2D
    /// From the middle of the map to the camera, in meters.
    public var distance: Double
    /// Where the top looks, to the right of north, in degrees.
    public var heading: Double
    /// How far it looks toward the horizon, 0 for straight down.
    public var pitch: Double
    public init(centerCoordinate: CLLocationCoordinate2D, distance: Double, heading: Double = 0, pitch: Double = 0) {
        (self.centerCoordinate, self.distance, self.heading, self.pitch) = (centerCoordinate, distance, heading, pitch)
    }
    public init(_ camera: MKMapCamera) {
        self.init(centerCoordinate: camera.centerCoordinate, distance: camera.centerCoordinateDistance, heading: camera.heading, pitch: Double(camera.pitch))
    }
    public static func == (a: Self, b: Self) -> Bool {
        a.centerCoordinate.isSame(as: b.centerCoordinate) && a.distance == b.distance && a.heading == b.heading && a.pitch == b.pitch
    }
}
extension MapCamera: Animatable {
    public var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { AnimatablePair(AnimatablePair(centerCoordinate.latitude, centerCoordinate.longitude), AnimatablePair(distance, AnimatablePair(heading, pitch))) }
        set {
            centerCoordinate = CLLocationCoordinate2D(latitude: newValue.first.first, longitude: newValue.first.second)
            (distance, heading, pitch) = (newValue.second.first, newValue.second.second.first, newValue.second.second.second)
        }
    }
}

/// Within what a camera stays: its middle in an area, and its distance in a range.
public struct MapCameraBounds {
    let area: MKMapRect?
    let minimumDistance, maximumDistance: Double?
    public init(centerCoordinateBounds: MKCoordinateRegion, minimumDistance: Double? = nil, maximumDistance: Double? = nil) {
        self.init(centerCoordinateBounds: centerCoordinateBounds.rect, minimumDistance: minimumDistance, maximumDistance: maximumDistance)
    }
    public init(centerCoordinateBounds: MKMapRect, minimumDistance: Double? = nil, maximumDistance: Double? = nil) {
        // One that is nowhere bounds nothing.
        (area, self.minimumDistance, self.maximumDistance) = (centerCoordinateBounds.isFinite ? centerCoordinateBounds : nil, minimumDistance, maximumDistance)
    }
    public init(minimumDistance: Double? = nil, maximumDistance: Double? = nil) { (area, self.minimumDistance, self.maximumDistance) = (nil, minimumDistance, maximumDistance) }
}

/// What the camera is to show, whatever the size of the map.
public struct MapCameraPosition: Equatable {
    indirect enum Kind {
        case automatic, byUser, camera(MapCamera), region(MKCoordinateRegion), rect(MKMapRect), item(MKMapItem, Bool), user(followsHeading: Bool, fallback: MapCameraPosition)
    }
    let kind: Kind
    static let byUser = MapCameraPosition(kind: .byUser)

    /// All that is on the map.
    public static var automatic: MapCameraPosition { MapCameraPosition(kind: .automatic) }
    public static func camera(_ camera: MapCamera) -> MapCameraPosition { MapCameraPosition(kind: .camera(camera)) }
    public static func region(_ region: MKCoordinateRegion) -> MapCameraPosition { MapCameraPosition(kind: .region(region)) }
    public static func rect(_ rect: MKMapRect) -> MapCameraPosition { MapCameraPosition(kind: .rect(rect)) }
    public static func item(_ item: MKMapItem, allowsAutomaticPitch: Bool = true) -> MapCameraPosition { MapCameraPosition(kind: .item(item, allowsAutomaticPitch)) }
    /// Goes with the user, and shows the fallback for as long as it is not known where they are.
    public static func userLocation(followsHeading: Bool = false, fallback: MapCameraPosition) -> MapCameraPosition {
        MapCameraPosition(kind: .user(followsHeading: followsHeading, fallback: fallback))
    }

    public var camera: MapCamera? { if case .camera(let camera) = kind { camera } else { nil } }
    public var region: MKCoordinateRegion? { if case .region(let region) = kind { region } else { nil } }
    public var rect: MKMapRect? { if case .rect(let rect) = kind { rect } else { nil } }
    public var item: MKMapItem? { if case .item(let item, _) = kind { item } else { nil } }
    public var allowsAutomaticPitch: Bool { if case .item(_, let allows) = kind { allows } else { false } }
    public var fallbackPosition: MapCameraPosition? { if case .user(_, let fallback) = kind { fallback } else { nil } }
    public var followsUserLocation: Bool { if case .user = kind { true } else { false } }
    public var followsUserHeading: Bool { if case .user(let follows, _) = kind { follows } else { false } }
    /// Whether the user has moved the map since the app last said what it shows.
    public var positionedByUser: Bool { if case .byUser = kind { true } else { false } }

    public static func == (a: Self, b: Self) -> Bool {
        switch (a.kind, b.kind) {
        case (.automatic, .automatic), (.byUser, .byUser): true
        case (.camera(let one), .camera(let other)): one == other
        case (.region(let one), .region(let other)): one.isSame(as: other)
        case (.rect(let one), .rect(let other)): one.isSame(as: other)
        case (.item(let one, let isPitched), .item(let other, let isOther)): one == other && isPitched == isOther
        case (.user(let one, let fallback), .user(let other, let another)): one == other && fallback == another
        default: false
        }
    }
}

/// How often the app hears that the camera has moved.
public struct MapCameraUpdateFrequency: Equatable, Sendable {
    let isContinuous: Bool
    /// With each frame.
    public static var continuous: MapCameraUpdateFrequency { MapCameraUpdateFrequency(isContinuous: true) }
    /// Once it has come to rest.
    public static var onEnd: MapCameraUpdateFrequency { MapCameraUpdateFrequency(isContinuous: false) }
}
public struct MapCameraUpdateContext {
    public let camera: MapCamera
    public let rect: MKMapRect
    public let region: MKCoordinateRegion
}

/// What the user may do with a map.
public struct MapInteractionModes: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let pan = MapInteractionModes(rawValue: 1), zoom = MapInteractionModes(rawValue: 2), pitch = MapInteractionModes(rawValue: 4), rotate = MapInteractionModes(rawValue: 8)
    public static let all: MapInteractionModes = [.pan, .zoom, .pitch, .rotate]
}

/// The camera of an `MKMapView`.
open class MKMapCamera: NSObject, NSCopying, @unchecked Sendable {
    open var centerCoordinate = CLLocationCoordinate2D()
    open var centerCoordinateDistance: CLLocationDistance = 0
    open var pitch: CGFloat = 0
    open var heading: CLLocationDirection = 0
    @available(*, deprecated, renamed: "centerCoordinateDistance") open var altitude: CLLocationDistance {
        get { centerCoordinateDistance * cos(Double(pitch) * .pi / 180) }
        set { centerCoordinateDistance = max(newValue, 0) / cos(Double(pitch) * .pi / 180) }
    }
    public override init() { super.init() }
    public convenience init(lookingAtCenter centerCoordinate: CLLocationCoordinate2D, fromDistance distance: CLLocationDistance, pitch: CGFloat, heading: CLLocationDirection) {
        self.init()
        (self.centerCoordinate, centerCoordinateDistance, self.pitch, self.heading) = (centerCoordinate, distance, pitch, heading)
    }
    /// The eye is over a place and looks at another.
    public convenience init(lookingAtCenter centerCoordinate: CLLocationCoordinate2D, fromEyeCoordinate eyeCoordinate: CLLocationCoordinate2D, eyeAltitude: CLLocationDistance) {
        let eye = MKMapPoint(eyeCoordinate), center = MKMapPoint(centerCoordinate), way = eye.distance(to: center)
        let heading = way == 0 ? 0 : atan2(remainder(center.x - eye.x, World.width), eye.y - center.y) * 180 / .pi
        self.init(lookingAtCenter: centerCoordinate, fromDistance: hypot(way, eyeAltitude), pitch: CGFloat(atan2(way, eyeAltitude) * 180 / .pi), heading: heading < 0 ? heading + 360 : heading)
    }
    /// So that a place is seen well in a map of that size.
    public convenience init(lookingAt mapItem: MKMapItem, forViewSize viewSize: CGSize, allowPitch: Bool) {
        var view = Viewpoint()
        view.size = viewSize
        view.show(item: mapItem, allowsPitch: allowPitch)
        self.init(lookingAtCenter: view.center.coordinate, fromDistance: view.distance, pitch: CGFloat(view.pitch), heading: 0)
    }
    convenience init(_ camera: MapCamera) {
        self.init(lookingAtCenter: camera.centerCoordinate, fromDistance: camera.distance, pitch: CGFloat(camera.pitch), heading: camera.heading)
    }
    public func copy(with zone: NSZone? = nil) -> Any { MKMapCamera(lookingAtCenter: centerCoordinate, fromDistance: centerCoordinateDistance, pitch: pitch, heading: heading) }
    open override func isEqual(_ object: Any?) -> Bool { (object as? MKMapCamera).map { MapCamera($0) == MapCamera(self) } ?? false }
    open override var hash: Int { centerCoordinate.latitude.hashValue ^ centerCoordinate.longitude.hashValue }
}

extension Viewpoint {
    /// As a camera sees it, that looks at a point of the picture.
    func camera(at middle: CGPoint) -> MapCamera {
        var there = self
        there.center = unproject(middle) ?? center
        var coordinate = there.center.coordinate
        coordinate.longitude = remainder360(coordinate.longitude)
        return MapCamera(centerCoordinate: coordinate, distance: there.distance, heading: heading, pitch: pitch)
    }
    /// What an app has reckoned may be no number, such as the middle of no places. Such a camera, rectangle or region is nowhere: false, and the map stays where it is.
    @discardableResult mutating func show(_ camera: MapCamera, at middle: CGPoint) -> Bool {
        guard camera.centerCoordinate.isFinite, !camera.distance.isNaN, camera.heading.isFinite, !camera.pitch.isNaN else { return false }
        center = MKMapPoint(camera.centerCoordinate)
        distance = camera.distance
        // From however far, there is no more to see than all of it.
        scale = max(scale, Double(size.height) / World.width, 1e-9)
        (heading, pitch) = (camera.heading, min(max(camera.pitch, 0), Self.steepest))
        bring(center, to: middle)
        return true
    }
    /// All of a rectangle, as large as it fits into `room`, from straight above.
    @discardableResult mutating func show(_ rect: MKMapRect, around place: MKMapPoint? = nil, in room: CGRect) -> Bool {
        guard rect.isFinite, room.width > 0, room.height > 0 else { return false }
        (heading, pitch) = (0, 0)
        let place = place ?? MKMapPoint(x: rect.midX, y: rect.midY)
        let across = 2 * max(rect.maxX - place.x, place.x - rect.minX), down = 2 * max(rect.maxY - place.y, place.y - rect.minY)
        scale = min(across > 0 ? Double(room.width) / across : .infinity, down > 0 ? Double(room.height) / down : .infinity)
        if !scale.isFinite { scale = Self.scale(zoom: Self.largestZoom) }
        bring(place, to: CGPoint(x: room.midX, y: room.midY))
        return true
    }
    /// The region stays in the middle of the room, though a map shows its northern and its southern half of different heights.
    @discardableResult mutating func show(_ region: MKCoordinateRegion, in room: CGRect) -> Bool { region.isFinite && show(region.rect, around: MKMapPoint(region.center), in: room) }
    /// A place with what is around it, half a kilometer to each side.
    @discardableResult mutating func show(item: MKMapItem, allowsPitch: Bool, in room: CGRect? = nil) -> Bool {
        let room = room ?? CGRect(origin: .zero, size: size), coordinate = item.location.coordinate
        guard show(MKCoordinateRegion(center: coordinate, latitudinalMeters: 1000, longitudinalMeters: 1000), in: room) else { return false }
        guard allowsPitch else { return true }
        pitch = 45
        bring(MKMapPoint(coordinate), to: CGPoint(x: room.midX, y: room.midY))
        return true
    }
}
