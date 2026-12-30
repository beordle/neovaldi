import Foundation
import FoundationAdditions
import HostServices
#if os(WASI)
import RunLoops
#endif

public struct AVAudioTimePitchAlgorithm: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let timeDomain = Self(rawValue: "TimeDomain"), spectral = Self(rawValue: "Spectral"), varispeed = Self(rawValue: "Varispeed")
}

/// An asset while it is played: where it stands, and what is there of it. The browser gets it once a player has it.
open class AVPlayerItem: NSObject, NSCopying, _KeyValueObserved, @unchecked Sendable {
    public enum Status: Int, Sendable { case unknown = 0, readyToPlay, failed }
    public let asset: AVAsset
    public init(asset: AVAsset) { self.asset = asset }
    public convenience init(url URL: URL) { self.init(asset: AVURLAsset(url: URL, options: nil)) }

    @MainActor private(set) var playback: _Playback?
    /// The one that has it. An item is never in two.
    @MainActor private(set) weak var player: AVPlayer?
    /// Where it was sent before there was anything to be sent.
    private var position = 0.0, state: _Playback.State?, failure: AVError?
    private var seeks = 0, waiting: [(Int, (Bool) -> Void)] = []

    open var status: Status { onMainNow { failure != nil ? .failed : state?.isReady == true ? .readyToPlay : .unknown } }
    open var error: (any Error)? { onMainNow { failure } }
    /// Indefinite until it is known, and for what goes on for ever.
    open var duration: CMTime { onMainNow { state?.duration.map { CMTime(seconds: $0) } ?? .indefinite } }
    /// Zero until it is known, and for a sound.
    open var presentationSize: CGSize { onMainNow { CGSize(width: state?.width ?? 0, height: state?.height ?? 0) } }
    open var loadedTimeRanges: [NSValue] { onMainNow { ranges(state?.loaded) } }
    open var seekableTimeRanges: [NSValue] { onMainNow { ranges(state?.seekable) } }
    private func ranges(_ ranges: [[Double]]?) -> [NSValue] { (ranges ?? []).map { NSValue(timeRange: CMTimeRange(start: CMTime(seconds: $0[0]), end: CMTime(seconds: $0[1]))) } }
    /// How far it can go on from where it stands with what is there.
    @MainActor private var ahead: Double {
        let time = seconds
        return state?.loaded.first { $0[0] <= time + 0.1 && time < $0[1] }.map { $0[1] - time } ?? 0
    }
    @MainActor private var isWhole: Bool { state?.duration.map { seconds + ahead >= $0 - 0.1 } ?? false }
    open var isPlaybackLikelyToKeepUp: Bool { onMainNow { status == .readyToPlay && (ahead > 3 || isWhole) } }
    open var isPlaybackBufferEmpty: Bool { onMainNow { ahead < 0.05 && !isWhole } }
    /// Slower than it is, and up to sixteen times as fast; no browser plays backwards.
    open var canPlaySlowForward: Bool { status == .readyToPlay }
    open var canPlayFastForward: Bool { status == .readyToPlay }
    open var canPlayReverse: Bool { false }
    open var canPlayFastReverse: Bool { false }
    open var canPlaySlowReverse: Bool { false }

    /// Where it ends instead of its own end.
    open var forwardPlaybackEndTime = CMTime.invalid { didSet { onMainNow { playback?.set(["end": end]) } } }
    private var end: Any { forwardPlaybackEndTime.isNumeric ? forwardPlaybackEndTime.seconds : NSNull() }
    /// Only for what is played at another rate: whether its pitch stays.
    open var audioTimePitchAlgorithm = AVAudioTimePitchAlgorithm.timeDomain { didSet { onMainNow { playback?.set(["keepsPitch": keepsPitch]) } } }
    private var keepsPitch: Bool { audioTimePitchAlgorithm != .varispeed }

    // MARK: Its player

    @MainActor func join(_ player: AVPlayer) {
        precondition(self.player == nil || self.player === player, "An AVPlayerItem cannot be associated with more than one instance of AVPlayer")
        guard self.player == nil else { return }
        self.player = player
        guard playback == nil else { return playback!.set(player.sound) }
        playback = _Playback(asset.source, player.sound.merging(["end": end, "keepsPitch": keepsPitch]) { $1 }, stopped: { [weak self] in self?.player?.stopped(by: nil) }) { [weak self] in self?.hear($0) }
        if position > 0 { playback!.seek(to: position) }
    }
    /// It stays where it is, and has what it had.
    @MainActor func leave() {
        playback?.pause()
        player = nil
    }
    @MainActor private func hear(_ event: _Playback.Event) {
        let was = (status, player?.timeControlStatus)
        switch event {
        case .told(let state):
            self.state = state
            announce()
            if was.0 != status { player?.itemIsReady() }
            player?.heard(state, of: self)
            if state.what == "stalled" { post(Self.playbackStalledNotification) }
            if state.what == "jumped" { post(Self.timeJumpedNotification) }
        case .failed(let failure):
            self.failure = AVError(playing: failure)
            announce()
            for (_, done) in take({ _ in true }) { done(false) }
            player?.itemFailed(self)
            if was.0 == .readyToPlay { post(Self.failedToPlayToEndTimeNotification, [AVPlayerItemFailedToPlayToEndTimeErrorKey: self.failure!]) }
        }
    }
    @MainActor private func announce() {
        for path in [\AVPlayerItem.status, \.error, \.duration, \.presentationSize, \.loadedTimeRanges, \.seekableTimeRanges, \.isPlaybackLikelyToKeepUp, \.isPlaybackBufferEmpty] as [PartialKeyPath<AVPlayerItem>] { _announce(path) }
    }
    func post(_ name: NSNotification.Name, _ info: [AnyHashable: Any]? = nil) { NotificationCenter.default.post(name: name, object: self, userInfo: info) }

    // MARK: Its time

    @MainActor var seconds: Double { playback?.time ?? position }
    open func currentTime() -> CMTime { onMainNow { CMTime(seconds: seconds) } }
    /// The handler is told whether it got there: one that is sent somewhere else on the way does not.
    open func seek(to time: CMTime, completionHandler: (@Sendable (Bool) -> Void)? = nil) { seek(to: time, toleranceBefore: .positiveInfinity, toleranceAfter: .positiveInfinity, completionHandler: completionHandler) }
    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime, completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        onMain { [self] in
            guard !time.isIndefinite, time.isValid, failure == nil else { completionHandler?(false); return }
            cancelSeeks()
            seeks += 1
            let number = seeks
            if let completionHandler { waiting.append((number, completionHandler)) }
            position = max(0, min(time.seconds, state?.duration ?? .greatestFiniteMagnitude))
            guard let playback else {
                for (_, done) in take({ $0 == number }) { done(true) }
                return
            }
            // Where it is easy for the browser, if any place will do.
            playback.seek(to: position, isLoose: toleranceBefore > .zero && toleranceAfter > .zero) { [weak self] isThere in
                guard let self else { return }
                for (_, done) in take({ $0 == number }) { done(isThere) }
            }
            player?.jumped()
        }
    }
    open func seek(to time: CMTime) async -> Bool { await withCheckedContinuation { done in seek(to: time) { done.resume(returning: $0) } } }
    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime) async -> Bool {
        await withCheckedContinuation { done in seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter) { done.resume(returning: $0) } }
    }
    private func take(_ which: (Int) -> Bool) -> [(Int, (Bool) -> Void)] {
        let taken = waiting.filter { which($0.0) }
        waiting.removeAll { which($0.0) }
        return taken
    }
    @MainActor private func cancelSeeks() { for (_, done) in take({ _ in true }) { done(false) } }
    open func cancelPendingSeeks() { onMainNow { cancelSeeks() } }

    /// Another one of the same, from the beginning.
    open func copy(with zone: NSZone? = nil) -> Any {
        let item = AVPlayerItem(asset: asset)
        (item.forwardPlaybackEndTime, item.audioTimePitchAlgorithm) = (forwardPlaybackEndTime, audioTimePitchAlgorithm)
        return item
    }

    public static let didPlayToEndTimeNotification = NSNotification.Name("AVPlayerItemDidPlayToEndTimeNotification"), failedToPlayToEndTimeNotification = NSNotification.Name("AVPlayerItemFailedToPlayToEndTimeNotification")
    public static let timeJumpedNotification = NSNotification.Name("AVPlayerItemTimeJumpedNotification"), playbackStalledNotification = NSNotification.Name("AVPlayerItemPlaybackStalledNotification")
}
public let AVPlayerItemFailedToPlayToEndTimeErrorKey = "AVPlayerItemFailedToPlayToEndTimeErrorKey"
extension NSNotification.Name {
    public static let AVPlayerItemDidPlayToEndTime = AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItemFailedToPlayToEndTime = AVPlayerItem.failedToPlayToEndTimeNotification
    public static let AVPlayerItemTimeJumped = AVPlayerItem.timeJumpedNotification, AVPlayerItemPlaybackStalled = AVPlayerItem.playbackStalledNotification
}
