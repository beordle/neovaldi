import CoreGraphics
import Foundation
import HostServices
#if os(WASI)
import RunLoops
#endif

public enum UIDeviceOrientation: Int, Sendable {
    case unknown, portrait, portraitUpsideDown, landscapeLeft, landscapeRight, faceUp, faceDown
    public var isPortrait: Bool { self == .portrait || self == .portraitUpsideDown }
    public var isLandscape: Bool { self == .landscapeLeft || self == .landscapeRight }
    public var isFlat: Bool { self == .faceUp || self == .faceDown }
}
/// The device that the app takes itself to be on: by the size of its screen, a phone or a tablet.
@preconcurrency @MainActor open class UIDevice: NSObject {
    public class var current: UIDevice { shared }
    private static let shared = UIDevice()
    open var userInterfaceIdiom: UIUserInterfaceIdiom { UIScreen.main.traitCollection.userInterfaceIdiom }
    /// What a system says that keeps the owner's name for the device to itself.
    open var name: String { model }
    open var model: String { userInterfaceIdiom == .pad ? "iPad" : "iPhone" }
    open var localizedModel: String { model }
    open var systemName: String { userInterfaceIdiom == .pad ? "iPadOS" : "iOS" }
    /// That whose looks and interfaces these are.
    open var systemVersion: String { "26.0" }

    private struct Known: Decodable {
        struct Battery: Decodable { let level: Float, isCharging: Bool }
        let battery: Battery?, turn: Int?
    }
    private var known: Known? { try? HostServices.now("device.known")?.read() }
    private var changes: HostCall?
    /// Listens to the host while the app wants to hear of something.
    private func follow() {
        guard isBatteryMonitoringEnabled || orientationListeners > 0 else { return changes = nil }
        if changes == nil { changes = HostServices.call("device.changes") { [weak self] _ in self?._mayHaveChanged() } }
    }
    public func _mayHaveChanged() {
        if orientationListeners > 0, orientation != toldOrientation {
            toldOrientation = orientation
            post(Self.orientationDidChangeNotification)
        }
        guard isBatteryMonitoringEnabled else { return }
        let (level, state) = (batteryLevel, batteryState)
        let before = toldBattery
        toldBattery = (level, state)
        if level != before.level { post(Self.batteryLevelDidChangeNotification) }
        if state != before.state { post(Self.batteryStateDidChangeNotification) }
    }
    private func post(_ name: NSNotification.Name) { NotificationCenter.default.post(name: name, object: self) }

    /// How the device is held, as far as the page is turned with it. One that a browser does not call turned, such as a computer, is held as its window is shaped.
    open var orientation: UIDeviceOrientation {
        switch known?.turn {
        case 0: return .portrait
        case 90: return .landscapeLeft
        case 180: return .portraitUpsideDown
        case 270: return .landscapeRight
        default:
            let size = UIScreen.main.bounds.size
            return size == .zero ? .unknown : size.width > size.height ? .landscapeLeft : .portrait
        }
    }
    private var orientationListeners = 0, toldOrientation = UIDeviceOrientation.unknown
    open var isGeneratingDeviceOrientationNotifications: Bool { orientationListeners > 0 }
    /// Each is ended by one of the other.
    open func beginGeneratingDeviceOrientationNotifications() {
        if orientationListeners == 0 { toldOrientation = orientation }
        orientationListeners += 1
        follow()
    }
    open func endGeneratingDeviceOrientationNotifications() {
        orientationListeners = max(0, orientationListeners - 1)
        follow()
    }
    public nonisolated static let orientationDidChangeNotification = NSNotification.Name("UIDeviceOrientationDidChangeNotification")

    public enum BatteryState: Int, Sendable { case unknown = 0, unplugged, charging, full }
    private var toldBattery: (level: Float, state: BatteryState) = (-1, .unknown)
    /// Few browsers say anything of the battery: where one does not, it stays unknown.
    open var isBatteryMonitoringEnabled = false {
        didSet {
            toldBattery = (batteryLevel, batteryState)
            follow()
        }
    }
    /// From 0 to 1, or -1 where it is not known.
    open var batteryLevel: Float { isBatteryMonitoringEnabled ? known?.battery?.level ?? -1 : -1 }
    open var batteryState: BatteryState {
        guard isBatteryMonitoringEnabled, let battery = known?.battery else { return .unknown }
        return !battery.isCharging ? .unplugged : battery.level >= 1 ? .full : .charging
    }
    public nonisolated static let batteryLevelDidChangeNotification = NSNotification.Name("UIDeviceBatteryLevelDidChangeNotification")
    public nonisolated static let batteryStateDidChangeNotification = NSNotification.Name("UIDeviceBatteryStateDidChangeNotification")
}
