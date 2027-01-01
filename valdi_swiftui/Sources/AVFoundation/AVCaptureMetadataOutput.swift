import Dispatch
import Foundation
import HostServices

/// Something that was found in what a camera sees.
open class AVMetadataObject: NSObject {
    public struct ObjectType: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let qr = Self(rawValue: "org.iso.QRCode"), aztec = Self(rawValue: "org.iso.Aztec"), dataMatrix = Self(rawValue: "org.iso.DataMatrix"), pdf417 = Self(rawValue: "org.iso.PDF417")
        public static let code39 = Self(rawValue: "org.iso.Code39"), code93 = Self(rawValue: "com.intermec.Code93"), code128 = Self(rawValue: "org.iso.Code128"), codabar = Self(rawValue: "Codabar")
        public static let ean8 = Self(rawValue: "org.gs1.EAN-8"), ean13 = Self(rawValue: "org.gs1.EAN-13"), upce = Self(rawValue: "org.gs1.UPC-E")
        public static let interleaved2of5 = Self(rawValue: "org.ansi.Interleaved2of5"), itf14 = Self(rawValue: "org.gs1.ITF14")
        /// The page's names for them. One without a number of its own is among another kind.
        static let names: [(Self, String)] = [(.qr, "qr_code"), (.aztec, "aztec"), (.dataMatrix, "data_matrix"), (.pdf417, "pdf417"), (.code39, "code_39"), (.code93, "code_93"), (.code128, "code_128"),
                                              (.codabar, "codabar"), (.ean8, "ean_8"), (.ean13, "ean_13"), (.ean13, "upc_a"), (.upce, "upc_e"), (.interleaved2of5, "itf"), (.itf14, "itf")]
    }
    public let type: ObjectType
    /// From 0 to 1 of the sensor, or in the coordinates of a layer that it was made for.
    public let bounds: CGRect
    init(_ type: ObjectType, _ bounds: CGRect) { (self.type, self.bounds) = (type, bounds) }
    func moved(_ convert: (CGPoint) -> CGPoint) -> AVMetadataObject? { AVMetadataObject(type, SensorTurn.rect(bounds, convert)) }
}
/// A printed code.
open class AVMetadataMachineReadableCodeObject: AVMetadataObject {
    public let corners: [CGPoint]
    public let stringValue: String?
    init(_ type: ObjectType, _ text: String, _ corners: [CGPoint]) {
        (self.corners, stringValue) = (corners, text)
        super.init(type, SensorTurn.bounds(corners))
    }
    override func moved(_ convert: (CGPoint) -> CGPoint) -> AVMetadataObject? { AVMetadataMachineReadableCodeObject(type, stringValue ?? "", corners.map(convert)) }
}

public protocol AVCaptureMetadataOutputObjectsDelegate: NSObjectProtocol {
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection)
}
extension AVCaptureMetadataOutputObjectsDelegate {
    public func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {}
}

/// Finds printed codes in what the camera sees, where the browser can read them: `availableMetadataObjectTypes` is empty where it cannot.
open class AVCaptureMetadataOutput: AVCaptureOutput {
    public override init() {}
    /// As with a photo, there is something to find once there is a camera in the session.
    open var availableMetadataObjectTypes: [AVMetadataObject.ObjectType] {
        guard session != nil, !connections.isEmpty, let codes = onMainNow({ Cameras.known?.codes }) else { return [] }
        return AVMetadataObject.ObjectType.names.reduce(into: []) { if codes.contains($1.1), !$0.contains($1.0) { $0.append($1.0) } }
    }
    private var wanted: [AVMetadataObject.ObjectType] = []
    open var metadataObjectTypes: [AVMetadataObject.ObjectType]! {
        get { wanted }
        set {
            let available = availableMetadataObjectTypes, new = newValue ?? []
            let missing = new.filter { !available.contains($0) }
            if !missing.isEmpty { print("\(missing.map(\.rawValue)) cannot be found here: this browser reads \(available.map(\.rawValue))") }
            wanted = new.filter(available.contains)
            onMainNow { update() }
        }
    }
    /// The part of the sensor in which something is looked for.
    open var rectOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1)
    open private(set) weak var metadataObjectsDelegate: (any AVCaptureMetadataOutputObjectsDelegate)?
    open private(set) var metadataObjectsCallbackQueue: DispatchQueue?
    open func setMetadataObjectsDelegate(_ objectsDelegate: (any AVCaptureMetadataOutputObjectsDelegate)?, queue objectsCallbackQueue: DispatchQueue?) {
        (metadataObjectsDelegate, metadataObjectsCallbackQueue) = (objectsDelegate, objectsCallbackQueue)
        onMainNow { update() }
    }

    private var looking: (HostCall, camera: Int32, types: [AVMetadataObject.ObjectType])?
    override func cameraChanged() { update() }
    @MainActor private func update() {
        let camera = metadataObjectsDelegate != nil && !wanted.isEmpty && connections.first?.isEnabled == true ? session?.camera?.number : nil
        if let looking, looking.camera == camera, looking.types == wanted { return }
        looking = nil
        guard let camera else { return }
        let formats = AVMetadataObject.ObjectType.names.filter { wanted.contains($0.0) }.map(\.1)
        looking = (HostServices.call("camera.codesSeen", ["camera": camera, "formats": Array(Set(formats)).sorted()]) { [weak self] event in
            struct Found: Decodable {
                struct Code: Decodable { let text, format: String, corners: [[Double]] }
                let codes: [Code]
            }
            guard let self else { return }
            switch event {
            case .came(let answer): if let found = try? answer.read(Found.self) { tell(found.codes.compactMap { self.object($0.text, $0.format, $0.corners) }) }
            case .failed(let failure): print("No codes are found: \(failure)")
            case .ended: break
            }
        }, camera, wanted)
    }
    @MainActor private func object(_ text: String, _ format: String, _ corners: [[Double]]) -> AVMetadataObject? {
        let turn = SensorTurn(angle: Cameras.known?.angle ?? 0)
        let corners = corners.compactMap { $0.count == 2 ? turn.onSensor(CGPoint(x: $0[0], y: $0[1])) : nil }
        let object: AVMetadataMachineReadableCodeObject? = switch format {
        // A UPC-A is an EAN-13 that starts with 0.
        case "upc_a": .init(.ean13, "0" + text, corners)
        case "itf": .init(text.count == 14 && wanted.contains(.itf14) ? .itf14 : .interleaved2of5, text, corners)
        default: AVMetadataObject.ObjectType.names.first { $0.1 == format }.map { .init($0.0, text, corners) }
        }
        return object.flatMap { wanted.contains($0.type) && rectOfInterest.intersects($0.bounds) ? $0 : nil }
    }
    @MainActor private func tell(_ objects: [AVMetadataObject]) {
        guard let connection = connections.first else { return }
        nonisolated(unsafe) let told = (self, objects, connection)
        let tell: @Sendable () -> Void = { told.0.metadataObjectsDelegate?.metadataOutput(told.0, didOutput: told.1, from: told.2) }
        if let queue = metadataObjectsCallbackQueue { queue.async(execute: tell) } else { tell() }
    }
}
