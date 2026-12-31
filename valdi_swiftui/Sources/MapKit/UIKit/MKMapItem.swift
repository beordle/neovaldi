import CoreLocation
import SwiftUI

/// Where something is, in words.
open class MKAddress: NSObject, @unchecked Sendable {
    public let fullAddress: String
    public let shortAddress: String?
    /// Nil for an address that says nothing.
    public init?(fullAddress: String, shortAddress: String?) {
        guard !fullAddress.isEmpty else { return nil }
        (self.fullAddress, self.shortAddress) = (fullAddress, shortAddress)
    }
    open override func isEqual(_ object: Any?) -> Bool { (object as? MKAddress).map { $0.fullAddress == fullAddress && $0.shortAddress == shortAddress } ?? false }
    open override var hash: Int { fullAddress.hashValue }
}

/// A place that an app has made. No one is asked what is there: a map without a search knows of a place what the app says.
open class MKPlacemark: NSObject, MKAnnotation, @unchecked Sendable {
    public let coordinate: CLLocationCoordinate2D
    public init(coordinate: CLLocationCoordinate2D) { self.coordinate = coordinate }
    open var location: CLLocation? { CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude) }
    open var countryCode: String? { nil }
}

/// Something on the map that has a name.
open class MKMapItem: NSObject, @unchecked Sendable {
    public let location: CLLocation
    public let address: MKAddress?
    open var name: String?
    open var phoneNumber: String?
    open var url: URL?
    open var timeZone: TimeZone?
    open var pointOfInterestCategory: MKPointOfInterestCategory?
    public init(location: CLLocation, address: MKAddress?) { (self.location, self.address) = (location, address) }
    @available(*, deprecated) public init(placemark: MKPlacemark) {
        (location, address) = (CLLocation(latitude: placemark.coordinate.latitude, longitude: placemark.coordinate.longitude), nil)
    }
    @available(*, deprecated) open var placemark: MKPlacemark { MKPlacemark(coordinate: location.coordinate) }
    open var isCurrentLocation: Bool { false }

    /// Opens the place in Apple's maps, which have an address on the web that everybody can go to. False where nothing opens it.
    @MainActor @discardableResult open func openInMaps(launchOptions: [String: Any]? = nil) -> Bool { Self.openMaps(with: [self], launchOptions: launchOptions) }
    /// The web address takes one place, and of the options the kind of transport.
    @MainActor @discardableResult open class func openMaps(with mapItems: [MKMapItem], launchOptions: [String: Any]? = nil) -> Bool {
        guard let item = mapItems.last, var address = URLComponents(string: "https://maps.apple.com/") else { return false }
        let place = "\(item.location.coordinate.latitude),\(item.location.coordinate.longitude)"
        if let way = launchOptions?[MKLaunchOptionsDirectionsModeKey] as? String {
            address.path = "/directions"
            address.queryItems = [URLQueryItem(name: "destination", value: place)]
            if mapItems.count > 1 { address.queryItems!.append(URLQueryItem(name: "source", value: "\(mapItems[0].location.coordinate.latitude),\(mapItems[0].location.coordinate.longitude)")) }
            let modes = [MKLaunchOptionsDirectionsModeDriving: "driving", MKLaunchOptionsDirectionsModeWalking: "walking", MKLaunchOptionsDirectionsModeTransit: "transit"]
            if let mode = modes[way] { address.queryItems!.append(URLQueryItem(name: "mode", value: mode)) }
        } else {
            address.path = "/place"
            address.queryItems = [URLQueryItem(name: "coordinate", value: place)] + (item.name.map { [URLQueryItem(name: "name", value: $0)] } ?? [])
        }
        guard let url = address.url, UIApplication.shared.canOpenURL(url) else { return false }
        UIApplication.shared.open(url)
        return true
    }
}
public let MKLaunchOptionsDirectionsModeKey = "MKLaunchOptionsDirectionsMode"
public let MKLaunchOptionsDirectionsModeDefault = "MKLaunchOptionsDirectionsModeDefault"
public let MKLaunchOptionsDirectionsModeDriving = "MKLaunchOptionsDirectionsModeDriving"
public let MKLaunchOptionsDirectionsModeWalking = "MKLaunchOptionsDirectionsModeWalking"
public let MKLaunchOptionsDirectionsModeTransit = "MKLaunchOptionsDirectionsModeTransit"
