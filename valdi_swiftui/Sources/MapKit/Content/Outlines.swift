import CoreLocation
import SwiftUI

/// Lines or areas on the flat map. Their x may go on beyond the world, where they cross the 180th meridian.
enum MapOutline {
    case lines([[MKMapPoint]])
    /// Each with its outer edge first, and then the holes in it.
    case areas([[[MKMapPoint]]])

    var paths: [[MKMapPoint]] { switch self { case .lines(let lines): lines; case .areas(let areas): areas.flatMap { $0 } } }
    var isArea: Bool { if case .areas = self { true } else { false } }
    /// Without the points that are nowhere, which numbers that an app has reckoned may lead to.
    var known: MapOutline {
        guard paths.contains(where: { $0.contains { !$0.isFinite } }) else { return self }
        switch self {
        case .lines(let lines): return .lines(lines.map { $0.filter(\.isFinite) })
        case .areas(let areas): return .areas(areas.map { $0.map { $0.filter(\.isFinite) } })
        }
    }
    var bounds: MKMapRect { paths.reduce(.null) { $0.union(Self.bounds($1)) } }
    static func bounds(_ points: [MKMapPoint]) -> MKMapRect {
        guard var low = points.first else { return .null }
        var high = low
        for point in points { (low, high) = (MKMapPoint(x: min(low.x, point.x), y: min(low.y, point.y)), MKMapPoint(x: max(high.x, point.x), y: max(high.y, point.y))) }
        return MKMapRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
    }

    /// A circle that touches the sides of a rectangle, which is around it on the map.
    static func circle(in rect: MKMapRect) -> MapOutline {
        let steps = 120
        return .areas([[(0..<steps).map { step in
            let angle = 2 * Double.pi * Double(step) / Double(steps)
            return MKMapPoint(x: rect.midX + rect.width / 2 * cos(angle), y: rect.midY + rect.height / 2 * sin(angle))
        }]])
    }
    /// As far around a place as so many meters are there.
    static func square(around center: CLLocationCoordinate2D, _ radius: Double) -> MKMapRect {
        let middle = MKMapPoint(center), reach = radius * MKMapPointsPerMeterAtLatitude(center.latitude)
        return MKMapRect(x: middle.x - reach, y: middle.y - reach, width: 2 * reach, height: 2 * reach)
    }

    /// The shortest way over the Earth, a ball for this, from each place to the next. On the map it is bent, and may go around the edge of the world.
    static func shortest(through points: [MKMapPoint]) -> [MKMapPoint] {
        guard var last = points.first else { return [] }
        var way = [last]
        func ray(_ place: CLLocationCoordinate2D) -> SIMD3<Double> {
            let (latitude, longitude) = (place.latitude * .pi / 180, place.longitude * .pi / 180)
            return SIMD3(cos(latitude) * cos(longitude), cos(latitude) * sin(longitude), sin(latitude))
        }
        for point in points.dropFirst() {
            let a = ray(last.coordinate), b = ray(point.coordinate), angle = acos(min(max((a * b).sum(), -1), 1))
            // A piece for each degree or so. Between two places that are opposite each other every way is as short.
            let steps = angle > 1e-9 && angle < .pi - 1e-6 ? max(1, Int((angle * 180 / .pi).rounded(.up))) : 1
            for step in 1...steps {
                let part = Double(step) / Double(steps), there = steps == 1 ? b : (a * sin((1 - part) * angle) + b * sin(part * angle)) / sin(angle)
                var next = MKMapPoint(CLLocationCoordinate2D(latitude: asin(min(max(there.z, -1), 1)) * 180 / .pi, longitude: atan2(there.y, there.x) * 180 / .pi))
                next.x = way.last!.x + remainder(next.x - way.last!.x, World.width)
                way.append(next)
            }
            last = point
        }
        return way
    }
}

/// A line through places.
@MainActor @preconcurrency public struct MapPolyline: MapContent {
    public struct ContourStyle: Equatable, Sendable {
        let isGeodesic: Bool
        /// Straight on the map.
        public static var straight: ContourStyle { ContourStyle(isGeodesic: false) }
        /// The shortest way over the Earth.
        public static var geodesic: ContourStyle { ContourStyle(isGeodesic: true) }
    }
    nonisolated(unsafe) private let outline: MapOutline
    nonisolated public init(points: [MKMapPoint], contourStyle: ContourStyle = .straight) { outline = .lines([contourStyle.isGeodesic ? MapOutline.shortest(through: points) : points]) }
    nonisolated public init(coordinates: [CLLocationCoordinate2D], contourStyle: ContourStyle = .straight) { self.init(points: coordinates.map(MKMapPoint.init), contourStyle: contourStyle) }
    nonisolated public init(_ polyline: MKPolyline) { outline = .lines([polyline.way]) }
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { items.add(.shape(outline)) }
}
@MainActor @preconcurrency public struct MapPolygon: MapContent {
    nonisolated(unsafe) private let outline: MapOutline
    nonisolated public init(points: [MKMapPoint]) { outline = .areas([[points]]) }
    nonisolated public init(coordinates: [CLLocationCoordinate2D]) { self.init(points: coordinates.map(MKMapPoint.init)) }
    nonisolated public init(_ polygon: MKPolygon) { outline = .areas([polygon.rings]) }
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { items.add(.shape(outline)) }
}
@MainActor @preconcurrency public struct MapCircle: MapContent {
    nonisolated(unsafe) private let outline: MapOutline
    /// The radius in meters.
    nonisolated public init(center coordinate: CLLocationCoordinate2D, radius: CLLocationDistance) { outline = .circle(in: MapOutline.square(around: coordinate, radius)) }
    /// The largest that is in the rectangle.
    nonisolated public init(mapRect: MKMapRect) {
        let side = min(mapRect.width, mapRect.height)
        outline = .circle(in: MKMapRect(x: mapRect.midX - side / 2, y: mapRect.midY - side / 2, width: side, height: side))
    }
    nonisolated public init(_ circle: MKCircle) { outline = .circle(in: circle.boundingMapRect) }
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { items.add(.shape(outline)) }
}
