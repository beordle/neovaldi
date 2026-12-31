import Foundation
import HostServices

/// Plays a sound of the app's, from a file or from memory.
///
/// A browser lets no page be heard that the user has not touched. What is played before begins with the first touch.
open class AVAudioPlayer: NSObject, @unchecked Sendable {
    private struct Sound: Decodable { let duration: Double, channels: Int, rate: Double, bits: Int, format: String }
    private let source: _Playback.Source, sound: Sound
    private var playback: _Playback?, isWanted = false, position = 0.0, loops = 0
    private var levels: _Playback.Level?
    private var knobs: (volume: Float, pan: Float, rate: Float) = (1, 0, 1)
    open weak var delegate: (any AVAudioPlayerDelegate)?
    public let url: URL?, data: Data?

    /// It fails for a file that is not there, that is no sound, or one that this browser does not play.
    public init(contentsOf url: URL) throws {
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else { throw fileError("wht?", "There is no sound at \(url.absoluteString); an audio player takes files") }
        (self.url, data, source, sound) = (url, nil, .url(url), try Self.look(.url(url)))
    }
    public init(data: Data) throws { (url, self.data, source, sound) = (nil, data, .data(data), try Self.look(.data(data))) }
    /// The file itself says what it is, so nothing depends on the hint.
    public convenience init(contentsOf url: URL, fileTypeHint utiString: String?) throws { try self.init(contentsOf: url) }
    public convenience init(data: Data, fileTypeHint utiString: String?) throws { try self.init(data: data) }
    private static func look(_ source: _Playback.Source) throws -> Sound {
        do { return try onMainNow { try HostServices.tryNow("player.sound", source.values, content: source.content).read() } } catch let failure as HostFailure {
            throw fileError(failure.name == "NotSupportedError" ? "fmt?" : failure.name == "NotFoundError" ? "wht?" : "typ?", failure.message)
        }
    }

    @MainActor private var ready: _Playback {
        if let playback { return playback }
        let made = _Playback(source, ["volume": Double(knobs.volume), "pan": Double(knobs.pan), "loops": loops, "isMeasured": isMeteringEnabled], stopped: { [weak self] in self?.isWanted = false }) { [weak self] in self?.hear($0) }
        if position > 0 { made.seek(to: position) }
        playback = made
        return made
    }
    @MainActor private func hear(_ event: _Playback.Event) {
        switch event {
        case .told(let state) where state.what == "ended":
            isWanted = false
            // Else it would go on from where it is sent.
            playback?.pause()
            playback?.seek(to: 0)
            delegate?.audioPlayerDidFinishPlaying(self, successfully: true)
        case .told(let state): if state.what == "stopped" { isWanted = false }
        case .failed(let failure):
            let wasWanted = isWanted
            (playback, isWanted) = (nil, false)
            delegate?.audioPlayerDecodeErrorDidOccur(self, error: fileError("typ?", failure.message))
            if wasWanted { delegate?.audioPlayerDidFinishPlaying(self, successfully: false) }
        }
    }

    @discardableResult open func prepareToPlay() -> Bool { onMainNow { _ = ready }; return true }
    @discardableResult open func play() -> Bool { start(after: 0) }
    /// By the clock of `deviceCurrentTime`, so that several begin together.
    @discardableResult open func play(atTime time: TimeInterval) -> Bool {
        let delay = time - deviceCurrentTime
        return delay > 0 && start(after: delay)
    }
    private func start(after delay: Double) -> Bool {
        onMainNow {
            isWanted = true
            ready.play(rate: enableRate ? Double(knobs.rate) : 1, delay: delay)
        }
        return true
    }
    open func pause() {
        onMainNow {
            isWanted = false
            playback?.pause()
        }
    }
    /// It stays where it is, and gives back what it had prepared.
    open func stop() {
        onMainNow {
            position = playback?.time ?? position
            (isWanted, playback) = (false, nil)
        }
    }
    open var isPlaying: Bool { onMainNow { isWanted } }

    open var volume: Float { get { knobs.volume } set { knobs.volume = newValue; set(["volume": Double(newValue)]) } }
    open func setVolume(_ volume: Float, fadeDuration duration: TimeInterval) {
        knobs.volume = volume
        onMainNow { duration > 0 ? playback?.fade(to: Double(volume), over: duration) : playback?.set(["volume": Double(volume)]) }
    }
    /// From -1, on the left, to 1.
    open var pan: Float { get { knobs.pan } set { knobs.pan = min(1, max(-1, newValue)); set(["pan": Double(knobs.pan)]) } }
    /// To be set before it is prepared, for a rate to be heard.
    open var enableRate = false
    open var rate: Float {
        get { knobs.rate }
        set {
            knobs.rate = min(2, max(0.5, newValue))
            onMainNow { if enableRate, isWanted { playback?.play(rate: Double(knobs.rate)) } }
        }
    }
    /// How often it is played again; one below zero for as long as it is not stopped.
    open var numberOfLoops: Int { get { loops } set { loops = newValue; set(["loops": newValue]) } }
    private func set(_ values: [String: Any]) { onMainNow { playback?.set(values) } }

    open var currentTime: TimeInterval {
        get { onMainNow { playback?.time ?? position } }
        set {
            onMainNow {
                position = min(max(0, newValue), duration)
                playback?.seek(to: position)
            }
        }
    }
    open var duration: TimeInterval { sound.duration }
    open var deviceCurrentTime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    open var numberOfChannels: Int { sound.channels }
    open var format: AVAudioFormat { AVAudioFormat(settings) }
    open var settings: [String: Any] {
        var settings: [String: Any] = [AVFormatIDKey: Int(number(sound.format)), AVSampleRateKey: sound.rate, AVNumberOfChannelsKey: sound.channels]
        if sound.format == "lpcm" { settings[AVLinearPCMBitDepthKey] = sound.bits }
        return settings
    }

    open var isMeteringEnabled = false { didSet { set(["isMeasured": isMeteringEnabled]) } }
    /// Takes what the two below give.
    open func updateMeters() { levels = isMeteringEnabled ? onMainNow { playback?.level } : nil }
    /// In decibels, from -160 for nothing to 0 for the loudest.
    open func averagePower(forChannel channelNumber: Int) -> Float { levels?.average.dropFirst(channelNumber).first ?? -160 }
    open func peakPower(forChannel channelNumber: Int) -> Float { levels?.peak.dropFirst(channelNumber).first ?? -160 }
}

@MainActor public protocol AVAudioPlayerDelegate: NSObjectProtocol {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool)
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?)
}
extension AVAudioPlayerDelegate {
    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {}
    public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {}
}
