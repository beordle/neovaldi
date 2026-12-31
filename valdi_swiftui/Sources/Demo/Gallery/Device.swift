import CoreLocation
import CoreMotion
import Network
import SafariServices
import StoreKit
import SwiftUI
import UserNotifications

/// What an app asks of the device it is on: where it is, how it is held, what was copied, and to say something later. `tools/device_check.mjs` uses it.
struct DeviceGallery: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PlaceSection()
                NotificationSection()
                CopySection()
                AroundSection()
                HandingSection()
            }.padding().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

@MainActor @Observable private final class Place: NSObject, @MainActor CLLocationManagerDelegate {
    @ObservationIgnored private let manager = CLLocationManager()
    private(set) var word = "unknown"
    private(set) var note = "no place"
    private(set) var isOn = false
    override init() {
        super.init()
        manager.delegate = self
    }
    func start() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        isOn = true
    }
    func stop() {
        manager.stopUpdatingLocation()
        isOn = false
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        word = switch manager.authorizationStatus { case .notDetermined: "notDetermined"; case .restricted: "restricted"; case .denied: "denied"; default: "authorized" }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let home = CLLocation(latitude: 52.5, longitude: 13.4)
        note = String(format: "%.2f %.2f, %.0f km from home", last.coordinate.latitude, last.coordinate.longitude, last.distance(from: home) / 1000)
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) { note = (error as? CLError)?.code == .denied ? "not allowed" : "not known now" }
}
private struct PlaceSection: View {
    @State private var place = Place()
    @State private var live = "no updates"
    @State private var follows = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "Place \(place.word)").font(.headline)
            Text(verbatim: place.note)
            HStack {
                Button(place.isOn ? "Stop place" : "Start place") { if place.isOn { place.stop() } else { place.start() } }
                Button("Follow") { follows.toggle() }
            }.buttonStyle(.bordered)
            Text(verbatim: live).task(id: follows) {
                guard follows else { return }
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let place = update.location { live = String(format: "live %.2f", place.coordinate.latitude) } else if update.authorizationDenied { live = "live denied" }
                    }
                } catch {}
            }
        }
    }
}

@MainActor @Observable private final class Notes: NSObject, UNUserNotificationCenterDelegate {
    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    private(set) var word = "unknown"
    private(set) var note = "nothing said"
    private(set) var waiting = 0
    override init() {
        super.init()
        center.delegate = self
        center.setNotificationCategories([UNNotificationCategory(identifier: "tea", actions: [UNNotificationAction(identifier: "later", title: "Later")], intentIdentifiers: [])])
    }
    func look() async {
        word = switch await center.notificationSettings().authorizationStatus { case .notDetermined: "notDetermined"; case .denied: "denied"; default: "authorized" }
        waiting = await center.pendingNotificationRequests().count
    }
    func ask() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await look()
    }
    func add(after seconds: Double) async {
        let content = UNMutableNotificationContent()
        (content.title, content.body, content.categoryIdentifier) = ("Tea", "It is ready", "tea")
        do { try await center.add(UNNotificationRequest(identifier: "tea", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false))) } catch UNError.notificationsNotAllowed { note = "not allowed" } catch { note = error.localizedDescription }
        await look()
    }
    func remove() async {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        await look()
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        note = "came \(notification.request.content.title)"
        await look()
        return [.banner]
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        note = response.actionIdentifier == UNNotificationDefaultActionIdentifier ? "opened" : "chose \(response.actionIdentifier)"
    }
}
private struct NotificationSection: View {
    @State private var notes = Notes()
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "Notifications \(notes.word), \(notes.waiting) to come").font(.headline).task { await notes.look() }
            Text(verbatim: notes.note)
            HStack {
                Button("Ask") { Task { await notes.ask() } }
                Button("In a second") { Task { await notes.add(after: 1) } }
                Button("In an hour") { Task { await notes.add(after: 3600) } }
                Button("Remove all") { Task { await notes.remove() } }
            }.buttonStyle(.bordered).lineLimit(1).minimumScaleFactor(0.5)
        }
    }
}

private struct CopySection: View {
    @State private var note = "nothing pasted"
    @State private var copies = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "Clipboard").font(.headline)
            Text(verbatim: note)
            HStack {
                Button("Copy") {
                    UIPasteboard.general.string = "from the app"
                    copies += 1
                }.buttonStyle(.bordered).sensoryFeedback(.success, trigger: copies)
                PasteButton(payloadType: String.self) { note = "pasted \($0.joined(separator: ", "))" }
            }
        }
    }
}

@MainActor @Observable private final class Around {
    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private let motion = CMMotionManager()
    private(set) var path = "network unknown"
    private(set) var held = "not held"
    private(set) var battery = "battery unknown"
    var staysAwake = false { didSet { UIApplication.shared.isIdleTimerDisabled = staysAwake } }
    var canBeHeld: Bool { motion.isDeviceMotionAvailable }
    init() {
        monitor.pathUpdateHandler = { path in Task { @MainActor in self.path = path.status == .satisfied ? "online" : "offline" } }
        monitor.start(queue: .main)
        UIDevice.current.isBatteryMonitoringEnabled = true
        battery = UIDevice.current.batteryLevel < 0 ? "battery unknown" : "battery \(Int(UIDevice.current.batteryLevel * 100)) %"
    }
    func hold() {
        motion.deviceMotionUpdateInterval = 0.1
        motion.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self else { return }
            if let motion { held = String(format: "pitch %.0f, roll %.0f", motion.attitude.pitch * 180 / .pi, motion.attitude.roll * 180 / .pi) } else if error != nil { held = "cannot be known" }
        }
    }
}
private struct AroundSection: View {
    @State private var around = Around()
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "Around \(around.path)").font(.headline)
            Text(verbatim: "\(around.held), \(around.battery)")
            Button("Feel how it is held") { around.hold() }.buttonStyle(.bordered).disabled(!around.canBeHeld)
            Toggle("Keep awake", isOn: $around.staysAwake)
        }
    }
}

private struct Site: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
private struct HandingSection: View {
    @Environment(\.requestReview) private var requestReview
    @State private var file: URL?
    @State private var note = "no file"
    @State private var isMoving = false
    @State private var showsSite = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "Handing over").font(.headline)
            Text(verbatim: note)
            HStack {
                Button("Move a file") {
                    let made = FileManager.default.temporaryDirectory.appendingPathComponent("note.txt")
                    try? Data("moved".utf8).write(to: made)
                    (file, isMoving) = (made, true)
                }.fileMover(isPresented: $isMoving, file: file) { result in
                    let isGone = file.map { !FileManager.default.fileExists(atPath: $0.path) } ?? false
                    note = (try? result.get()).map { "moved \($0.lastPathComponent) \(isGone)" } ?? "failed"
                }
                ShareLink("Share", item: URL(string: "https://example.com")!, message: Text(verbatim: "Look"))
                Button("Site") { showsSite = true }
                Button("Review") { requestReview() }
            }.buttonStyle(.bordered).lineLimit(1).minimumScaleFactor(0.5)
        }.sheet(isPresented: $showsSite) { Site(url: URL(string: "https://example.com/page")!) }
    }
}
