import CoreLocation
import HostServices
import SwiftUI
import UIKit

/// One map on the screen: from where it is seen, what moves that, and what the page is asked for.
///
/// The app's position says where the camera is to be. Each new one is a goal with a number, and SwiftUI animates that number as it would any other value:
/// on the way from one to the next the camera flies (`viewpoint(at:)`). A finger, a wheel, or the keyframes of an app take the camera out of its hands
/// until there is a new goal.
@MainActor @Observable final class MapModel {
    @ObservationIgnored private(set) var settings = MapSettings()
    /// Changes when something else than SwiftUI has moved the camera.
    private(set) var ticks = 0
    let user = MapUser()

    init() {
        user.decided = { [weak self] in self?.userDecided() }
    }

    // MARK: Where the camera is to be

    @ObservationIgnored private(set) var view = Viewpoint()
    /// Where the map lies among the views, for a `MapProxy`.
    @ObservationIgnored var geometry: GeometryProxy?
    /// The part of the picture that no bar covers. What the camera shows is in the middle of that.
    @ObservationIgnored private(set) var room = CGRect.zero
    @ObservationIgnored private var flight: Flight?
    @ObservationIgnored private var goal = 0.0
    @ObservationIgnored private var start = 0.0
    @ObservationIgnored private var progress = 0.0
    /// The camera is where the user has it, and stays there until the app has another position.
    @ObservationIgnored private var isHeld = false
    /// The position of a map whose app does not keep one.
    private var own: MapCameraPosition?
    /// What the camera was sent to last. The app says it again each time that it makes the map.
    private struct Aim: Equatable {
        let position: MapCameraPosition
        var region: MKCoordinateRegion?, rect: MKMapRect?, place: CLLocation?, heading: Double?
        static func == (a: Self, b: Self) -> Bool {
            func isSame<T>(_ a: T?, _ b: T?, _ same: (T, T) -> Bool) -> Bool { if let a, let b { same(a, b) } else { a == nil && b == nil } }
            return a.position == b.position && isSame(a.region, b.region) { $0.isSame(as: $1) } && isSame(a.rect, b.rect) { $0.isSame(as: $1) }
                && isSame(a.place, b.place) { $0.coordinate.isSame(as: $1.coordinate) } && a.heading == b.heading
        }
    }
    @ObservationIgnored private var aim: Aim?
    /// What the user has moved an older map to, as it was told to the app.
    @ObservationIgnored private var told: Aim?
    /// All places and areas on the map, for a camera that is to show them.
    @ObservationIgnored private(set) var items: [MapItem] = []
    @ObservationIgnored private(set) var version = 0
    @ObservationIgnored private var bounds = MKMapRect.null
    var insets: EdgeInsets { EdgeInsets(top: room.minY, leading: room.minX, bottom: max(view.size.height - room.maxY, 0), trailing: max(view.size.width - room.maxX, 0)) }
    /// The camera over another place, that sees as much as it does now.
    func moved(to coordinate: CLLocationCoordinate2D) -> MapCamera {
        var there = view
        there.bring(MKMapPoint(coordinate), to: middle)
        return there.camera(at: middle)
    }
    var middle: CGPoint { CGPoint(x: room.midX, y: room.midY) }

    /// Called each time that the app has made the map. Returns the number of the goal.
    func take(_ settings: MapSettings, size: CGSize, insets: EdgeInsets, isLeftToRight: Bool = true) -> Double {
        self.settings = settings
        let room = CGRect(x: isLeftToRight ? insets.leading : insets.trailing, y: insets.top, width: max(size.width - insets.leading - insets.trailing, 0), height: max(size.height - insets.top - insets.bottom, 0))
        let isFirst = view.size == .zero, isResized = size != view.size || room != self.room
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return goal }
        if isResized, !isFirst {
            // What was in the middle stays there, as large as it was.
            let held = view.unproject(middle)
            view.size = size
            self.room = room
            if let held { view.bring(held, to: middle) }
            view.settle(settings.bounds, middle: middle)
            flight = nil
        }
        (view.size, self.room) = (size, room)
        followUser()
        let position = position, isAutomatic = position == .automatic
        var aim = Aim(position: position)
        switch settings.holder {
        case .region(let region): aim.region = region.wrappedValue
        case .rect(let rect): aim.rect = rect.wrappedValue
        default: if isAutomatic { aim.rect = bounds }
        }
        if follows { (aim.place, aim.heading) = (user.location, followsHeading ? heading(of: user.heading) : nil) }
        let isNew = aim != self.aim && aim != told
        let hadPlace = self.aim?.place != nil
        self.aim = aim
        // Where numbers lead that are none, no camera goes.
        let there = isNew || isFirst || isResized && !isHeld ? target(aim, hadPlace) ?? (isFirst ? whole : aim.position.positionedByUser ? view : nil) : nil
        if var next = there {
            next.settle(settings.bounds, middle: middle)
            if isNew || isFirst { goal += 1 }
            // On the way to where it was, and in no hurry: the size alone has changed.
            flight = isFirst || !isNew ? nil : Flight(from: view, to: next)
            start = progress
            if flight == nil { view = next }
            (isHeld, told, coast, frames, wheel) = (false, nil, nil, nil, nil)
        }
        keyframesMayRun()
        return goal
    }
    /// `chosen` is what stands for a feature of the map that is selected. The camera of the app has that to show no more than the feature itself.
    func show(_ items: [MapItem], chosen: [MapItem] = []) {
        let items = items.compactMap(\.known)
        self.items = items + chosen.compactMap(\.known)
        version += 1
        bounds = items.reduce(.null) { all, item in
            switch item.content {
            case .place(let place): all.union(Self.nearest(MKMapRect(origin: MKMapPoint(place.coordinate), size: MKMapSize()), to: all))
            case .shape(let outline): all.union(Self.nearest(outline.bounds, to: all))
            case .user: all
            }
        }
    }
    /// Of the worlds side by side, the rectangle in the one where it is closest.
    private static func nearest(_ rect: MKMapRect, to all: MKMapRect) -> MKMapRect {
        guard !all.isNull, !rect.isNull else { return rect }
        return rect.offsetBy(dx: all.midX + remainder(rect.midX - all.midX, World.width) - rect.midX, dy: 0)
    }

    var position: MapCameraPosition {
        get {
            if case .position(let position) = settings.holder { return position.wrappedValue }
            // The mode is the app's as much as the user's: each time that it says so, the map goes with the user again.
            if let mode = settings.tracking?.wrappedValue {
                if mode != .none { return .userLocation(followsHeading: mode == .followWithHeading, fallback: .automatic) }
                return own.flatMap { $0.followsUserLocation ? nil : $0 } ?? .automatic
            }
            if let own { return own }
            if case .own(let first) = settings.holder { return first }
            return .automatic
        }
        set {
            guard newValue != position else { return }
            if case .position(let position) = settings.holder { position.wrappedValue = newValue } else { own = newValue }
            settings.tracking?.wrappedValue = newValue.followsUserLocation ? (newValue.followsUserHeading ? .followWithHeading : .follow) : .none
        }
    }
    var follows: Bool { position.followsUserLocation || settings.tracking.map { $0.wrappedValue != .none } == true }
    private var followsHeading: Bool { position.followsUserHeading || settings.tracking?.wrappedValue == .followWithHeading }
    private func heading(of heading: CLHeading?) -> Double? { heading.map { $0.trueHeading >= 0 ? $0.trueHeading : $0.magneticHeading } }
    private func followUser() {
        let isShown = settings.showsUser || items.contains { if case .user = $0.content { true } else { false } }
        user.want(isShown || follows, heading: followsHeading)
    }

    /// All of the world, as far as it fits.
    private var whole: Viewpoint {
        var there = view
        (there.heading, there.pitch) = (0, 0)
        there.show(MKMapRect.world, in: room)
        return there
    }
    private func target(_ aim: Aim, _ hadPlace: Bool) -> Viewpoint? {
        var there = view
        if let place = aim.place {
            // As close as it was, if the camera is with the user already.
            guard place.coordinate.isFinite else { return nil }
            if hadPlace { there.bring(MKMapPoint(place.coordinate), to: middle) } else { there.show(MKCoordinateRegion(center: place.coordinate, latitudinalMeters: 1000, longitudinalMeters: 1000), in: room) }
            if let heading = aim.heading { there.heading = heading }
            there.bring(MKMapPoint(place.coordinate), to: middle)
            return there
        }
        if let region = aim.region { return there.show(region, in: room) ? there : nil }
        if let rect = aim.rect, aim.position != .automatic || !isAutomaticContent { return there.show(rect, in: room) ? there : nil }
        return target(of: aim.position)
    }
    private var isAutomaticContent: Bool { switch settings.holder { case .own, .position: true; default: false } }
    /// Where a position has the camera; nil for one that leaves it where it is.
    func target(of position: MapCameraPosition) -> Viewpoint? {
        var there = view, isSomewhere = true
        switch position.kind {
        case .byUser: return nil
        case .camera(let camera): isSomewhere = there.show(camera, at: middle)
        case .region(let region): isSomewhere = there.show(region, in: room)
        case .rect(let rect): isSomewhere = there.show(rect, in: room)
        case .item(let item, let allowsPitch): isSomewhere = there.show(item: item, allowsPitch: allowsPitch, in: room)
        case .user(_, let fallback): return target(of: fallback)
        case .automatic:
            guard !bounds.isNull else { return whole }
            // The balloons stand above their places.
            let beside = min(room.width / 6, 48), above = min(room.height / 5, 72), below = min(room.height / 6, 48)
            let inner = CGRect(x: room.minX + beside, y: room.minY + above, width: room.width - 2 * beside, height: room.height - above - below)
            // A single place with what is around it.
            let least = 1000 * MKMapPointsPerMeterAtLatitude(MKMapPoint(x: bounds.midX, y: bounds.midY).coordinate.latitude)
            there.show(bounds.width < least && bounds.height < least ? bounds.insetBy(dx: (bounds.width - least) / 2, dy: (bounds.height - least) / 2) : bounds, in: inner)
        }
        return isSomewhere ? there : nil
    }
    /// The camera that would show a position.
    func camera(for position: MapCameraPosition) -> MapCamera? {
        guard view.size.width > 0, var there = target(of: position) else { return nil }
        there.settle(settings.bounds, middle: middle)
        return there.camera(at: middle)
    }

    /// Where the camera is at a moment of the way to its goal.
    func viewpoint(at progress: Double) -> Viewpoint {
        self.progress = progress
        guard let flight else { return view }
        isFlying = progress != goal
        view = flight.at(goal == start ? 1 : (progress - start) / (goal - start))
        view.settle(settings.bounds, middle: middle)
        return view
    }

    /// Whether it is on the way to its goal.
    @ObservationIgnored private var isFlying = false

    // MARK: What moves it otherwise

    /// The map as it was when the fingers came down that are there now.
    private struct Hold {
        var points: [CGPoint], view: Viewpoint, place: MKMapPoint
        enum Way { case open, pinch, tilt }
        var way = Way.open, turned = 0.0
    }
    private struct Coast { var speed: CGVector, zoom: Double, at: CGPoint }
    @ObservationIgnored private var hold: Hold?
    @ObservationIgnored private var coast: Coast?
    @ObservationIgnored private var wheel: (left: Double, at: CGPoint)?
    @ObservationIgnored private var frames: (began: Double?, duration: Double, camera: (Double) -> MapCamera)?
    @ObservationIgnored private var trigger: CameraKeyframes?
    @ObservationIgnored private var lastFrame: Double?
    /// Whether the map has the finger, and not what is around it or something on it.
    @ObservationIgnored private var hasFinger = false
    @ObservationIgnored private var touch = MapTouch()

    /// The camera moves by the user's hand from here on.
    private func grab() {
        (coast, wheel, frames, flight) = (nil, nil, nil, nil)
        if !position.positionedByUser { position = .byUser }
        aim = Aim(position: position, region: aim?.region, rect: aim?.position == .automatic ? nil : aim?.rect)
        isHeld = true
    }
    private func moved() {
        view.settle(settings.bounds, middle: middle)
        ticks += 1
    }
    /// An app with one of the older maps finds in its own value where the user has it.
    private func tellOlder() {
        guard isHeld || follows else { return }
        let rect = shownRect
        switch settings.holder {
        case .region(let region):
            region.wrappedValue = MKCoordinateRegion(rect)
            told = Aim(position: position, region: region.wrappedValue)
        case .rect(let own):
            own.wrappedValue = rect
            told = Aim(position: position, rect: own.wrappedValue)
        default: break
        }
    }
    /// What is seen of the world between the bars.
    var shownRect: MKMapRect { rect(of: view) }
    func rect(of view: Viewpoint) -> MKMapRect {
        var inner = view
        inner.size = room.size
        inner.center = view.unproject(middle) ?? view.center
        // The eye is as far away as it is for the whole picture.
        guard view.pitch == 0 else {
            let corners = [CGPoint(x: room.minX, y: room.minY), CGPoint(x: room.maxX, y: room.minY), CGPoint(x: room.minX, y: room.maxY), CGPoint(x: room.maxX, y: room.maxY)].compactMap(view.unproject)
            return MapOutline.bounds(corners)
        }
        return inner.rect
    }

    /// The finger is the map's from here on: what it went before that is not made up for.
    func claim() {
        guard !hasFinger else { return }
        hasFinger = true
        if hold?.points.count == 1 { hold = Hold(points: [touch.last], view: view, place: view.unproject(touch.last) ?? view.center) }
    }
    func touched(_ event: SpatialEventCollection) {
        guard event.allSatisfy({ $0.phase != .cancelled }) else {
            (hold, hasFinger, touch) = (nil, false, MapTouch())
            return
        }
        let down = event.filter { $0.phase == .active }, points = down.map(\.location), time = event.first?.timestamp ?? 0
        if hold == nil, !points.isEmpty { (coast, wheel) = (nil, nil) }
        let tap = touch.take(points, at: time)
        // A finger more or less: the others go on from where they are.
        if points.count != hold?.points.count {
            hold = points.isEmpty ? nil : Hold(points: points, view: view, place: view.unproject(points.center) ?? view.center)
        } else if var hold, hasFinger || points.count > 1 || touch.isSecond {
            drag(&hold, points)
            self.hold = hold
        }
        if points.isEmpty {
            if hasFinger || touch.mostFingers > 1 { end(at: time) }
            hasFinger = false
        }
        guard settings.modes.contains(.zoom) else { return }
        switch tap {
        case .double(let point): zoom(by: 1, at: point)
        case .withTwoFingers(let point): zoom(by: -1, at: point)
        case nil: break
        }
    }
    private func drag(_ hold: inout Hold, _ points: [CGPoint]) {
        let modes = settings.modes, from = hold.points.center, to = points.center
        if points.count == 1 {
            if touch.isSecond {
                // The second tap stays and is drawn up or down.
                guard modes.contains(.zoom), touch.hasMoved else { return }
                if !isHeld { grab() }
                view = hold.view
                view.scale *= exp2(Double(to.y - from.y) / 100)
                view.bring(hold.place, to: from)
                return moved()
            }
            guard modes.contains(.pan), touch.hasMoved else { return }
            if !isHeld { grab() }
            view.bring(hold.place, to: to)
            return moved()
        }
        let (a, b, c, d) = (hold.points[0], hold.points[1], points[0], points[1])
        let before = hypot(b.x - a.x, b.y - a.y), now = hypot(d.x - c.x, d.y - c.y)
        var turn = remainder(Double(atan2(d.y - c.y, d.x - c.x) - atan2(b.y - a.y, b.x - a.x)) * 180 / .pi, 360)
        if hold.way == .open {
            let one = c.y - a.y, other = d.y - b.y
            // Both go up or down side by side.
            if modes.contains(.pitch), abs(one) > 8, abs(other) > 8, one * other > 0, abs(now - before) < 16, abs(turn) < 8, abs(to.x - from.x) < abs(to.y - from.y) { hold.way = .tilt } else if abs(now - before) > 8 || abs(turn) > 8 || hypot(to.x - from.x, to.y - from.y) > 12 { hold.way = .pinch } else { return }
        }
        if !isHeld { grab() }
        view = hold.view
        if hold.way == .tilt {
            view.pitch = hold.view.pitch - Double(to.y - from.y) * 0.4
            if let held = hold.view.unproject(middle) { view.bring(held, to: middle) }
            return moved()
        }
        if modes.contains(.zoom), before > 0, now > 0 { view.scale *= Double(now / before) }
        if modes.contains(.rotate) {
            // Nobody holds two fingers quite still: it turns once they mean it.
            if hold.turned == 0, abs(turn) > 12 { hold.turned = turn > 0 ? 12 : -12 }
            turn = hold.turned == 0 ? 0 : turn - hold.turned
            view.heading -= turn
        }
        view.bring(hold.place, to: modes.contains(.pan) ? to : from)
        moved()
    }
    private func end(at time: Double) {
        let speed = touch.speed(at: time), modes = settings.modes
        guard isHeld, !settings.isStill else { return }
        let pan = modes.contains(.pan) && hypot(speed.dx, speed.dy) > 60 && !touch.isSecond ? speed : .zero, zoom = modes.contains(.zoom) ? touch.zoomSpeed(at: time) : 0
        guard pan != .zero || abs(zoom) > 0.5 else { return }
        coast = Coast(speed: pan, zoom: abs(zoom) > 0.5 ? min(max(zoom, -6), 6) : 0, at: touch.last)
        UIDisplay._request()
    }

    /// Twice as large for each step, or half, around a point that stays where it is.
    func zoom(by steps: Double, at point: CGPoint? = nil) {
        guard view.size.width > 0 else { return }
        if !isHeld { grab() }
        wheel = (steps + (wheel?.left ?? 0), point ?? middle)
        coast = nil
        UIDisplay._request()
    }
    func wheel(at point: CGPoint, by turn: CGSize) {
        let turn = turn.height == 0 ? turn.width : turn.height
        zoom(by: -min(max(Double(turn), -400), 400) / 220, at: point)
    }
    /// A step of a third of the picture, for those who do not use a finger.
    func pan(x: Double, y: Double) {
        guard view.size.width > 0 else { return }
        grab()
        let there = CGPoint(x: middle.x + room.width / 3 * x, y: middle.y + room.height / 3 * y)
        if let place = view.unproject(there) { view.bring(place, to: middle) }
        moved()
    }
    /// The user presses a control.
    func turn(heading: Double? = nil, pitch: Double? = nil) {
        guard let held = view.unproject(middle) else { return }
        var there = view
        there.heading = heading ?? view.heading
        there.pitch = pitch ?? view.pitch
        there.bring(held, to: middle)
        // The camera flies there, and stays the user's.
        grab()
        withAnimation(settings.isStill ? nil : .smooth(duration: 0.4)) { fly(to: there) }
    }
    /// Has SwiftUI animate the camera to where no position of the app is.
    private func fly(to there: Viewpoint) {
        var there = there
        there.settle(settings.bounds, middle: middle)
        (flight, start) = (Flight(from: view, to: there), progress)
        goal += 1
        flights += 1
    }
    /// Changes when the goal does without the app having made the map again.
    private(set) var flights = 0

    private func keyframesMayRun() {
        guard let wanted = settings.keyframes else { return trigger = nil }
        defer { trigger = wanted }
        guard let trigger, !wanted.isSame(trigger.trigger) else { return }
        let made = wanted.make(view.camera(at: middle))
        (frames, coast, wheel, flight, isHeld) = ((nil, made.duration, made.camera), nil, nil, nil, false)
        UIDisplay._request()
    }

    /// After each frame that the map was drawn in: moves what moves by itself, and tells the app how far the camera has come.
    func frame(at time: Double) {
        let step = min(max(time - (lastFrame ?? time), 0), 0.1)
        lastFrame = time
        if let frames {
            let began = frames.began ?? time, part = min(time - began, frames.duration)
            self.frames?.began = began
            view.show(frames.camera(part), at: middle)
            if part >= frames.duration { self.frames = nil }
            view.settle(settings.bounds, middle: middle)
            ticks += 1
        }
        if let left = wheel {
            // Most of the way at once, and the rest gently.
            let part = settings.isStill || abs(left.left) < 0.002 ? 1 : 1 - exp(-max(step, 1 / 120) / 0.06), way = left.left * part, held = view.unproject(left.at)
            wheel = part == 1 ? nil : (left.left - way, left.at)
            view.scale *= exp2(way)
            if let held { view.bring(held, to: left.at) }
            moved()
        }
        if var rest = coast, hold == nil {
            if step > 0 {
                let slower = exp(-step / 0.4), way = 0.4 * (1 - slower)
                if let held = view.unproject(rest.at) {
                    view.scale *= exp2(rest.zoom * way / 2)
                    view.bring(held, to: rest.at)
                }
                if let held = view.unproject(middle) { view.bring(held, to: CGPoint(x: middle.x + rest.speed.dx * way, y: middle.y + rest.speed.dy * way)) }
                rest.speed = CGVector(dx: rest.speed.dx * slower, dy: rest.speed.dy * slower)
                rest.zoom *= slower * slower
                coast = hypot(rest.speed.dx, rest.speed.dy) < 8 && abs(rest.zoom) < 0.05 ? nil : rest
                moved()
            }
            UIDisplay._request()
        }
        if frames != nil || wheel != nil { UIDisplay._request() }
        report()
    }

    // MARK: What the app hears

    @ObservationIgnored private var reported: Viewpoint?
    @ObservationIgnored private var isResting = true
    private func report() {
        guard view.size.width > 0 else { return }
        if view != reported {
            let isFirst = reported == nil
            (reported, isResting) = (view, false)
            tellOlder()
            tell(isLast: false)
            controls.take(self, isMoving: !isFirst)
            UIDisplay._request()
        } else if hold == nil || !isHeld, coast == nil, frames == nil, wheel == nil, flight == nil || !isFlying {
            if !isResting {
                isResting = true
                tell(isLast: true)
                controls.take(self, isMoving: false)
            }
            if let position = aim?.position { settled(position) }
        }
    }
    private func tell(isLast: Bool) {
        let listeners = settings.changes.filter { $0.frequency.isContinuous != isLast }
        guard !listeners.isEmpty else { return }
        let rect = shownRect, context = MapCameraUpdateContext(camera: view.camera(at: middle), rect: rect, region: MKCoordinateRegion(rect))
        listeners.forEach { $0.action(context) }
    }
    let controls = MapState()
    /// Told after each frame in which nothing moved, with the position that the camera has been sent to.
    @ObservationIgnored var settled: (MapCameraPosition) -> Void = { _ in }

    // MARK: What is touched

    /// Where the items lie in the picture, as they were laid out last.
    @ObservationIgnored var laid: [MapIdentity: CGRect] = [:]

    func select(at point: CGPoint) {
        guard let selection = settings.selection else { return }
        if let item = item(at: point), let tag = selection.tag(of: item) { return selection.set(tag) }
        if let value = selection.value, let ground = page.feature(at: point), !settings.isFeatureDisabled(ground) { return selection.set(value(ground)) }
        if selection.get() != nil { selection.set(nil) }
    }
    func select(_ id: MapIdentity) {
        guard let selection = settings.selection, let item = items.first(where: { $0.id == id }), let tag = selection.tag(of: item) else { return }
        selection.set(selection.get() == tag ? nil : tag)
    }
    /// The topmost that can be selected.
    private func item(at point: CGPoint) -> MapItem? {
        guard let selection = settings.selection else { return nil }
        let there = items.reversed().filter { selection.tag(of: $0) != nil }
        return there.first { item in
            // No smaller than a finger.
            guard let place = laid[item.id] else { return false }
            return place.insetBy(dx: min(place.width / 2 - 22, 0), dy: min(place.height / 2 - 22, 0)).contains(point)
        }
            ?? there.first { if case .shape(let outline) = $0.content { isTouched(outline, $0.look, point) } else { false } }
    }
    private func isTouched(_ outline: MapOutline, _ look: MapLook, _ point: CGPoint) -> Bool {
        let paths = projected(outline, view)
        if outline.isArea, look.foreground != nil || look.strokePaint == nil && look.stroke == nil {
            // Inside of it, and not in one of its holes.
            var isInside = false
            for path in paths {
                for (a, b) in zip(path, path.dropFirst() + path.prefix(1)) where (a.y > point.y) != (b.y > point.y) && point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x { isInside.toggle() }
            }
            if isInside { return true }
        }
        let reach = max((look.stroke?.lineWidth ?? 1) / 2, 12)
        return paths.contains { path in
            zip(path, outline.isArea ? Array(path.dropFirst() + path.prefix(1)) : Array(path.dropFirst())).contains { a, b in
                let way = CGVector(dx: b.x - a.x, dy: b.y - a.y), length = way.dx * way.dx + way.dy * way.dy
                let part = length == 0 ? 0 : min(max(((point.x - a.x) * way.dx + (point.y - a.y) * way.dy) / length, 0), 1)
                return hypot(a.x + way.dx * part - point.x, a.y + way.dy * part - point.y) <= reach
            }
        }
    }
    /// An outline in the picture, in the world where it is closest to the middle.
    func projected(_ outline: MapOutline, _ view: Viewpoint) -> [[CGPoint]] {
        let bounds = outline.bounds, away = ((view.center.x - bounds.midX) / World.width).rounded() * World.width
        return outline.paths.map { $0.compactMap { view.project(unwrapped: MKMapPoint(x: $0.x + away, y: $0.y)) } }
    }

    // MARK: Following the user

    @ObservationIgnored private var isAskedToFollow = false
    func follow() {
        // They may have decided it before.
        user.ready()
        if !user.isKnown {
            isAskedToFollow = true
            return user.ask()
        }
        // Pressed once more, the map turns with the user, where the device knows which way that is.
        let turns = position.followsUserLocation && !position.followsUserHeading && CLLocationManager.headingAvailable()
        withAnimation { position = .userLocation(followsHeading: turns, fallback: .camera(view.camera(at: middle))) }
        followUser()
        if case .position = settings.holder {} else { flights += 1 }
    }
    private func userDecided() {
        if isAskedToFollow, user.isKnown { follow() }
        isAskedToFollow = false
    }

    // MARK: The page

    let page = MapPage()
}

extension [CGPoint] {
    var center: CGPoint { CGPoint(x: map(\.x).reduce(0, +) / CGFloat(Swift.max(count, 1)), y: map(\.y).reduce(0, +) / CGFloat(Swift.max(count, 1))) }
}

/// The fingers of one touch: how fast they went, and whether they only tapped.
struct MapTouch {
    enum Tap { case double(CGPoint), withTwoFingers(CGPoint) }
    private(set) var hasMoved = false, mostFingers = 0, last = CGPoint.zero
    /// It came down where another has just tapped.
    private(set) var isSecond = false
    private var began = 0.0, first: [CGPoint] = [], count = 0
    private struct Sample { let time: Double, at: CGPoint, spread: CGFloat }
    private var samples: [Sample] = []
    private var tapped: (time: Double, at: CGPoint)?, spreading: (time: Double, speed: Double)?

    mutating func take(_ points: [CGPoint], at time: Double) -> Tap? {
        if points.isEmpty { return leave(at: time) }
        if count == 0 {
            isSecond = tapped.map { time - $0.time < 0.3 && hypot($0.at.x - points[0].x, $0.at.y - points[0].y) < 40 } ?? false
            (began, hasMoved, mostFingers, tapped, spreading) = (time, false, 0, nil, nil)
        }
        if points.count != count {
            // Fingers do not leave all at once.
            if points.count < 2, let speed = rate({ $0.spread }, at: time), count > 1 { spreading = (time, speed) }
            (first, samples, count) = (points, [], points.count)
        }
        mostFingers = max(mostFingers, points.count)
        last = points.center
        let spread = points.count > 1 ? log2(max(hypot(points[1].x - points[0].x, points[1].y - points[0].y), 1)) : 0
        samples.append(Sample(time: time, at: last, spread: spread))
        samples.removeAll { time - $0.time > 0.1 }
        if zip(first, points).contains(where: { hypot($0.x - $1.x, $0.y - $1.y) > 10 }) { hasMoved = true }
        return nil
    }
    private mutating func leave(at time: Double) -> Tap? {
        if count > 1, let speed = rate({ $0.spread }, at: time) { spreading = (time, speed) }
        count = 0
        guard !hasMoved, time - began < 0.35 else { return nil }
        if mostFingers == 2 { return .withTwoFingers(last) }
        guard mostFingers == 1 else { return nil }
        if isSecond { return .double(last) }
        tapped = (time, last)
        return nil
    }
    /// A finger that rests before it leaves pushes nothing.
    private func rate(_ value: (Sample) -> CGFloat, at time: Double) -> Double? {
        guard let a = samples.first, let b = samples.last, b.time > a.time, time - b.time < 0.08 else { return nil }
        return Double(value(b) - value(a)) / (b.time - a.time)
    }
    func speed(at time: Double) -> CGVector { CGVector(dx: rate({ $0.at.x }, at: time) ?? 0, dy: rate({ $0.at.y }, at: time) ?? 0) }
    /// Doublings of the size in a second.
    func zoomSpeed(at time: Double) -> Double { spreading.map { time - $0.time < 0.15 ? $0.speed : 0 } ?? 0 }
}
