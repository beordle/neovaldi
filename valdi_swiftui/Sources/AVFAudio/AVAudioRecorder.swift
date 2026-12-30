import Foundation
import HostServices

/// Writes what the microphone hears into a file of the app's. The user is asked the first time, by the browser.
///
/// Samples (`kAudioFormatLinearPCM`) go into .wav, .caf and .aif files, Apple Lossless into .caf and .m4a files, and AAC and Opus into .m4a and
/// .mp4 files, as far as the browser encodes them: some have no AAC. Then a file for it holds Opus, and `settings` and `format` say so.
open class AVAudioRecorder: NSObject, Sounding, @unchecked Sendable {
    private enum State { case idle, recording, paused, ending }
    public let url: URL
    private let kind: String, chosen: Settings
    private var isKept: Bool { url.path != "/dev/null" }
    private var state = State.idle, call: HostCall?, heardRate: Double?, length = 0.0
    /// Whether the microphone is there. Before that the page still asks the user, or waits for its time.
    private var isHearing = false
    private var levels: _Playback.Level?
    open weak var delegate: (any AVAudioRecorderDelegate)?
    open var isMeteringEnabled = false

    public init(url: URL, settings: [String: Any]) throws {
        var read = Settings(settings)
        let kinds = ["wav": "wav", "wave": "wav", "caf": "caf", "aif": "aiff", "aiff": "aiff", "m4a": "mp4", "mp4": "mp4", "m4b": "mp4"]
        // What has no name for its kind is one of Core Audio's files; so an app that only measures writes to /dev/null.
        guard url.isFileURL, let kind = url.pathExtension.isEmpty ? "caf" : kinds[url.pathExtension.lowercased()] else { throw fileError("typ?", "No recording is written into \(url.lastPathComponent)") }
        read.format = read.format ?? (kind == "mp4" ? kAudioFormatMPEG4AAC : kAudioFormatLinearPCM)
        read.channels = min(2, max(1, read.channels ?? 1))
        if kind == "wav" { read.isBigEndian = false } else if kind == "aiff" { read.isBigEndian = true }
        if read.format == kAudioFormatLinearPCM {
            guard (read.isFloat ? [32, 64] : [8, 16, 24, 32]).contains(read.bits) else { throw fileError("fmt?", "There are no samples of \(read.bits) bits") }
        }
        if read.format == kAudioFormatAppleLossless { read.bits = read.depth >= 32 ? 32 : read.depth > 16 ? 24 : 16 }
        func can(_ format: AudioFormatID) -> Bool {
            struct Answer: Decodable { let can: Bool }
            return onMainNow { (try? HostServices.now("recorder.can", ["kind": kind, "format": letters(format)])?.read(Answer.self))?.can ?? false }
        }
        if !can(read.format!) {
            guard read.format == kAudioFormatMPEG4AAC, can(kAudioFormatOpus) else { throw fileError("fmt?", "This browser writes no \(letters(read.format!)) into a file of the kind \(url.pathExtension)") }
            print("AVAudioRecorder: this browser does not encode AAC, so \(url.lastPathComponent) holds Opus")
            read.format = kAudioFormatOpus
        }
        (self.url, self.kind, chosen) = (url, kind, read)
    }
    public convenience init(url: URL, format: AVAudioFormat) throws { try self.init(url: url, settings: format.settings) }

    /// Makes the file, over one that is there.
    @discardableResult open func prepareToRecord() -> Bool { state != .idle || !isKept || FileManager.default.createFile(atPath: url.path, contents: nil) }
    @discardableResult open func record() -> Bool { start() }
    @discardableResult open func record(atTime time: TimeInterval) -> Bool { start(at: time) }
    @discardableResult open func record(forDuration duration: TimeInterval) -> Bool { start(for: duration) }
    @discardableResult open func record(atTime time: TimeInterval, forDuration duration: TimeInterval) -> Bool { start(at: time, for: duration) }
    private func start(at time: TimeInterval? = nil, for duration: TimeInterval? = nil) -> Bool {
        onMainNow {
            if state == .paused, let call {
                HostServices.tell("recorder.resume", ["recorder": call.number])
                state = .recording
                Sounds.set(self, isGoing: true)
                return true
            }
            guard state == .idle else { return state == .recording }
            // Nothing is heard by one that the user refused, or where there is no microphone.
            guard ["granted", "prompt"].contains(_CaptureAccess.microphone), prepareToRecord() else { return false }
            var values: [String: Any] = ["kind": kind, "format": letters(chosen.format!), "channels": chosen.channels!, "bits": chosen.bits, "isFloat": chosen.isFloat, "isBigEndian": chosen.isBigEndian]
            values["path"] = isKept ? url.path : nil
            values["rate"] = chosen.rate
            values["bitrate"] = chosen.bitrate
            values["seconds"] = duration
            values["delay"] = time.map { max(0, $0 - deviceCurrentTime) }
            (state, length, isHearing) = (.recording, 0, false)
            Sounds.set(self, isGoing: true)
            // It goes on until its file is whole, even if the app lets go of this once it stopped.
            var going: HostCall?
            going = HostServices.call("recorder.record", values) { [weak self] event in
                switch event {
                case .came(let answer):
                    struct Running: Decodable { let rate: Double }
                    self?.heardRate = (try? answer.read(Running.self))?.rate
                    self?.isHearing = true
                    return
                case .ended: self?.finish(nil)
                case .failed(let failure): self?.finish(failure)
                }
                going = nil
            }
            if state == .recording { call = going }
            return true
        }
    }
    @MainActor private func finish(_ failure: HostFailure?, isWhole: Bool = true) {
        if let call { length = Self.time(call) ?? length }
        (state, call) = (.idle, nil)
        Sounds.set(self, isGoing: false)
        if let failure { delegate?.audioRecorderEncodeErrorDidOccur(self, error: fileError("wht?", failure.message)) }
        delegate?.audioRecorderDidFinishRecording(self, successfully: isWhole && failure == nil)
    }
    @MainActor private static func time(_ call: HostCall) -> Double? { try? HostServices.now("recorder.time", ["recorder": call.number])?.read() }

    open func pause() {
        onMainNow {
            guard state == .recording, let call else { return }
            HostServices.tell("recorder.pause", ["recorder": call.number])
            state = .paused
            Sounds.set(self, isGoing: false)
        }
    }
    /// The file is there now; what a browser encodes is whole when the delegate hears of it.
    open func stop() {
        onMainNow {
            guard let call, state != .ending else { return }
            // One that has not begun has heard nothing.
            guard isHearing else {
                call.cancel()
                return finish(nil, isWhole: false)
            }
            length = Self.time(call) ?? length
            state = .ending
            Sounds.set(self, isGoing: false)
            HostServices.tell("recorder.finish", ["recorder": call.number])
        }
    }
    func silence() { stop() }
    deinit { if state != .ending { call?.cancel() } }
    open var isRecording: Bool { onMainNow { state == .recording } }
    /// Only of one that stands still.
    @discardableResult open func deleteRecording() -> Bool { onMainNow { state == .idle } && (try? FileManager.default.removeItem(at: url)) != nil }

    /// Of what is recorded; nothing when it stands still.
    open var currentTime: TimeInterval { onMainNow { state == .recording || state == .paused ? call.flatMap(Self.time) ?? 0 : 0 } }
    open var deviceCurrentTime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    open var format: AVAudioFormat { AVAudioFormat(settings) }
    /// As the file has it: the rate is that of the microphone if the browser gives it at no other.
    open var settings: [String: Any] {
        var settings: [String: Any] = [AVFormatIDKey: Int(chosen.format!), AVSampleRateKey: heardRate ?? chosen.rate ?? AVAudioSession.sharedInstance().sampleRate, AVNumberOfChannelsKey: chosen.channels!]
        if chosen.format == kAudioFormatLinearPCM { settings.merge([AVLinearPCMBitDepthKey: chosen.bits, AVLinearPCMIsFloatKey: chosen.isFloat, AVLinearPCMIsBigEndianKey: chosen.isBigEndian]) { $1 } }
        if chosen.format == kAudioFormatAppleLossless { settings[AVEncoderBitDepthHintKey] = chosen.bits } else if chosen.format != kAudioFormatLinearPCM { settings[AVEncoderBitRateKey] = chosen.bitrate }
        return settings
    }

    open func updateMeters() { levels = isMeteringEnabled ? onMainNow { state == .recording ? call.flatMap { try? HostServices.now("recorder.level", ["recorder": $0.number])?.read() } : nil } : nil }
    /// In decibels, from -160 for nothing to 0 for the loudest.
    open func averagePower(forChannel channelNumber: Int) -> Float { levels?.average.dropFirst(channelNumber).first ?? -160 }
    open func peakPower(forChannel channelNumber: Int) -> Float { levels?.peak.dropFirst(channelNumber).first ?? -160 }
}

public protocol AVAudioRecorderDelegate: NSObjectProtocol, Sendable {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool)
    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?)
}
extension AVAudioRecorderDelegate {
    public func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {}
    public func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?) {}
}
