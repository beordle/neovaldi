import Foundation
import HostServices

/// Shows what the camera of a session sees. The pictures go from the browser to the screen; the app only says where.
open class AVCaptureVideoPreviewLayer: CALayer {
    public required init() {
        super.init()
        contentsGravity = videoGravity.contents
        masksToBounds = true
    }
    public convenience init(session: AVCaptureSession) {
        self.init()
        // An initializer has no observers called.
        self.session = session
        onMainNow { session.show(in: self) }
    }
    open var session: AVCaptureSession? {
        didSet {
            guard session !== oldValue else { return }
            onMainNow {
                oldValue?.hide(self)
                take(nil)
                if let session { session.show(in: self) } else { connect(nil) }
            }
        }
    }
    open private(set) var connection: AVCaptureConnection?
    open var videoGravity = AVLayerVideoGravity.resizeAspect { didSet { contentsGravity = videoGravity.contents } }
    /// Whether there is a picture.
    open var isPreviewing: Bool { contents != nil }

    @MainActor func connect(_ port: AVCaptureInput.Port?) {
        if port !== connection?.inputPorts.first { connection = port.map { AVCaptureConnection($0, nil, self) } }
        update()
    }
    @MainActor func update() {
        _isMirrored = connection?.isVideoMirrored == true
        if connection?.isEnabled != true { _show(nil) }
    }
    @MainActor func take(_ picture: CGImage?) { _show(connection?.isEnabled == true ? picture : nil) }

    // MARK: Places

    /// Where the picture is in the layer. Before there is one, it is taken to fill it.
    private var place: CGRect { _picture?.frame ?? CGRect(origin: .zero, size: bounds.size) }
    private var turn: SensorTurn { SensorTurn(angle: onMainNow { Cameras.known?.angle } ?? 0) }
    /// From the coordinates of the sensor, which are from 0 to 1.
    open func layerPointConverted(fromCaptureDevicePoint captureDevicePointOfInterest: CGPoint) -> CGPoint {
        let seen = turn.seen(captureDevicePointOfInterest), place = place
        return CGPoint(x: place.minX + (_isMirrored ? 1 - seen.x : seen.x) * place.width, y: place.minY + seen.y * place.height)
    }
    open func captureDevicePointConverted(fromLayerPoint pointInLayer: CGPoint) -> CGPoint {
        let place = place
        guard place.width > 0, place.height > 0 else { return .zero }
        let x = (pointInLayer.x - place.minX) / place.width
        return turn.onSensor(CGPoint(x: _isMirrored ? 1 - x : x, y: (pointInLayer.y - place.minY) / place.height))
    }
    open func layerRectConverted(fromMetadataOutputRect rectInMetadataOutputCoordinates: CGRect) -> CGRect { SensorTurn.rect(rectInMetadataOutputCoordinates, layerPointConverted) }
    open func metadataOutputRectConverted(fromLayerRect rectInLayerCoordinates: CGRect) -> CGRect { SensorTurn.rect(rectInLayerCoordinates, captureDevicePointConverted) }
    open func transformedMetadataObject(for metadataObject: AVMetadataObject) -> AVMetadataObject? { metadataObject.moved(layerPointConverted) }
}
