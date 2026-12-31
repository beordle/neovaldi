import Foundation
import HostServices

/// How a photo is to be taken. Each is for one.
open class AVCapturePhotoSettings: NSObject {
    public let uniqueID: Int64
    public let format: [String: Any]?
    open var flashMode = AVCaptureDevice.FlashMode.off
    open var photoQualityPrioritization = AVCapturePhotoOutput.QualityPrioritization.balanced
    nonisolated(unsafe) private static var last: Int64 = 0
    public override convenience init() { self.init(format: nil) }
    public init(format: [String: Any]?) {
        Self.last += 1
        (uniqueID, self.format) = (Self.last, format ?? [AVVideoCodecKey: AVVideoCodecType.jpeg])
    }
    public convenience init(from photoSettings: AVCapturePhotoSettings) {
        self.init(format: photoSettings.format)
        (flashMode, photoQualityPrioritization) = (photoSettings.flashMode, photoSettings.photoQualityPrioritization)
    }
    var codec: AVVideoCodecType? { (format?[AVVideoCodecKey] as? AVVideoCodecType) ?? (format?[AVVideoCodecKey] as? String).map(AVVideoCodecType.init(rawValue:)) }
}
/// How a photo is taken.
open class AVCaptureResolvedPhotoSettings: NSObject {
    public let uniqueID: Int64
    public let photoDimensions: CMVideoDimensions
    public let isFlashEnabled: Bool
    open var expectedPhotoCount: Int { 1 }
    init(_ uniqueID: Int64, _ size: CMVideoDimensions, _ isFlashEnabled: Bool) { (self.uniqueID, photoDimensions, self.isFlashEnabled) = (uniqueID, size, isFlashEnabled) }
}
open class AVCapturePhoto: NSObject {
    public let resolvedSettings: AVCaptureResolvedPhotoSettings
    open var photoCount: Int { 1 }
    open var isRawPhoto: Bool { false }
    private let file: Data
    init(_ settings: AVCaptureResolvedPhotoSettings, _ file: Data) { (resolvedSettings, self.file) = (settings, file) }
    /// The file as the browser made it.
    open func fileDataRepresentation() -> Data? { file.isEmpty ? nil : file }
    open func cgImageRepresentation() -> CGImage? { CGImage(_file: file) }
}

public protocol AVCapturePhotoCaptureDelegate: NSObjectProtocol {
    func photoOutput(_ output: AVCapturePhotoOutput, willBeginCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings)
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings)
    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings)
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?)
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?)
}
extension AVCapturePhotoCaptureDelegate {
    public func photoOutput(_ output: AVCapturePhotoOutput, willBeginCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {}
}

/// Takes photos, as JPEG files: what the browser makes of a camera.
open class AVCapturePhotoOutput: AVCaptureOutput {
    public enum QualityPrioritization: Int, Sendable { case speed = 1, balanced, quality }
    public enum CaptureReadiness: Int, Sendable { case sessionNotRunning, ready, notReadyMomentarily, notReadyWaitingForCapture, notReadyWaitingForProcessing }
    public override init() {}
    open var availablePhotoCodecTypes: [AVVideoCodecType] { connections.isEmpty ? [] : [.jpeg] }
    open var availablePhotoFileTypes: [AVFileType] { connections.isEmpty ? [] : [.jpg] }
    /// Known when the camera runs.
    open var supportedFlashModes: [AVCaptureDevice.FlashMode] { (connections.first?.inputPorts.first?.input as? AVCaptureDeviceInput)?.device.flashModes ?? [] }
    /// With `speed` a photo is a picture of the video, which is there at once and as large as that; else the camera takes one as it can best, if the browser lets it.
    open var maxPhotoQualityPrioritization = QualityPrioritization.balanced
    open var isLivePhotoCaptureSupported: Bool { false }
    open var isDepthDataDeliverySupported: Bool { false }
    open var captureReadiness: CaptureReadiness {
        guard let session, session.isRunning, !connections.isEmpty else { return .sessionNotRunning }
        return onMainNow { session.camera?.number } == nil ? .notReadyMomentarily : isTaking ? .notReadyWaitingForCapture : .ready
    }

    private struct Request { let settings: AVCapturePhotoSettings, delegate: any AVCapturePhotoCaptureDelegate }
    /// One after the other; the first ones may wait for the camera.
    private var requests: [Request] = []
    private var isTaking = false
    /// The delegate is kept until it was told everything.
    open func capturePhoto(with settings: AVCapturePhotoSettings, delegate: any AVCapturePhotoCaptureDelegate) {
        onMainNow {
            requests.append(Request(settings: settings, delegate: delegate))
            cameraChanged()
        }
    }
    override func cameraChanged() {
        guard !requests.isEmpty, !isTaking else { return }
        guard let session, session.isRunning, session.camera != nil, connections.first?.isEnabled == true else {
            for request in requests { finish(request, nil, AVError(.sessionNotRunning, "There is no camera running that could take a photo")) }
            requests = []
            return
        }
        guard let camera = session.camera?.number else { return }
        isTaking = true
        take(requests.removeFirst(), camera)
    }
    private func finish(_ request: Request, _ resolved: AVCaptureResolvedPhotoSettings?, _ error: AVError?) {
        let resolved = resolved ?? AVCaptureResolvedPhotoSettings(request.settings.uniqueID, CMVideoDimensions(), false)
        // It is told of a failure as it is of a photo: after the call.
        nonisolated(unsafe) let told = (self, request.delegate, resolved)
        onMain { Task { told.1.photoOutput(told.0, didFinishCaptureFor: told.2, error: error) } }
    }
    @MainActor private func take(_ request: Request, _ camera: Int32) {
        let (settings, delegate) = (request.settings, request.delegate)
        var resolved: AVCaptureResolvedPhotoSettings?
        func end(_ error: AVError?) {
            isTaking = false
            finish(request, resolved, error)
            cameraChanged()
        }
        guard settings.codec == .jpeg else { return end(AVError(.unsupportedOutputSettings, "A photo can only be a JPEG here; ask availablePhotoCodecTypes")) }
        if !supportedFlashModes.contains(settings.flashMode) { print("This camera has no such flash; ask supportedFlashModes") }
        let flash = !supportedFlashModes.contains(settings.flashMode) ? "off" : ["off", "flash", "auto"][settings.flashMode.rawValue]
        let isQuick = min(settings.photoQualityPrioritization.rawValue, maxPhotoQualityPrioritization.rawValue) == QualityPrioritization.speed.rawValue
        struct Taken: Decodable { let width, height: Int32, flash: Bool }
        taking = HostServices.call("camera.photo", ["camera": camera, "flash": flash, "isQuick": isQuick]) { [weak self] event in
            guard let self else { return }
            switch event {
            case .came(let answer):
                guard let taken = try? answer.read(Taken.self) else { return }
                let used = AVCaptureResolvedPhotoSettings(settings.uniqueID, CMVideoDimensions(width: taken.width, height: taken.height), taken.flash)
                resolved = used
                delegate.photoOutput(self, willBeginCaptureFor: used)
                delegate.photoOutput(self, willCapturePhotoFor: used)
            case .ended(let answer):
                let used = resolved ?? AVCaptureResolvedPhotoSettings(settings.uniqueID, CMVideoDimensions(), false)
                delegate.photoOutput(self, didCapturePhotoFor: used)
                delegate.photoOutput(self, didFinishProcessingPhoto: AVCapturePhoto(used, answer.content), error: nil)
                end(nil)
            case .failed(let failure): end(AVError(failure))
            }
        }
    }
    private var taking: HostCall?
}
