@_exported import AVFoundation
import HostServices
import SwiftUI

/// Shows what a player plays, with the controls of the system.
@MainActor @preconcurrency public struct VideoPlayer<VideoOverlay: View>: View {
    private let player: AVPlayer?, overlay: VideoOverlay
    /// The overlay stands over the video and under the controls.
    public init(player: AVPlayer?, @ViewBuilder videoOverlay: () -> VideoOverlay) { (self.player, overlay) = (player, videoOverlay()) }
    @State private var look = PlayerLook()
    public var body: some View { PlayerScreen(player: player, look: look, overlay: overlay) }
}
extension VideoPlayer where VideoOverlay == EmptyView {
    public init(player: AVPlayer?) { self.init(player: player) { EmptyView() } }
}

/// How a player is shown.
@MainActor @Observable final class PlayerLook {
    var gravity = AVLayerVideoGravity.resizeAspect
    var showsControls = true
    var isLinear = false
    var speeds = AVPlaybackSpeed.systemDefaultSpeeds
    var speed: AVPlaybackSpeed?
    var isFull = false
    var entersFull = false
    var exitsFull = false
    @ObservationIgnored weak var layer: AVPlayerLayer?
}

/// Shows the pictures of a player.
private struct Surface: UIViewRepresentable {
    final class Screen: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var video: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    let player: AVPlayer?, look: PlayerLook, gravity: AVLayerVideoGravity
    func makeUIView(context: Context) -> Screen {
        let screen = Screen()
        look.layer = screen.video
        return screen
    }
    func updateUIView(_ screen: Screen, context: Context) {
        screen.video.player = player
        screen.video.videoGravity = gravity
    }
    static func dismantleUIView(_ screen: Screen, coordinator: ()) { screen.video.player = nil }
}

/// What the controls say of a player.
@MainActor @Observable final class PlayerState {
    enum Phase { case none, waiting, ready, failed }
    private(set) var phase = Phase.none
    private(set) var isPlaying = false
    private(set) var isStalled = false
    private(set) var isMuted = false
    private(set) var isSeen = false
    private(set) var hasEnded = false
    private(set) var time = 0.0
    private(set) var duration: Double?
    /// Where the user has the slider.
    var scrubbed: Double?
    private struct Watch {
        var player: AVPlayer?, item: AVPlayerItem?, observations: [NSKeyValueObservation] = [], ofItem: [NSKeyValueObservation] = [], clock: Any?
        var goesOn = false, began: () -> Void = {}, ended: () -> Void = {}
    }
    @ObservationIgnored private var watch = Watch()
    private var player: AVPlayer? { watch.player }

    func follow(_ player: AVPlayer?, began: @escaping () -> Void, ended: @escaping () -> Void) {
        let isAnother = player !== self.player
        if isAnother { leave() }
        (watch.began, watch.ended) = (began, ended)
        guard isAnother else { return }
        watch.player = player
        guard let player else { return read() }
        watch.observations = [
            player.observe(\.timeControlStatus) { [weak self] _, _ in self?.later() }, player.observe(\.isMuted) { [weak self] _, _ in self?.later() }, player.observe(\.reasonForWaitingToPlay) { [weak self] _, _ in self?.later() },
            player.observe(\.currentItem) { [weak self] _, _ in self?.later() },
        ]
        watch.clock = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: nil) { [weak self] _ in self?.later() }
        read()
    }
    /// The player goes on without being looked at.
    func leave() {
        if let player, let clock = watch.clock { player.removeTimeObserver(clock) }
        (watch, scrubbed) = (Watch(), nil)
    }
    nonisolated private func later() { onMain { [weak self] in self?.read() } }
    private func read() {
        let new = player?.currentItem
        if new !== watch.item {
            watch.item = new
            watch.ofItem = new.map { item in [item.observe(\.status) { [weak self] _, _ in self?.later() }, item.observe(\.duration) { [weak self] _, _ in self?.later() }, item.observe(\.presentationSize) { [weak self] _, _ in self?.later() }] } ?? []
        }
        let item = new
        func set<T: Equatable>(_ path: ReferenceWritableKeyPath<PlayerState, T>, _ value: T) { if self[keyPath: path] != value { self[keyPath: path] = value } }
        set(\.phase, item.map { switch $0.status { case .unknown: .waiting; case .readyToPlay: .ready; case .failed: .failed } } ?? .none)
        set(\.duration, item.flatMap { $0.duration.isNumeric ? $0.duration.seconds : nil })
        set(\.isSeen, item.map { $0.presentationSize != .zero } ?? false)
        set(\.time, item?.currentTime().seconds ?? 0)
        set(\.isMuted, player?.isMuted ?? false)
        // One that waits for the user is one that they can start.
        let waits = player?.reasonForWaitingToPlay
        set(\.isStalled, waits == .toMinimizeStalls || waits == .evaluatingBufferingRate)
        let plays = player.map { $0.timeControlStatus != .paused && waits != ._userToTouchPage && waits != .noItemToPlay } ?? false
        let atEnd = duration.map { time >= $0 - 0.05 } ?? false
        let (starts, ends) = (plays && !isPlaying, !plays && atEnd && !hasEnded)
        set(\.isPlaying, plays)
        set(\.hasEnded, !plays && atEnd)
        if starts { watch.began() }
        if ends { watch.ended() }
    }

    func toggle(_ speed: Float?) {
        guard let player else { return }
        if isPlaying { return player.pause() }
        if hasEnded { player.seek(to: .zero) }
        if let speed { player.rate = speed } else { player.play() }
    }
    func skip(_ seconds: Double) { go(to: time + seconds) }
    func go(to time: Double) { player?.seek(to: CMTime(seconds: max(0, min(time, duration ?? time)), preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
    func mute() { player?.isMuted.toggle() }
    /// It stands still while the user looks for a place.
    func scrub(_ begins: Bool, _ speed: Float?) {
        guard let player else { return }
        if begins {
            watch.goesOn = isPlaying
            player.pause()
            scrubbed = scrubbed ?? time
        } else {
            if let scrubbed { go(to: scrubbed) }
            scrubbed = nil
            if watch.goesOn { player.rate = speed ?? player.defaultRate }
        }
    }
}

struct PlayerScreen<Overlay: View>: View {
    let player: AVPlayer?, look: PlayerLook, overlay: Overlay
    /// Over the whole screen, from a smaller one.
    var isCover = false
    @State private var state = PlayerState()
    @State private var showsControls = true
    @State private var touches = 0
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPresented) private var isPresented
    private var isChinese: Bool { locale.language.languageCode?.identifier == "zh" }
    /// Those of a sound stay: there is nothing under them.
    private var hides: Bool { state.isPlaying && state.isSeen && state.scrubbed == nil }
    private var isShown: Bool { showsControls || !hides }

    var body: some View {
        GeometryReader { place in
            ZStack {
                Color.black
                // One of two shows it: the smaller one waits.
                if !look.isFull || isCover {
                    Surface(player: player, look: look, gravity: look.gravity)
                    overlay
                }
                if look.showsControls || isCover {
                    Color.clear.contentShape(Rectangle()).onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { showsControls.toggle() }; touches += 1 }
                        .accessibilityLabel(isChinese ? "视频" : "Video").accessibilityHint(isChinese ? "显示或隐藏控件" : "Shows or hides the controls").accessibilityAddTraits(.isButton)
                    if isShown { controls(place).transition(.opacity) }
                }
            }
            .clipped()
        }
        .environment(\.colorScheme, .dark).tint(.white)
        .onAppear { follow() }
        .onChange(of: player.map(ObjectIdentifier.init)) { follow() }
        .onDisappear { state.leave() }
        .task(id: [hides ? 1 : 0, touches]) {
            guard hides, showsControls, (try? await Task.sleep(for: .seconds(3))) != nil else { return }
            withAnimation(.easeInOut(duration: 0.3)) { showsControls = false }
        }
        .fullScreenCover(isPresented: Binding { look.isFull && !isCover } set: { if !isCover { look.isFull = $0 } }) { PlayerScreen<Overlay>(player: player, look: look, overlay: overlay, isCover: true).ignoresSafeArea() }
    }
    private func follow() {
        state.follow(player) { if look.entersFull, !isCover { look.isFull = true } } ended: { if look.exitsFull { look.isFull = false } }
    }

    /// Whether it is all there is on the screen, and was put there: then it has a button to leave.
    private func isAlone(_ place: GeometryProxy) -> Bool {
        let frame = place.frame(in: .global), screen = UIScreen.main.bounds
        return isPresented && frame.width >= screen.width - 1 && frame.height >= screen.height - place.safeAreaInsets.top - place.safeAreaInsets.bottom - 1
    }
    @ViewBuilder private func controls(_ place: GeometryProxy) -> some View {
        let isSmall = place.size.height < 180, isAlone = isCover || isAlone(place)
        ZStack {
            Color.black.opacity(0.25).allowsHitTesting(false)
            HStack(spacing: isSmall ? 20 : 36) {
                if !look.isLinear, state.duration != nil { round("gobackward.10", isChinese ? "后退 10 秒" : "Skip Back 10 Seconds", isSmall ? 36 : 48) { state.skip(-10) } }
                switch state.phase {
                case .failed:
                    VStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle").font(.title2)
                        Text(isChinese ? "不能播放" : "This Cannot Be Played").font(.footnote)
                    }.foregroundStyle(.white).accessibilityElement(children: .combine)
                case .none: Image(systemName: "play.slash").font(.title).foregroundStyle(.white.opacity(0.6)).accessibilityLabel(isChinese ? "没有视频" : "No Video")
                case .waiting where !state.isPlaying, .ready, .waiting:
                    if state.isStalled { ProgressView().tint(.white).frame(width: isSmall ? 44 : 64, height: isSmall ? 44 : 64) } else {
                        round(state.isPlaying ? "pause.fill" : "play.fill", state.isPlaying ? (isChinese ? "暂停" : "Pause") : isChinese ? "播放" : "Play", isSmall ? 44 : 64) { state.toggle(look.speed?.rate) }
                    }
                }
                if !look.isLinear, state.duration != nil { round("goforward.10", isChinese ? "前进 10 秒" : "Skip Forward 10 Seconds", isSmall ? 36 : 48) { state.skip(10) } }
            }
            VStack(spacing: 0) {
                HStack {
                    if isAlone { round("xmark", isChinese ? "关闭" : "Close", 36) { if isCover { look.isFull = false } else { dismiss() } } } else {
                        round("arrow.up.left.and.arrow.down.right", isChinese ? "全屏" : "Full Screen", 36) { look.isFull = true }
                    }
                    Spacer()
                    round(state.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", state.isMuted ? (isChinese ? "取消静音" : "Unmute") : isChinese ? "静音" : "Mute", 36) { state.mute() }
                }
                Spacer(minLength: 0)
                if state.phase == .ready { timeline(isSmall) }
            }
            .padding(isSmall ? 8 : 12)
            .padding(isCover ? place.safeAreaInsets : EdgeInsets())
        }
        .foregroundStyle(.white)
    }
    @ViewBuilder private func timeline(_ isSmall: Bool) -> some View {
        HStack(spacing: 10) {
            if let duration = state.duration {
                let time = state.scrubbed ?? min(state.time, duration)
                Text(clock(time)).accessibilityLabel(isChinese ? "已播放 \(clock(time))" : "Elapsed \(clock(time))")
                if look.isLinear { ProgressView(value: time, total: max(duration, 0.01)) } else {
                    Slider(value: Binding { time } set: { state.scrubbed = $0; state.go(to: $0) }, in: 0...max(duration, 0.01)) { Text(isChinese ? "播放位置" : "Position") } onEditingChanged: { state.scrub($0, look.speed?.rate); touches += 1 }
                        .accessibilityValue(clock(time))
                }
                Text("-" + clock(duration - time)).accessibilityLabel(isChinese ? "剩余 \(clock(duration - time))" : "Remaining \(clock(duration - time))")
            } else {
                Text(isChinese ? "直播" : "LIVE").fontWeight(.semibold)
                Spacer()
            }
            if !look.speeds.isEmpty, !look.isLinear, !isSmall {
                Menu {
                    ForEach(look.speeds, id: \.rate) { speed in
                        Button { choose(speed) } label: { if speed.rate == (look.speed?.rate ?? 1) { Label(speed.localizedNumericName, systemImage: "checkmark") } else { Text(speed.localizedNumericName) } }
                    }
                } label: { Image(systemName: "gauge.with.dots.needle.50percent").frame(width: 32, height: 32).contentShape(Rectangle()) }
                    .accessibilityLabel(isChinese ? "播放速度" : "Playback Speed")
            }
        }
        .font(.caption.monospacedDigit()).padding(.horizontal, 12).frame(height: 40).background(.black.opacity(0.35), in: Capsule())
    }
    private func choose(_ speed: AVPlaybackSpeed) {
        look.speed = speed
        player?.defaultRate = speed.rate
        if state.isPlaying { player?.rate = speed.rate }
    }
    private func round(_ symbol: String, _ name: String, _ size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button { action(); touches += 1 } label: { Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold)).frame(width: size, height: size).background(.black.opacity(0.35), in: Circle()).contentShape(Circle()) }
            .buttonStyle(.plain).accessibilityLabel(name)
    }
    private func clock(_ seconds: Double) -> String {
        let all = Int(max(0, seconds).rounded(.down))
        return all >= 3600 ? String(format: "%d:%02d:%02d", all / 3600, all / 60 % 60, all % 60) : String(format: "%d:%02d", all / 60, all % 60)
    }
}
