import Foundation
import HostServices

/// Tells an app where the device is, as the browser knows it, while the page is in use and the user allows it. The browser asks them when the app does.
open class CLLocationManager: NSObject, @unchecked Sendable {
    private let core: Core
    public override init() {
        core = onMainNow { Core() }
        super.init()
        onMainNow { core.start(for: self) }
    }
    deinit { onMain { [core] in core.end() } }

    open weak var delegate: (any CLLocationManagerDelegate)? {
        get { onMainNow { core.delegate } }
        set { onMainNow { core.delegate = newValue } }
    }
    open var authorizationStatus: CLAuthorizationStatus { onMainNow { PageLocation.status } }
    @available(*, deprecated) open class func authorizationStatus() -> CLAuthorizationStatus { onMainNow { PageLocation.status } }
    /// A browser does not say when the user gives it only the neighborhood: the accuracy of what comes does.
    open var accuracyAuthorization: CLAccuracyAuthorization { .fullAccuracy }
    /// Whether a page can know where it is at all.
    open class func locationServicesEnabled() -> Bool { onMainNow { PageLocation.status != .restricted } }
    open class func headingAvailable() -> Bool { onMainNow { PageLocation.hasHeading } }
    open func requestWhenInUseAuthorization() { onMain { PageLocation.ask() } }
    /// The user can allow a page no more than while it is in use, and that is what the status then says.
    open func requestAlwaysAuthorization() { onMain { PageLocation.ask() } }

    /// The browser is asked for its most accurate way for less than a hundred meters, else for the one that costs less.
    open var desiredAccuracy: CLLocationAccuracy {
        get { onMainNow { core.accuracy } }
        set { onMainNow { core.accuracy = newValue } }
    }
    open var distanceFilter: CLLocationDistance {
        get { onMainNow { core.distanceFilter } }
        set { onMainNow { core.distanceFilter = newValue } }
    }
    /// A hint for a system that saves power. A browser takes none.
    open var activityType: CLActivityType {
        get { onMainNow { core.activity } }
        set { onMainNow { core.activity = newValue } }
    }
    /// The system may, but a browser does not.
    open var pausesLocationUpdatesAutomatically: Bool {
        get { onMainNow { core.mayPause } }
        set { onMainNow { core.mayPause = newValue } }
    }
    open var location: CLLocation? { onMainNow { core.location } }
    open func startUpdatingLocation() { onMainNow { core.want(.many) } }
    open func stopUpdatingLocation() { onMainNow { core.want(nil) } }
    open func requestLocation() { onMainNow { core.request() } }

    open var headingFilter: CLLocationDegrees {
        get { onMainNow { core.headingFilter } }
        set { onMainNow { core.headingFilter = newValue } }
    }
    open var headingOrientation: CLDeviceOrientation {
        get { onMainNow { core.headingOrientation } }
        set { onMainNow { core.headingOrientation = newValue } }
    }
    open var heading: CLHeading? { onMainNow { core.heading } }
    /// Needs no permission for the location. Where the browser has one for the sensors, it asks when the user next touches the page.
    open func startUpdatingHeading() { onMainNow { core.startHeading() } }
    open func stopUpdatingHeading() { onMainNow { core.stopHeading() } }
}

@MainActor private final class Core {
    enum Wish { case one, many }
    private weak var manager: CLLocationManager?
    weak var delegate: (any CLLocationManagerDelegate)? { didSet { if delegate != nil { introduce() } } }
    private var told: CLAuthorizationStatus?
    private var wish: Wish?, updates: HostCall?
    /// The delegate knows already that what it wants is not to be had.
    private var isRefused = false
    /// The last place that the delegate was told.
    private var last: CLLocation?
    private(set) var location: CLLocation?
    var accuracy = kCLLocationAccuracyBest { didSet { if accuracy != oldValue, updates != nil { open() } } }
    var distanceFilter = kCLDistanceFilterNone
    var activity = CLActivityType.other, mayPause = true
    private var headings: HostCall?
    private(set) var heading: CLHeading?
    private var lastHeading: Double?
    var headingFilter = 1.0, headingOrientation = CLDeviceOrientation.portrait
    nonisolated init() {}

    func start(for manager: CLLocationManager) {
        self.manager = manager
        PageLocation.listen(self) { [weak self] in self?.statusMayHaveChanged() }
    }
    func end() {
        (wish, updates, headings) = (nil, nil, nil)
        PageLocation.forget(ObjectIdentifier(self))
    }
    /// The delegate is told how things are once it is there, after what the app is doing now.
    private func introduce() {
        guard told == nil else { return }
        Task { [weak self] in self?.statusMayHaveChanged() }
    }
    private func statusMayHaveChanged() {
        let status = PageLocation.status
        guard let manager, let delegate, status != told else { return follow() }
        told = status
        delegate.locationManagerDidChangeAuthorization(manager)
        follow()
    }

    func want(_ wish: Wish?) {
        // What goes on already does so.
        if wish == .many, self.wish == .many { return }
        (self.wish, updates, last, isRefused) = (wish, nil, nil, false)
        follow()
    }
    func request() { if wish == nil { want(.one) } }
    /// Opens what is wanted once the user has allowed it: opening it would ask them, which only the app may.
    private func follow() {
        guard wish != nil else { return }
        switch PageLocation.status {
        case .authorizedAlways, .authorizedWhenInUse:
            isRefused = false
            if updates == nil { open() }
        case .denied, .restricted:
            updates = nil
            guard !isRefused else { return }
            isRefused = true
            let isOver = wish == .one
            if isOver { wish = nil }
            // Not before the app has done what it is at.
            Task { [weak self] in
                guard let self, isOver || wish != nil, let manager else { return }
                delegate?.locationManager(manager, didFailWithError: CLError(.denied, "The user does not let this page know where it is"))
            }
        case .notDetermined: break
        }
    }
    private func open() {
        updates = PageLocation.watch(once: wish == .one, accuracy: accuracy) { [weak self] result in
            guard let self, let manager else { return }
            if wish == .one { (wish, updates) = (nil, nil) }
            switch result {
            case .success(let new):
                location = new
                if let last, distanceFilter > 0, new.distance(from: last) < distanceFilter { return }
                last = new
                delegate?.locationManager(manager, didUpdateLocations: [new])
            case .failure(let error):
                if error.code == .denied { (updates, isRefused) = (nil, true) }
                delegate?.locationManager(manager, didFailWithError: error)
            }
        }
    }

    func startHeading() {
        guard headings == nil else { return }
        lastHeading = nil
        headings = PageLocation.headings { [weak self] result in
            guard let self, let manager else { return }
            switch result {
            case .success(let new):
                // What of the device is taken for its top.
                let turn: Double = switch headingOrientation { case .landscapeLeft: 90; case .landscapeRight: -90; case .portraitUpsideDown: 180; default: 0 }
                let degrees = (new.degrees + turn + 360).truncatingRemainder(dividingBy: 360)
                if let lastHeading, headingFilter > 0, abs(remainder(degrees - lastHeading, 360)) < headingFilter { return }
                lastHeading = degrees
                let heading = CLHeading(degrees, accuracy: new.accuracy)
                self.heading = heading
                delegate?.locationManager(manager, didUpdateHeading: heading)
            case .failure(let error):
                headings = nil
                delegate?.locationManager(manager, didFailWithError: error)
            }
        }
    }
    func stopHeading() { headings = nil }
}

/// What a manager says, all on the main thread. What a page never has to say (regions, visits, beacons, pauses) is not here.
public protocol CLLocationManagerDelegate: NSObjectProtocol {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager)
    /// Told to those who do not have the one above.
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus)
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation])
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error)
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading)
}
extension CLLocationManagerDelegate {
    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { locationManager(manager, didChangeAuthorization: manager.authorizationStatus) }
    public func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {}
    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    public func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
    public func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {}
}
