import CoreLocation
import SwiftUI

/// A kind of place. What map data does not tell apart is on no map as its own kind.
public struct MKPointOfInterestCategory: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    private static let prefix = "MKPOICategory"
    init(_ name: String) { rawValue = Self.prefix + name }
    /// As the page calls it.
    var name: String { rawValue.hasPrefix(Self.prefix) ? String(rawValue.dropFirst(Self.prefix.count)) : rawValue }

    public static let museum = Self("Museum"), musicVenue = Self("MusicVenue"), theater = Self("Theater"), library = Self("Library")
    public static let planetarium = Self("Planetarium"), school = Self("School"), university = Self("University"), movieTheater = Self("MovieTheater")
    public static let nightlife = Self("Nightlife"), fireStation = Self("FireStation"), hospital = Self("Hospital"), pharmacy = Self("Pharmacy")
    public static let police = Self("Police"), castle = Self("Castle"), fortress = Self("Fortress"), landmark = Self("Landmark")
    public static let nationalMonument = Self("NationalMonument"), bakery = Self("Bakery"), brewery = Self("Brewery"), cafe = Self("Cafe")
    public static let distillery = Self("Distillery"), foodMarket = Self("FoodMarket"), restaurant = Self("Restaurant"), winery = Self("Winery")
    public static let animalService = Self("AnimalService"), atm = Self("ATM"), automotiveRepair = Self("AutomotiveRepair"), bank = Self("Bank")
    public static let beauty = Self("Beauty"), evCharger = Self("EVCharger"), fitnessCenter = Self("FitnessCenter"), laundry = Self("Laundry")
    public static let mailbox = Self("Mailbox"), postOffice = Self("PostOffice"), restroom = Self("Restroom"), spa = Self("Spa"), store = Self("Store")
    public static let amusementPark = Self("AmusementPark"), aquarium = Self("Aquarium"), beach = Self("Beach"), campground = Self("Campground")
    public static let fairground = Self("Fairground"), marina = Self("Marina"), nationalPark = Self("NationalPark"), park = Self("Park"), rvPark = Self("RVPark")
    public static let zoo = Self("Zoo"), baseball = Self("Baseball"), basketball = Self("Basketball"), bowling = Self("Bowling"), goKart = Self("GoKart")
    public static let golf = Self("Golf"), hiking = Self("Hiking"), miniGolf = Self("MiniGolf"), rockClimbing = Self("RockClimbing"), skatePark = Self("SkatePark")
    public static let skating = Self("Skating"), skiing = Self("Skiing"), soccer = Self("Soccer"), stadium = Self("Stadium"), tennis = Self("Tennis")
    public static let volleyball = Self("Volleyball"), airport = Self("Airport"), carRental = Self("CarRental"), conventionCenter = Self("ConventionCenter")
    public static let gasStation = Self("GasStation"), hotel = Self("Hotel"), parking = Self("Parking"), publicTransport = Self("PublicTransport")
    public static let fishing = Self("Fishing"), kayaking = Self("Kayaking"), surfing = Self("Surfing"), swimming = Self("Swimming")
    public static let airportTerminal = Self("AirportTerminal"), automotiveDealership = Self("AutomotiveDealership")
    public static let commercialVehicleDealership = Self("CommercialVehicleDealership"), informationBooth = Self("InformationBooth")
    public static let motorbikeDealership = Self("MotorbikeDealership"), picnicArea = Self("PicnicArea"), rangerStation = Self("RangerStation")
    public static let restArea = Self("RestArea"), scenicView = Self("ScenicView"), ticketOffice = Self("TicketOffice"), visitorCenter = Self("VisitorCenter")
}

/// Which kinds of places a map shows.
public struct PointOfInterestCategories: ExpressibleByArrayLiteral, Equatable, Sendable {
    /// Nothing else than these, or everything but these.
    var only: Set<MKPointOfInterestCategory>?
    var without: Set<MKPointOfInterestCategory> = []
    public static var all: PointOfInterestCategories { PointOfInterestCategories(only: nil) }
    public static var excludingAll: PointOfInterestCategories { PointOfInterestCategories(only: []) }
    public static func including(_ categories: [MKPointOfInterestCategory]) -> PointOfInterestCategories { PointOfInterestCategories(only: Set(categories)) }
    public static func including(_ categories: MKPointOfInterestCategory...) -> PointOfInterestCategories { including(categories) }
    public static func excluding(_ categories: [MKPointOfInterestCategory]) -> PointOfInterestCategories { PointOfInterestCategories(without: Set(categories)) }
    public static func excluding(_ categories: MKPointOfInterestCategory...) -> PointOfInterestCategories { excluding(categories) }
    init(only: Set<MKPointOfInterestCategory>? = nil, without: Set<MKPointOfInterestCategory> = []) { (self.only, self.without) = (only, without) }
    public init(arrayLiteral elements: MKPointOfInterestCategory...) { self.init(only: Set(elements)) }
    var described: [String: Any] { only.map { ["only": $0.map(\.name).sorted()] } ?? ["without": without.map(\.name).sorted()] }
}
open class MKPointOfInterestFilter: NSObject, @unchecked Sendable {
    let categories: PointOfInterestCategories
    private init(_ categories: PointOfInterestCategories) { self.categories = categories }
    public convenience init(including categories: [MKPointOfInterestCategory]) { self.init(PointOfInterestCategories(only: Set(categories))) }
    public convenience init(excluding categories: [MKPointOfInterestCategory]) { self.init(PointOfInterestCategories(without: Set(categories))) }
    open class var includingAll: MKPointOfInterestFilter { MKPointOfInterestFilter(.all) }
    open class var excludingAll: MKPointOfInterestFilter { MKPointOfInterestFilter(.excludingAll) }
    open func includes(_ category: MKPointOfInterestCategory) -> Bool { categories.only?.contains(category) ?? !categories.without.contains(category) }
    open func excludes(_ category: MKPointOfInterestCategory) -> Bool { !includes(category) }
    open override func isEqual(_ object: Any?) -> Bool { (object as? MKPointOfInterestFilter)?.categories == categories }
    open override var hash: Int { categories.without.hashValue ^ categories.only.hashValue }
}

/// How a map looks. There is the one that is drawn from map data; pictures from above and the traffic nobody gives away.
public struct MapStyle: Equatable, Sendable {
    public struct Elevation: Equatable, Sendable {
        let isRealistic: Bool
        public static var automatic: Elevation { flat }
        public static var flat: Elevation { Elevation(isRealistic: false) }
        /// Buildings stand up once the map is seen from the side. The ground stays flat.
        public static var realistic: Elevation { Elevation(isRealistic: true) }
    }
    public struct StandardEmphasis: Equatable, Sendable {
        let isMuted: Bool
        public static var automatic: StandardEmphasis { StandardEmphasis(isMuted: false) }
        /// Paler, for what the app shows on it.
        public static var muted: StandardEmphasis { StandardEmphasis(isMuted: true) }
    }
    var elevation = Elevation.automatic, emphasis = StandardEmphasis.automatic, places = PointOfInterestCategories.all
    public static var standard: MapStyle { MapStyle() }
    public static func standard(elevation: Elevation = .automatic, emphasis: StandardEmphasis = .automatic, pointsOfInterest: PointOfInterestCategories = .all) -> MapStyle {
        MapStyle(elevation: elevation, emphasis: emphasis, places: pointsOfInterest)
    }
}
