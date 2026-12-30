@_exported import CoreMedia
@_exported import UIKit
import HostServices

public struct AVMediaType: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let video = Self("vide"), audio = Self("soun"), metadataObject = Self("mobj")
}
public struct AVFileType: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let jpg = Self("public.jpeg")
}
public struct AVVideoCodecType: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let jpeg = Self(rawValue: "jpeg"), hevc = Self(rawValue: "hvc1"), h264 = Self(rawValue: "avc1")
}
/// The key of the codec in the settings of a photo.
public let AVVideoCodecKey = "AVVideoCodecKey"

/// How a video is in its layer.
public struct AVLayerVideoGravity: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let resize = Self(rawValue: "AVLayerVideoGravityResize"), resizeAspect = Self(rawValue: "AVLayerVideoGravityResizeAspect")
    public static let resizeAspectFill = Self(rawValue: "AVLayerVideoGravityResizeAspectFill")
    var contents: CALayerContentsGravity { self == .resizeAspectFill ? .resizeAspectFill : self == .resize ? .resize : .resizeAspect }
}

/// What can go wrong with a camera.
public struct AVError: Error, Hashable, Sendable, LocalizedError, CustomNSError {
    public enum Code: Int, Sendable {
        case unknown = -11800, sessionNotRunning = -11803, noDataCaptured = -11805, sessionConfigurationChanged = -11806, deviceWasDisconnected = -11808, deviceNotConnected = -11814
        case deviceInUseByAnotherApplication = -11815, sessionWasInterrupted = -11818, torchLevelUnavailable = -11846, applicationIsNotAuthorizedToUseDevice = -11852
        case unsupportedOutputSettings = -11861, operationNotAllowed = -11862
        /// For `catch AVError.unknown`.
        public static func ~= (code: Self, error: any Error) -> Bool { (error as? AVError)?.code == code }
    }
    public let code: Code
    private let reason: String
    public init(_ code: Code) { self.init(code, "The operation could not be completed") }
    init(_ code: Code, _ reason: String) { (self.code, self.reason) = (code, reason) }
    /// Why the browser did not open a camera.
    init(_ failure: HostFailure) {
        let code: Code = switch failure.name {
        case "NotAllowedError", "SecurityError": .applicationIsNotAuthorizedToUseDevice
        case "NotFoundError", "OverconstrainedError": .deviceNotConnected
        case "NotReadableError": .deviceInUseByAnotherApplication
        case "InvalidStateError": .sessionNotRunning
        default: .unknown
        }
        self.init(code, failure.message)
    }
    public static var errorDomain: String { "AVFoundationErrorDomain" }
    public var errorCode: Int { code.rawValue }
    public var errorDescription: String? { reason }
    public static func == (a: Self, b: Self) -> Bool { a.code == b.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }
    public static var sessionNotRunning: Code { .sessionNotRunning }
    public static var deviceNotConnected: Code { .deviceNotConnected }
    public static var deviceWasDisconnected: Code { .deviceWasDisconnected }
    public static var deviceInUseByAnotherApplication: Code { .deviceInUseByAnotherApplication }
    public static var applicationIsNotAuthorizedToUseDevice: Code { .applicationIsNotAuthorizedToUseDevice }
    public static var torchLevelUnavailable: Code { .torchLevelUnavailable }
    public static var unsupportedOutputSettings: Code { .unsupportedOutputSettings }
    public static var unknown: Code { .unknown }
}

/// Apps use a session from any thread, and what it does is done on the main one.
func onMainNow<T>(_ work: @MainActor () -> T) -> T {
    withoutActuallyEscaping(work) { work in
        nonisolated(unsafe) let work = work
        nonisolated(unsafe) var result: T?
        nowOnMain { result = work() }
        return result!
    }
}

/// What the page says of its cameras.
@MainActor enum Cameras {
    struct Known: Decodable {
        struct Camera: Decodable {
            let id, name, facing: String, isBuiltIn: Bool, abilities: Abilities?
        }
        struct Microphone: Decodable { let id, name: String }
        let camera, microphone: String, angle: Int, codes: [String], cameras: [Camera], microphones: [Microphone]
    }
    struct Abilities: Decodable {
        let hasTorch: Bool, zoom: [Double]?, focusModes, exposureModes: [String], hasPoints: Bool, flashModes: [String]
    }
    static var known: Known? { try? HostServices.now("camera.known")?.read() }

    private static var listening: HostCall?
    /// From the first time that an app asks for a camera it hears of those that come and go.
    static func listen(_ changed: @escaping (Known) -> Void) {
        guard listening == nil else { return }
        listening = HostServices.call("camera.changes") { if case .came(let answer) = $0, let known = try? answer.read(Known.self) { changed(known) } }
    }

    /// Asks the user once, however many want to know.
    private static var waiting: [Bool: [(Bool) -> Void]] = [:]
    static func ask(microphone: Bool, _ done: @escaping (Bool) -> Void) {
        waiting[microphone, default: []].append(done)
        guard waiting[microphone]!.count == 1 else { return }
        HostServices.call("camera.ask", ["microphone": microphone]) { result in
            let isAllowed = (try? result.get().read(Bool.self)) ?? false
            waiting.removeValue(forKey: microphone)?.forEach { $0(isAllowed) }
        }
    }
    /// When the user is not being asked.
    static func whenAnswered(_ work: @escaping () -> Void) { if waiting[false] != nil { waiting[false]!.append { _ in work() } } else { work() } }
}

/// A point on the picture as it is seen, from the top left, and the same for the sensor, which counts from its own: held upright, it lies on its side.
struct SensorTurn {
    let angle: Int
    func seen(_ p: CGPoint) -> CGPoint {
        switch angle { case 90: CGPoint(x: 1 - p.y, y: p.x); case 180: CGPoint(x: 1 - p.x, y: 1 - p.y); case 270: CGPoint(x: p.y, y: 1 - p.x); default: p }
    }
    func onSensor(_ p: CGPoint) -> CGPoint {
        switch angle { case 90: CGPoint(x: p.y, y: 1 - p.x); case 180: CGPoint(x: 1 - p.x, y: 1 - p.y); case 270: CGPoint(x: 1 - p.y, y: p.x); default: p }
    }
    static func rect(_ rect: CGRect, _ convert: (CGPoint) -> CGPoint) -> CGRect { bounds([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)].map(convert)) }
    static func bounds(_ points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .zero }
        let (left, right) = points.reduce((first.x, first.x)) { (min($0.0, $1.x), max($0.1, $1.x)) }, (top, bottom) = points.reduce((first.y, first.y)) { (min($0.0, $1.y), max($0.1, $1.y)) }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
}
