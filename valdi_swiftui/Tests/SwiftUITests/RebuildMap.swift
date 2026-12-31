import CoreLocation
import MapKit
import SwiftUI

extension RebuildTests {
    /// A map whose content, look, size and camera change.
    struct Mapped: View {
        let model: Model
        private func place(_ row: Model.Row) -> CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: 50 + row.level, longitude: 10 + Double(row.id)) }
        private var position: MapCameraPosition {
            model.look == 0 ? .automatic : .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: 50, longitude: 10 + Double(model.choice)), distance: 1e6, heading: model.isWide ? 20 : 0, pitch: model.isLarge ? 40 : 0))
        }
        var body: some View {
            Map(position: .constant(position), interactionModes: model.isPlain ? .pan : .all) {
                ForEach(model.rows) { row in
                    if row.isOn { Marker(row.name, systemImage: "star", coordinate: place(row)).tint(model.isWide ? .blue : .red) } else {
                        Annotation(row.name, coordinate: place(row), anchor: .bottom) { Text(verbatim: "at \(row.id)") }.annotationTitles(model.isOpen ? .hidden : .automatic)
                    }
                }
                Marker(coordinate: CLLocationCoordinate2D(latitude: 51, longitude: 11)) { Text(verbatim: "place"); Text(verbatim: "below \(model.choice)") }.annotationSubtitles(model.isLarge ? .visible : .automatic)
                if model.isWide { MapPolyline(coordinates: model.rows.map(place)).stroke(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom), lineWidth: 1 + model.spacing) }
            }
            .mapStyle(.standard(emphasis: model.isOpen ? .muted : .automatic)).mapControls { if model.isLarge { MapCompass(); MapPitchToggle() }; MapScaleView() }
            .mapControlVisibility(model.hidesBar ? .hidden : .visible)
            .frame(height: model.isOpen ? 200 : 150)
        }
    }
}
