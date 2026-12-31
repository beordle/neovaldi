import CoreLocation
import Foundation
import HostServices
@testable import MapKit
@testable import SwiftUI
import Testing
@testable import UIKit

private let berlin = CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405), sydney = CLLocationCoordinate2D(latitude: -33.8688, longitude: 151.2093)
private let nowhere = CLLocationCoordinate2D(latitude: .nan, longitude: .nan)
private func near(_ a: Double, _ b: Double, _ by: Double = 1e-6) -> Bool { abs(a - b) <= by }
private func near(_ a: CLLocationCoordinate2D?, _ b: CLLocationCoordinate2D, _ by: Double = 1e-6) -> Bool { a.map { near($0.latitude, b.latitude, by) && near($0.longitude, b.longitude, by) } ?? false }
private func near(_ a: CGPoint?, _ b: CGPoint, _ by: Double = 0.5) -> Bool { a.map { near(Double($0.x), Double(b.x), by) && near(Double($0.y), Double(b.y), by) } ?? false }
private func around(_ place: CLLocationCoordinate2D, _ meters: Double = 3000) -> MKCoordinateRegion { MKCoordinateRegion(center: place, latitudinalMeters: meters, longitudinalMeters: meters) }

@MainActor private enum MapTestPlaces { static var all: [SystemModules.MapTests.Place] { SystemModules.MapTests.places } }

extension SystemModules.MapTests {
    // MARK: What the page tells

    @Test func whatIsLearntOfTheSourceIsShown() {
        let window = Window { Map() }
        window.page.tell("map.open", ["state": "slow"])
        window.frame(2)
        #expect(window.screen.texts.contains("正在载入地图…"))
        // Whose data it is may be known only after the first picture.
        window.page.tell("map.open", ["state": "ready", "attribution": [] as [Any]])
        window.frame(2)
        #expect(!window.screen.texts.contains("正在载入地图…"))
        window.page.tell("map.open", ["state": "partial", "reason": "offline"])
        window.page.tell("map.open", ["state": "credits", "attribution": [["text": "© Somebody"]]])
        window.frame(2)
        #expect(window.screen.texts.contains("© Somebody") && window.screen.texts.contains { $0.contains("连不上地图的服务器") })
        let other = Window { Map() }
        other.page.tell("map.open", ["state": "failed", "reason": "address"])
        other.frame(2)
        #expect(other.screen.texts.contains("地图来源的网址不对。"))
    }
    /// What an app has on the map is there without a ground, in one piece, and once there is one it is drawn on that.
    @Test func shapesDoNotWaitForTheGround() {
        let window = Window {
            Map(initialPosition: .region(around(berlin))) {
                MapPolyline(coordinates: [berlin, Self.places[1].coordinate]).stroke(.green, lineWidth: 4)
                MapCircle(center: berlin, radius: 300).foregroundStyle(.red)
            }.mapControls {}
        }
        window.page.pictures["map.draw"] = CGImage(_heldByHost: 21, width: 390, height: 700)
        func shapes() -> Int { window.screen.all.count { $0.name == "shape" && $0.place.width > 50 } }
        #expect(shapes() == 2)
        window.page.tell("map.open", ["state": "failed", "reason": "offline"])
        window.frame(2)
        #expect(shapes() == 2)
    }
    @Test func shapesAreTheGroundsOnceItIsThere() async {
        let window = Window { Map(initialPosition: .region(around(berlin))) { MapCircle(center: berlin, radius: 300).foregroundStyle(.red) }.mapControls {} }
        window.page.pictures["map.draw"] = CGImage(_heldByHost: 21, width: 390, height: 700)
        window.ready()
        func shapes() -> Int {
            window.frame()
            return window.screen.all.count { $0.name == "shape" && $0.place.width > 50 }
        }
        await soon { shapes() == 0 }
        #expect(shapes() == 0)
        window.page.tell("map.open", ["state": "failed", "reason": "unable"])
        window.frame(2)
        #expect(shapes() == 1)
    }

    // MARK: The camera

    @Test func aFeatureThatIsSelectedMovesNoCamera() {
        struct Chosen: View {
            @Bindable var model: Model
            let isAlone: Bool
            var body: some View { Map(position: $model.position, selection: $model.feature) { if !isAlone { ForEach(MapTestPlaces.all) { Marker($0.name, coordinate: $0.coordinate) } } } }
        }
        for isAlone in [true, false] {
            let model = Model()
            model.position = .automatic
            let window = Window { Chosen(model: model, isAlone: isAlone) }
            window.page.known["map.feature"] = { ["kind": "territory", "name": "Land", "longitude": 20, "latitude": 40] as [String: Any] }
            window.ready()
            let zoom = window.drawn["zoom"] as! Double, latitude = window.drawn["latitude"] as! Double
            window.screen.session.event(element: window.screen.all.first { $0.attributes["onTap"] != nil }!.id, name: "onTap", arguments: "[{\"x\": 50, \"y\": 60, \"absoluteX\": 50, \"absoluteY\": 60}]")
            window.frame(10)
            #expect(model.feature != nil && model.position == .automatic && window.drawn["zoom"] as? Double == zoom && window.drawn["latitude"] as? Double == latitude)
        }
    }
    /// Apps reckon places, and what they reckon with may be nothing. That moves no map, and ends no app.
    @Test func whatIsNowhereMovesNoCamera() {
        let nothing = [CLLocationCoordinate2D]().reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize())) }
        let positions: [MapCameraPosition] = [
            .region(MKCoordinateRegion(nothing)), .rect(nothing), .region(MKCoordinateRegion(center: berlin, span: MKCoordinateSpan(latitudeDelta: .nan, longitudeDelta: 1))), .region(MKCoordinateRegion(center: nowhere, span: MKCoordinateSpan())),
            .rect(MKMapRect(x: 0, y: 0, width: .infinity, height: 1)), .rect(MKMapRect(x: .nan, y: 0, width: 1, height: 1)), .camera(MapCamera(centerCoordinate: nowhere, distance: 1000)), .camera(MapCamera(centerCoordinate: berlin, distance: .nan)),
            .camera(MapCamera(centerCoordinate: berlin, distance: 1000, heading: .infinity)), .camera(MapCamera(centerCoordinate: berlin, distance: 1000, pitch: .nan)), .item(MKMapItem(location: CLLocation(latitude: .nan, longitude: 0), address: nil)),
        ]
        for position in positions {
            let model = Model(), window = Window { Shown(model: model) }
            window.ready()
            model.position = position
            window.frame(5)
            #expect(near(window.drawn["latitude"] as! Double, berlin.latitude, 1e-3), "\(position)")
            // Nor does it hold what comes after it, or what the user does.
            window.touch(0, [CGPoint(x: 150, y: 350), CGPoint(x: 250, y: 350)])
            window.touch(1, [CGPoint(x: 100, y: 350), CGPoint(x: 300, y: 350)])
            window.touch(2, [CGPoint(x: 100, y: 350), CGPoint(x: 300, y: 350)])
            model.position = .region(around(sydney))
            window.frame(60)
            #expect(near(window.drawn["latitude"] as! Double, sydney.latitude, 1e-3), "\(position)")
            // A map may begin with it as well.
            let first = Window { Map(initialPosition: position) { Marker("x", coordinate: berlin) } }
            first.ready()
            #expect((first.drawn["zoom"] as? Double)?.isFinite == true, "\(position)")
        }
        // From endlessly far there is all of the world.
        let far = Window { Map(initialPosition: .camera(MapCamera(centerCoordinate: berlin, distance: .infinity, pitch: .infinity))) }
        far.ready()
        #expect((far.drawn["zoom"] as! Double) < 2 && far.drawn["pitch"] as? Double == Viewpoint.steepest)
        let bound = Window { Map(initialPosition: .region(around(berlin)), bounds: MapCameraBounds(centerCoordinateBounds: nothing, minimumDistance: .nan)) }
        bound.ready()
        #expect(near(bound.drawn["latitude"] as! Double, berlin.latitude, 1e-3))
    }
    @Test func whatIsNowhereIsNotShown() {
        let window = Window {
            Map {
                Marker("lost", coordinate: nowhere)
                Annotation("gone", coordinate: CLLocationCoordinate2D(latitude: .infinity, longitude: 0)) { Text("away") }
                ForEach(Self.places) { Marker($0.name, coordinate: $0.coordinate) }
                MapPolyline(coordinates: [berlin, nowhere, Self.places[1].coordinate]).stroke(.green, style: StrokeStyle(lineWidth: 4, miterLimit: .nan, dash: [.nan]))
                MapPolyline(coordinates: [berlin, Self.places[1].coordinate]).stroke(.red, lineWidth: .infinity)
                MapPolygon(coordinates: [nowhere, nowhere]).foregroundStyle(.red)
                MapCircle(center: nowhere, radius: 5)
                MapCircle(center: berlin, radius: .nan)
            }
        }
        window.ready()
        #expect(window.screen.texts.contains("one") && !window.screen.texts.contains("lost") && !window.screen.texts.contains("away"))
        #expect(near(window.drawn["latitude"] as! Double, 52.52, 0.01))
        let model = Model(), read = Window { Shown(model: model) }
        read.ready()
        // The camera that would show nothing is the one that is there.
        #expect(near(model.proxy!.camera(framing: MKMapRect.null).centerCoordinate, berlin, 1e-3) && model.proxy!.convert(nowhere, to: .local) == nil)
        #expect(near(MapProxy(scope: MapScope()).camera(framing: MKMapRect.null).centerCoordinate.latitude, 0, 1e-3))
    }
    @Test func aRectangleIsNullAsDocumented() {
        let rect = MKMapRect(x: 0, y: 0, width: 10, height: 10)
        #expect(rect.contains(MKMapRect.null) && MKMapRect.null.contains(MKMapRect.null) && !MKMapRect.null.contains(rect))
        #expect(MKMapRect(x: .nan, y: 0, width: 1, height: 1).isNull && MKMapRect(x: 0, y: .infinity, width: 1, height: 1).isNull && !rect.isNull)
        let union = rect.union(MKMapRect(x: .nan, y: 0, width: 1, height: 1))
        #expect(union.width == 10 && union.minX == 0)
    }
    struct Tracked: View {
        @Bindable var model: Model
        @Binding var mode: MapUserTrackingMode
        var body: some View { Map(coordinateRegion: $model.region, showsUserLocation: true, userTrackingMode: $mode) }
    }
    @Observable final class Mode { var mode = MapUserTrackingMode.follow }
    private func standAtSydney(_ window: Window) async {
        await soon { !window.page.asked("location.watch").isEmpty }
        window.page.tell("location.watch", ["latitude": sydney.latitude, "longitude": sydney.longitude, "accuracy": 5, "altitude": NSNull(), "altitudeAccuracy": NSNull(), "heading": NSNull(), "speed": NSNull(), "time": 0])
        window.frame(80)
    }
    /// Both the app and the user say how the map goes with the user, as often as they like.
    @Test func aFingerTakesAnOlderMapOffTheUserEachTime() async {
        let model = Model(), mode = Mode()
        model.isThere = false
        let window = Window { There(model: model) { Tracked(model: model, mode: Bindable(mode).mode) } }
        window.page.known["location.known"] = { ["state": "granted", "hasHeading": false] as [String: Any] }
        model.isThere = true
        window.frame(3)
        window.ready()
        await standAtSydney(window)
        for _ in 0..<3 {
            #expect(near(window.drawn["latitude"] as! Double, sydney.latitude, 1e-4))
            window.touch(0, [CGPoint(x: 150, y: 350), CGPoint(x: 250, y: 350)])
            window.touch(1, [CGPoint(x: 150, y: 450), CGPoint(x: 250, y: 420)])
            window.touch(1, [CGPoint(x: 150, y: 460), CGPoint(x: 250, y: 430)])
            window.touch(2, [CGPoint(x: 150, y: 460), CGPoint(x: 250, y: 430)])
            window.frame(120)
            #expect(mode.mode == .none && abs((window.drawn["latitude"] as! Double) - sydney.latitude) > 1e-4)
            mode.mode = .follow
            window.frame(5)
        }
    }

    // MARK: What is on it

    @Test func aSubtitleIsShownAsTheAppWants() {
        struct Titled: View {
            @Bindable var model: Model
            let visibility: Visibility?
            private var content: some MapContent {
                Group {
                    Marker(coordinate: berlin) { Text("title"); Text("below") }.tag(1)
                    Annotation(coordinate: MapTestPlaces.all[1].coordinate) { Circle().frame(width: 9, height: 9) } label: { Text("other"); Text("under") }.tag(2)
                }
            }
            var body: some View { Map(selection: $model.selection) { if let visibility { content.annotationSubtitles(visibility) } else { content } } }
        }
        func texts(_ visibility: Visibility?, _ selection: Int?) -> [String] {
            let model = Model()
            model.selection = selection
            let window = Window { Titled(model: model, visibility: visibility) }
            window.ready()
            // Of what a screen reader alone reads, nothing is seen.
            func seen(_ node: RecordingBackend.Node) -> [String] { node.attributes["opacity"] as? Double == 0 ? [] : [node.attributes["value"] as? String].compactMap { $0 } + node.children.flatMap(seen) }
            // A text has shadows, each of which has its letters.
            return Set(seen(window.screen.backend.root!)).filter { ["title", "below", "other", "under"].contains($0) }.sorted()
        }
        #expect(texts(.hidden, nil) == ["other", "title"] && texts(.hidden, 1) == ["other", "title"])
        #expect(texts(.visible, nil) == ["below", "other", "title", "under"])
        for automatic in [nil, Visibility.automatic] {
            #expect(texts(automatic, nil) == ["other", "title"] && texts(automatic, 1) == ["below", "other", "title"] && texts(automatic, 2) == ["other", "title", "under"])
        }
    }
    @Test func aReaderAsksTheFirstMap() {
        struct Two: View {
            let model: Model
            var body: some View {
                MapReader { proxy in
                    let _ = model.proxy = proxy
                    VStack(spacing: 0) {
                        if model.isThere { Map(initialPosition: .region(around(berlin))) }
                        Map(initialPosition: .region(around(sydney)))
                    }
                }
            }
        }
        let model = Model(), window = Window { Two(model: model) }
        window.frame(3)
        #expect(near(model.proxy!.convert(berlin, to: .local), CGPoint(x: 195, y: 175)) && model.proxy!.convert(sydney, to: .local) == nil)
        model.isThere = false
        window.frame(3)
        #expect(near(model.proxy!.convert(sydney, to: .local), CGPoint(x: 195, y: 350)))
        model.isThere = true
        window.frame(3)
        #expect(model.proxy!.convert(berlin, to: .local) != nil)
    }

    // MARK: Without a finger

    private func element(_ window: Window, _ name: String) -> RecordingBackend.Node? { window.screen.all.first { $0.attributes["accessibilityLabel"] as? String == name } }
    @Test func theKeysMoveTheMap() {
        let model = Model(), window = Window { Shown(model: model) }
        window.ready()
        window.screen.session.focus(on: element(window, "地图")!.id)
        func press(_ name: String, _ modifiers: EventModifiers = []) -> Bool {
            defer { window.frame(60) }
            return window.screen.session.key(name, characters: name.count == 1 ? name : "", modifiers: modifiers, phase: .down)
        }
        let latitude = window.drawn["latitude"] as! Double, zoom = window.drawn["zoom"] as! Double
        #expect(press("ArrowUp") && (window.drawn["latitude"] as! Double) > latitude && press("ArrowDown") && near(window.drawn["latitude"] as! Double, latitude, 1e-6))
        #expect(press("ArrowRight") && (window.drawn["longitude"] as! Double) > berlin.longitude && press("ArrowLeft"))
        #expect(press("+") && near(window.drawn["zoom"] as! Double, zoom + 1) && press("-") && near(window.drawn["zoom"] as! Double, zoom))
        #expect(!press("+", .control) && !press("a") && near(window.drawn["zoom"] as! Double, zoom) && model.position.positionedByUser)
        // What the app does not allow is the page's: it scrolls by the arrows.
        let still = Window { Map(initialPosition: .region(around(berlin)), interactionModes: .zoom) }
        still.ready()
        still.screen.session.focus(on: element(still, "地图")!.id)
        #expect(!still.screen.session.key("ArrowUp", characters: "", modifiers: [], phase: .down) && still.screen.session.key("+", characters: "+", modifiers: [], phase: .down))
    }
    @Test func aMarkerIsAButtonForTheKeysToo() {
        let model = Model(), window = Window { Shown(model: model) }
        window.ready()
        let one = element(window, "one")!
        #expect(one.attributes["accessibilityCategory"] as? String == "button")
        // The engine takes a button for one where something listens for touches.
        #expect(one.attributes["onHoverChange"] != nil)
        #expect(window.screen.session.perform(.activate, on: one.id))
        window.frame(3)
        #expect(model.selection == 1)
        // Where nothing can be selected it is told of, and is none.
        let plain = Window { Map { Marker("one", systemImage: "star", coordinate: berlin) } }
        plain.ready()
        #expect(element(plain, "one") != nil && element(plain, "one")!.attributes["accessibilityCategory"] as? String != "button")
    }

    // MARK: MKMapView

    private func shown(_ map: MKMapView) -> Window {
        let window = Window { Hosted(map: map) }
        window.ready()
        return window
    }
    /// Each beginning has an end, whatever the app sets and however often.
    @Test func whatBeginsToChangeEnds() {
        let map = MKMapView(frame: .zero), delegate = Delegate()
        map.delegate = delegate
        map.setRegion(around(berlin), animated: false)
        let window = shown(map), ways: [(String, () -> Void)] = [
            ("region", { map.setRegion(around(berlin), animated: false) }), ("animated", { map.setRegion(around(berlin), animated: true) }), ("camera", { map.camera = map.camera }), ("center", { map.centerCoordinate = map.centerCoordinate }),
            ("rect", { map.visibleMapRect = map.visibleMapRect }), ("nowhere", { map.setRegion(MKCoordinateRegion(MKMapRect.null), animated: false) }), ("tracking", { map.userTrackingMode = .none }), ("bounds", { map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 10) }),
        ]
        #expect(delegate.said == ["will", "did"])
        for (name, set) in ways {
            for _ in 0..<2 {
                delegate.said = []
                set()
                window.frame(60)
                #expect(delegate.said == [] || delegate.said == ["will", "did"], "\(name): \(delegate.said)")
            }
            delegate.said = []
            map.setRegion(around(sydney), animated: false)
            window.frame(5)
            #expect(delegate.said == ["will", "did"], "after \(name): \(delegate.said)")
            map.setRegion(around(berlin), animated: false)
            window.frame(5)
        }
        delegate.said = []
        map.setRegion(around(berlin), animated: false)
        window.frame(5)
        #expect(delegate.said == [])
        // On the way there it has not ended.
        window.screen.clock.isWatched = true
        map.setRegion(around(sydney), animated: true)
        window.frame(10)
        #expect(delegate.said == ["will"])
        window.frame(60)
        #expect(delegate.said == ["will", "did"])
    }
    @Test func pointsAreInTheViewThatIsAskedFor() {
        let map = MKMapView(frame: CGRect(x: 40, y: 100, width: 300, height: 400)), around = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        around.addSubview(map)
        map.setRegion(MapKitCase.region, animated: false)
        struct Held: UIViewRepresentable {
            let view: UIView
            func makeUIView(context: Context) -> UIView { view }
            func updateUIView(_ view: UIView, context: Context) {}
        }
        let window = Window { VStack(spacing: 0) { Color.red.frame(height: 50); Held(view: around) } }
        window.ready()
        let own = CGPoint(x: 150, y: 200), above = CGPoint(x: 190, y: 300), there = CGPoint(x: 190, y: 350)
        for (view, point) in [(map as UIView?, own), (around, above), (nil, there)] {
            #expect(near(map.convert(berlin, toPointTo: view), point) && near(map.convert(point, toCoordinateFrom: view), berlin, 1e-4))
            let rect = map.convert(MapKitCase.region, toRectTo: view)
            #expect(near(CGPoint(x: rect.midX, y: rect.midY), point) && near(map.convert(rect, toRegionFrom: view).center, berlin, 1e-3))
        }
        // As every view converts: also into one that shows another part of itself.
        around.bounds.origin.y = 100
        #expect(near(map.convert(berlin, toPointTo: around), map.convert(map.convert(berlin, toPointTo: map), to: around)))
    }
    @Test func controlsStandOnAMapWhereTheirConstraintsSay() {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 300, height: 400)), button = MKUserTrackingButton(mapView: map)
        button.translatesAutoresizingMaskIntoConstraints = false
        map.addSubview(button)
        NSLayoutConstraint.activate([button.trailingAnchor.constraint(equalTo: map.trailingAnchor, constant: -10), button.bottomAnchor.constraint(equalTo: map.bottomAnchor, constant: -20)])
        map.layoutIfNeeded()
        // It brings its own size.
        #expect(button.frame == CGRect(x: 246, y: 336, width: 44, height: 44))
    }
    enum MapKitCase { static let region = around(berlin) }

    @Test func buildingsStandUpUnlessTheAppSaysOtherwise() {
        let map = MKMapView(frame: .zero)
        #expect(map.showsBuildings)
        let window = shown(map)
        func isHigh() -> Bool? {
            window.frame(2)
            return (window.page.asked("map.dress").last ?? window.page.asked("map.open").last)?.values["hasHighBuildings"] as? Bool
        }
        #expect(isHigh() == true)
        map.showsBuildings = false
        #expect(isHigh() == false)
        map.mapType = .mutedStandard
        #expect(isHigh() == false && !map.showsBuildings)
        map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .realistic)
        #expect(isHigh() == true)
    }
    final class Views: NSObject, MKMapViewDelegate {
        var view: (any MKAnnotation) -> MKAnnotationView? = { _ in nil }
        var asked: [any MKAnnotation] = []
        func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
            asked.append(annotation)
            return view(annotation)
        }
    }
    private static func picture(_ side: Int) -> UIImage { UIImage(cgImage: CGImage(_heldByHost: UInt32(30 + side), width: side, height: side)) }
    /// Where a view stands is reckoned by its size, whenever it has got that.
    @Test func aViewStandsAtItsPlaceWhateverItsSize() {
        let map = MKMapView(frame: .zero), delegate = Views(), view = MKAnnotationView(annotation: nil, reuseIdentifier: nil)
        delegate.view = { _ in view }
        map.delegate = delegate
        map.setRegion(around(berlin), animated: false)
        map.addAnnotation(MKPointAnnotation(coordinate: berlin))
        let window = shown(map)
        func place() -> CGRect? {
            window.frame(3)
            return map.model.laid.values.first
        }
        let middle = CGPoint(x: 195, y: 350)
        for side in [40, 80, 24] {
            view.image = Self.picture(side)
            #expect(place().map { near(CGPoint(x: $0.midX, y: $0.midY), middle) && near(Double($0.width), Double(side)) } == true)
        }
        view.frame.size = CGSize(width: 100, height: 50)
        #expect(place().map { near(CGPoint(x: $0.midX, y: $0.midY), middle) && $0.width == 100 && $0.height == 50 } == true)
        view.bounds.size = CGSize(width: 60, height: 60)
        #expect(place().map { near(CGPoint(x: $0.midX, y: $0.midY), middle) && $0.width == 60 } == true)
        view.isHidden = true
        #expect(place() == nil)
        view.isHidden = false
        #expect(place()?.width == 60)
    }
    @Test func aMarkerIsAView() {
        let map = MKMapView(frame: .zero), one = MKPointAnnotation(coordinate: berlin, title: "one", subtitle: nil)
        map.setRegion(around(berlin), animated: false)
        map.addAnnotation(one)
        let window = shown(map), view = map.view(for: one) as! MKMarkerAnnotationView
        func isThere() -> Bool {
            window.frame(3)
            return window.screen.texts.contains("one") && map.model.laid.count == 1
        }
        #expect(isThere())
        view.isHidden = true
        #expect(!isThere())
        view.isHidden = false
        #expect(isThere())
        view.alpha = 0.25
        window.frame(3)
        #expect(window.screen.all.contains { $0.attributes["opacity"] as? Double == 0.25 })
        // Of a text and a picture, the text is seen.
        (view.glyphImage, view.glyphText) = (Self.picture(20), "3")
        window.frame(3)
        #expect(window.screen.texts.contains("3"))
        view.glyphText = nil
        window.frame(3)
        #expect(!window.screen.texts.contains("3"))
    }
    @Test func eachMapHearsOfAnAnnotation() {
        let one = MKPointAnnotation(coordinate: berlin, title: "one", subtitle: nil), maps = (0..<2).map { _ in MKMapView(frame: .zero) }
        for map in maps {
            map.setRegion(around(berlin), animated: false)
            map.addAnnotation(one)
        }
        let window = Window { VStack(spacing: 0) { Hosted(map: maps[0]); Hosted(map: maps[1]) } }
        window.frame(3)
        func rows() -> [Double] { maps.map { Double($0.model.laid.values.first?.maxY ?? 0) } }
        let before = rows()
        one.coordinate = CLLocationCoordinate2D(latitude: 52.523, longitude: 13.405)
        window.frame(3)
        #expect(zip(before, rows()).allSatisfy { $1 < $0 - 10 } && rows()[0] == rows()[1])
        one.title = "new"
        window.frame(3)
        #expect(window.screen.texts.count { $0 == "new" } >= 2 && !window.screen.texts.contains("one"))
        maps[0].removeAnnotation(one)
        one.coordinate = berlin
        window.frame(3)
        #expect(maps[0].model.laid.isEmpty && near(rows()[1], before[1]))
    }
    @Test func theUserMayHaveAViewOfTheApps() async {
        let map = MKMapView(frame: .zero), delegate = Views(), own = MKAnnotationView(annotation: nil, reuseIdentifier: nil)
        own.image = Self.picture(40)
        delegate.view = { $0 is MKUserLocation ? own : nil }
        map.delegate = delegate
        map.setRegion(around(sydney), animated: false)
        let model = Model()
        model.isThere = false
        let window = Window { There(model: model) { Hosted(map: map) } }
        window.page.known["location.known"] = { ["state": "granted", "hasHeading": false] as [String: Any] }
        model.isThere = true
        window.frame(3)
        window.ready()
        map.showsUserLocation = true
        window.frame(3)
        #expect(!delegate.asked.contains { $0 is MKUserLocation })
        await standAtSydney(window)
        #expect(delegate.asked.count { $0 is MKUserLocation } == 1 && map.view(for: map.userLocation) === own && element(window, "我的位置") == nil)
        #expect(map.model.laid.values.contains { near(CGPoint(x: $0.midX, y: $0.midY), CGPoint(x: 195, y: 350)) && $0.width == 40 })
        map.selectAnnotation(map.userLocation, animated: false)
        #expect(own.isSelected && map.selectedAnnotations.first === map.userLocation)
        // Without one of the app's there is the blue dot.
        delegate.view = { _ in nil }
        map.delegate = delegate
        window.frame(3)
        #expect(map.view(for: map.userLocation) == nil && element(window, "我的位置") != nil)
    }
    @Test func theUserIsVisibleAsFarAsThePlaceIsKnown() {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        for place in [berlin, CLLocationCoordinate2D(latitude: 0, longitude: 179.9999)] {
            map.setRegion(around(place, 1000), animated: false)
            func isVisible(_ meters: Double, _ accuracy: Double) -> Bool {
                var longitude = place.longitude + meters / (111_319.5 * cos(place.latitude * .pi / 180))
                if longitude > 180 { longitude -= 360 }
                map.userLocation.location = CLLocation(coordinate: CLLocationCoordinate2D(latitude: place.latitude, longitude: longitude), altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: -1, timestamp: Date())
                return map.isUserLocationVisible
            }
            #expect(isVisible(0, 5) && isVisible(450, 5) && !isVisible(560, 5) && isVisible(560, 100) && !isVisible(700, 100) && !isVisible(560, -1))
        }
        map.userLocation.location = nil
        #expect(!map.isUserLocationVisible)
    }
}
