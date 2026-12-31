@_exported import CoreLocation
import Foundation

/// How large the world is once it is flat: the projection of Mercator on a square, as wide as the equator is long.
enum World {
    static let width = 268_435_456.0
    /// The equator of WGS 84 in meters.
    static let equator = 40_075_016.685578488
    /// Where the square ends. What lies nearer to a pole is not on it.
    static let farthest = 85.0511287798066
    /// The same place on the map, within the world.
    static func wrapped(_ x: Double) -> Double {
        let rest = x.truncatingRemainder(dividingBy: width)
        return rest < 0 ? rest + width : rest
    }
}

/// A place on the flat map, counted from its corner in the north-west.
public struct MKMapPoint: Sendable {
    public var x = 0.0
    public var y = 0.0
    public init() {}
    public init(x: Double, y: Double) { (self.x, self.y) = (x, y) }
    public init(_ coordinate: CLLocationCoordinate2D) {
        let latitude = min(max(coordinate.latitude, -World.farthest), World.farthest) * .pi / 180
        self.init(x: (coordinate.longitude + 180) / 360 * World.width, y: (1 - asinh(tan(latitude)) / .pi) / 2 * World.width)
    }
    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: atan(sinh(.pi * (1 - 2 * y / World.width))) * 180 / .pi, longitude: x / World.width * 360 - 180)
    }
    /// In meters along the Earth, not on the map.
    public func distance(to b: MKMapPoint) -> CLLocationDistance { Self.location(self).distance(from: Self.location(b)) }
    private static func location(_ point: MKMapPoint) -> CLLocation { CLLocation(latitude: point.coordinate.latitude, longitude: point.coordinate.longitude) }
}
/// A map shows what is near a pole larger than what is near the equator.
public func MKMetersPerMapPointAtLatitude(_ latitude: CLLocationDegrees) -> CLLocationDistance { World.equator / World.width * cos(latitude * .pi / 180) }
public func MKMapPointsPerMeterAtLatitude(_ latitude: CLLocationDegrees) -> Double { 1 / MKMetersPerMapPointAtLatitude(latitude) }

public struct MKMapSize: Sendable {
    public static let world = MKMapSize(width: World.width, height: World.width)
    public var width = 0.0
    public var height = 0.0
    public init() {}
    public init(width: Double, height: Double) { (self.width, self.height) = (width, height) }
}

public struct MKMapRect: Sendable {
    public static let null = MKMapRect(x: .infinity, y: .infinity, width: 0, height: 0)
    public static let world = MKMapRect(origin: MKMapPoint(), size: .world)
    public var origin = MKMapPoint()
    public var size = MKMapSize()
    public init() {}
    public init(origin: MKMapPoint, size: MKMapSize) { (self.origin, self.size) = (origin, size) }
    public init(x: Double, y: Double, width: Double, height: Double) { self.init(origin: MKMapPoint(x: x, y: y), size: MKMapSize(width: width, height: height)) }
    private init(from low: MKMapPoint, to high: MKMapPoint) { self.init(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y) }

    public var minX: Double { origin.x }
    public var minY: Double { origin.y }
    public var midX: Double { origin.x + size.width / 2 }
    public var midY: Double { origin.y + size.height / 2 }
    public var maxX: Double { origin.x + size.width }
    public var maxY: Double { origin.y + size.height }
    public var width: Double { size.width }
    public var height: Double { size.height }
    /// It begins nowhere, by an infinite number or one that is none.
    public var isNull: Bool { !origin.x.isFinite || !origin.y.isFinite }
    public var isEmpty: Bool { isNull || size.width == 0 || size.height == 0 }

    public func contains(_ point: MKMapPoint) -> Bool { !isNull && point.x >= minX && point.x < maxX && point.y >= minY && point.y < maxY }
    /// Nothing lies outside of anything.
    public func contains(_ rect2: MKMapRect) -> Bool { rect2.isNull || !isNull && rect2.minX >= minX && rect2.maxX <= maxX && rect2.minY >= minY && rect2.maxY <= maxY }
    public func intersects(_ rect2: MKMapRect) -> Bool { !intersection(rect2).isEmpty }
    public func union(_ rect2: MKMapRect) -> MKMapRect {
        if isNull { return rect2 }
        if rect2.isNull { return self }
        return MKMapRect(from: MKMapPoint(x: min(minX, rect2.minX), y: min(minY, rect2.minY)), to: MKMapPoint(x: max(maxX, rect2.maxX), y: max(maxY, rect2.maxY)))
    }
    public func intersection(_ rect2: MKMapRect) -> MKMapRect {
        guard !isNull, !rect2.isNull else { return .null }
        let low = MKMapPoint(x: max(minX, rect2.minX), y: max(minY, rect2.minY)), high = MKMapPoint(x: min(maxX, rect2.maxX), y: min(maxY, rect2.maxY))
        return low.x <= high.x && low.y <= high.y ? MKMapRect(from: low, to: high) : .null
    }
    public func insetBy(dx: Double, dy: Double) -> MKMapRect {
        guard !isNull, size.width >= 2 * dx, size.height >= 2 * dy else { return .null }
        return MKMapRect(x: minX + dx, y: minY + dy, width: size.width - 2 * dx, height: size.height - 2 * dy)
    }
    public func offsetBy(dx: Double, dy: Double) -> MKMapRect { isNull ? self : MKMapRect(x: minX + dx, y: minY + dy, width: size.width, height: size.height) }

    /// Whether it goes on past the edge of the world, where the other side of it begins.
    public var spans180thMeridian: Bool { !isNull && (minX < 0 || maxX > World.width) }
    /// The part of it that is past that edge, where the world has it.
    public var remainder: MKMapRect {
        guard spans180thMeridian else { return .null }
        if minX < 0 { return MKMapRect(x: minX + World.width, y: minY, width: min(-minX, size.width), height: size.height) }
        let start = max(minX, World.width)
        return MKMapRect(x: start - World.width, y: minY, width: maxX - start, height: size.height)
    }
}

/// What a map shows is as wide and as high as so many degrees.
public struct MKCoordinateSpan: Sendable {
    public var latitudeDelta: CLLocationDegrees = 0
    public var longitudeDelta: CLLocationDegrees = 0
    public init() {}
    public init(latitudeDelta: CLLocationDegrees, longitudeDelta: CLLocationDegrees) { (self.latitudeDelta, self.longitudeDelta) = (latitudeDelta, longitudeDelta) }
}
public struct MKCoordinateRegion: Sendable {
    public var center = CLLocationCoordinate2D()
    public var span = MKCoordinateSpan()
    public init() {}
    public init(center: CLLocationCoordinate2D, span: MKCoordinateSpan) { (self.center, self.span) = (center, span) }
    /// So many meters from its middle to the north and the south together, and to the west and the east.
    public init(center centerCoordinate: CLLocationCoordinate2D, latitudinalMeters: CLLocationDistance, longitudinalMeters: CLLocationDistance) {
        // How the ellipsoid of WGS 84 is bent there: along the meridian, and across it.
        let long = 6_378_137.0, flat = 1 / 298.257223563, square = flat * (2 - flat), latitude = centerCoordinate.latitude * .pi / 180
        let part = 1 - square * sin(latitude) * sin(latitude), across = long / part.squareRoot(), along = across * (1 - square) / part
        let parallel = across * cos(latitude)
        self.init(center: centerCoordinate, span: MKCoordinateSpan(latitudeDelta: min(latitudinalMeters / along * 180 / .pi, 180),
                                                                   longitudeDelta: parallel > 1 ? min(longitudinalMeters / parallel * 180 / .pi, 360) : 360))
    }
    public init(_ rect: MKMapRect) {
        let north = MKMapPoint(x: rect.minX, y: rect.minY).coordinate, south = MKMapPoint(x: rect.maxX, y: rect.maxY).coordinate
        var center = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
        center.longitude = remainder360(center.longitude)
        self.init(center: center, span: MKCoordinateSpan(latitudeDelta: north.latitude - south.latitude, longitudeDelta: south.longitude - north.longitude))
    }
    /// From its north-west to its south-east.
    var rect: MKMapRect {
        let north = MKMapPoint(CLLocationCoordinate2D(latitude: center.latitude + span.latitudeDelta / 2, longitude: center.longitude - span.longitudeDelta / 2))
        let south = MKMapPoint(CLLocationCoordinate2D(latitude: center.latitude - span.latitudeDelta / 2, longitude: center.longitude + span.longitudeDelta / 2))
        return MKMapRect(x: north.x, y: north.y, width: south.x - north.x, height: south.y - north.y)
    }
}
func remainder360(_ longitude: Double) -> Double { longitude >= -180 && longitude <= 180 ? longitude : remainder(longitude, 360) }

extension CLLocationCoordinate2D {
    var isFinite: Bool { latitude.isFinite && longitude.isFinite }
    func isSame(as other: Self) -> Bool { latitude == other.latitude && longitude == other.longitude }
}
extension MKCoordinateRegion {
    var isFinite: Bool { center.isFinite && span.latitudeDelta.isFinite && span.longitudeDelta.isFinite }
    func isSame(as other: Self) -> Bool { center.isSame(as: other.center) && span.latitudeDelta == other.span.latitudeDelta && span.longitudeDelta == other.span.longitudeDelta }
}
extension MKMapPoint { var isFinite: Bool { x.isFinite && y.isFinite } }
extension MKMapRect {
    var isFinite: Bool { origin.isFinite && size.width.isFinite && size.height.isFinite }
    func isSame(as other: Self) -> Bool { origin.x == other.origin.x && origin.y == other.origin.y && size.width == other.size.width && size.height == other.size.height }
}
