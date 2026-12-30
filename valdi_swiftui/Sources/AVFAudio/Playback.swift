import Foundation
import HostServices

/// Something that the page's player plays, for as long as something refers to this. Apple's players are made of these.
@MainActor public final class _Playback {
    public struct State: Decodable {
        /// Why it is told: something is another than it was, or it ended, or jumped, or stands still for want of more, or was refused or stopped.
        public let what: String, isReady: Bool
        /// Nil for what goes on for ever.
        public let duration: Double?
        public let width, height: Double, loaded, seekable: [[Double]], isMoving, isRefused: Bool
    }
    public enum Event { case told(State), failed(HostFailure) }
    /// What the page plays: an address, a file of the app's, or its bytes.
    public enum Source {
        case url(URL), data(Data)
        public var values: [String: Any] { if case .url(let url) = self { url.isFileURL ? ["path": url.path] : ["url": url.absoluteString] } else { [:] } }
        public var content: Data { if case .data(let data) = self { data } else { Data() } }
    }

    private var call: HostCall!
    /// Where it was sent and is not yet.
    private var target: Double?, seeks = 0
    public private(set) var isMoving = false { didSet { if isMoving { _Playback.moving[ObjectIdentifier(self)] = Weak(playback: self) } else { _Playback.moving[ObjectIdentifier(self)] = nil } } }
    private var stopped: () -> Void

    /// `stopped` is called when the app says that it wants to be heard no more.
    public init(_ source: Source, _ settings: [String: Any] = [:], stopped: @escaping () -> Void, heard: @escaping (Event) -> Void) {
        self.stopped = stopped
        call = HostServices.call("player.open", source.values.merging(settings) { $1 }, content: source.content) { [weak self] event in
            guard let self else { return }
            switch event {
            case .came(let answer):
                guard let state = try? answer.read(State.self) else { return }
                isMoving = state.isMoving
                heard(.told(state))
            case .ended: isMoving = false
            case .failed(let failure):
                isMoving = false
                heard(.failed(failure))
            }
        }
    }
    deinit { onMain { [id = ObjectIdentifier(self)] in if _Playback.moving[id]?.playback == nil { _Playback.moving[id] = nil } } }

    private var me: [String: Any] { ["player": call.number] }
    public func set(_ settings: [String: Any]) { HostServices.tell("player.set", me.merging(settings) { $1 }) }
    /// Whether the browser lets it be heard yet; if not, it begins when the user touches the page.
    @discardableResult public func play(rate: Double, delay: Double = 0) -> Bool { (try? HostServices.now("player.play", me.merging(["rate": rate, "delay": delay]) { $1 })?.read()) ?? false }
    public func pause() {
        HostServices.tell("player.pause", me)
        isMoving = false
    }
    public func fade(to volume: Double, over seconds: Double) { HostServices.tell("player.fade", me.merging(["volume": volume, "seconds": seconds]) { $1 }) }
    public var time: Double { target ?? (try? HostServices.now("player.time", me)?.read()) ?? 0 }
    public func seek(to time: Double, isLoose: Bool = false, _ done: @escaping (Bool) -> Void = { _ in }) {
        (target, seeks) = (time, seeks + 1)
        HostServices.call("player.seek", me.merging(["time": time, "isLoose": isLoose]) { $1 }) { [weak self, seeks] result in
            if let self, self.seeks == seeks { target = nil }
            done((try? result.get()) != nil)
        }
    }
    struct Level: Decodable { let average, peak: [Float] }
    var level: Level? { try? HostServices.now("player.level", me)?.read() }
    /// Its pictures as they come, until the call ends.
    public func pictures(_ heard: @escaping (HostAnswer) -> Void) -> HostCall { HostServices.call("player.pictures", me) { if case .came(let answer) = $0 { heard(answer) } } }

    private struct Weak { weak var playback: _Playback? }
    private static var moving: [ObjectIdentifier: Weak] = [:]
    /// Whether anything was to be heard.
    static func stopAll() -> Bool {
        let all = moving.values.compactMap(\.playback)
        for playback in all {
            playback.pause()
            playback.stopped()
        }
        return !all.isEmpty
    }
}
