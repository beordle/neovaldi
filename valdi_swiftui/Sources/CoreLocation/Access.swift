import Foundation
import HostServices

public enum CLAuthorizationStatus: Int32, Sendable {
    case notDetermined = 0, restricted, denied, authorizedAlways, authorizedWhenInUse
    @available(*, deprecated, renamed: "authorizedAlways") public static var authorized: Self { .authorizedAlways }
}
public enum CLAccuracyAuthorization: Int, Sendable { case fullAccuracy = 0, reducedAccuracy }
public enum CLActivityType: Int, Sendable { case other = 1, automotiveNavigation, fitness, otherNavigation, airborne }
public enum CLDeviceOrientation: Int32, Sendable { case unknown = 0, portrait, portraitUpsideDown, landscapeLeft, landscapeRight, faceUp, faceDown }

public let kCLErrorDomain = "kCLErrorDomain"
public struct CLError: Error, Hashable, Sendable, LocalizedError, CustomNSError {
    public enum Code: Int, Sendable {
        case locationUnknown = 0, denied, network, headingFailure
        /// For `catch CLError.denied`.
        public static func ~= (code: Self, error: any Error) -> Bool { (error as? CLError)?.code == code }
    }
    public let code: Code
    private let reason: String
    public init(_ code: Code) { self.init(code, "The operation couldn’t be completed.") }
    init(_ code: Code, _ reason: String) { (self.code, self.reason) = (code, reason) }
    init(_ failure: HostFailure) { self.init(failure.name == "NotAllowedError" ? .denied : .locationUnknown, failure.message) }
    public static var locationUnknown: Code { .locationUnknown }
    public static var denied: Code { .denied }
    public static var network: Code { .network }
    public static var headingFailure: Code { .headingFailure }
    public static var errorDomain: String { kCLErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: reason] }
    public var errorDescription: String? { reason }
}

/// What the browser says of whether the page may know where it is, and what it says of that.
@MainActor enum PageLocation {
    private struct Known: Decodable { let state: String, hasHeading: Bool }
    private static var known: Known? { try? HostServices.now("location.known")?.read() }
    /// A page knows where it is only while it is in use. One that can never know, such as one that is not safe, is restricted.
    static var status: CLAuthorizationStatus {
        switch known?.state { case "prompt": .notDetermined; case "granted": .authorizedWhenInUse; case "denied": .denied; default: .restricted }
    }
    static var hasHeading: Bool { known?.hasHeading ?? false }

    static private(set) var isAsking = false
    /// The browser asks the user, once at a time and only if they did not say yet.
    static func ask() {
        guard !isAsking, status == .notDetermined else { return }
        isAsking = true
        HostServices.call("location.ask", answered: { _ in
            isAsking = false
            tell()
        })
    }

    /// Those who are told when it is another, for as long as they are there.
    private static var listeners: [ObjectIdentifier: () -> Void] = [:], changes: HostCall?
    static func listen(_ listener: AnyObject, _ changed: @escaping () -> Void) {
        listeners[ObjectIdentifier(listener)] = changed
        if changes == nil { changes = HostServices.call("location.changes") { _ in tell() } }
    }
    static func forget(_ listener: ObjectIdentifier) {
        listeners[listener] = nil
        if listeners.isEmpty { changes = nil }
    }
    private static func tell() { for (key, changed) in listeners where listeners[key] != nil { changed() } }

    private struct Fix: Decodable {
        let latitude, longitude, accuracy, time: Double
        let altitude, altitudeAccuracy, heading, speed: Double?
        var location: CLLocation {
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), altitude: altitude ?? 0, horizontalAccuracy: accuracy,
                       verticalAccuracy: altitude == nil ? -1 : altitudeAccuracy ?? -1, course: heading ?? -1, speed: speed ?? -1, timestamp: Date(timeIntervalSince1970: time / 1000))
        }
    }
    /// Where the device is from now on, or just once.
    static func watch(once: Bool, accuracy: CLLocationAccuracy, _ heard: @escaping (Result<CLLocation, CLError>) -> Void) -> HostCall {
        // A browser knows two kinds: what the networks around say, and what costs power.
        HostServices.call("location.watch", ["once": once, "isPrecise": accuracy < kCLLocationAccuracyHundredMeters]) { event in
            switch event {
            case .came(let answer):
                // A failure that may pass comes among the others.
                if let fix = try? answer.read(Fix.self) { heard(.success(fix.location)) } else { heard(.failure(CLError(.locationUnknown, "The browser does not know where the device is"))) }
            case .ended: break
            case .failed(let failure): heard(.failure(CLError(failure)))
            }
        }
    }
    private struct Turn: Decodable { let degrees: Double, accuracy: Double? }
    static func headings(_ heard: @escaping (Result<(degrees: Double, accuracy: Double), CLError>) -> Void) -> HostCall {
        HostServices.call("location.headings") { event in
            switch event {
            case .came(let answer): if let turn = try? answer.read(Turn.self) { heard(.success((turn.degrees, turn.accuracy ?? 180))) }
            case .ended: break
            case .failed(let failure): heard(.failure(CLError(failure.name == "NotAllowedError" ? .denied : .headingFailure, failure.message)))
            }
        }
    }
}
