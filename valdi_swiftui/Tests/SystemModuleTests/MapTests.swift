import CoreLocation
import Foundation
import HostServices
@testable import MapKit
@testable import SwiftUI
import Testing
@testable import UIKit

private let berlin = CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405), sydney = CLLocationCoordinate2D(latitude: -33.8688, longitude: 151.2093)
private func near(_ a: Double, _ b: Double, _ by: Double = 1e-6) -> Bool { abs(a - b) <= by }
private func near(_ a: CLLocationCoordinate2D?, _ b: CLLocationCoordinate2D, _ by: Double = 1e-6) -> Bool { a.map { near($0.latitude, b.latitude, by) && near($0.longitude, b.longitude, by) } ?? false }
private func near(_ a: CGPoint?, _ b: CGPoint, _ by: Double = 0.01) -> Bool { a.map { near(Double($0.x), Double(b.x), by) && near(Double($0.y), Double(b.y), by) } ?? false }

private func same(_ a: MKMapRect, _ b: MKMapRect) -> Bool { a.minX == b.minX && a.minY == b.minY && a.width == b.width && a.height == b.height }

/// The arithmetic that Apple documents: the world as a square of 268,435,456 points, by Mercator's projection.
@MainActor @Suite struct MapArithmeticTests {
    @Test func aPlaceIsWhereMercatorHasIt() {
        let world = 268_435_456.0
        for place in [berlin, sydney, CLLocationCoordinate2D(), CLLocationCoordinate2D(latitude: 85, longitude: -180)] {
            let point = MKMapPoint(place), sine = sin(place.latitude * .pi / 180)
            #expect(near(point.x, (place.longitude + 180) / 360 * world, 1e-3) && near(point.y, (0.5 - log((1 + sine) / (1 - sine)) / (4 * .pi)) * world, 1e-3))
            #expect(near(point.coordinate, place, 1e-9))
        }
        #expect(MKMapRect.world.width == world && MKMapSize.world.height == world)
        #expect(near(MKMetersPerMapPointAtLatitude(60) * MKMapPointsPerMeterAtLatitude(60), 1, 1e-12) && near(MKMetersPerMapPointAtLatitude(60) / MKMetersPerMapPointAtLatitude(0), 0.5, 0.01))
        #expect(near(MKMapPoint(berlin).distance(to: MKMapPoint(sydney)), 16_090_000, 60_000))
    }
    @Test func aRegionIsAsHighAndWideAsItSays() {
        let region = MKCoordinateRegion(center: berlin, span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 20)), rect = region.rect
        #expect(near(MKMapPoint(x: rect.minX, y: rect.minY).coordinate, CLLocationCoordinate2D(latitude: 57.52, longitude: 3.405), 1e-6))
        #expect(near(MKMapPoint(x: rect.maxX, y: rect.maxY).coordinate, CLLocationCoordinate2D(latitude: 47.52, longitude: 23.405), 1e-6))
        let meters = MKCoordinateRegion(center: berlin, latitudinalMeters: 1000, longitudinalMeters: 1000)
        #expect(near(meters.span.latitudeDelta, 0.00899, 2e-5) && near(meters.span.longitudeDelta, 0.01473, 5e-5))
        let across = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 0, longitude: 179), span: MKCoordinateSpan(latitudeDelta: 4, longitudeDelta: 6)).rect
        #expect(across.spans180thMeridian && !across.remainder.isNull)
    }
    @Test func rectanglesMeetAndPart() {
        let a = MKMapRect(x: 0, y: 0, width: 10, height: 10), b = MKMapRect(x: 5, y: 5, width: 10, height: 10)
        #expect(same(a.intersection(b), MKMapRect(x: 5, y: 5, width: 5, height: 5)) && same(a.union(b), MKMapRect(x: 0, y: 0, width: 15, height: 15)))
        #expect(a.intersects(b) && !a.contains(b) && a.contains(MKMapPoint(x: 3, y: 3)) && a.intersection(b.offsetBy(dx: 20, dy: 0)).isNull && MKMapRect.null.isNull && MKMapRect.null.union(a).width == 10)
        #expect(a.insetBy(dx: 2, dy: 1).height == 8)
    }
    /// What the camera shows and what a finger touches are the same way, there and back.
    @Test func aViewpointGoesBothWays() {
        var view = Viewpoint()
        view.size = CGSize(width: 390, height: 700)
        view.show(MapCamera(centerCoordinate: berlin, distance: 4000, heading: 30, pitch: 50), at: CGPoint(x: 195, y: 300))
        #expect(near(view.project(MKMapPoint(berlin)), CGPoint(x: 195, y: 300)))
        for point in [CGPoint(x: 0, y: 0), CGPoint(x: 390, y: 0), CGPoint(x: 100, y: 650), CGPoint(x: 195, y: 300)] { #expect(near(view.project(view.unproject(point)!), point, 1e-4)) }
        let camera = view.camera(at: CGPoint(x: 195, y: 300))
        #expect(near(camera.centerCoordinate, berlin) && near(camera.distance, 4000, 4000 * 0.02) && camera.heading == 30 && camera.pitch == 50)
        // North is up, east is right, and what is behind the horizon is nowhere.
        view.show(MapCamera(centerCoordinate: berlin, distance: 4000), at: CGPoint(x: 195, y: 350))
        let north = view.project(MKMapPoint(CLLocationCoordinate2D(latitude: 52.521, longitude: 13.405)))!, east = view.project(MKMapPoint(CLLocationCoordinate2D(latitude: 52.52, longitude: 13.406)))!
        #expect(north.y < 350 && near(Double(north.x), 195, 1e-6) && east.x > 195)
        // As many points as the distance says, for an eye that takes in 30 degrees.
        #expect(near(Double(350 - north.y), 111.2 * 700 / (2 * 4000 * tan(15 * .pi / 180)), 0.2))
    }
    @Test func aFlightEndsWhereItIsToEnd() {
        var a = Viewpoint(), b = Viewpoint()
        (a.size, b.size) = (CGSize(width: 390, height: 700), CGSize(width: 390, height: 700))
        a.show(MapCamera(centerCoordinate: berlin, distance: 5000), at: CGPoint(x: 195, y: 350))
        b.show(MapCamera(centerCoordinate: sydney, distance: 9000, heading: 350), at: CGPoint(x: 195, y: 350))
        let flight = Flight(from: a, to: b)
        #expect(near(flight.at(0).center.x, a.center.x, 1e-3) && near(flight.at(0).scale / a.scale, 1, 1e-6) && flight.at(1) == b)
        // On the way everything between the two is to be seen, and it turns by the shorter side.
        #expect(flight.at(0.5).scale < a.scale / 100 && flight.at(0.5).heading == -5)
        #expect(near(Flight(from: a, to: a).at(0.5).scale, a.scale, 1e-9))
    }
    @Test func theShortestWayBendsAndMayCrossTheEdge() {
        let way = MapOutline.shortest(through: [MKMapPoint(CLLocationCoordinate2D(latitude: 35.55, longitude: 139.78)), MKMapPoint(CLLocationCoordinate2D(latitude: 37.62, longitude: -122.38))])
        #expect(way.count > 50 && way.last!.x > World.width && way.map(\.coordinate.latitude).max()! > 45)
        #expect(zip(way, way.dropFirst()).allSatisfy { abs($1.x - $0.x) < World.width / 50 })
    }
    @Test func theScaleIsRound() {
        let german = Locale(identifier: "de_DE"), american = Locale(identifier: "en_US")
        #expect(ScaleRule(metersPerPoint: 3, locale: german) == ScaleRule(metersPerPoint: 3, locale: german))
        #expect(ScaleRule(metersPerPoint: 3, locale: german).text == "200 m" && near(Double(ScaleRule(metersPerPoint: 3, locale: german).width), 66.67, 0.01))
        #expect(ScaleRule(metersPerPoint: 50, locale: german).text == "5 km" && ScaleRule(metersPerPoint: 3, locale: american).text == "500 ft" && ScaleRule(metersPerPoint: 33, locale: american).text == "2 mi")
        #expect(ScaleRule(metersPerPoint: 3, locale: Locale(identifier: "zh_CN")).text == "200 米")
    }
}

extension SystemModules {
    /// Maps on a page that draws what it is asked to.
    @MainActor @Suite struct MapTests {
        @Observable final class Model {
            var position = MapCameraPosition.region(MKCoordinateRegion(center: berlin, latitudinalMeters: 2000, longitudinalMeters: 2000))
            var region = MKCoordinateRegion(center: berlin, span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1))
            var selection: Int?
            var isThere = true
            var trigger = 0
            var feature: MapFeature?
            @ObservationIgnored var proxy: MapProxy?
            @ObservationIgnored var moved: [MapCameraUpdateContext] = []
            @ObservationIgnored var rested: [MapCameraUpdateContext] = []
        }
        struct Place: Identifiable { let id: Int, name: String, coordinate: CLLocationCoordinate2D }
        static let places = [Place(id: 1, name: "one", coordinate: berlin), Place(id: 2, name: "two", coordinate: CLLocationCoordinate2D(latitude: 52.523, longitude: 13.41))]

        struct There<Content: View>: View {
            let model: Model
            @ViewBuilder let content: () -> Content
            var body: some View { if model.isThere { content() } else { Text("none") } }
        }

        /// A window with a map in it, and its frames.
        @MainActor struct Window {
            let page = FakePage(), screen: Screen
            init(_ size: CGSize = CGSize(width: 390, height: 700), safeArea: EdgeInsets = EdgeInsets(), @ViewBuilder _ view: @escaping () -> some View) {
                page.known["map.draw"] = { [:] as [String: Any] }
                page.known["location.known"] = { ["state": "prompt", "hasHeading": false] as [String: Any] }
                screen = Screen(size, safeArea: safeArea, view)
                frame(3)
            }
            func frame(_ count: Int = 1) {
                for _ in 0..<count {
                    screen.pass(1 / 60)
                    UIDisplay._frame(at: screen.clock.time)
                }
            }
            var drawn: [String: Any] { page.asked("map.draw").last?.values ?? [:] }
            func ready() {
                page.tell("map.open", ["state": "ready", "attribution": [["text": "© OpenStreetMap", "url": "https://www.openstreetmap.org/copyright"]]])
                frame(2)
            }
            var surface: RecordingBackend.Node { screen.all.first { $0.attributes["onTouch"] != nil }! }
            func touch(_ state: Int, _ points: [CGPoint]) {
                // One finger comes after the other.
                if state == 0, points.count > 1 { touch(0, [points[0]]) }
                let place = surface.place, middle = points.center
                let list = points.map { "{\"x\": \(Double($0.x)), \"y\": \(Double($0.y))}" }.joined(separator: ", ")
                screen.session.event(element: surface.id, name: "onTouch", arguments: "[{\"state\": \(state), \"x\": \(Double(middle.x - place.minX)), \"y\": \(Double(middle.y - place.minY)), \"absoluteX\": \(Double(middle.x)), \"absoluteY\": \(Double(middle.y)), \"pointerCount\": \(points.count), \"pointerLocations\": [\(list)]}]")
                frame()
            }
        }

        @Test func nothingIsAskedBeforeTheMapIsSeen() {
            let model = Model()
            model.isThere = false
            let window = Window { There(model: model) { Map() } }
            #expect(window.page.calls.allSatisfy { !$0.function.hasPrefix("map.") })
            model.isThere = true
            window.frame(2)
            #expect(window.page.asked("map.open").count == 1 && window.page.asked("map.draw").isEmpty && window.page.asked("location.watch").isEmpty)
            #expect(window.page.asked("map.open")[0].values["language"] as? String == "zh-CN")
            // Whose map it is, is seen from the first picture on.
            window.ready()
            #expect(window.page.asked("map.draw").count > 0 && window.screen.texts.contains("© OpenStreetMap"))
            model.isThere = false
            window.frame(2)
            #expect(window.page.cancelled.contains(window.page.asked("map.open")[0].number))
        }
        @Test func aMapThatDoesNotComeSaysWhy() {
            let window = Window { Map() }
            window.page.tell("map.open", ["state": "failed", "reason": "offline", "message": "Failed to fetch"])
            window.frame(2)
            #expect(window.screen.texts.contains("地图未能载入") && window.screen.texts.contains { $0.contains("没有网络连接") })
            window.ready()
            #expect(!window.screen.texts.contains("地图未能载入"))
            window.page.tell("map.open", ["state": "partial", "reason": "refused"])
            window.frame(2)
            #expect(window.screen.texts.contains { $0.contains("部分地图未能载入") })
            window.page.tell("map.open", ["state": "whole"])
            window.frame(2)
            #expect(!window.screen.texts.contains { $0.contains("部分地图未能载入") })
        }

        struct Shown: View {
            @Bindable var model: Model
            var modes = MapInteractionModes.all, bounds: MapCameraBounds?
            var body: some View {
                MapReader { proxy in
                    let _ = model.proxy = proxy
                    Map(position: $model.position, bounds: bounds, interactionModes: modes, selection: $model.selection) {
                        ForEach(places) { Marker($0.name, coordinate: $0.coordinate) }
                    }
                    .onMapCameraChange(frequency: .continuous) { model.moved.append($0) }
                    .onMapCameraChange { model.rested.append($0) }
                    .mapCameraKeyframeAnimator(trigger: model.trigger) { camera in KeyframeTrack(\MapCamera.distance) { LinearKeyframe(camera.distance * 2, duration: 0.5) } }
                }
            }
        }
        /// The page's picture and what lies over it are of the same camera, in each frame.
        private func isTogether(_ window: Window, _ model: Model, _ size: CGSize = CGSize(width: 390, height: 700)) -> Bool {
            let drawn = window.drawn
            var view = Viewpoint()
            view.size = size
            view.scale = Viewpoint.scale(zoom: drawn["zoom"] as! Double)
            view.center = MKMapPoint(CLLocationCoordinate2D(latitude: drawn["latitude"] as! Double, longitude: drawn["longitude"] as! Double))
            (view.heading, view.pitch) = (drawn["heading"] as! Double, drawn["pitch"] as! Double)
            let title = window.screen.backend.root!.all.first { $0.attributes["value"] as? String == "two" }
            guard let title, let point = view.project(MKMapPoint(Self.places[1].coordinate)) else { return false }
            return near(Double(title.place.midX), Double(point.x), 0.6) && near(Double(title.place.minY), Double(point.y), 0.6)
        }

        @Test func aFingerTakesTheMapWithIt() {
            let model = Model(), window = Window { Shown(model: model) }
            window.ready()
            #expect(isTogether(window, model) && model.rested.count == 1 && near(model.rested[0].camera.centerCoordinate, berlin))
            let there = model.proxy!.convert(CGPoint(x: 200, y: 300), from: .local)!
            window.touch(0, [CGPoint(x: 200, y: 280)])
            do { window.screen.session.event(element: window.screen.all.first { $0.attributes["onDrag"] != nil }!.id, name: "onDrag", arguments: "[{\"state\": 0, \"x\": 200, \"y\": 300, \"absoluteX\": 200, \"absoluteY\": 300, \"deltaX\": 0, \"deltaY\": 20}]") }
            window.touch(1, [CGPoint(x: 200, y: 300)])
            for step in 1...10 {
                window.touch(1, [CGPoint(x: 200 + 6 * step, y: 300)])
                #expect(isTogether(window, model))
            }
            #expect(near(model.proxy!.convert(there, to: .local), CGPoint(x: 260, y: 300), 1) && model.position.positionedByUser && model.moved.count > 5)
            // It goes on for a while, and tells once that it rests.
            let before = model.rested.count, last = model.proxy!.convert(there, to: .local)!
            window.touch(2, [CGPoint(x: 260, y: 300)])
            window.frame(10)
            #expect(model.proxy!.convert(there, to: .local)!.x > last.x + 20 && isTogether(window, model) && model.rested.count == before)
            window.frame(300)
            #expect(model.rested.count == before + 1)
            // The app has the last word.
            model.position = .camera(MapCamera(centerCoordinate: berlin, distance: 3000))
            window.frame(2)
            #expect(near(model.proxy!.convert(berlin, to: .local), CGPoint(x: 195, y: 350)))
        }
        @Test func twoFingersHoldTwoPlaces() {
            let model = Model(), window = Window { Shown(model: model) }
            window.ready()
            let a = model.proxy!.convert(CGPoint(x: 150, y: 350), from: .local)!, b = model.proxy!.convert(CGPoint(x: 250, y: 350), from: .local)!
            window.touch(0, [CGPoint(x: 150, y: 350), CGPoint(x: 250, y: 350)])
            window.touch(1, [CGPoint(x: 130, y: 350), CGPoint(x: 270, y: 350)])
            window.touch(1, [CGPoint(x: 100, y: 350), CGPoint(x: 300, y: 350)])
            #expect(near(model.proxy!.convert(a, to: .local), CGPoint(x: 100, y: 350), 0.5) && near(model.proxy!.convert(b, to: .local), CGPoint(x: 300, y: 350), 0.5) && isTogether(window, model))
            window.touch(2, [CGPoint(x: 100, y: 350), CGPoint(x: 300, y: 350)])
            // Turned, it turns with them; the map does not follow a hand that only trembles.
            window.frame(200)
            window.touch(0, [CGPoint(x: 100, y: 350), CGPoint(x: 300, y: 350)])
            window.touch(1, [CGPoint(x: 100, y: 345), CGPoint(x: 300, y: 355)])
            #expect(window.drawn["heading"] as? Double == 0)
            window.touch(1, [CGPoint(x: 200, y: 250), CGPoint(x: 200, y: 450)])
            #expect(near(window.drawn["heading"] as! Double, 360 - 78, 0.5) && isTogether(window, model))
            window.touch(2, [CGPoint(x: 200, y: 250), CGPoint(x: 200, y: 450)])
            // Side by side they lean it back.
            window.frame(200)
            window.touch(0, [CGPoint(x: 150, y: 450), CGPoint(x: 250, y: 450)])
            window.touch(1, [CGPoint(x: 150, y: 400), CGPoint(x: 250, y: 400)])
            window.touch(1, [CGPoint(x: 150, y: 350), CGPoint(x: 250, y: 350)])
            #expect(near(window.drawn["pitch"] as! Double, 40, 0.1) && isTogether(window, model))
        }
        @Test func whatTheAppDoesNotAllowDoesNotHappen() {
            let model = Model(), window = Window { Shown(model: model, modes: .pan) }
            window.ready()
            let zoom = window.drawn["zoom"] as! Double
            window.touch(0, [CGPoint(x: 150, y: 350), CGPoint(x: 250, y: 350)])
            window.touch(1, [CGPoint(x: 100, y: 300), CGPoint(x: 300, y: 400)])
            #expect(near(window.drawn["zoom"] as! Double, zoom) && window.drawn["heading"] as? Double == 0)
            #expect(!window.screen.session.wheel(at: CGPoint(x: 200, y: 300), by: CGSize(width: 0, height: 100)))
            let still = Window { Shown(model: Model(), modes: []) }
            #expect(still.screen.all.allSatisfy { $0.attributes["onDrag"] == nil && $0.attributes["onPinch"] == nil })
        }
        @Test func aCameraStaysInItsBounds() {
            let model = Model(), region = MKCoordinateRegion(center: berlin, latitudinalMeters: 5000, longitudinalMeters: 5000)
            let window = Window { Shown(model: model, bounds: MapCameraBounds(centerCoordinateBounds: region, minimumDistance: 1000, maximumDistance: 20000)) }
            window.ready()
            model.position = .camera(MapCamera(centerCoordinate: sydney, distance: 100))
            window.frame(2)
            let camera = model.moved.last!.camera
            #expect(camera.distance >= 999 && region.rect.insetBy(dx: -1, dy: -1).contains(MKMapPoint(camera.centerCoordinate)))
            model.position = .camera(MapCamera(centerCoordinate: berlin, distance: 1e6))
            window.frame(2)
            #expect(model.moved.last!.camera.distance <= 20001)
        }
        @Test func theCameraFliesInAnAnimation() {
            let model = Model(), window = Window { Shown(model: model) }
            window.ready()
            window.screen.clock.isWatched = true
            withAnimation(.linear(duration: 1)) { model.position = .camera(MapCamera(centerCoordinate: sydney, distance: 3000)) }
            window.frame(30)
            #expect((window.drawn["zoom"] as! Double) < 8 && model.position.camera != nil)
            let rested = model.rested.count
            window.frame(60)
            #expect(near(model.moved.last!.camera.centerCoordinate, sydney, 1e-4) && model.rested.count == rested + 1)
        }
        @Test func keyframesMoveTheCameraUntilTheUserDoes() {
            let model = Model(), window = Window { Shown(model: model) }
            window.ready()
            let distance = model.moved.last!.camera.distance
            model.trigger += 1
            window.frame(17)
            #expect((1.3...1.7).contains(model.moved.last!.camera.distance / distance) && isTogether(window, model))
            window.touch(0, [CGPoint(x: 150, y: 350), CGPoint(x: 250, y: 350)])
            window.touch(1, [CGPoint(x: 160, y: 340), CGPoint(x: 260, y: 340)])
            window.touch(1, [CGPoint(x: 180, y: 340), CGPoint(x: 280, y: 340)])
            let held = model.moved.last!.camera.distance
            window.frame(30)
            #expect(near(model.moved.last!.camera.distance, held, 1))
        }
        @Test func aTapSelects() {
            let model = Model(), window = Window { Shown(model: model) }
            window.ready()
            func tap(_ point: CGPoint) {
                window.touch(0, [point])
                window.screen.session.event(element: window.screen.all.first { $0.attributes["onTap"] != nil }!.id, name: "onTap", arguments: "[{\"x\": \(Double(point.x)), \"y\": \(Double(point.y)), \"absoluteX\": \(Double(point.x)), \"absoluteY\": \(Double(point.y))}]")
                window.touch(2, [point])
                window.frame(30)
            }
            let two = model.proxy!.convert(Self.places[1].coordinate, to: .local)!
            tap(CGPoint(x: two.x, y: two.y - 20))
            #expect(model.selection == 2)
            tap(CGPoint(x: 20, y: 650))
            #expect(model.selection == nil)
        }
        /// The bars cover a part of the map, which goes on under them. What it shows is in the middle of the rest.
        @Test func theMapGoesOnUnderTheBars() {
            let model = Model(), insets = EdgeInsets(top: 100, leading: 0, bottom: 40, trailing: 0), window = Window(safeArea: insets) { Shown(model: model) }
            window.ready()
            #expect(window.drawn["height"] as? Double == 700)
            #expect(near(model.proxy!.convert(berlin, to: .global), CGPoint(x: 195, y: 380)) && near(model.proxy!.convert(berlin, to: .local), CGPoint(x: 195, y: 280)))
            #expect(near(model.proxy!.convert(CGPoint(x: 195, y: 280), from: .local), berlin) && model.proxy!.convert(sydney, to: .local) == nil)
        }
        @Test func anAutomaticMapShowsAllOfIt() {
            let model = Model()
            model.position = .automatic
            let window = Window { Shown(model: model) }
            window.ready()
            for place in Self.places { #expect(CGRect(x: 0, y: 60, width: 390, height: 600).contains(model.proxy!.convert(place.coordinate, to: .local)!)) }
        }
        @Test func aWheelIsForTheMapUnderIt() {
            let model = Model(), window = Window { Shown(model: model) }
            window.ready()
            let zoom = window.drawn["zoom"] as! Double, place = model.proxy!.convert(CGPoint(x: 100, y: 200), from: .local)!
            window.screen.session.event(element: window.screen.all.first { $0.attributes["onHoverChange"] != nil }!.id, name: "onHoverChange", arguments: "[{\"hovered\": true}]")
            #expect(window.screen.session.wheel(at: CGPoint(x: 100, y: 200), by: CGSize(width: 0, height: -110)))
            window.frame(60)
            #expect(near(window.drawn["zoom"] as! Double, zoom + 0.5, 1e-6) && near(model.proxy!.convert(place, to: .local), CGPoint(x: 100, y: 200), 0.1))
        }

        struct Older: View {
            @Bindable var model: Model
            var body: some View { Map(coordinateRegion: $model.region, annotationItems: places) { MapMarker(coordinate: $0.coordinate, tint: .blue) } }
        }
        @Test func anOlderMapKeepsItsRegion() {
            let model = Model(), window = Window { Older(model: model) }
            window.ready()
            // As much as is in the region fits, whatever the shape of the map.
            #expect(near(window.drawn["latitude"] as! Double, berlin.latitude, 1e-3) && model.region.span.longitudeDelta == 0.1)
            window.touch(0, [CGPoint(x: 150, y: 350), CGPoint(x: 250, y: 350)])
            window.touch(1, [CGPoint(x: 100, y: 350), CGPoint(x: 300, y: 350)])
            window.frame(2)
            #expect(near(model.region.span.longitudeDelta, 0.05, 1e-3) && near(model.region.center, berlin, 1e-3))
            window.touch(2, [CGPoint(x: 100, y: 350), CGPoint(x: 300, y: 350)])
            window.frame(100)
            model.region.center = sydney
            window.frame(3)
            #expect(near(window.drawn["latitude"] as! Double, sydney.latitude, 1e-3))
        }
        @Test func shapesOfOneColorAreTheGroundsAndOthersLieOverIt() {
            let line = [berlin, Self.places[1].coordinate]
            let window = Window {
                Map {
                    MapCircle(center: berlin, radius: 300).foregroundStyle(.red.opacity(0.5)).stroke(.blue, lineWidth: 2)
                    MapPolyline(coordinates: line).stroke(.green, style: StrokeStyle(lineWidth: 4, dash: [8, 4])).mapOverlayLevel(level: .aboveLabels)
                    MapPolygon(coordinates: line + [CLLocationCoordinate2D(latitude: 52.51, longitude: 13.41)]).foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom))
                }
            }
            window.ready()
            let steps = window.page.asked("map.shapes").last!.values["steps"] as! [[String: Any]]
            #expect(steps.map { $0["above"] as! String } == ["roads", "roads", "names"] && steps[0]["fill"] != nil && steps[1]["line"] != nil)
            let dashed = steps[2]["line"] as! [String: Any], shape = (dashed["shapes"] as! [[String: Any]])[0]
            #expect(dashed["dash"] as! [Double] == [2, 1] && shape["width"] as? Double == 4 && dashed["width"] as? Double == 4 && near(((shape["points"] as! [[[Double]]])[0][0])[1], berlin.latitude))
            let circle = ((steps[0]["fill"] as! [String: Any])["shapes"] as! [[String: Any]])[0]["points"] as! [[[Double]]]
            for point in circle[0] { #expect(near(MKMapPoint(CLLocationCoordinate2D(latitude: point[1], longitude: point[0])).distance(to: MKMapPoint(berlin)), 300, 2)) }
        }
        struct Features: View {
            @Bindable var model: Model
            var body: some View { Map(selection: $model.feature) }
        }
        struct Followed: View {
            @Bindable var model: Model
            var isMarked = true
            var body: some View { Map(position: $model.position) { if isMarked { UserAnnotation() } }.mapControls { MapUserLocationButton(); Text("no control") } }
        }
        @Test func aFeatureOfTheMapCanBeSelected() {
            let chosen = Model(), window = Window { Features(model: chosen) }
            window.page.known["map.feature"] = { ["kind": "poi", "name": "博物馆", "longitude": 0, "latitude": 0, "category": "Museum", "color": "#b0609a"] as [String: Any] }
            window.ready()
            window.screen.session.event(element: window.screen.all.first { $0.attributes["onTap"] != nil }!.id, name: "onTap", arguments: "[{\"x\": 50, \"y\": 60, \"absoluteX\": 50, \"absoluteY\": 60}]")
            window.frame(5)
            #expect(chosen.feature?.title == "博物馆" && chosen.feature?.pointOfInterestCategory == .museum && chosen.feature?.kind == .pointOfInterest && window.screen.texts.contains("博物馆"))
        }
        @Test func theUserIsShownOnlyWhenTheyAllowIt() async {
            let model = Model(), window = Window {
                Followed(model: model)
            }
            window.ready()
            #expect(window.page.asked("location.watch").isEmpty && window.page.asked("location.ask").isEmpty && !window.screen.texts.contains("no control"))
            window.screen.send("onTap", toNamed: "我的位置")
            await soon { !window.page.asked("location.ask").isEmpty }
            window.page.known["location.known"] = { ["state": "granted", "hasHeading": false] as [String: Any] }
            window.page.tell("location.changes", "granted")
            window.page.end("location.ask", "granted")
            await soon { !window.page.asked("location.watch").isEmpty }
            window.page.tell("location.watch", ["latitude": -33.8688, "longitude": 151.2093, "accuracy": 5, "altitude": NSNull(), "altitudeAccuracy": NSNull(), "heading": NSNull(), "speed": NSNull(), "time": 0])
            window.frame(80)
            #expect(model.position.followsUserLocation && near(window.drawn["latitude"] as! Double, sydney.latitude, 1e-3))
        }
        /// One who has allowed it before is not asked again, and is shown at once.
        @Test func theUserIsFollowedWhoAllowedItBefore() async {
            let model = Model(), window = Window { Followed(model: model, isMarked: false) }
            window.page.known["location.known"] = { ["state": "granted", "hasHeading": false] as [String: Any] }
            window.ready()
            window.screen.send("onTap", toNamed: "我的位置")
            await soon { !window.page.asked("location.watch").isEmpty }
            #expect(model.position.followsUserLocation && window.page.asked("location.watch").count == 1)
        }
        @Test func aMapIsLetGoOf() {
            let model = Model()
            var screen: Screen?
            weak var kept: MapModel?
            do {
                let window = Window { There(model: model) { Shown(model: model) } }
                window.ready()
                kept = model.proxy?.scope.model
                #expect(kept != nil)
                var held = HeldViews()
                #expect(held.problem(window.screen) == nil)
                model.isThere = false
                window.frame(3)
                #expect(held.problem(window.screen) == nil)
                screen = window.screen
            }
            #expect(kept == nil)
            #expect(HeldViews.problem(closing: &screen) == nil)
        }

        // MARK: MKMapView

        final class Delegate: NSObject, MKMapViewDelegate {
            var said: [String] = []
            func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) { said.append("will") }
            func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) { said.append("did") }
            func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) { said.append("select \(view.annotation?.title ?? "")") }
            func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) { said.append("deselect") }
            func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
                let renderer = MKCircleRenderer(overlay: overlay)
                (renderer.fillColor, renderer.strokeColor, renderer.lineWidth) = (UIColor.red.withAlphaComponent(0.2), .red, 3)
                return renderer
            }
        }
        struct Hosted: UIViewRepresentable {
            let map: MKMapView
            func makeUIView(context: Context) -> MKMapView { map }
            func updateUIView(_ view: MKMapView, context: Context) {}
        }
        @Test func aMapViewIsAMap() {
            let map = MKMapView(frame: .zero), delegate = Delegate(), one = MKPointAnnotation(coordinate: berlin, title: "one", subtitle: nil)
            map.delegate = delegate
            map.setRegion(MKCoordinateRegion(center: berlin, latitudinalMeters: 3000, longitudinalMeters: 3000), animated: false)
            map.addAnnotation(one)
            map.addOverlay(MKCircle(center: berlin, radius: 200))
            #expect(near(map.centerCoordinate, berlin, 1e-4))
            let window = Window { Hosted(map: map) }
            window.ready()
            #expect(near(map.convert(berlin, toPointTo: map), CGPoint(x: 195, y: 350), 0.5) && near(map.convert(CGPoint(x: 195, y: 350), toCoordinateFrom: map), berlin, 1e-4))
            #expect(window.screen.texts.contains("one") && (window.page.asked("map.shapes").last?.values["steps"] as? [Any])?.count == 2 && delegate.said.last == "did")
            map.selectAnnotation(one, animated: true)
            window.frame(2)
            #expect(delegate.said.last == "select one" && map.selectedAnnotations.count == 1)
            map.setCenter(sydney, animated: false)
            #expect(near(map.region.center, sydney, 0.01))
            window.frame(3)
            #expect(near(window.drawn["latitude"] as! Double, sydney.latitude, 1e-3) && near(map.centerCoordinate, sydney, 1e-4))
            map.removeAnnotation(one)
            window.frame(2)
            #expect(map.annotations.isEmpty && !window.screen.texts.contains("one"))
        }
    }
}
