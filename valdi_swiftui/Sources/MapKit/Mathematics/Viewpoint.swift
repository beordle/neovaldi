import CoreLocation
import Foundation

/// From where the flat world is seen, and where each place of it is on the screen then. What the page draws and what lies over it both go by this.
struct Viewpoint: Equatable {
    /// How much of the height the eye takes in, in degrees. Apple says how far a camera is from the map, but not how wide it sees; this is what comes out
    /// where the two are compared.
    static let angle = 30.0
    /// The page's renderer leans no further, nor does it know more of a place than this.
    static let steepest = 60.0, largestZoom = 21.0

    /// What is in the middle of the picture. Its x may lie beyond the world, which begins again there.
    var center = MKMapPoint(x: World.width / 2, y: World.width / 2)
    /// Points of the screen to one of the map, in the middle.
    var scale = 1.0
    /// To which side the top looks, in degrees to the right of north.
    var heading = 0.0
    var pitch = 0.0
    var size = CGSize.zero

    static func == (a: Self, b: Self) -> Bool {
        a.center.x == b.center.x && a.center.y == b.center.y && a.scale == b.scale && a.heading == b.heading && a.pitch == b.pitch && a.size == b.size
    }

    /// How far the eye is from the middle, in points.
    private var reach: Double { Double(size.height) / 2 / tan(Self.angle / 2 * .pi / 180) }
    /// The same in meters.
    var distance: Double {
        get { reach / scale * MKMetersPerMapPointAtLatitude(center.coordinate.latitude) }
        set { scale = reach / max(newValue, 0.1) * MKMetersPerMapPointAtLatitude(center.coordinate.latitude) }
    }
    /// How often the world was doubled from 512 points across, which is how tiles count.
    var zoom: Double { log2(scale * World.width / 512) }
    static func scale(zoom: Double) -> Double { 512 * exp2(zoom) / World.width }

    private var turn: (sin: Double, cos: Double) { (sin(heading * .pi / 180), cos(heading * .pi / 180)) }
    private var tilt: (sin: Double, cos: Double) { (sin(pitch * .pi / 180), cos(pitch * .pi / 180)) }

    /// Where a way on the map from the middle ends on the screen; nil for what is behind the eye.
    func project(way x: Double, _ y: Double) -> CGPoint? {
        let (sine, cosine) = turn, lean = tilt
        let across = (x * cosine + y * sine) * scale, down = (y * cosine - x * sine) * scale, depth = reach - down * lean.sin
        guard depth > reach * 0.01 else { return nil }
        let nearer = reach / depth
        return CGPoint(x: Double(size.width) / 2 + across * nearer, y: Double(size.height) / 2 + down * lean.cos * nearer)
    }
    /// Of the worlds that lie side by side, the place in the one that is nearest to the middle.
    func project(_ point: MKMapPoint) -> CGPoint? { project(way: remainder(point.x - center.x, World.width), point.y - center.y) }
    /// The place where it says, also when that is in another world.
    func project(unwrapped point: MKMapPoint) -> CGPoint? { project(way: point.x - center.x, point.y - center.y) }

    /// The way from the middle to what is seen there; nil above the horizon.
    private func way(to point: CGPoint) -> (x: Double, y: Double)? {
        let (sine, cosine) = turn, lean = tilt
        let across = Double(point.x) - Double(size.width) / 2, down = Double(point.y) - Double(size.height) / 2, share = reach * lean.cos + down * lean.sin
        guard share > reach * 0.001 else { return nil }
        let y = down * reach / share, x = across * (reach - y * lean.sin) / reach
        return ((x * cosine - y * sine) / scale, (x * sine + y * cosine) / scale)
    }
    /// Its x may lie beyond the world.
    func unproject(_ point: CGPoint) -> MKMapPoint? { way(to: point).map { MKMapPoint(x: center.x + $0.x, y: center.y + $0.y) } }

    /// Moves the map until a place of it is there on the screen.
    mutating func bring(_ place: MKMapPoint, to point: CGPoint) {
        guard let way = way(to: point) else { return }
        center = MKMapPoint(x: place.x - way.x, y: place.y - way.y)
    }

    /// Keeps the map within what there is of the world, and `middle`, the point that a camera looks at, within its bounds.
    mutating func settle(_ bounds: MapCameraBounds?, middle: CGPoint) {
        guard size.width > 0, size.height > 0 else { return }
        pitch = min(max(pitch, 0), Self.steepest)
        heading = heading.truncatingRemainder(dividingBy: 360)
        if heading < 0 { heading += 360 }
        let smallest = Double(size.height) / World.width, held = unproject(middle)
        scale = min(max(scale, smallest), max(Self.scale(zoom: Self.largestZoom), smallest))
        if let bounds {
            if let least = bounds.minimumDistance, distance < least { distance = least }
            if let most = bounds.maximumDistance, distance > most { distance = most }
            scale = max(scale, smallest)
        }
        if let held { bring(held, to: middle) }
        if let area = bounds?.area, var place = unproject(middle) {
            // Of the worlds side by side the one that the bounds are in.
            place.x = area.midX + remainder(place.x - area.midX, World.width)
            bring(MKMapPoint(x: min(max(place.x, area.minX), area.maxX), y: min(max(place.y, area.minY), area.maxY)), to: middle)
        }
        let half = Double(size.height) / 2 / scale
        center = MKMapPoint(x: World.wrapped(center.x), y: min(max(center.y, half), World.width - half))
    }

    /// Everything that can be seen, as far as the ground goes on.
    var rect: MKMapRect {
        // Above the horizon there is none; near it, what is seen has no end.
        let corners = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)].compactMap(unproject)
        guard let first = corners.first else { return .null }
        let rect = corners.dropFirst().reduce(MKMapRect(origin: first, size: MKMapSize())) { $0.union(MKMapRect(origin: $1, size: MKMapSize())) }
        return MKMapRect(x: rect.minX, y: max(rect.minY, 0), width: min(rect.width, World.width), height: min(rect.maxY, World.width) - max(rect.minY, 0))
    }
}

/// The way of a camera from one viewpoint to another, `part` from 0 to 1: what is far away is reached from further up, so that the user sees where it goes.
///
/// J. J. van Wijk and W. A. A. Nuij, "Smooth and efficient zooming and panning" (2003): the way on which everything seems to move as fast as everything else.
struct Flight: Equatable {
    let start, end: Viewpoint
    private static let height = 1.42
    private let wayX, wayY, turn: Double

    init(from start: Viewpoint, to end: Viewpoint) {
        (self.start, self.end) = (start, end)
        // The shorter way around the world, and around the compass.
        wayX = remainder(end.center.x - start.center.x, World.width)
        wayY = end.center.y - start.center.y
        turn = remainder(end.heading - start.heading, 360)
    }
    static func == (a: Self, b: Self) -> Bool { a.start == b.start && a.end == b.end }

    func at(_ part: Double) -> Viewpoint {
        if part == 1 { return end }
        var there = end
        there.heading = start.heading + turn * part
        there.pitch = start.pitch + (end.pitch - start.pitch) * part
        // How much of the map is seen, at both ends and on the way.
        let across = Double(max(end.size.width, end.size.height, 1)), w0 = across / start.scale, w1 = across / end.scale, way = hypot(wayX, wayY), rho = Self.height
        let gone: Double, seen: Double
        if way < max(w0, w1) * 1e-6 || part < 0 || part > 1 {
            (gone, seen) = (part, w0 * exp(part * log(w1 / w0)))
        } else {
            func rise(_ a: Double, _ sign: Double) -> Double {
                let b = (w1 * w1 - w0 * w0 + sign * rho * rho * rho * rho * way * way) / (2 * a * rho * rho * way)
                return -asinh(b)
            }
            let r0 = rise(w0, 1), r1 = rise(w1, -1), length = (r1 - r0) / rho, s = part * length
            (gone, seen) = (w0 / (rho * rho) * (cosh(r0) * tanh(rho * s + r0) - sinh(r0)) / way, w0 * cosh(r0) / cosh(rho * s + r0))
        }
        there.center = MKMapPoint(x: start.center.x + wayX * gone, y: start.center.y + wayY * gone)
        there.scale = across / seen
        return there
    }
}
