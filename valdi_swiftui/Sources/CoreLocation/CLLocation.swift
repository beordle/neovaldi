@_exported import Foundation

public typealias CLLocationDegrees = Double
public typealias CLLocationDistance = Double
public typealias CLLocationAccuracy = Double
public typealias CLLocationSpeed = Double
public typealias CLLocationSpeedAccuracy = Double
public typealias CLLocationDirection = Double
public typealias CLLocationDirectionAccuracy = Double

public let kCLLocationAccuracyBestForNavigation: CLLocationAccuracy = -2, kCLLocationAccuracyBest: CLLocationAccuracy = -1
public let kCLLocationAccuracyNearestTenMeters: CLLocationAccuracy = 10, kCLLocationAccuracyHundredMeters: CLLocationAccuracy = 100
public let kCLLocationAccuracyKilometer: CLLocationAccuracy = 1000, kCLLocationAccuracyThreeKilometers: CLLocationAccuracy = 3000
/// As coarse as it can be.
public let kCLLocationAccuracyReduced: CLLocationAccuracy = .greatestFiniteMagnitude
public let kCLDistanceFilterNone: CLLocationDistance = -1, CLLocationDistanceMax: CLLocationDistance = .greatestFiniteMagnitude
public let kCLHeadingFilterNone: CLLocationDegrees = -1
public let CLTimeIntervalMax: TimeInterval = .greatestFiniteMagnitude

/// A place on the Earth, by WGS 84.
public struct CLLocationCoordinate2D: Sendable {
    public var latitude: CLLocationDegrees = 0
    public var longitude: CLLocationDegrees = 0
    public init() {}
    public init(latitude: CLLocationDegrees, longitude: CLLocationDegrees) { (self.latitude, self.longitude) = (latitude, longitude) }
}
public func CLLocationCoordinate2DMake(_ latitude: CLLocationDegrees, _ longitude: CLLocationDegrees) -> CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
public func CLLocationCoordinate2DIsValid(_ coord: CLLocationCoordinate2D) -> Bool { abs(coord.latitude) <= 90 && abs(coord.longitude) <= 180 }
public let kCLLocationCoordinate2DInvalid = CLLocationCoordinate2D(latitude: -180, longitude: -180)

/// The floor of a building. The system makes these, and an app does not.
open class CLFloor: NSObject, @unchecked Sendable {
    /// 0 for the ground floor.
    public let level: Int
    private init(level: Int) { self.level = level }
}

/// Where the device was, when, and how well that is known. A negative accuracy says that what it belongs to is not known.
open class CLLocation: NSObject, NSCopying, @unchecked Sendable {
    public let coordinate: CLLocationCoordinate2D
    /// Above the sea as Core Location has it. A browser counts from the ellipsoid of WGS 84, which is off by up to a hundred meters: the shape of the
    /// sea is not known here.
    public let altitude: CLLocationDistance
    public let ellipsoidalAltitude: CLLocationDistance
    public let horizontalAccuracy, verticalAccuracy: CLLocationAccuracy
    public let course: CLLocationDirection, courseAccuracy: CLLocationDirectionAccuracy
    public let speed: CLLocationSpeed, speedAccuracy: CLLocationSpeedAccuracy
    public let timestamp: Date
    /// Nil where nobody says.
    public let sourceInformation: CLLocationSourceInformation?
    /// Nil for a place whose floor is not known: no browser knows it.
    open var floor: CLFloor? { nil }

    public convenience init(latitude: CLLocationDegrees, longitude: CLLocationDegrees) {
        self.init(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), altitude: 0, horizontalAccuracy: 0, verticalAccuracy: -1, timestamp: Date())
    }
    public convenience init(coordinate: CLLocationCoordinate2D, altitude: CLLocationDistance, horizontalAccuracy hAccuracy: CLLocationAccuracy, verticalAccuracy vAccuracy: CLLocationAccuracy, timestamp: Date) {
        self.init(coordinate: coordinate, altitude: altitude, horizontalAccuracy: hAccuracy, verticalAccuracy: vAccuracy, course: -1, speed: -1, timestamp: timestamp)
    }
    public convenience init(coordinate: CLLocationCoordinate2D, altitude: CLLocationDistance, horizontalAccuracy hAccuracy: CLLocationAccuracy, verticalAccuracy vAccuracy: CLLocationAccuracy,
                            course: CLLocationDirection, speed: CLLocationSpeed, timestamp: Date) {
        self.init(coordinate: coordinate, altitude: altitude, horizontalAccuracy: hAccuracy, verticalAccuracy: vAccuracy, course: course, courseAccuracy: -1, speed: speed, speedAccuracy: -1, timestamp: timestamp)
    }
    public convenience init(coordinate: CLLocationCoordinate2D, altitude: CLLocationDistance, horizontalAccuracy hAccuracy: CLLocationAccuracy, verticalAccuracy vAccuracy: CLLocationAccuracy,
                            course: CLLocationDirection, courseAccuracy: CLLocationDirectionAccuracy, speed: CLLocationSpeed, speedAccuracy: CLLocationSpeedAccuracy, timestamp: Date) {
        self.init(coordinate, altitude, hAccuracy, vAccuracy, course, courseAccuracy, speed, speedAccuracy, timestamp, nil)
    }
    public convenience init(coordinate: CLLocationCoordinate2D, altitude: CLLocationDistance, horizontalAccuracy hAccuracy: CLLocationAccuracy, verticalAccuracy vAccuracy: CLLocationAccuracy,
                            course: CLLocationDirection, courseAccuracy: CLLocationDirectionAccuracy, speed: CLLocationSpeed, speedAccuracy: CLLocationSpeedAccuracy, timestamp: Date,
                            sourceInfo: CLLocationSourceInformation) {
        self.init(coordinate, altitude, hAccuracy, vAccuracy, course, courseAccuracy, speed, speedAccuracy, timestamp, sourceInfo)
    }
    private init(_ coordinate: CLLocationCoordinate2D, _ altitude: Double, _ horizontal: Double, _ vertical: Double, _ course: Double, _ courseAccuracy: Double, _ speed: Double, _ speedAccuracy: Double,
                 _ timestamp: Date, _ source: CLLocationSourceInformation?) {
        (self.coordinate, self.altitude, ellipsoidalAltitude, horizontalAccuracy, verticalAccuracy) = (coordinate, altitude, altitude, horizontal, vertical)
        (self.course, self.courseAccuracy, self.speed, self.speedAccuracy, self.timestamp, sourceInformation) = (course, courseAccuracy, speed, speedAccuracy, timestamp, source)
    }
    /// It never changes.
    open func copy(with zone: NSZone? = nil) -> Any { self }

    /// Along the Earth's surface, whatever the altitudes.
    open func distance(from location: CLLocation) -> CLLocationDistance { Geodesic.distance(coordinate, location.coordinate) }
    open override var description: String {
        "<\(coordinate.latitude >= 0 ? "+" : "")\(coordinate.latitude),\(coordinate.longitude >= 0 ? "+" : "")\(coordinate.longitude)> +/- \(horizontalAccuracy)m (speed \(speed) mps / course \(course)) @ \(timestamp)"
    }
}
open class CLLocationSourceInformation: NSObject, @unchecked Sendable {
    public let isSimulatedBySoftware, isProducedByAccessory: Bool
    public init(softwareSimulationState isSoftware: Bool, andExternalAccessoryState isAccessory: Bool) { (isSimulatedBySoftware, isProducedByAccessory) = (isSoftware, isAccessory) }
}

/// Which way the top of the device points.
open class CLHeading: NSObject, @unchecked Sendable {
    public let magneticHeading: CLLocationDirection
    /// Negative: where the magnetic pole lies from here is not known.
    public let trueHeading: CLLocationDirection = -1
    /// 180 where the browser does not say how good its compass is, for that is how far it may be off.
    public let headingAccuracy: CLLocationDirection
    public let timestamp = Date()
    init(_ magneticHeading: CLLocationDirection, accuracy: CLLocationDirection) { (self.magneticHeading, headingAccuracy) = (magneticHeading, accuracy) }
}

/// A part of the Earth. Nothing watches whether the user comes into it: a page that is not looked at does not know where it is.
open class CLRegion: NSObject, @unchecked Sendable {
    public let identifier: String
    init(identifier: String) { self.identifier = identifier }
    open override func isEqual(_ object: Any?) -> Bool { (object as? CLRegion)?.identifier == identifier }
    open override var hash: Int { identifier.hashValue }
}
open class CLCircularRegion: CLRegion, @unchecked Sendable {
    public let center: CLLocationCoordinate2D, radius: CLLocationDistance
    public init(center: CLLocationCoordinate2D, radius: CLLocationDistance, identifier: String) {
        (self.center, self.radius) = (center, radius)
        super.init(identifier: identifier)
    }
    open func contains(_ coordinate: CLLocationCoordinate2D) -> Bool { Geodesic.distance(center, coordinate) <= radius }
}

/// The shortest line on the ellipsoid of WGS 84.
enum Geodesic {
    /// T. Vincenty, "Direct and Inverse Solutions of Geodesics on the Ellipsoid" (1975): exact to a millimeter. It finds no end for two places that lie
    /// nearly opposite each other on the Earth; there the Earth is taken for a ball, which is off by half a percent at most.
    static func distance(_ from: CLLocationCoordinate2D, _ to: CLLocationCoordinate2D) -> Double {
        let long = 6378137.0, flat = 1 / 298.257223563, short = long * (1 - flat), radian = Double.pi / 180
        let reduced = (atan((1 - flat) * tan(from.latitude * radian)), atan((1 - flat) * tan(to.latitude * radian)))
        let (sin1, cos1, sin2, cos2) = (sin(reduced.0), cos(reduced.0), sin(reduced.1), cos(reduced.1))
        let apart = remainder(to.longitude - from.longitude, 360) * radian
        var lambda = apart
        for _ in 0..<100 {
            let across = cos2 * sin(lambda), along = cos1 * sin2 - sin1 * cos2 * cos(lambda)
            let sinArc = (across * across + along * along).squareRoot()
            if sinArc == 0 { return 0 }
            let cosArc = sin1 * sin2 + cos1 * cos2 * cos(lambda), arc = atan2(sinArc, cosArc)
            let sinAlpha = cos1 * cos2 * sin(lambda) / sinArc, cosAlpha2 = 1 - sinAlpha * sinAlpha
            // On the equator there is no middle to speak of.
            let middle = cosAlpha2 < 1e-15 ? 0 : cosArc - 2 * sin1 * sin2 / cosAlpha2
            let c = flat / 16 * cosAlpha2 * (4 + flat * (4 - 3 * cosAlpha2)), before = lambda
            lambda = apart + (1 - c) * flat * sinAlpha * (arc + c * sinArc * (middle + c * cosArc * (2 * middle * middle - 1)))
            guard abs(lambda - before) < 1e-12 else { continue }
            let u = cosAlpha2 * (long * long - short * short) / (short * short)
            let a = 1 + u / 16384 * (4096 + u * (-768 + u * (320 - 175 * u))), b = u / 1024 * (256 + u * (-128 + u * (74 - 47 * u)))
            let rest = b * sinArc * (middle + b / 4 * (cosArc * (2 * middle * middle - 1) - b / 6 * middle * (4 * sinArc * sinArc - 3) * (4 * middle * middle - 3)))
            return short * a * (arc - rest)
        }
        let latitudes = (from.latitude * radian, to.latitude * radian)
        let half = pow(sin((latitudes.1 - latitudes.0) / 2), 2) + cos(latitudes.0) * cos(latitudes.1) * pow(sin(apart / 2), 2)
        return 2 * 6371008.8 * asin(min(1, half.squareRoot()))
    }
}
