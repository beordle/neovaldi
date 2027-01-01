import CoreLocation
import SwiftUI

/// Where the user is, for a map that shows or follows them. It asks nobody for leave: until an app has done that, there is no place.
@MainActor @Observable final class MapUser: NSObject, @preconcurrency CLLocationManagerDelegate {
    private(set) var location: CLLocation?
    private(set) var heading: CLHeading?
    private(set) var status = CLAuthorizationStatus.notDetermined
    @ObservationIgnored private var manager: CLLocationManager?
    @ObservationIgnored private var isWanted = false
    @ObservationIgnored private var wantsHeading = false
    /// Called when the user has decided whether the app may know it.
    @ObservationIgnored var decided: (() -> Void)?
    /// Called with each new place.
    @ObservationIgnored var moved: (() -> Void)?
    var isKnown: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    /// Whether anything of it is to be seen now.
    func want(_ isWanted: Bool, heading wantsHeading: Bool = false) {
        guard isWanted != self.isWanted || wantsHeading != self.wantsHeading else { return }
        (self.isWanted, self.wantsHeading) = (isWanted, wantsHeading)
        follow()
    }
    func ask() {
        manager?.requestWhenInUseAuthorization()
    }
    /// Says what the user has decided already.
    func ready() {
        guard manager == nil else { return }
        let manager = CLLocationManager()
        self.manager = manager
        status = manager.authorizationStatus
        manager.delegate = self
    }
    private func follow() {
        guard isWanted else {
            manager?.stopUpdatingLocation()
            manager?.stopUpdatingHeading()
            manager?.delegate = nil
            manager = nil
            return
        }
        ready()
        guard isKnown else { return }
        manager?.startUpdatingLocation()
        if wantsHeading { manager?.startUpdatingHeading() } else { manager?.stopUpdatingHeading() }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let isDecided = status == .notDetermined && manager.authorizationStatus != .notDetermined
        status = manager.authorizationStatus
        if !isKnown { (location, heading) = (nil, nil) }
        if isWanted { follow() }
        if isDecided { decided?() }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let place = locations.last else { return }
        // The dot goes there rather than jumps, and a camera that follows it with it.
        withAnimation(location == nil ? nil : .linear(duration: 0.5)) { location = place }
        moved?()
    }
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) { withAnimation(.linear(duration: 0.2)) { heading = newHeading } }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
}
