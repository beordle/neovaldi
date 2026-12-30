import Foundation
import FoundationAdditions
import HostServices
#if os(WASI)
import Dispatch
import RunLoops
#endif

public enum AVPlayerAudiovisualBackgroundPlaybackPolicy: Int, Sendable { case automatic = 1, pauses, continuesIfPossible }

/// Plays an item with the player of the browser.
///
/// A browser lets no page be heard that the user has not touched. What is played before waits (`timeControlStatus`), and begins with the
/// first touch; what is muted plays at once.
open class AVPlayer: NSObject, _KeyValueObserved, @unchecked Sendable {
    public enum Status: Int, Sendable { case unknown = 0, readyToPlay, failed }
    public enum TimeControlStatus: Int, Sendable { case paused = 0, waitingToPlayAtSpecifiedRate, playing }
    public enum ActionAtItemEnd: Int, Sendable { case advance = 0, pause, none }
    public struct WaitingReason: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let toMinimizeStalls = Self(rawValue: "AVPlayerWaitingToMinimizeStallsReason"), evaluatingBufferingRate = Self(rawValue: "AVPlayerWaitingWhileEvaluatingBufferingRateReason")
        public static let noItemToPlay = Self(rawValue: "AVPlayerWaitingWithNoItemToPlayReason")
        /// The browser lets it be heard when the user touches the page. Apple's systems know no such reason.
        public static let _userToTouchPage = Self(rawValue: "WaitingForUserToTouchPage")
    }
    public struct RateDidChangeReason: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let setRateCalled = Self(rawValue: "AVPlayerRateDidChangeReasonSetRateCalled"), setRateFailed = Self(rawValue: "AVPlayerRateDidChangeReasonSetRateFailed")
        public static let audioSessionInterrupted = Self(rawValue: "AVPlayerRateDidChangeReasonAudioSessionInterrupted"), appBackgrounded = Self(rawValue: "AVPlayerRateDidChangeReasonAppBackgrounded")
    }
    public static let rateDidChangeNotification = NSNotification.Name("AVPlayerRateDidChangeNotification")
    public static let rateDidChangeReasonKey = "AVPlayerRateDidChangeReasonKey"

    /// What it plays, and what comes after.
    fileprivate(set) var queue: [AVPlayerItem] = []
    private var wanted: Float = 0, isAtEnd = false, wasReady = false
    private var isRefused = false, isMoving = false
    fileprivate var action = ActionAtItemEnd.pause
    private var layers: [ObjectIdentifier: () -> Void] = [:]
    private var observers: [ObjectIdentifier: Observer] = [:]

    public override init() {}
    public init(playerItem item: AVPlayerItem?) {
        super.init()
        if let item { onMainNow { put([item]) } }
    }
    public convenience init(url URL: URL) { self.init(playerItem: AVPlayerItem(url: URL)) }
    deinit {
        observers.values.forEach { $0.end() }
        onMain { [queue] in queue.forEach { $0.leave() } }
    }

    // MARK: What it plays

    open var currentItem: AVPlayerItem? { onMainNow { queue.first } }
    open func replaceCurrentItem(with item: AVPlayerItem?) {
        onMainNow {
            guard item !== queue.first || item == nil else { return }
            put((item.map { [$0] } ?? []) + queue.dropFirst())
        }
    }
    /// The first two are got: the next one is to begin without a pause.
    @MainActor fileprivate func put(_ items: [AVPlayerItem]) {
        let old = queue
        for item in old where !items.contains(where: { $0 === item }) { item.leave() }
        queue = items
        for item in items.prefix(2) { item.join(self) }
        guard old.first !== items.first else { return }
        (isAtEnd, isRefused, isMoving) = (false, false, false)
        _announce(\AVPlayer.currentItem)
        if items.first?.status == .readyToPlay { itemIsReady() }
        // What failed already will not begin.
        if items.first?.status == .failed { setRate(0, nil) } else if wanted != 0 { start() }
        announceState()
        layers.values.forEach { $0() }
        jumped()
    }
    @MainActor func itemIsReady() {
        wasReady = true
        _announce(\AVPlayer.status)
    }
    @MainActor func itemFailed(_ item: AVPlayerItem) {
        guard queue.first === item else { return }
        if action == .advance, queue.count > 1 { return put(Array(queue.dropFirst())) }
        if wanted != 0 { setRate(0, nil) }
        announceState()
    }
    open var status: Status { onMainNow { wasReady ? .readyToPlay : .unknown } }
    /// A player itself does not fail; an item does.
    open var error: (any Error)? { nil }

    // MARK: Whether it plays

    open func play() { rate = defaultRate }
    open func pause() { rate = 0 }
    open func playImmediately(atRate rate: Float) { self.rate = rate }
    /// How fast it is to play; 0 for one that stands still. No browser plays backwards.
    open var rate: Float {
        get { onMainNow { wanted } }
        set {
            onMainNow {
                guard newValue >= 0 else { return setRate(wanted, .setRateFailed) }
                setRate(newValue, .setRateCalled)
            }
        }
    }
    open var defaultRate: Float = 1 { didSet { onMainNow { _announce(\AVPlayer.defaultRate) } } }
    @MainActor private func setRate(_ rate: Float, _ reason: RateDidChangeReason?) {
        let isAnother = rate != wanted
        wanted = rate
        if rate == 0 { queue.first?.playback?.pause() } else { start() }
        if isAnother || reason == .setRateFailed {
            _announce(\AVPlayer.rate)
            NotificationCenter.default.post(name: Self.rateDidChangeNotification, object: self, userInfo: reason.map { [Self.rateDidChangeReasonKey: $0.rawValue] })
        }
        announceState()
        jumped()
    }
    @MainActor private func start() {
        isAtEnd = false
        queue.first?.playback?.play(rate: Double(wanted))
    }
    open var timeControlStatus: TimeControlStatus { onMainNow { wanted == 0 ? .paused : isMoving || isAtEnd ? .playing : .waitingToPlayAtSpecifiedRate } }
    open var reasonForWaitingToPlay: WaitingReason? {
        onMainNow {
            guard timeControlStatus == .waitingToPlayAtSpecifiedRate else { return nil }
            return queue.isEmpty ? .noItemToPlay : isRefused ? ._userToTouchPage : queue[0].status == .unknown ? .evaluatingBufferingRate : .toMinimizeStalls
        }
    }
    @MainActor private func announceState() {
        _announce(\AVPlayer.timeControlStatus)
        _announce(\AVPlayer.reasonForWaitingToPlay)
    }

    @MainActor func heard(_ state: _Playback.State, of item: AVPlayerItem) {
        guard item === queue.first else { return }
        (isMoving, isRefused) = (state.isMoving, state.isRefused)
        if state.isMoving { isAtEnd = false }
        switch state.what {
        case "ended":
            switch action {
            case .pause: setRate(0, nil)
            case .none: isAtEnd = true
            case .advance: put(Array(queue.dropFirst()))
            }
            item.post(AVPlayerItem.didPlayToEndTimeNotification)
        case "stopped": stopped(by: .audioSessionInterrupted)
        case "backgrounded": stopped(by: .appBackgrounded)
        default: break
        }
        announceState()
        jumped()
    }
    @MainActor func stopped(by reason: RateDidChangeReason?) { if wanted != 0 { setRate(0, reason) } }
    open var actionAtItemEnd: ActionAtItemEnd {
        get { action }
        set {
            precondition(newValue != .advance || self is AVQueuePlayer, "Only an AVQueuePlayer has another item to go to")
            action = newValue
            onMainNow { _announce(\AVPlayer.actionAtItemEnd) }
        }
    }

    // MARK: How it is heard and seen

    open var volume: Float = 1 { didSet { onMainNow { changeSound(\.volume, ["volume": Double(volume)]) } } }
    open var isMuted = false { didSet { onMainNow { changeSound(\.isMuted, ["isMuted": isMuted]) } } }
    /// The screen stays on while a video of this is seen.
    open var preventsDisplaySleepDuringVideoPlayback = true { didSet { onMainNow { changeSound(\.preventsDisplaySleepDuringVideoPlayback, ["staysAwake": preventsDisplaySleepDuringVideoPlayback]) } } }
    /// A video that is seen stops when the page is not, unless it is to go on; a sound goes on.
    open var audiovisualBackgroundPlaybackPolicy = AVPlayerAudiovisualBackgroundPlaybackPolicy.automatic {
        didSet { onMainNow { changeSound(\.audiovisualBackgroundPlaybackPolicy, ["background": background]) } }
    }
    private var background: String { switch audiovisualBackgroundPlaybackPolicy { case .automatic: "automatic"; case .pauses: "pauses"; case .continuesIfPossible: "continues" } }
    @MainActor private func changeSound(_ path: PartialKeyPath<AVPlayer>, _ values: [String: Any]) {
        queue.forEach { $0.playback?.set(values) }
        _announce(path)
    }
    @MainActor var sound: [String: Any] { ["volume": Double(volume), "isMuted": isMuted, "staysAwake": preventsDisplaySleepDuringVideoPlayback, "background": background] }
    /// Told when there is another item.
    @MainActor func watch(_ layer: AnyObject, _ changed: (() -> Void)?) { layers[ObjectIdentifier(layer)] = changed }
    @MainActor func forget(_ layer: ObjectIdentifier) { layers[layer] = nil }

    // MARK: Its time

    open func currentTime() -> CMTime { currentItem?.currentTime() ?? .zero }
    open func seek(to time: CMTime) { currentItem?.seek(to: time) }
    open func seek(to time: CMTime, completionHandler: @escaping @Sendable (Bool) -> Void) { if let item = currentItem { item.seek(to: time, completionHandler: completionHandler) } else { completionHandler(false) } }
    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime) { currentItem?.seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter) }
    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime, completionHandler: @escaping @Sendable (Bool) -> Void) {
        if let item = currentItem { item.seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter, completionHandler: completionHandler) } else { completionHandler(false) }
    }
    @discardableResult open func seek(to time: CMTime) async -> Bool { await currentItem?.seek(to: time) ?? false }
    @discardableResult open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime) async -> Bool { await currentItem?.seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter) ?? false }

    /// The block is called each time that so much of the item was played, and when it starts, stops or jumps, for as long as what this gives is there and not removed.
    open func addPeriodicTimeObserver(forInterval interval: CMTime, queue: DispatchQueue?, using block: @escaping @Sendable (CMTime) -> Void) -> Any {
        observe(Periodic(max(interval.isNumeric ? interval.seconds : 0, 1 / 120)), queue, block)
    }
    /// The block is called each time that one of the times is played.
    open func addBoundaryTimeObserver(forTimes times: [NSValue], queue: DispatchQueue?, using block: @escaping @Sendable () -> Void) -> Any {
        observe(Boundaries(times.map(\.timeValue).filter(\.isNumeric).map(\.seconds).sorted()), queue) { _ in block() }
    }
    private func observe(_ times: any ObservedTimes, _ queue: DispatchQueue?, _ block: @escaping @Sendable (CMTime) -> Void) -> Any {
        let observer = Observer(times, self) { time in if let queue { queue.async { block(time) } } else { block(time) } }
        onMainNow {
            observers[ObjectIdentifier(observer)] = observer
            observer.jumped()
        }
        return observer
    }
    open func removeTimeObserver(_ observer: Any) {
        guard let observer = observer as? Observer else { return }
        onMainNow { observers.removeValue(forKey: ObjectIdentifier(observer)) }?.end()
    }
    /// It is somewhere else, or goes on, or stands still.
    @MainActor func jumped() { observers.values.forEach { $0.jumped() } }
    @MainActor fileprivate var moves: Bool { isMoving && wanted > 0 }
}

// MARK: Times that are waited for

private protocol ObservedTimes: Sendable {
    /// The next one after a time.
    func after(_ time: Double) -> Double?
    /// Whether it is also told when the time is another, or stands still.
    var tellsJumps: Bool { get }
}
private struct Periodic: ObservedTimes {
    let interval: Double
    init(_ interval: Double) { self.interval = interval }
    func after(_ time: Double) -> Double? { ((time / interval + 1e-6).rounded(.down) + 1) * interval }
    var tellsJumps: Bool { true }
}
private struct Boundaries: ObservedTimes {
    let times: [Double]
    init(_ times: [Double]) { self.times = times }
    func after(_ time: Double) -> Double? { times.first { $0 > time } }
    var tellsJumps: Bool { false }
}
private final class Observer: @unchecked Sendable {
    private let times: any ObservedTimes, tell: (CMTime) -> Void
    private weak var player: AVPlayer?
    private var task: Task<Void, Never>?, state: (time: Double, moves: Bool)?
    init(_ times: any ObservedTimes, _ player: AVPlayer, _ tell: @escaping (CMTime) -> Void) { (self.times, self.player, self.tell) = (times, player, tell) }
    func end() { task?.cancel() }

    @MainActor func jumped() {
        guard let player else { return }
        let time = player.currentItem?.seconds ?? 0, moves = player.moves
        if times.tellsJumps, state == nil || state!.moves != moves || abs(state!.time - time) > 0.001 && !moves || moves && time < state!.time { tell(CMTime(seconds: time)) }
        state = (time, moves)
        task?.cancel()
        guard moves else { return }
        task = Task { @MainActor [weak self] in
            var from = time
            while let self, let next = times.after(from) {
                repeat {
                    guard let player = self.player, player.moves else { return }
                    let left = next - (player.currentItem?.seconds ?? 0)
                    guard left > 0.002 else { break }
                    try? await Task.sleep(for: .seconds(max(0.004, min(left / Double(max(player.rate, 0.01)), 1))))
                    if Task.isCancelled { return }
                } while true
                let time = self.player?.currentItem?.seconds ?? next
                state = (time, true)
                tell(CMTime(seconds: time))
                // Those that it was too late for are left out.
                from = times.tellsJumps ? max(next, time) : next
            }
        }
    }
}

// MARK: Several

/// Plays one item after the other. Each one is gone from it when it was played.
open class AVQueuePlayer: AVPlayer, @unchecked Sendable {
    public override init() {
        super.init()
        action = .advance
    }
    public override init(playerItem item: AVPlayerItem?) {
        super.init(playerItem: item)
        action = .advance
    }
    public init(items: [AVPlayerItem]) {
        super.init()
        action = .advance
        onMainNow { put(items) }
    }
    open func items() -> [AVPlayerItem] { onMainNow { queue } }
    open func advanceToNextItem() { onMainNow { put(Array(queue.dropFirst())) } }
    open func canInsert(_ item: AVPlayerItem, after afterItem: AVPlayerItem?) -> Bool {
        onMainNow { item.player == nil && !queue.contains { $0 === item } && (afterItem == nil || queue.contains { $0 === afterItem }) }
    }
    /// At the end if after none.
    open func insert(_ item: AVPlayerItem, after afterItem: AVPlayerItem?) {
        onMainNow {
            precondition(canInsert(item, after: afterItem), "An item cannot be put into a queue twice, nor after one that is not in it")
            var items = queue
            items.insert(item, at: afterItem.flatMap { after in items.firstIndex { $0 === after } }.map { $0 + 1 } ?? items.count)
            put(items)
        }
    }
    open func remove(_ item: AVPlayerItem) { onMainNow { put(queue.filter { $0 !== item }) } }
    open func removeAllItems() { onMainNow { put([]) } }
}

/// Has a queue play the same again and again, by putting copies of it into the queue in turn.
open class AVPlayerLooper: NSObject, _KeyValueObserved, @unchecked Sendable {
    public enum Status: Int, Sendable { case unknown = 0, ready, failed, cancelled }
    public enum ItemOrdering: Int, Sendable { case loopingItemsPrecedeExistingItems = 0, loopingItemsFollowExistingItems }
    private weak var player: AVQueuePlayer?
    private let start: CMTime
    private var isOver = false, watches: [NSObjectProtocol] = [], observation: NSKeyValueObservation?
    /// The copies that it plays in turn.
    public private(set) var loopingPlayerItems: [AVPlayerItem] = []
    /// How often it was played to its end.
    public private(set) var loopCount = 0

    /// An invalid range is for all of it.
    public init(player: AVQueuePlayer, templateItem itemToLoop: AVPlayerItem, timeRange loopRange: CMTimeRange = .invalid, existingItemsOrdering itemOrdering: ItemOrdering = .loopingItemsPrecedeExistingItems) {
        self.player = player
        let hasRange = loopRange.isValid && !loopRange.isEmpty
        start = hasRange ? loopRange.start : .zero
        super.init()
        loopingPlayerItems = (0..<2).map { _ in
            let item = itemToLoop.copy() as! AVPlayerItem
            if hasRange, loopRange.end.isNumeric { item.forwardPlaybackEndTime = loopRange.end }
            return item
        }
        onMainNow {
            for item in loopingPlayerItems {
                if start != .zero { item.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero) }
                watches.append(NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: nil) { [weak self] _ in onMain { self?.ended(item) } })
            }
            let others = player.queue
            player.put(itemOrdering == .loopingItemsPrecedeExistingItems ? loopingPlayerItems + others : others + loopingPlayerItems)
            observation = loopingPlayerItems[0].observe(\.status) { [weak self] _, _ in self?._announce(\AVPlayerLooper.status) }
        }
    }
    deinit { watches.forEach(NotificationCenter.default.removeObserver) }
    open var status: Status { onMainNow { isOver ? .cancelled : loopingPlayerItems[0].status == .failed ? .failed : loopingPlayerItems[0].status == .readyToPlay ? .ready : .unknown } }
    open var error: (any Error)? { loopingPlayerItems[0].error }

    @MainActor private func ended(_ item: AVPlayerItem) {
        guard !isOver, let player else { return }
        loopCount += 1
        _announce(\AVPlayerLooper.loopCount)
        item.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero)
        // A queue that is told to stay with an item has it still.
        guard let other = loopingPlayerItems.first(where: { $0 !== item }), player.canInsert(item, after: other) else { return }
        player.insert(item, after: other)
    }
    /// What is played is played to its end, and what else is in the queue comes after it.
    open func disableLooping() {
        onMainNow {
            guard !isOver else { return }
            isOver = true
            if let player { player.put(player.queue.filter { item in item === player.queue.first || !loopingPlayerItems.contains { $0 === item } }) }
            _announce(\AVPlayerLooper.status)
        }
    }
}
