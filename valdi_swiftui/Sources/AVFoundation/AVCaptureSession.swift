import Foundation
import HostServices
#if os(WASI)
import RunLoops
#endif

/// What gives something to a session.
open class AVCaptureInput: NSObject {
    /// One kind of what an input gives.
    open class Port: NSObject {
        public let mediaType: AVMediaType
        public unowned let input: AVCaptureInput
        open var isEnabled = true
        init(_ mediaType: AVMediaType, _ input: AVCaptureInput) { (self.mediaType, self.input) = (mediaType, input) }
        open var sourceDeviceType: AVCaptureDevice.DeviceType? { (input as? AVCaptureDeviceInput)?.device.deviceType }
        open var sourceDevicePosition: AVCaptureDevice.Position { (input as? AVCaptureDeviceInput)?.device.position ?? .unspecified }
    }
    open fileprivate(set) var ports: [Port] = []
    override init() {}
}
open class AVCaptureDeviceInput: AVCaptureInput {
    public let device: AVCaptureDevice
    /// The user is asked if they were not before; it gives nothing until they answer. It throws if they said no, or if no page may.
    public init(device: AVCaptureDevice) throws {
        self.device = device
        super.init()
        let kind: AVMediaType = device.hasMediaType(.audio) ? .audio : .video
        switch AVCaptureDevice.authorizationStatus(for: kind) {
        case .authorized: break
        case .notDetermined: onMainNow { Cameras.ask(microphone: kind == .audio) { _ in } }
        case .denied, .restricted: throw AVError(.applicationIsNotAuthorizedToUseDevice, "\(device.localizedName.isEmpty ? "The device" : device.localizedName) may not be used")
        }
        guard device.isConnected else { throw AVError(.deviceNotConnected, "\(device.localizedName) is not there any more") }
        ports = [Port(kind, self)]
    }
}

/// What takes something from a session.
open class AVCaptureOutput: NSObject {
    override init() {}
    open fileprivate(set) var connections: [AVCaptureConnection] = []
    open func connection(with mediaType: AVMediaType) -> AVCaptureConnection? { connections.first { $0.inputPorts.contains { $0.mediaType == mediaType } } }
    weak var session: AVCaptureSession?
    /// The camera of the session opened, or closed.
    @MainActor func cameraChanged() {}
}

@available(*, deprecated) public enum AVCaptureVideoOrientation: Int, Sendable { case portrait = 1, portraitUpsideDown, landscapeRight, landscapeLeft }

/// Between an input and what takes from it.
///
/// A browser gives its pictures upright, however the device is held. So there is one angle that a video can be turned by, the one that it is turned by.
open class AVCaptureConnection: NSObject {
    public let inputPorts: [AVCaptureInput.Port]
    public private(set) weak var output: AVCaptureOutput?
    public private(set) weak var videoPreviewLayer: AVCaptureVideoPreviewLayer?
    init(_ port: AVCaptureInput.Port, _ output: AVCaptureOutput?, _ layer: AVCaptureVideoPreviewLayer?) { (inputPorts, self.output, videoPreviewLayer) = ([port], output, layer) }

    private var isVideo: Bool { inputPorts.contains { $0.mediaType == .video } }
    private var session: AVCaptureSession? { output?.session ?? videoPreviewLayer?.session }
    /// Nothing goes through it while it is not enabled.
    open var isEnabled = true { didSet { if isEnabled != oldValue { changed() } } }
    open var isActive: Bool { isEnabled && session?.isRunning == true }

    open func isVideoRotationAngleSupported(_ videoRotationAngle: CGFloat) -> Bool { isVideo && videoRotationAngle == self.videoRotationAngle }
    open var videoRotationAngle: CGFloat {
        get { isVideo ? CGFloat(onMainNow { Cameras.known?.angle } ?? 0) : 0 }
        set { if newValue != videoRotationAngle { print("A video can only be turned by \(videoRotationAngle) degrees here") } }
    }
    @available(*, deprecated) open var isVideoOrientationSupported: Bool { false }
    @available(*, deprecated) open var videoOrientation: AVCaptureVideoOrientation {
        get { switch videoRotationAngle { case 90: .portrait; case 270: .portraitUpsideDown; case 180: .landscapeLeft; default: .landscapeRight } }
        set { if newValue != videoOrientation { print("A video goes with how the device is held here") } }
    }

    /// What is seen by a preview; a photo is kept as the camera took it.
    open var isVideoMirroringSupported: Bool { isVideo && videoPreviewLayer != nil }
    /// Whether the preview of a camera that looks at the user is like a mirror, without being told.
    open var automaticallyAdjustsVideoMirroring = true { didSet { changed() } }
    private var mirrors = false
    open var isVideoMirrored: Bool {
        get { isVideoMirroringSupported && (automaticallyAdjustsVideoMirroring ? inputPorts.contains { $0.sourceDevicePosition == .front } : mirrors) }
        set {
            guard isVideoMirroringSupported, !automaticallyAdjustsVideoMirroring else {
                if newValue != isVideoMirrored { print("The mirroring is not set while it is not supported or adjusted automatically") }
                return
            }
            mirrors = newValue
            changed()
        }
    }
    private func changed() {
        onMainNow {
            videoPreviewLayer?.update()
            output?.cameraChanged()
        }
    }
}

/// The error in what `runtimeErrorNotification` tells, and why in what `wasInterruptedNotification` tells: the number of an `InterruptionReason`.
public let AVCaptureSessionErrorKey = "AVCaptureSessionErrorKey", AVCaptureSessionInterruptionReasonKey = "AVCaptureSessionInterruptionReasonKey"

/// Has what a camera sees go to what shows it, takes photos of it or finds codes in it.
///
/// A browser takes a while to open a camera, and nobody can wait for that here. A session runs from `startRunning()` on: photos wait until the camera is
/// there, `didStartRunningNotification` comes when it is, and `runtimeErrorNotification` if it cannot be. While the page is not seen the camera is closed and the
/// session interrupted.
open class AVCaptureSession: NSObject {
    public struct Preset: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        private init(_ name: String) { rawValue = "AVCaptureSessionPreset" + name }
        public static let photo = Self("Photo"), high = Self("High"), medium = Self("Medium"), low = Self("Low"), inputPriority = Self("InputPriority")
        public static let cif352x288 = Self("352x288"), vga640x480 = Self("640x480"), hd1280x720 = Self("1280x720"), hd1920x1080 = Self("1920x1080"), hd4K3840x2160 = Self("3840x2160")
        public static let iFrame960x540 = Self("iFrame960x540"), iFrame1280x720 = Self("iFrame1280x720")
        /// What the browser is asked to come close to.
        var size: (width: Int, height: Int)? {
            switch self {
            case .photo: (1920, 1440); case .high, .hd1920x1080: (1920, 1080); case .medium: (480, 360); case .low: (192, 144); case .cif352x288: (352, 288); case .vga640x480: (640, 480)
            case .hd1280x720, .iFrame1280x720: (1280, 720); case .iFrame960x540: (960, 540); case .hd4K3840x2160: (3840, 2160)
            default: nil
            }
        }
    }
    public enum InterruptionReason: Int, Sendable {
        case videoDeviceNotAvailableInBackground = 1, audioDeviceInUseByAnotherClient, videoDeviceInUseByAnotherClient, videoDeviceNotAvailableWithMultipleForegroundApps
        case videoDeviceNotAvailableDueToSystemPressure, sensitiveContentMitigationActivated
    }
    public static let didStartRunningNotification = NSNotification.Name("AVCaptureSessionDidStartRunningNotification"), didStopRunningNotification = NSNotification.Name("AVCaptureSessionDidStopRunningNotification")
    public static let wasInterruptedNotification = NSNotification.Name("AVCaptureSessionWasInterruptedNotification"), interruptionEndedNotification = NSNotification.Name("AVCaptureSessionInterruptionEndedNotification")
    public static let runtimeErrorNotification = NSNotification.Name("AVCaptureSessionRuntimeErrorNotification")

    public override init() {}
    deinit { if let camera { onMain { camera.close() } } }

    // MARK: What is in it

    open private(set) var inputs: [AVCaptureInput] = []
    open private(set) var outputs: [AVCaptureOutput] = []
    open var connections: [AVCaptureConnection] { outputs.flatMap(\.connections) + layers.compactMap { $0.layer?.connection } }
    private var video: AVCaptureDeviceInput? { inputs.lazy.compactMap { $0 as? AVCaptureDeviceInput }.first { $0.device.hasMediaType(.video) } }
    /// Changes between these two are made at once.
    private var depth = 0
    open func beginConfiguration() { onMainNow { depth += 1 } }
    open func commitConfiguration() {
        onMainNow {
            depth = max(0, depth - 1)
            update()
        }
    }
    open var sessionPreset = Preset.high { didSet { if sessionPreset != oldValue { onMainNow { update() } } } }
    /// The browser takes the size that comes closest.
    open func canSetSessionPreset(_ preset: Preset) -> Bool { preset == .inputPriority || preset.size != nil }

    /// One camera and one microphone.
    open func canAddInput(_ input: AVCaptureInput) -> Bool {
        !inputs.contains { old in old === input || old.ports.contains { old in input.ports.contains { $0.mediaType == old.mediaType } } }
    }
    open func addInput(_ input: AVCaptureInput) {
        onMainNow {
            guard canAddInput(input) else { preconditionFailure("The session cannot have another input of this kind; ask canAddInput(_:)") }
            inputs.append(input)
            connect()
            update()
        }
    }
    open func removeInput(_ input: AVCaptureInput) {
        onMainNow {
            inputs.removeAll { $0 === input }
            connect()
            update()
        }
    }
    open func canAddOutput(_ output: AVCaptureOutput) -> Bool { output.session == nil && !outputs.contains { type(of: $0) == type(of: output) } }
    open func addOutput(_ output: AVCaptureOutput) {
        onMainNow {
            guard canAddOutput(output) else { preconditionFailure("The session cannot have another output of this kind; ask canAddOutput(_:)") }
            outputs.append(output)
            output.session = self
            connect()
            output.cameraChanged()
        }
    }
    open func removeOutput(_ output: AVCaptureOutput) {
        onMainNow {
            guard outputs.contains(where: { $0 === output }) else { return }
            outputs.removeAll { $0 === output }
            (output.session, output.connections) = (nil, [])
            output.cameraChanged()
        }
    }
    /// Connections last as long as both ends of them.
    @MainActor private func connect() {
        let port = video?.ports.first
        for output in outputs where output.connections.first?.inputPorts.first !== port || output.connections.isEmpty { output.connections = port.map { [AVCaptureConnection($0, output, nil)] } ?? [] }
        for layer in layers { layer.layer?.connect(port) }
    }

    // MARK: Previews

    struct Preview { weak var layer: AVCaptureVideoPreviewLayer? }
    private var layers: [Preview] = []
    @MainActor func show(in layer: AVCaptureVideoPreviewLayer) {
        layers.removeAll { $0.layer == nil || $0.layer === layer }
        layers.append(Preview(layer: layer))
        layer.connect(video?.ports.first)
        if let last = camera?.last { layer.take(last) }
    }
    @MainActor func hide(_ layer: AVCaptureVideoPreviewLayer) { layers.removeAll { $0.layer == nil || $0.layer === layer } }

    // MARK: Running

    open private(set) var isRunning = false
    /// Whether another app or the system has the camera for now, or nobody sees the page.
    open private(set) var isInterrupted = false
    private(set) var camera: OpenCamera?
    open func startRunning() {
        onMainNow {
            guard !isRunning else { return }
            isRunning = true
            update()
        }
    }
    open func stopRunning() {
        onMainNow {
            guard isRunning else { return }
            (isRunning, isInterrupted) = (false, false)
            update()
            tell(Self.didStopRunningNotification)
        }
    }
    @MainActor private func tell(_ name: NSNotification.Name, _ info: [AnyHashable: Any]? = nil) { NotificationCenter.default.post(name: name, object: self, userInfo: info) }

    /// Opens and closes cameras as it is wanted now.
    @MainActor private func update() {
        guard depth == 0 else { return }
        let device = isRunning ? video?.device : nil
        if let camera, camera.device === device, camera.preset == sessionPreset { return }
        camera?.close()
        camera = nil
        defer { outputs.forEach { $0.cameraChanged() } }
        guard let device else {
            layers.forEach { $0.layer?.take(nil) }
            return
        }
        let camera = OpenCamera(device, sessionPreset)
        self.camera = camera
        camera.open { [weak self, weak camera] event in
            guard let self, let camera, self.camera === camera else { return }
            switch event {
            case .opened:
                outputs.forEach { $0.cameraChanged() }
                // A front camera is known to be one from now on.
                layers.forEach { $0.layer?.update() }
                tell(Self.didStartRunningNotification)
            case .picture(let picture): for layer in layers { layer.layer?.take(picture) }
            case .interrupted(let reason):
                let isInterrupted = reason != nil
                guard isInterrupted != self.isInterrupted else { return }
                self.isInterrupted = isInterrupted
                if let reason { tell(Self.wasInterruptedNotification, [AVCaptureSessionInterruptionReasonKey: reason.rawValue]) } else { tell(Self.interruptionEndedNotification) }
            case .failed(let error):
                print("The camera does not run: \(error.localizedDescription)")
                (isRunning, isInterrupted, self.camera) = (false, false, nil)
                layers.forEach { $0.layer?.take(nil) }
                outputs.forEach { $0.cameraChanged() }
                tell(Self.runtimeErrorNotification, [AVCaptureSessionErrorKey: error])
            }
        }
    }
}

/// A camera that the page has open for a session, or is about to.
@MainActor final class OpenCamera {
    enum Event { case opened, picture(CGImage), interrupted(AVCaptureSession.InterruptionReason?), failed(AVError) }
    let device: AVCaptureDevice, preset: AVCaptureSession.Preset
    private var call: HostCall?
    private(set) var isOver = false
    private(set) var last: CGImage?
    /// What other calls name it by, from when it runs on.
    private(set) var number: Int32?
    init(_ device: AVCaptureDevice, _ preset: AVCaptureSession.Preset) { (self.device, self.preset) = (device, preset) }

    func open(_ heard: @escaping (Event) -> Void) {
        // Whoever was asked for the camera is not asked again.
        Cameras.whenAnswered { [weak self] in
            guard let self, !isOver else { return }
            struct Answer: Decodable { let camera: String?, isInterrupted: Bool?, why: String? }
            var values: [String: Any] = ["id": device.uniqueID]
            if let size = preset.size { values.merge(["width": size.width, "height": size.height]) { $1 } }
            call = HostServices.call("camera.open", values) { [weak self] event in
                guard let self, !isOver else { return }
                switch event {
                case .came(let answer):
                    if let picture = answer.picture {
                        last = picture
                        heard(.picture(picture))
                    } else if let answer = try? answer.read(Answer.self) {
                        if let id = answer.camera, let call {
                            number = call.number
                            device.isFound(as: id)
                            _ = AVCaptureDevice.named(id)
                            device.open = number
                            heard(.opened)
                        }
                        if let isInterrupted = answer.isInterrupted { heard(.interrupted(isInterrupted ? answer.why == "hidden" ? .videoDeviceNotAvailableInBackground : .videoDeviceInUseByAnotherClient : nil)) }
                    }
                case .ended: end()
                case .failed(let failure):
                    end()
                    heard(.failed(AVError(failure)))
                }
            }
        }
    }
    func close() {
        call?.cancel()
        end()
    }
    private func end() {
        if device.open == number { device.open = nil }
        (isOver, call, last, number) = (true, nil, nil, nil)
    }
}
