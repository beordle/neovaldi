import Foundation
import HostServices

/// Whether the user lets the page see and hear them. The browser asks once for both, whichever module wants to know.
@MainActor public enum _CaptureAccess {
    private struct Known: Decodable {
        struct Microphone: Decodable { let id: String }
        let microphone: String, microphones: [Microphone]
    }
    private static var known: Known? { try? HostServices.now("camera.known")?.read() }
    static var hasMicrophone: Bool { known.map { $0.microphone != "unable" && !$0.microphones.isEmpty } ?? false }
    static var microphone: String { known?.microphone ?? "unable" }

    private static var waiting: [Bool: [(Bool) -> Void]] = [:]
    /// Asks the user once, however many want to know.
    public static func ask(microphone: Bool, _ done: @escaping (Bool) -> Void) {
        waiting[microphone, default: []].append(done)
        guard waiting[microphone]!.count == 1 else { return }
        HostServices.call("camera.ask", ["microphone": microphone]) { result in
            let isAllowed = (try? result.get().read(Bool.self)) ?? false
            waiting.removeValue(forKey: microphone)?.forEach { $0(isAllowed) }
        }
    }
    /// When the user is not being asked for the camera.
    public static func whenAnswered(_ work: @escaping () -> Void) { if waiting[false] != nil { waiting[false]!.append { _ in work() } } else { work() } }
}

open class AVAudioApplication: NSObject, @unchecked Sendable {
    public enum recordPermission: Int, Sendable { case undetermined = 0x756E6474, denied = 0x64656E79, granted = 0x67726E74 }
    public class var shared: AVAudioApplication { application }
    private static let application = AVAudioApplication()
    open var recordPermission: recordPermission {
        // One that can never be asked is one that is not given.
        switch onMainNow({ _CaptureAccess.microphone }) { case "granted": .granted; case "prompt": .undetermined; default: .denied }
    }
    /// The browser asks the user, unless they said already.
    open class func requestRecordPermission(completionHandler response: @escaping @Sendable (Bool) -> Void) { onMain { _CaptureAccess.ask(microphone: true, response) } }
    open class func requestRecordPermission() async -> Bool { await withCheckedContinuation { answer in requestRecordPermission { answer.resume(returning: $0) } } }
}
