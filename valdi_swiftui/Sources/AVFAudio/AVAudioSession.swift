import Foundation
import HostServices
#if os(WASI)
import RunLoops
#endif

/// What the sound of the app is for. A browser that asks for it is told; elsewhere it is as the browser has it for every page.
open class AVAudioSession: NSObject, @unchecked Sendable {
    public struct Category: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let ambient = Self(rawValue: "AVAudioSessionCategoryAmbient"), soloAmbient = Self(rawValue: "AVAudioSessionCategorySoloAmbient"), playback = Self(rawValue: "AVAudioSessionCategoryPlayback")
        public static let record = Self(rawValue: "AVAudioSessionCategoryRecord"), playAndRecord = Self(rawValue: "AVAudioSessionCategoryPlayAndRecord"), multiRoute = Self(rawValue: "AVAudioSessionCategoryMultiRoute")
    }
    public struct Mode: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let `default` = Self(rawValue: "AVAudioSessionModeDefault"), gameChat = Self(rawValue: "AVAudioSessionModeGameChat"), measurement = Self(rawValue: "AVAudioSessionModeMeasurement")
        public static let moviePlayback = Self(rawValue: "AVAudioSessionModeMoviePlayback"), spokenAudio = Self(rawValue: "AVAudioSessionModeSpokenAudio"), videoChat = Self(rawValue: "AVAudioSessionModeVideoChat")
        public static let videoRecording = Self(rawValue: "AVAudioSessionModeVideoRecording"), voiceChat = Self(rawValue: "AVAudioSessionModeVoiceChat"), voicePrompt = Self(rawValue: "AVAudioSessionModeVoicePrompt")
    }
    public struct CategoryOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let mixWithOthers = Self(rawValue: 1), duckOthers = Self(rawValue: 2), allowBluetoothHFP = Self(rawValue: 4), defaultToSpeaker = Self(rawValue: 8)
        public static let interruptSpokenAudioAndMixWithOthers = Self(rawValue: 17), allowBluetoothA2DP = Self(rawValue: 32), allowAirPlay = Self(rawValue: 64)
        @available(*, deprecated, renamed: "allowBluetoothHFP") public static var allowBluetooth: Self { .allowBluetoothHFP }
    }
    public struct SetActiveOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let notifyOthersOnDeactivation = Self(rawValue: 1)
    }
    public enum RouteSharingPolicy: UInt, Sendable { case `default` = 0, longFormAudio, independent, longFormVideo }
    public enum RecordPermission: UInt, Sendable { case undetermined = 0x756E6474, denied = 0x64656E79, granted = 0x67726E74 }
    public enum InterruptionType: UInt, Sendable { case ended = 0, began }
    public struct InterruptionOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let shouldResume = Self(rawValue: 1)
    }
    /// The codes of its errors.
    public enum ErrorCode: Int, Sendable { case none = 0, isBusy = 0x21616374, badParam = -50, resourceNotAvailable = 0x21726573 }

    private static let session = AVAudioSession()
    open class func sharedInstance() -> AVAudioSession { session }
    private struct Setting { var category = Category.soloAmbient, mode = Mode.default, options = CategoryOptions(), policy = RouteSharingPolicy.default }
    private let lock = NSLock()
    private var setting = Setting(), interruptions: HostCall?
    public override init() {
        super.init()
        onMain { [self] in
            interruptions = HostServices.call("sound.interruptions") { event in
                guard case .came(let answer) = event, let isTaken: Bool = try? answer.read() else { return }
                var info: [AnyHashable: Any] = [AVAudioSessionInterruptionTypeKey: (isTaken ? InterruptionType.began : .ended).rawValue]
                if !isTaken { info[AVAudioSessionInterruptionOptionKey] = InterruptionOptions.shouldResume.rawValue }
                NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: self, userInfo: info)
            }
        }
    }
    private func error(_ code: ErrorCode, _ reason: String) -> NSError { NSError(domain: NSOSStatusErrorDomain, code: code.rawValue, userInfo: [NSLocalizedDescriptionKey: reason]) }

    open var category: Category { lock.withLock { setting.category } }
    open var mode: Mode { lock.withLock { setting.mode } }
    open var categoryOptions: CategoryOptions { lock.withLock { setting.options } }
    open var routeSharingPolicy: RouteSharingPolicy { lock.withLock { setting.policy } }
    /// All but those that play on several devices at once.
    open var availableCategories: [Category] { [.ambient, .soloAmbient, .playback, .record, .playAndRecord] }
    open func setCategory(_ category: Category) throws { try setCategory(category, mode: .default, options: []) }
    open func setCategory(_ category: Category, options: CategoryOptions = []) throws { try setCategory(category, mode: mode, options: options) }
    open func setCategory(_ category: Category, mode: Mode, options: CategoryOptions = []) throws { try setCategory(category, mode: mode, policy: .default, options: options) }
    open func setCategory(_ category: Category, mode: Mode, policy: RouteSharingPolicy, options: CategoryOptions = []) throws {
        guard availableCategories.contains(category) else { throw error(.badParam, "A page has no sound of the category \(category.rawValue)") }
        lock.withLock { setting = Setting(category: category, mode: mode, options: options, policy: policy) }
        let kind = switch category {
        case .record, .playAndRecord: "play-and-record"
        case .ambient: "ambient"
        case .playback: options.contains(.duckOthers) ? "transient" : options.contains(.mixWithOthers) ? "ambient" : "playback"
        default: "transient-solo"
        }
        onMain { HostServices.tell("sound.setKind", ["kind": kind]) }
    }
    open func setMode(_ mode: Mode) throws { lock.withLock { setting.mode = mode } }

    /// A page has its sound when it plays. When the app gives it up, what still plays, records or speaks is stopped, and that is an error.
    open func setActive(_ active: Bool, options: SetActiveOptions = []) throws {
        if !active, onMainNow({ Sounds.silenceAll() }) { throw error(.isBusy, "Something was still playing or recording, and was stopped") }
    }

    open var isInputAvailable: Bool { onMainNow { _CaptureAccess.hasMicrophone } }
    /// Samples a second of the device.
    open var sampleRate: Double {
        struct Known: Decodable { let rate: Double }
        return onMainNow { (try? HostServices.now("sound.known")?.read(Known.self))?.rate ?? 48000 }
    }
    open var recordPermission: RecordPermission { RecordPermission(rawValue: UInt(AVAudioApplication.shared.recordPermission.rawValue))! }
    open func requestRecordPermission(_ response: @escaping @Sendable (Bool) -> Void) { AVAudioApplication.requestRecordPermission(completionHandler: response) }

    /// Another app took the sound, or gave it back, where the browser says so.
    public static let interruptionNotification = NSNotification.Name("AVAudioSessionInterruptionNotification")
}
public let AVAudioSessionInterruptionTypeKey = "AVAudioSessionInterruptionTypeKey", AVAudioSessionInterruptionOptionKey = "AVAudioSessionInterruptionOptionKey"
