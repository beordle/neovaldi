import CoreLocation
import SwiftUI

/// Something of the map itself that the user can touch, such as a museum, a town or a mountain.
public struct MapFeature: Hashable {
    public struct FeatureKind: Hashable, Sendable {
        let name: String
        public static var pointOfInterest: FeatureKind { FeatureKind(name: "poi") }
        public static var territory: FeatureKind { FeatureKind(name: "territory") }
        public static var physicalFeature: FeatureKind { FeatureKind(name: "physical") }
    }
    public let kind: FeatureKind
    public let coordinate: CLLocationCoordinate2D
    public let title: String?
    public let pointOfInterestCategory: MKPointOfInterestCategory?
    private let color: String?
    public var backgroundColor: Color? { color.map { Color(hex: $0) } }
    /// Only what is a place has one.
    public var image: Image? { kind == .pointOfInterest ? Image(systemName: pointOfInterestCategory.flatMap { Self.symbols[$0] } ?? "mappin") : nil }

    /// As the page tells of it.
    struct Told: Decodable { let kind, name: String, longitude, latitude: Double, category, color: String? }
    init(_ told: Told) {
        (kind, title, color) = (FeatureKind(name: told.kind), told.name, told.color)
        coordinate = CLLocationCoordinate2D(latitude: told.latitude, longitude: told.longitude)
        pointOfInterestCategory = told.category.map { MKPointOfInterestCategory($0) }
    }
    public static func == (a: Self, b: Self) -> Bool {
        a.kind == b.kind && a.title == b.title && a.pointOfInterestCategory == b.pointOfInterestCategory && a.coordinate.isSame(as: b.coordinate)
    }
    public func hash(into hasher: inout Hasher) {
        hasher.combine(title)
        hasher.combine(coordinate.latitude)
        hasher.combine(coordinate.longitude)
    }

    private static let symbols: [MKPointOfInterestCategory: String] = [
        .restaurant: "fork.knife", .cafe: "cup.and.saucer.fill", .bakery: "birthday.cake.fill", .nightlife: "wineglass.fill", .winery: "wineglass.fill", .brewery: "mug.fill", .foodMarket: "cart.fill",
        .store: "bag.fill", .museum: "building.columns.fill", .theater: "theatermasks.fill", .movieTheater: "film.fill", .musicVenue: "music.note", .library: "books.vertical.fill", .school: "graduationcap.fill",
        .university: "graduationcap.fill", .hospital: "cross.fill", .pharmacy: "pills.fill", .police: "shield.fill", .fireStation: "flame.fill", .hotel: "bed.double.fill", .park: "tree.fill", .nationalPark: "tree.fill",
        .campground: "tent.fill", .beach: "umbrella.fill", .zoo: "pawprint.fill", .aquarium: "fish.fill", .animalService: "pawprint.fill", .marina: "ferry.fill", .airport: "airplane", .publicTransport: "tram.fill",
        .parking: "parkingsign", .gasStation: "fuelpump.fill", .evCharger: "bolt.fill", .carRental: "car.fill", .automotiveRepair: "wrench.fill", .postOffice: "envelope.fill", .mailbox: "envelope.fill",
        .bank: "banknote.fill", .atm: "banknote.fill", .stadium: "sportscourt.fill", .fitnessCenter: "dumbbell.fill", .soccer: "soccerball", .tennis: "tennis.racket", .hiking: "figure.hiking",
        .landmark: "star.fill", .castle: "building.columns.fill", .nationalMonument: "building.columns.fill",
    ]
}
private extension Color {
    init(hex: String) {
        let value = Int64(hex.dropFirst(), radix: 16) ?? 0
        self.init(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}

/// What can stand for a feature of the map in an app's selection.
public protocol MapSelectable: Hashable {
    init(_ feature: MapFeature?)
    var feature: MapFeature? { get }
}
/// Either something of the app's, by its tag, or a feature of the map.
public struct MapSelection<SelectionValue: Hashable>: MapSelectable {
    public let value: SelectionValue?
    public let feature: MapFeature?
    public init(_ value: SelectionValue) { (self.value, feature) = (value, nil) }
    public init(_ feature: MapFeature?) { (value, self.feature) = (nil, feature) }
}
