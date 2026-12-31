import Foundation
import HostServices
#if os(WASI)
import RunLoops
#endif

public enum AVAuthorizationStatus: Int, Sendable { case notDetermined, restricted, denied, authorized }

/// A camera or a microphone.
///
/// A browser names them only once the user has allowed them. Until then there are those that a page may ask for: the one at the back and the one at the
/// front of what is held in a hand, one of other devices. What a camera can do beside giving a picture (torch, zoom, focus) is known from the first time that a
/// session runs with it.
open class AVCaptureDevice: NSObject, _FoundByNumber {
    public enum Position: Int, Sendable { case unspecified, back, front }
    public struct DeviceType: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let builtInWideAngleCamera = Self(rawValue: "AVCaptureDeviceTypeBuiltInWideAngleCamera"), builtInUltraWideCamera = Self(rawValue: "AVCaptureDeviceTypeBuiltInUltraWideCamera")
        public static let builtInTelephotoCamera = Self(rawValue: "AVCaptureDeviceTypeBuiltInTelephotoCamera"), builtInDualCamera = Self(rawValue: "AVCaptureDeviceTypeBuiltInDualCamera")
        public static let builtInDualWideCamera = Self(rawValue: "AVCaptureDeviceTypeBuiltInDualWideCamera"), builtInTripleCamera = Self(rawValue: "AVCaptureDeviceTypeBuiltInTripleCamera")
        public static let builtInTrueDepthCamera = Self(rawValue: "AVCaptureDeviceTypeBuiltInTrueDepthCamera"), external = Self(rawValue: "AVCaptureDeviceTypeExternal")
        public static let microphone = Self(rawValue: "AVCaptureDeviceTypeMicrophone")

        /// Phones name the cameras of theirs so.
        init(camera: Cameras.Known.Camera) {
            let name = camera.name.lowercased()
            self = !camera.isBuiltIn ? .external : name.contains("ultra wide") || name.contains("ultrawide") ? .builtInUltraWideCamera : name.contains("telephoto") ? .builtInTelephotoCamera
                : name.contains("triple") ? .builtInTripleCamera : name.contains("dual wide") ? .builtInDualWideCamera : name.contains("dual") ? .builtInDualCamera
                : name.contains("truedepth") ? .builtInTrueDepthCamera : .builtInWideAngleCamera
        }
    }
    public enum FlashMode: Int, Sendable { case off, on, auto }
    public enum TorchMode: Int, Sendable { case off, on, auto }
    public enum FocusMode: Int, Sendable { case locked, autoFocus, continuousAutoFocus }
    public enum ExposureMode: Int, Sendable { case locked, autoExpose, continuousAutoExposure, custom }

    // MARK: Which there are

    @MainActor private static var made: [String: AVCaptureDevice] = [:]
    /// The one object for each. Of those that are there, the ones that look away from the user come first.
    @MainActor private static func all() -> [AVCaptureDevice] {
        Cameras.listen(changed)
        guard let known = Cameras.known else { return [] }
        if known.cameras.contains(where: { !Self.isAsked($0.id) }) { hasNamed = true }
        return known.cameras.map { camera in
            let device = made[camera.id] ?? AVCaptureDevice(camera.id, .video)
            made[camera.id] = device
            device.describe(camera)
            return device
        } + known.microphones.map { microphone in
            let id = "audio " + microphone.id, device = made[id] ?? AVCaptureDevice(id, .audio)
            made[id] = device
            (device.localizedName, device.deviceType) = (microphone.name, .microphone)
            return device
        }
    }
    @MainActor private static func changed(_ known: Cameras.Known) {
        let areNamed = known.cameras.contains { !isAsked($0.id) }
        let there = Set(known.cameras.map(\.id) + known.microphones.map { "audio " + $0.id })
        for (id, device) in made where device.isConnected && !there.contains(id) && made[device.uniqueID] === device {
            // That it has a name now does not take it away.
            if areNamed, isAsked(id) { continue }
            device.isConnected = false
            NotificationCenter.default.post(name: wasDisconnectedNotification, object: device)
        }
        for id in there {
            let isNew = made[id] == nil, wasGone = made[id]?.isConnected == false
            guard isNew || wasGone, !isAsked(id), hasNamed || wasGone else { continue }
            _ = all()
            guard let device = made[id] else { continue }
            device.isConnected = true
            NotificationCenter.default.post(name: wasConnectedNotification, object: device)
        }
        if areNamed { _ = all() }
    }
    /// Whether it stands for what a page may ask for.
    private static func isAsked(_ id: String) -> Bool { ["user", "environment", "audio microphone"].contains(id) }
    /// Whether the browser said before which there are: what it names the first time was there all along.
    @MainActor private static var hasNamed = false
    /// The one that was opened for what a page may ask for is that from now on.
    @MainActor func isFound(as id: String) {
        guard id != uniqueID else { return }
        uniqueID = id
        Self.made[id] = self
    }
    private func describe(_ camera: Cameras.Known.Camera) {
        (localizedName, position, deviceType) = (camera.name, camera.facing == "user" ? .front : .back, DeviceType(camera: camera))
        if let abilities = camera.abilities { self.abilities = abilities }
    }

    public static let wasConnectedNotification = NSNotification.Name("AVCaptureDeviceWasConnectedNotification"), wasDisconnectedNotification = NSNotification.Name("AVCaptureDeviceWasDisconnectedNotification")

    private let mediaType: AVMediaType
    private init(_ id: String, _ mediaType: AVMediaType) { (uniqueID, self.mediaType) = (id, mediaType) }
    public static func `default`(for mediaType: AVMediaType) -> AVCaptureDevice? { onMainNow { all().first { $0.hasMediaType(mediaType) } } }
    public static func `default`(_ deviceType: DeviceType, for mediaType: AVMediaType?, position: Position) -> AVCaptureDevice? {
        DiscoverySession(deviceTypes: [deviceType], mediaType: mediaType, position: position).devices.first
    }
    @available(*, deprecated) open class func devices() -> [AVCaptureDevice] { onMainNow { all() } }
    @available(*, deprecated) open class func devices(for mediaType: AVMediaType) -> [AVCaptureDevice] { onMainNow { all().filter { $0.hasMediaType(mediaType) } } }
    static func named(_ uniqueID: String) -> AVCaptureDevice? { onMainNow { all().first { $0.uniqueID == uniqueID } } }
    /// Those of some kinds, in the order of the kinds.
    open class DiscoverySession: NSObject {
        public let devices: [AVCaptureDevice]
        public init(deviceTypes: [DeviceType], mediaType: AVMediaType?, position: Position) {
            let all = onMainNow { AVCaptureDevice.all() }.filter { (mediaType == nil || $0.hasMediaType(mediaType!)) && (position == .unspecified || $0.position == position) }
            devices = deviceTypes.flatMap { type in all.filter { $0.deviceType == type } }
        }
    }

    open private(set) var uniqueID: String
    /// Empty as long as the user has not allowed it.
    open private(set) var localizedName = ""
    open private(set) var position = Position.unspecified
    open private(set) var deviceType = DeviceType.builtInWideAngleCamera
    open private(set) var isConnected = true
    open func hasMediaType(_ mediaType: AVMediaType) -> Bool { mediaType == self.mediaType }
    open func supportsSessionPreset(_ preset: AVCaptureSession.Preset) -> Bool { mediaType == .video }

    // MARK: What the user allows

    /// `restricted` is where the browser has no camera for the page, whatever the user says: one that is not served safely, or that is in another page.
    open class func authorizationStatus(for mediaType: AVMediaType) -> AVAuthorizationStatus {
        guard mediaType == .video || mediaType == .audio else { preconditionFailure("Only cameras and microphones are allowed or not") }
        return onMainNow {
            guard let known = Cameras.known else { return .restricted }
            return switch mediaType == .video ? known.camera : known.microphone { case "prompt": .notDetermined; case "granted": .authorized; case "denied": .denied; default: .restricted }
        }
    }
    /// The browser asks the user, unless they have answered already.
    open class func requestAccess(for mediaType: AVMediaType, completionHandler handler: @escaping @Sendable (Bool) -> Void) {
        switch authorizationStatus(for: mediaType) {
        case .notDetermined: onMain { Cameras.ask(microphone: mediaType == .audio) { handler($0) } }
        case .authorized: onMain { Task { handler(true) } }
        default: onMain { Task { handler(false) } }
        }
    }
    open class func requestAccess(for mediaType: AVMediaType) async -> Bool { await withCheckedContinuation { waiting in requestAccess(for: mediaType) { waiting.resume(returning: $0) } } }

    // MARK: What can be changed

    var abilities: Cameras.Abilities?
    /// The call by which the page has it open.
    var open: Int32? {
        didSet {
            guard let open, open != oldValue, !settings.isEmpty else { return }
            send(settings)
        }
    }
    private var settings: [String: Any] = [:]
    /// The page changes it now, or when the camera runs.
    private func set(_ values: [String: Any]) {
        settings.merge(values) { $1 }
        send(values)
    }
    private func send(_ values: [String: Any]) {
        guard let open else { return }
        onMainNow { HostServices.call("camera.set", values.merging(["camera": open]) { a, _ in a }) { if case .failure(let failure) = $0 { print("The camera does not take \(values.keys.sorted()): \(failure)") } } }
    }
    /// There is no other app that would change it at the same time.
    open func lockForConfiguration() throws {}
    open func unlockForConfiguration() {}

    open var hasTorch: Bool { abilities?.hasTorch == true }
    open var isTorchAvailable: Bool { hasTorch && open != nil }
    open var isTorchActive: Bool { isTorchAvailable && torchMode == .on }
    open func isTorchModeSupported(_ torchMode: TorchMode) -> Bool { hasTorch && torchMode != .auto }
    open var torchMode = TorchMode.off {
        didSet {
            guard isTorchModeSupported(torchMode) else {
                torchMode = oldValue
                return
            }
            set(["torch": torchMode == .on])
        }
    }
    /// The browser knows on and off.
    public static let maxAvailableTorchLevel: Float = 1
    open var torchLevel: Float { isTorchActive ? 1 : 0 }
    open func setTorchModeOn(level torchLevel: Float) throws {
        guard isTorchModeSupported(.on), torchLevel == Self.maxAvailableTorchLevel else { throw AVError(.torchLevelUnavailable, "The torch has no level of \(torchLevel)") }
        torchMode = .on
    }
    var flashModes: [FlashMode] { [.off] + (abilities.map { $0.flashModes.contains("flash") ? [.on] : [] } ?? []) + (abilities.map { $0.flashModes.contains("auto") ? [.auto] : [] } ?? []) }
    open var hasFlash: Bool { flashModes.count > 1 }
    open var isFlashAvailable: Bool { hasFlash }

    /// How it takes its pictures.
    open class Format: NSObject {
        public let videoMaxZoomFactor: CGFloat
        init(videoMaxZoomFactor: CGFloat) { self.videoMaxZoomFactor = videoMaxZoomFactor }
    }
    open var activeFormat: Format { Format(videoMaxZoomFactor: maxAvailableVideoZoomFactor) }
    private var zoom: (least: Double, most: Double)? { abilities?.zoom.flatMap { $0.count == 2 && $0[0] > 0 && $0[1] > $0[0] ? ($0[0], $0[1]) : nil } }
    open var minAvailableVideoZoomFactor: CGFloat { 1 }
    /// 1 for a camera that the browser cannot zoom.
    open var maxAvailableVideoZoomFactor: CGFloat { zoom.map { $0.most / $0.least } ?? 1 }
    open var videoZoomFactor: CGFloat = 1 {
        didSet {
            videoZoomFactor = min(max(videoZoomFactor, 1), maxAvailableVideoZoomFactor)
            if videoZoomFactor != oldValue, let zoom { set(["zoom": zoom.least * videoZoomFactor]) }
        }
    }

    private static func name(_ mode: Int) -> String { ["manual", "single-shot", "continuous"][mode] }
    open func isFocusModeSupported(_ focusMode: FocusMode) -> Bool { abilities?.focusModes.contains(Self.name(focusMode.rawValue)) == true }
    open var focusMode = FocusMode.continuousAutoFocus {
        didSet { if isFocusModeSupported(focusMode) { set(["focusMode": Self.name(focusMode.rawValue)]) } else { focusMode = oldValue } }
    }
    open func isExposureModeSupported(_ exposureMode: ExposureMode) -> Bool { exposureMode != .custom && abilities?.exposureModes.contains(Self.name(exposureMode.rawValue)) == true }
    open var exposureMode = ExposureMode.continuousAutoExposure {
        didSet { if isExposureModeSupported(exposureMode) { set(["exposureMode": Self.name(exposureMode.rawValue)]) } else { exposureMode = oldValue } }
    }
    open var isFocusPointOfInterestSupported: Bool { abilities?.hasPoints == true }
    open var isExposurePointOfInterestSupported: Bool { abilities?.hasPoints == true }
    /// A browser has the same point for both. It is used with the next mode that is set.
    open var focusPointOfInterest = CGPoint(x: 0.5, y: 0.5) { didSet { look(at: focusPointOfInterest) } }
    open var exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5) { didSet { look(at: exposurePointOfInterest) } }
    private func look(at point: CGPoint) {
        guard isFocusPointOfInterestSupported else { return }
        let seen = SensorTurn(angle: onMainNow { Cameras.known?.angle } ?? 0).seen(point)
        set(["pointsOfInterest": [["x": Double(seen.x), "y": Double(seen.y)]]])
    }

    /// By how much what the sensor gives is turned to be upright. The browser has done that already.
    open class RotationCoordinator: NSObject {
        public private(set) weak var device: AVCaptureDevice?
        public private(set) weak var previewLayer: CALayer?
        public init(device: AVCaptureDevice, previewLayer: CALayer?) { (self.device, self.previewLayer) = (device, previewLayer) }
        open var videoRotationAngleForHorizonLevelPreview: CGFloat { CGFloat(onMainNow { Cameras.known?.angle } ?? 0) }
        open var videoRotationAngleForHorizonLevelCapture: CGFloat { videoRotationAngleForHorizonLevelPreview }
    }
}
/// Has the initializer that finds a device again: there is one object for each, and only a protocol's initializer can give one that is there already.
public protocol _FoundByNumber {}
extension _FoundByNumber {
    public init?(uniqueID deviceUniqueID: String) {
        guard let device = AVCaptureDevice.named(deviceUniqueID) as? Self else { return nil }
        self = device
    }
}
