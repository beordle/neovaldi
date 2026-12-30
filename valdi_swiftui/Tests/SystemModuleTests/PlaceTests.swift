import CoreLocation
import CoreMotion
import Foundation
import Network
import Testing
@testable import UIKit

private let known: (String) -> [String: Any] = { ["state": $0, "hasHeading": true] }
private let berlin: [String: Any] = ["latitude": 52.52, "longitude": 13.405, "accuracy": 20, "altitude": 34, "altitudeAccuracy": 5, "heading": NSNull(), "speed": NSNull(), "time": 1_700_000_000_000]

extension SystemModules {
    @MainActor @Suite struct LocationTests {
        final class Heard: NSObject, CLLocationManagerDelegate {
            var said: [String] = []
            func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { said.append("\(manager.authorizationStatus)") }
            func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { said += locations.map { "\($0.coordinate.latitude)" } }
            func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) { said.append((error as? CLError)?.code == .denied ? "denied" : "unknown") }
            func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) { said.append("\(newHeading.magneticHeading)") }
        }
        @Test func theUserIsAskedOnlyWhenTheAppAsks() async {
            let page = FakePage()
            var state = "prompt"
            page.known["location.known"] = { known(state) }
            let manager = CLLocationManager(), heard = Heard()
            manager.delegate = heard
            await soon { !heard.said.isEmpty }
            #expect(heard.said == ["notDetermined"] && manager.authorizationStatus == .notDetermined)
            // Wanted already, but nothing is asked of the browser that would make it ask.
            manager.startUpdatingLocation()
            #expect(page.asked("location.ask").isEmpty && page.asked("location.watch").isEmpty)
            manager.requestWhenInUseAuthorization()
            await soon { !page.asked("location.ask").isEmpty }
            state = "granted"
            page.tell("location.changes", "granted")
            page.end("location.ask", "granted")
            await soon { !page.asked("location.watch").isEmpty }
            #expect(heard.said == ["notDetermined", "authorizedWhenInUse"] && page.asked("location.watch").count == 1)
            page.tell("location.watch", berlin)
            #expect(heard.said.last == "52.52")
            let place = manager.location!
            #expect(place.course == -1 && place.speed == -1 && place.altitude == 34 && place.verticalAccuracy == 5 && place.timestamp == Date(timeIntervalSince1970: 1_700_000_000))
            manager.stopUpdatingLocation()
            #expect(page.cancelled.contains(page.asked("location.watch")[0].number))
        }
        @Test func oneWhoSaysNoIsHeardOnce() async {
            let page = FakePage()
            page.known["location.known"] = { known("denied") }
            let manager = CLLocationManager(), heard = Heard()
            manager.delegate = heard
            manager.requestLocation()
            manager.startUpdatingLocation()
            await soon { heard.said.count > 1 }
            #expect(manager.authorizationStatus == .denied && page.asked("location.watch").isEmpty && heard.said.contains("denied"))
            page.known["location.known"] = { known("unable") }
            #expect(CLLocationManager().authorizationStatus == .restricted)
        }
        @Test func smallStepsAreLeftOut() async {
            let page = FakePage()
            page.known["location.known"] = { known("granted") }
            let manager = CLLocationManager(), heard = Heard()
            manager.delegate = heard
            manager.distanceFilter = 100
            manager.startUpdatingLocation()
            await soon { !page.asked("location.watch").isEmpty }
            func at(_ latitude: Double) { page.tell("location.watch", berlin.merging(["latitude": latitude]) { $1 }) }
            at(50); at(50.0001); at(50.01)
            page.tell("location.watch", NSNull())
            #expect(heard.said.suffix(3) == ["50.0", "50.01", "unknown"])
            manager.startUpdatingHeading()
            page.tell("location.headings", ["degrees": 90, "accuracy": 10])
            #expect(heard.said.last == "90.0" && manager.heading?.trueHeading == -1)
        }
        @Test func updatesAskAndSayWhatIsWrong() async throws {
            let page = FakePage()
            var state = "prompt"
            page.known["location.known"] = { known(state) }
            let task = Task {
                var found: [CLLocationUpdate] = []
                for try await update in CLLocationUpdate.liveUpdates() {
                    found.append(update)
                    if update.location != nil { break }
                }
                return found
            }
            await soon { !page.asked("location.ask").isEmpty }
            state = "granted"
            page.tell("location.changes", "granted")
            page.end("location.ask", "granted")
            await soon { !page.asked("location.watch").isEmpty }
            page.tell("location.watch", berlin)
            let found = try await task.value
            #expect(found.last?.location?.coordinate.longitude == 13.405 && found.last?.authorizationDenied == false)
            #expect(found.last?.insufficientlyInUse == false && found.last?.serviceSessionRequired == false && found.last?.location?.floor?.level == nil)
        }
        @Test func distancesAreThoseOfTheEarth() {
            func at(_ latitude: Double, _ longitude: Double) -> CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
            // A degree along the equator, and one from it to the north, of the ellipsoid that satellites use.
            #expect(abs(at(0, 0).distance(from: at(0, 1)) - 111_319.49) < 0.1 && abs(at(0, 0).distance(from: at(1, 0)) - 110_574.39) < 0.1)
            #expect(at(10, 10).distance(from: at(10, 10)) == 0 && abs(at(0, 0).distance(from: at(0, 180)) - 20_003_931) < 20_000)
            let region = CLCircularRegion(center: at(52.52, 13.405).coordinate, radius: 1000, identifier: "here")
            #expect(region.contains(at(52.521, 13.405).coordinate) && !region.contains(at(52.54, 13.405).coordinate))
            #expect(!CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: 91, longitude: 0)) && !CLLocationCoordinate2DIsValid(kCLLocationCoordinate2DInvalid))
        }
    }

    @MainActor @Suite struct MotionTests {
        /// As the page says it of a device held as the angles are.
        private func sample(_ angles: [Double]) -> [String: Any] {
            let (b, g) = (angles[1] * .pi / 180, angles[2] * .pi / 180)
            return ["angles": angles, "gravity": [cos(b) * sin(g), -sin(b), -cos(b) * cos(g)], "acceleration": [0.1, 0, 0], "total": [0.1, 0, -1], "rotation": [1, 2, 3]]
        }
        private func attitude(_ angles: [Double]) async -> CMDeviceMotion {
            let page = FakePage(), manager = CMMotionManager()
            manager.startDeviceMotionUpdates()
            page.tell("motion.watch", sample(angles))
            return manager.deviceMotion!
        }
        @Test func theAnglesAreThoseOfTheAxes() async {
            // Upright: pitch; on its right side: roll; turned on the table: yaw.
            let up = await attitude([0, 60, 0]).attitude, side = await attitude([0, 0, 40]).attitude, turned = await attitude([30, 0, 0]).attitude
            let near = { (a: Double, b: Double) in abs(a - b * .pi / 180) < 1e-9 }
            #expect(near(up.pitch, 60) && near(up.roll, 0) && near(side.roll, 40) && near(side.pitch, 0) && near(turned.yaw, 30) && near(turned.roll, 0))
        }
        @Test func gravityIsWhereTheAttitudeSaysThatDownIs() async {
            for angles in [[10.0, 20, 30], [200, -70, 50], [300, 130, -20], [45, -170, 80]] {
                let motion = await attitude(angles), m = motion.attitude.rotationMatrix, down = motion.gravity
                // Down in the frame, turned into the axes of the device.
                #expect(abs(-m.m13 - down.x) < 1e-9 && abs(-m.m23 - down.y) < 1e-9 && abs(-m.m33 - down.z) < 1e-9)
            }
        }
        @Test func oneTurnIsTakenFromAnother() async {
            let first = await attitude([20, 10, 5]).attitude, second = await attitude([50, 10, 5]).attitude
            let other = first.copy() as! CMAttitude
            other.multiply(byInverseOf: first)
            #expect(abs(other.quaternion.w) > 1 - 1e-12)
            second.multiply(byInverseOf: first)
            #expect(abs(2 * acos(abs(second.quaternion.w)) - 30 * .pi / 180) < 1e-6)
        }
        @Test func theHandlerHearsWhatIsNotToBeHad() async {
            let page = FakePage(), manager = CMMotionManager()
            page.known["motion.known"] = { ["isAble": true] }
            #expect(manager.isDeviceMotionAvailable && manager.isGyroAvailable && !manager.isMagnetometerAvailable)
            final class Heard: @unchecked Sendable { var x: [Double] = [], codes: [Int] = [] }
            let heard = Heard()
            manager.accelerometerUpdateInterval = 0.1
            manager.startAccelerometerUpdates(to: .main) { data, error in
                if let data { heard.x.append(data.acceleration.x) }
                if let error { heard.codes.append((error as NSError).code) }
            }
            #expect(page.asked("motion.watch")[0].values["interval"] as? Double == 0.1)
            page.tell("motion.watch", sample([0, 0, 0]))
            await soon { !heard.x.isEmpty }
            page.fail("motion.watch", "NotAllowedError")
            await soon { !heard.codes.isEmpty }
            #expect(heard.x == [0.1] && heard.codes == [Int(CMErrorNotAuthorized.rawValue)] && !manager.isAccelerometerActive)
            manager.startDeviceMotionUpdates(using: .xTrueNorthZVertical, to: .main) { _, error in heard.codes.append((error! as NSError).code) }
            await soon { heard.codes.count > 1 }
            #expect(heard.codes.last == Int(CMErrorNotAvailable.rawValue))
        }
    }

    @MainActor @Suite struct NetworkTests {
        @Test func aMonitorTellsTheStartAndEachChange() async {
            let page = FakePage()
            var now: [String: Any] = ["isOnline": true, "type": "cellular", "savesData": true]
            page.known["connection.known"] = { now }
            let monitor = NWPathMonitor()
            final class Heard: @unchecked Sendable { var paths: [NWPath] = [] }
            let heard = Heard()
            monitor.pathUpdateHandler = { heard.paths.append($0) }
            monitor.start(queue: .main)
            await soon { !heard.paths.isEmpty }
            #expect(heard.paths[0].status == .satisfied && heard.paths[0].isExpensive && heard.paths[0].isConstrained && heard.paths[0].usesInterfaceType(.cellular))
            page.tell("connection.changes", NSNull())
            now = ["isOnline": false, "type": NSNull(), "savesData": false]
            page.tell("connection.changes", NSNull())
            await soon { heard.paths.count > 1 }
            #expect(heard.paths.map(\.status) == [.satisfied, .unsatisfied])
            // One that wants a kind of network that the browser does not name has none.
            now = ["isOnline": true, "type": NSNull(), "savesData": false]
            #expect(NWPathMonitor(requiredInterfaceType: .wifi).currentPath.status == .unsatisfied && NWPathMonitor(prohibitedInterfaceTypes: [.cellular]).currentPath.usesInterfaceType(.other))
            monitor.cancel()
            await soon { !page.cancelled.isEmpty }
            #expect(!page.cancelled.isEmpty)
        }
        @Test func theDeviceSaysHowItIsHeldAndHowFullItIs() {
            let page = FakePage(), device = UIDevice.current
            var now: [String: Any] = ["battery": ["level": 0.5, "isCharging": false], "turn": 0]
            page.known["device.known"] = { now }
            #expect(device.batteryLevel == -1 && device.batteryState == .unknown && device.orientation == .portrait)
            var said: [String] = []
            let names = [UIDevice.orientationDidChangeNotification, UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification]
            let observers = names.map { name in NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { said.append($0.name.rawValue) } }
            device.isBatteryMonitoringEnabled = true
            device.beginGeneratingDeviceOrientationNotifications()
            #expect(device.batteryLevel == 0.5 && device.batteryState == .unplugged && page.asked("device.changes").count == 1)
            now = ["battery": ["level": 1, "isCharging": true], "turn": 90]
            page.tell("device.changes", NSNull())
            #expect(said == names.map(\.rawValue) && device.batteryState == .full && device.orientation == .landscapeLeft && device.orientation.isLandscape)
            device.isBatteryMonitoringEnabled = false
            device.endGeneratingDeviceOrientationNotifications()
            #expect(page.cancelled.contains(page.asked("device.changes")[0].number))
            observers.forEach(NotificationCenter.default.removeObserver)
            UIApplication.shared.isIdleTimerDisabled = true
            UIApplication.shared.isIdleTimerDisabled = true
            #expect(page.asked("device.stayAwake").count == 1)
            UIApplication.shared.isIdleTimerDisabled = false
            #expect(page.cancelled.contains(page.asked("device.stayAwake")[0].number) && !UIApplication.shared.isIdleTimerDisabled)
        }
    }
}
