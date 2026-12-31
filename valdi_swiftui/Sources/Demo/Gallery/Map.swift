import CoreLocation
import MapKit
import SwiftUI

/// Maps: what an app puts on one, how it moves its camera and what the user chooses.
struct MapGallery: View {
    enum Kind: String, CaseIterable, Identifiable {
        case places = "Places", spots = "Spots", older = "Older", view = "View"
        var id: Self { self }
    }
    @State private var kind = Kind.places

    var body: some View {
        ZStack {
            switch kind {
            case .places: PlacesOnAMap()
            case .spots: SpotsOnAMap()
            case .older: AnOlderMap()
            case .view: AMapView().ignoresSafeArea()
            }
        }
        .safeAreaInset(edge: .top) {
            Picker("Kind", selection: $kind) { ForEach(Kind.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).padding(.horizontal).padding(.bottom, 8)
        }
    }
}

private struct Sight: Identifiable, Hashable {
    let id: String, picture: String, latitude: Double, longitude: Double
    var place: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    static let all = [Sight(id: "Museum", picture: "building.columns.fill", latitude: 52.517, longitude: 13.399), square, Sight(id: "Harbor", picture: "ferry.fill", latitude: 52.524, longitude: 13.412)]
    static let square = Sight(id: "Square", picture: "star.fill", latitude: 52.52, longitude: 13.405)
    static let harbor = CLLocationCoordinate2D(latitude: 52.524, longitude: 13.412)
}

private struct PlacesOnAMap: View {
    @State private var position = MapCameraPosition.automatic
    @State private var selection: MapSelection<String>?
    @State private var camera: MapCamera?
    @State private var isMuted = false
    @State private var rests = 0
    @Namespace private var scope

    var body: some View {
        Map(position: $position, selection: $selection, scope: scope) {
            ForEach(Sight.all) { Marker($0.id, systemImage: $0.picture, coordinate: $0.place).tint($0.id == "Harbor" ? .blue : .red).tag(MapSelection($0.id)) }
            Annotation("Café", coordinate: CLLocationCoordinate2D(latitude: 52.5185, longitude: 13.409)) {
                Image(systemName: "cup.and.saucer.fill").font(.footnote).padding(8).glassEffect(.regular.interactive(), in: .circle)
            }
            .tag(MapSelection("Café"))
            MapPolyline(coordinates: Sight.all.map(\.place)).stroke(.blue, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            MapCircle(center: Sight.harbor, radius: 180).foregroundStyle(.green.opacity(0.25)).stroke(.green, lineWidth: 2)
            UserAnnotation()
        }
        .mapStyle(.standard(emphasis: isMuted ? .muted : .automatic))
        .mapControls { MapCompass(); MapScaleView(); MapPitchToggle(); MapUserLocationButton() }
        .onMapCameraChange { change in (camera, rests) = (change.camera, rests + 1) }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Text("Chosen: \(selection?.value ?? selection?.feature?.title ?? "none")")
                if let camera { Text("\(camera.centerCoordinate.latitude, specifier: "%.4f") \(camera.centerCoordinate.longitude, specifier: "%.4f"), \(camera.distance, specifier: "%.0f") m, \(camera.heading, specifier: "%.0f")°, \(camera.pitch, specifier: "%.0f")°, rested \(rests)") }
                HStack {
                    Button("Fly") { withAnimation(.easeInOut(duration: 1)) { position = .camera(MapCamera(centerCoordinate: Sight.harbor, distance: 900, heading: 30, pitch: 55)) } }
                    Button("All") { withAnimation { position = .automatic } }
                    Button("Mute") { isMuted.toggle() }
                }
                .buttonStyle(.bordered)
            }
            .font(.footnote).padding(12).frame(maxWidth: .infinity).glassEffect(in: .rect(cornerRadius: 24)).padding(.horizontal)
        }
    }
}

/// Marks exactly where they belong: a map that has its own marks at the same places shows how well the two agree.
private struct SpotsOnAMap: View {
    @State private var position = MapCameraPosition.camera(MapCamera(centerCoordinate: Sight.square.place, distance: 6000))
    @State private var touched = "nowhere"
    var body: some View {
        MapReader { map in
            Map(position: $position) {
                ForEach(Sight.all) { sight in Annotation(sight.id, coordinate: sight.place) { Rectangle().fill(Color(red: 0, green: 1, blue: 1)).frame(width: 5, height: 5) }.annotationTitles(.hidden) }
            }
            .onTapGesture { point in
                if let place = map.convert(point, from: .local) { touched = String(format: "%.4f %.4f", place.latitude, place.longitude) }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text("Touched \(touched)")
                Button("Tilt") { position = .camera(MapCamera(centerCoordinate: Sight.square.place, distance: 6000, heading: 40, pitch: 50)) }
            }
            .padding(12).background(.background)
        }
    }
}

private struct AnOlderMap: View {
    @State private var region = MKCoordinateRegion(center: Sight.square.place, latitudinalMeters: 1600, longitudinalMeters: 1600)
    var body: some View {
        VStack {
            Map(coordinateRegion: $region, annotationItems: Sight.all) { MapMarker(coordinate: $0.place, tint: .purple) }
                .clipShape(.rect(cornerRadius: 30)).padding()
            Text("Spans \(region.span.longitudeDelta, specifier: "%.4f")°")
        }
    }
}

private struct AMapView: UIViewRepresentable {
    final class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
            guard annotation is MKPointAnnotation else { return nil }
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: "sight") as? MKMarkerAnnotationView ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: "sight")
            view.annotation = annotation
            (view.markerTintColor, view.canShowCallout) = (.systemIndigo, true)
            return view
        }
        func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
            let renderer = MKPolylineRenderer(overlay: overlay)
            (renderer.strokeColor, renderer.lineWidth) = (.systemOrange, 4)
            return renderer
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.region = MKCoordinateRegion(center: Sight.square.place, latitudinalMeters: 1600, longitudinalMeters: 1600)
        for sight in Sight.all {
            let mark = MKPointAnnotation()
            (mark.coordinate, mark.title, mark.subtitle) = (sight.place, sight.id, "A sight")
            map.addAnnotation(mark)
        }
        map.addOverlay(MKPolyline(coordinates: Sight.all.map(\.place), count: Sight.all.count))
        return map
    }
    func updateUIView(_ map: MKMapView, context: Context) {}
}
