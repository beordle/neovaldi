import CoreLocation
import Foundation

/// Something at a place, for an `MKMapView`.
public protocol MKAnnotation: NSObjectProtocol {
    var coordinate: CLLocationCoordinate2D { get }
    var title: String? { get }
    var subtitle: String? { get }
}
extension MKAnnotation {
    public var title: String? { nil }
    public var subtitle: String? { nil }
}
/// Something that covers a part of the map.
public protocol MKOverlay: MKAnnotation {
    var boundingMapRect: MKMapRect { get }
    func intersects(_ mapRect: MKMapRect) -> Bool
}
extension MKOverlay {
    public func intersects(_ mapRect: MKMapRect) -> Bool { boundingMapRect.intersects(mapRect) }
}

open class MKShape: NSObject, MKAnnotation, @unchecked Sendable {
    public override init() { super.init() }
    open var title: String? { didSet { if title != oldValue { tell() } } }
    open var subtitle: String? { didSet { if subtitle != oldValue { tell() } } }
    open var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D() }
    /// The maps that show it, each of which shows what it is now.
    var shown: [ObjectIdentifier: () -> Void] = [:]
    func tell() { shown.values.forEach { $0() } }
}
open class MKPointAnnotation: MKShape, @unchecked Sendable {
    private var place = CLLocationCoordinate2D()
    public override init() { super.init() }
    public convenience init(coordinate: CLLocationCoordinate2D) { self.init(coordinate: coordinate, title: nil, subtitle: nil) }
    public convenience init(coordinate: CLLocationCoordinate2D, title: String?, subtitle: String?) {
        self.init()
        (place, self.title, self.subtitle) = (coordinate, title, subtitle)
    }
    /// The maps that show it move it there.
    open override var coordinate: CLLocationCoordinate2D {
        get { place }
        set {
            place = newValue
            tell()
        }
    }
}

open class MKMultiPoint: MKShape, @unchecked Sendable {
    let given: [MKMapPoint]
    private let room: UnsafeMutablePointer<MKMapPoint>
    init(_ points: [MKMapPoint]) {
        given = points
        room = .allocate(capacity: max(points.count, 1))
        room.initialize(from: points, count: points.count)
        super.init()
    }
    deinit { room.deallocate() }
    /// They are there for as long as the shape is.
    open func points() -> UnsafeMutablePointer<MKMapPoint> { room }
    open var pointCount: Int { given.count }
    open func getCoordinates(_ coords: UnsafeMutablePointer<CLLocationCoordinate2D>, range: NSRange) {
        for (index, point) in given[range.location..<range.location + range.length].enumerated() { coords[index] = point.coordinate }
    }
    /// How far along the whole line a point is, from 0 to 1, as the line is on the map.
    open func location(atPointIndex index: Int) -> CGFloat { CGFloat(shares[index]) }
    open func locations(at indexes: IndexSet) -> [CGFloat] { indexes.map { CGFloat(shares[$0]) } }
    private lazy var shares: [Double] = {
        var sums = [0.0]
        for (a, b) in zip(given, given.dropFirst()) { sums.append(sums.last! + hypot(b.x - a.x, b.y - a.y)) }
        return sums.map { sums.last! > 0 ? $0 / sums.last! : 0 }
    }()
    public var boundingMapRect: MKMapRect { MapOutline.bounds(given) }
    open override var coordinate: CLLocationCoordinate2D { boundingMapRect.isNull ? kCLLocationCoordinate2DInvalid : MKMapPoint(x: boundingMapRect.midX, y: boundingMapRect.midY).coordinate }
}
public func MKMapPointMake(_ x: Double, _ y: Double) -> MKMapPoint { MKMapPoint(x: x, y: y) }

open class MKPolyline: MKMultiPoint, MKOverlay, @unchecked Sendable {
    public convenience init(points: UnsafePointer<MKMapPoint>, count: Int) { self.init(Array(UnsafeBufferPointer(start: points, count: count))) }
    public convenience init(coordinates coords: UnsafePointer<CLLocationCoordinate2D>, count: Int) { self.init(UnsafeBufferPointer(start: coords, count: count).map(MKMapPoint.init)) }
    /// What is drawn.
    var way: [MKMapPoint] { given }
}
open class MKGeodesicPolyline: MKPolyline, @unchecked Sendable {
    private lazy var bent = MapOutline.shortest(through: given)
    override var way: [MKMapPoint] { bent }
    public override var boundingMapRect: MKMapRect { MapOutline.bounds(bent) }
}
open class MKPolygon: MKMultiPoint, MKOverlay, @unchecked Sendable {
    /// The holes in it.
    public private(set) var interiorPolygons: [MKPolygon]?
    public convenience init(points: UnsafePointer<MKMapPoint>, count: Int) { self.init(points: points, count: count, interiorPolygons: nil) }
    public convenience init(points: UnsafePointer<MKMapPoint>, count: Int, interiorPolygons: [MKPolygon]?) {
        self.init(Array(UnsafeBufferPointer(start: points, count: count)))
        self.interiorPolygons = interiorPolygons
    }
    public convenience init(coordinates coords: UnsafePointer<CLLocationCoordinate2D>, count: Int) { self.init(coordinates: coords, count: count, interiorPolygons: nil) }
    public convenience init(coordinates coords: UnsafePointer<CLLocationCoordinate2D>, count: Int, interiorPolygons: [MKPolygon]?) {
        self.init(UnsafeBufferPointer(start: coords, count: count).map(MKMapPoint.init))
        self.interiorPolygons = interiorPolygons
    }
    var rings: [[MKMapPoint]] { [given] + (interiorPolygons ?? []).map(\.given) }
}
open class MKMultiPolyline: MKShape, MKOverlay, @unchecked Sendable {
    public let polylines: [MKPolyline]
    public init(_ polylines: [MKPolyline]) { self.polylines = polylines }
    open var boundingMapRect: MKMapRect { polylines.reduce(.null) { $0.union($1.boundingMapRect) } }
    open override var coordinate: CLLocationCoordinate2D { MKMapPoint(x: boundingMapRect.midX, y: boundingMapRect.midY).coordinate }
}
open class MKMultiPolygon: MKShape, MKOverlay, @unchecked Sendable {
    public let polygons: [MKPolygon]
    public init(_ polygons: [MKPolygon]) { self.polygons = polygons }
    open var boundingMapRect: MKMapRect { polygons.reduce(.null) { $0.union($1.boundingMapRect) } }
    open override var coordinate: CLLocationCoordinate2D { MKMapPoint(x: boundingMapRect.midX, y: boundingMapRect.midY).coordinate }
}
open class MKCircle: MKShape, MKOverlay, @unchecked Sendable {
    /// In meters.
    public let radius: CLLocationDistance
    public let boundingMapRect: MKMapRect
    private let middle: CLLocationCoordinate2D
    open override var coordinate: CLLocationCoordinate2D { middle }
    private init(_ middle: CLLocationCoordinate2D, _ radius: CLLocationDistance) {
        (self.middle, self.radius, boundingMapRect) = (middle, radius, MapOutline.square(around: middle, radius))
    }
    public convenience init(center coord: CLLocationCoordinate2D, radius: CLLocationDistance) { self.init(coord, radius) }
    /// Around the middle of the rectangle, as wide as its longer side.
    public convenience init(mapRect: MKMapRect) {
        let middle = MKMapPoint(x: mapRect.midX, y: mapRect.midY).coordinate
        self.init(middle, max(mapRect.width, mapRect.height) / 2 * MKMetersPerMapPointAtLatitude(middle.latitude))
    }
}
