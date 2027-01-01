import AVFoundation
import Combine
import Foundation
import FoundationAdditions
import HostServices
import Testing

/// What the page tells of something that it plays.
private func state(_ what: String = "changed", duration: Double? = 10, size: (Int, Int) = (320, 180), loaded: Double = 10, moves: Bool = false, refused: Bool = false) -> [String: Any] {
    ["what": what, "isReady": true, "duration": duration as Any? ?? NSNull(), "width": size.0, "height": size.1, "loaded": [[0, loaded]], "seekable": [[0, loaded]], "isMoving": moves, "isRefused": refused]
}
private func seconds(_ value: Double) -> CMTime { CMTime(seconds: value, preferredTimescale: 600) }
@MainActor private final class Clock {
    var time = 0.0
    func page() -> FakePage {
        let page = FakePage()
        page.known["player.time"] = { self.time }
        page.known["player.play"] = { true }
        return page
    }
}
private let film = URL(string: "https://example.com/film.mp4")!

extension SystemModules {
    @MainActor @Suite struct PlayerTests {
        @Test func anItemIsGotWhenAPlayerHasIt() {
            let clock = Clock(), page = clock.page(), item = AVPlayerItem(url: film)
            #expect(item.status == .unknown && item.duration.isIndefinite && page.calls.isEmpty)
            let player = AVPlayer(playerItem: item)
            var heard: [AVPlayerItem.Status] = [], sizes: [CGSize] = []
            let watches = [item.observe(\.status, options: [.initial, .new]) { _, change in heard.append(change.newValue!) }, item.observe(\.presentationSize) { item, _ in sizes.append(item.presentationSize) }]
            let values = page.asked("player.open")[0].values
            #expect(values["url"] as? String == film.absoluteString && values["volume"] as? Double == 1 && values["isMuted"] as? Bool == false && values["end"] is NSNull)
            page.tell("player.open", state(loaded: 4))
            page.tell("player.open", state(loaded: 8))
            #expect(heard == [.unknown, .readyToPlay] && sizes == [CGSize(width: 320, height: 180)] && item.duration == seconds(10) && player.status == .readyToPlay)
            #expect(item.loadedTimeRanges.map(\.timeRangeValue.end.seconds) == [8] && item.isPlaybackLikelyToKeepUp && !item.isPlaybackBufferEmpty)
            withExtendedLifetime(watches) {}
        }
        @Test func aLiveOneGoesOnForEver() {
            let page = Clock().page(), player = AVPlayer(url: film)
            page.tell("player.open", state(duration: nil))
            #expect(player.currentItem!.duration.isIndefinite && player.currentItem!.status == .readyToPlay)
        }
        @Test func playingWaitsUntilItMoves() {
            let page = Clock().page(), player = AVPlayer(url: film)
            var states: [AVPlayer.TimeControlStatus] = [], reasons: [String] = []
            let watch = player.publisher(for: \.timeControlStatus).sink { states.append($0) }
            let listener = NotificationCenter.default.addObserver(forName: AVPlayer.rateDidChangeNotification, object: player, queue: nil) { reasons.append($0.userInfo?[AVPlayer.rateDidChangeReasonKey] as? String ?? "") }
            #expect(player.timeControlStatus == .paused && player.reasonForWaitingToPlay == nil)
            player.play()
            #expect(player.rate == 1 && player.reasonForWaitingToPlay == .evaluatingBufferingRate)
            page.tell("player.open", state())
            #expect(player.reasonForWaitingToPlay == .toMinimizeStalls)
            page.tell("player.open", state(moves: true))
            #expect(player.timeControlStatus == .playing && player.reasonForWaitingToPlay == nil)
            player.pause()
            #expect(states == [.paused, .waitingToPlayAtSpecifiedRate, .playing, .paused] && reasons == [AVPlayer.RateDidChangeReason.setRateCalled.rawValue, AVPlayer.RateDidChangeReason.setRateCalled.rawValue])
            #expect(page.asked("player.play").count == 1 && page.asked("player.pause").count == 1)
            NotificationCenter.default.removeObserver(listener)
            watch.cancel()
        }
        @Test func aBrowserThatWantsATouchIsWaitedFor() {
            let page = Clock().page(), player = AVPlayer(url: film)
            page.tell("player.open", state())
            player.play()
            page.tell("player.open", state("refused", refused: true))
            #expect(player.timeControlStatus == .waitingToPlayAtSpecifiedRate && player.reasonForWaitingToPlay == ._userToTouchPage && player.rate == 1)
            page.tell("player.open", state(moves: true))
            #expect(player.timeControlStatus == .playing)
        }
        @Test func aPlayerWithoutAnItemWaitsForOne() {
            let page = Clock().page(), player = AVPlayer()
            #expect(player.currentItem == nil && player.currentTime() == .zero)
            player.play()
            #expect(player.reasonForWaitingToPlay == .noItemToPlay)
            var items: [AVPlayerItem?] = []
            let watch = player.observe(\.currentItem) { player, _ in items.append(player.currentItem) }
            let item = AVPlayerItem(url: film)
            player.replaceCurrentItem(with: item)
            #expect(items.count == 1 && items[0] === item && page.asked("player.play").count == 1)
            player.replaceCurrentItem(with: nil)
            #expect(player.currentItem == nil && page.asked("player.pause").count == 1)
            // It can go to another player now.
            let other = AVPlayer(playerItem: item)
            #expect(other.currentItem === item && page.asked("player.open").count == 1)
            withExtendedLifetime(watch) {}
        }
        @Test func ratesAndSoundGoToThePage() {
            let page = Clock().page(), player = AVPlayer(url: film)
            player.defaultRate = 1.5
            player.play()
            #expect(player.rate == 1.5 && page.asked("player.play")[0].values["rate"] as? Double == 1.5)
            player.rate = -1
            #expect(player.rate == 1.5 && player.currentItem!.canPlayReverse == false)
            player.volume = 0.25
            player.isMuted = true
            player.currentItem!.audioTimePitchAlgorithm = .varispeed
            player.currentItem!.forwardPlaybackEndTime = seconds(4)
            let sets = page.asked("player.set").map(\.values)
            #expect(sets[0]["volume"] as? Double == 0.25 && sets[1]["isMuted"] as? Bool == true && sets[2]["keepsPitch"] as? Bool == false && sets[3]["end"] as? Double == 4)
            // The next item is as loud.
            player.replaceCurrentItem(with: AVPlayerItem(url: film))
            #expect(page.asked("player.open")[1].values["volume"] as? Double == 0.25 && page.asked("player.open")[1].values["isMuted"] as? Bool == true)
        }
        @Test func aSeekThatIsOvertakenDidNotGetThere() async {
            let clock = Clock(), page = clock.page(), player = AVPlayer(url: film)
            page.tell("player.open", state())
            nonisolated(unsafe) var got: [Bool] = []
            player.seek(to: seconds(3)) { got.append($0) }
            #expect(player.currentTime() == seconds(3) && page.asked("player.seek")[0].values["isLoose"] as? Bool == true)
            player.seek(to: seconds(30), toleranceBefore: .zero, toleranceAfter: .zero) { got.append($0) }
            #expect(got == [false] && page.asked("player.seek")[1].values["time"] as? Double == 10 && page.asked("player.seek")[1].values["isLoose"] as? Bool == false)
            clock.time = 10
            page.end("player.seek", ["time": 10])
            #expect(got == [false, true] && player.currentTime() == seconds(10))
            async let isThere = player.seek(to: seconds(1))
            await soon { page.asked("player.seek").count == 3 }
            page.end("player.seek", ["time": 1])
            #expect(await isThere)
        }
        @Test func anEndIsToldOnceItStandsStill() {
            let page = Clock().page(), player = AVPlayer(url: film), item = player.currentItem!
            nonisolated(unsafe) var rates: [Float] = []
            let listener = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: nil) { _ in rates.append(player.rate) }
            page.tell("player.open", state())
            player.play()
            page.tell("player.open", state("ended"))
            #expect(rates == [0] && player.timeControlStatus == .paused)
            player.actionAtItemEnd = .none
            player.play()
            page.tell("player.open", state("ended"))
            // One that goes on from its beginning is still playing.
            #expect(rates == [0, 1] && player.timeControlStatus == .playing)
            NotificationCenter.default.removeObserver(listener)
        }
        @Test func whatCannotBePlayedFails() {
            let page = Clock().page(), player = AVPlayer(url: film), item = player.currentItem!
            var error: (any Error)?
            let watch = item.observe(\.status) { item, _ in error = item.error }
            player.play()
            page.fail("player.open", "NotSupportedError")
            #expect(item.status == .failed && (error as? AVError)?.code == .fileFormatNotRecognized && player.timeControlStatus == .paused && player.rate == 0)
            nonisolated(unsafe) var got: Bool?
            player.seek(to: seconds(1)) { got = $0 }
            #expect(got == false)
            withExtendedLifetime(watch) {}
        }
        @Test func aPageThatIsNotSeenStopsAVideo() {
            let page = Clock().page(), player = AVPlayer(url: film)
            var reason: String?
            let listener = NotificationCenter.default.addObserver(forName: AVPlayer.rateDidChangeNotification, object: player, queue: nil) { reason = $0.userInfo?[AVPlayer.rateDidChangeReasonKey] as? String }
            player.play()
            page.tell("player.open", state(moves: true))
            page.tell("player.open", state("backgrounded"))
            #expect(player.rate == 0 && reason == AVPlayer.RateDidChangeReason.appBackgrounded.rawValue)
            player.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
            #expect(page.asked("player.set").last!.values["background"] as? String == "continues")
            NotificationCenter.default.removeObserver(listener)
        }
        @Test func thePageStopsWhenNobodyHasThePlayer() async {
            let page = Clock().page()
            var player: AVPlayer? = AVPlayer(url: film)
            let token = player!.addPeriodicTimeObserver(forInterval: seconds(1), queue: nil) { _ in }
            player!.play()
            weak var gone = player
            player = nil
            #expect(gone == nil && page.cancelled == [page.asked("player.open")[0].number])
            withExtendedLifetime(token) {}
        }

        // MARK: Times

        @Test func timesAreToldAsTheyArePlayed() async {
            let clock = Clock(), page = clock.page(), player = AVPlayer(url: film)
            page.tell("player.open", state())
            nonisolated(unsafe) var times: [Double] = [], passed = 0
            let every = player.addPeriodicTimeObserver(forInterval: seconds(0.5), queue: .main) { times.append(($0.seconds * 100).rounded() / 100) }
            let at = player.addBoundaryTimeObserver(forTimes: [NSValue(time: seconds(0.7)), NSValue(time: seconds(0.2))], queue: nil) { passed += 1 }
            await soon { times == [0] }
            #expect(times == [0])
            player.rate = 16
            page.tell("player.open", state(moves: true))
            clock.time = 0.3
            await soon { passed == 1 }
            #expect(passed == 1)
            clock.time = 0.75
            await soon { passed == 2 && times.last == 0.75 }
            #expect(passed == 2 && times == [0, 0, 0.75])
            player.removeTimeObserver(every)
            player.removeTimeObserver(at)
            clock.time = 3
            try? await Task.sleep(for: .milliseconds(80))
            #expect(times.count == 3 && passed == 2)
        }

        // MARK: Several

        @Test func aQueueGoesOnToTheNext() {
            let page = Clock().page(), items = (0..<3).map { _ in AVPlayerItem(url: film) }, player = AVQueuePlayer(items: items)
            // The second is got before the first ends, and not the third.
            #expect(player.items() == items && page.asked("player.open").count == 2 && player.actionAtItemEnd == .advance)
            player.play()
            let first = page.asked("player.open")[0].number
            page.tell("player.open", state(moves: true), to: first)
            var current: [AVPlayerItem?] = []
            let watch = player.observe(\.currentItem) { player, _ in current.append(player.currentItem) }
            page.tell("player.open", state("ended"), to: first)
            #expect(player.currentItem === items[1] && player.rate == 1 && page.asked("player.play").count == 2 && page.asked("player.open").count == 3 && current.count == 1)
            #expect(!player.canInsert(items[1], after: nil) && player.canInsert(items[0], after: items[1]))
            player.insert(items[0], after: items[1])
            #expect(player.items() == [items[1], items[0], items[2]])
            player.remove(items[0])
            player.advanceToNextItem()
            #expect(player.items() == [items[2]])
            player.removeAllItems()
            #expect(player.currentItem == nil && player.reasonForWaitingToPlay == .noItemToPlay)
            withExtendedLifetime(watch) {}
        }
        @Test func aLooperPlaysCopiesInTurn() {
            let page = Clock().page(), player = AVQueuePlayer(), template = AVPlayerItem(url: film)
            let looper = AVPlayerLooper(player: player, templateItem: template, timeRange: CMTimeRange(start: seconds(2), end: seconds(5)))
            #expect(looper.status == .unknown && player.items() == looper.loopingPlayerItems && !player.items().contains(template))
            let calls = page.asked("player.open")
            #expect(calls.map { $0.values["end"] as? Double } == [5, 5] && page.asked("player.seek").map { $0.values["time"] as? Double } == [2, 2])
            for call in calls { page.tell("player.open", state(), to: call.number) }
            #expect(looper.status == .ready)
            player.play()
            for round in 1...3 {
                page.tell("player.open", state("ended"), to: calls[(round - 1) % 2].number)
                #expect(looper.loopCount == round && player.currentItem === looper.loopingPlayerItems[round % 2] && player.items().count == 2 && player.rate == 1)
            }
            // Stopped while a round ends, it stands still at the beginning of the next.
            player.pause()
            let starts = page.asked("player.play").count
            page.tell("player.open", state("ended"), to: calls[1].number)
            #expect(player.rate == 0 && player.timeControlStatus == .paused && page.asked("player.play").count == starts && looper.loopCount == 4)
            player.play()
            page.tell("player.open", state("ended"), to: calls[0].number)
            looper.disableLooping()
            #expect(looper.status == .cancelled && player.items().count == 1)
            page.tell("player.open", state("ended"), to: calls[1].number)
            #expect(player.items().isEmpty && looper.loopCount == 5)
        }

        // MARK: Seen

        @Test func aLayerHasThePicturesOfWhatIsPlayed() {
            let page = Clock().page(), player = AVPlayer(url: film)
            page.tell("player.open", state())
            var layer: AVPlayerLayer? = AVPlayerLayer(player: player)
            layer!.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
            var readiness: [Bool] = []
            let watch = layer!.observe(\.isReadyForDisplay, options: .new) { readiness.append($1.newValue!) }
            #expect(!layer!.isReadyForDisplay && layer!.videoRect == .zero)
            page.tell("player.pictures", picture: CGImage(_heldByHost: 5, width: 320, height: 180))
            #expect(layer!.isReadyForDisplay && layer!.videoRect == CGRect(x: 0, y: 21.875, width: 100, height: 56.25))
            layer!.videoGravity = .resizeAspectFill
            #expect(layer!.videoRect.height == 100)
            player.replaceCurrentItem(with: AVPlayerItem(url: film))
            #expect(!layer!.isReadyForDisplay && page.asked("player.pictures").count == 2 && page.cancelled.contains(page.asked("player.pictures")[0].number) && readiness == [true, false])
            layer = nil
            #expect(page.cancelled.contains(page.asked("player.pictures")[1].number))
            withExtendedLifetime(watch) {}
        }

        // MARK: Assets

        @Test func whatAnAssetSays() async throws {
            let page = FakePage(), asset = AVAsset(url: film)
            #expect((asset as? AVURLAsset)?.url == film)
            guard case .notYetLoaded = asset.status(of: .duration) else { return #expect(Bool(false)) }
            async let loaded = asset.load(.duration, .isPlayable)
            await soon { !page.asked("player.look").isEmpty }
            page.end("player.look", ["duration": 12.5, "width": 640, "height": 360])
            let (duration, isPlayable) = try await loaded
            #expect(duration == seconds(12.5) && isPlayable)
            // It is asked once.
            #expect(try await asset.load(.duration) == seconds(12.5) && page.asked("player.look").count == 1)
            if case .loaded(let value) = asset.status(of: .isPlayable) { #expect(value) } else { #expect(Bool(false)) }

            page.refused["player.look"] = "NotSupportedError"
            #expect(try await AVURLAsset(url: film).load(.isPlayable) == false)
            page.refused["player.look"] = "SecurityError"
            await #expect(throws: AVError(.serverIncorrectlyConfigured)) { try await AVURLAsset(url: film).load(.duration) }
        }
        @Test func anAssetHasTracks() async throws {
            let page = FakePage()
            /// As the browser says it of a file.
            func asset(_ looked: [String: Any]) -> AVURLAsset {
                page.known["player.look"] = { looked }
                return AVURLAsset(url: film)
            }
            let video = asset(["duration": 12.5, "width": 640, "height": 360, "hasSound": true]), tracks = try await video.load(.tracks)
            #expect(tracks.map(\.mediaType) == [.video, .audio] && tracks.map(\.trackID) == [1, 2] && tracks[0].asset === video)
            let (size, transform, range) = try await tracks[0].load(.naturalSize, .preferredTransform, .timeRange)
            #expect(size == CGSize(width: 640, height: 360) && transform == .identity && range.duration == seconds(12.5))
            #expect(try await tracks[1].load(.naturalSize) == .zero)
            #expect(try await video.loadTracks(withMediaType: .audio) == [tracks[1]])
            #expect(try await video.loadTracks(withMediaCharacteristic: .visual) == [tracks[0]])
            #expect(try await video.loadTrack(withTrackID: 2) == tracks[1])
            #expect(try await video.loadTrack(withTrackID: 3) == nil)
            #expect(try await video.loadTracks(withMediaType: AVMediaType("text")).isEmpty && page.asked("player.look").count == 1)
            #expect(try await asset(["duration": 3, "width": 0, "height": 0]).load(.tracks).map(\.mediaType) == [.audio])
            #expect(try await asset(["duration": 3, "width": 4, "height": 3, "hasSound": false]).load(.tracks).map(\.mediaType) == [.video])
            // A browser that does not say whether there is a sound still says how large the pictures are.
            let silent = asset(["duration": 3, "width": 4, "height": 3])
            #expect(try await silent.loadTracks(withMediaType: .video).first?.load(.naturalSize) == CGSize(width: 4, height: 3))
            await #expect(throws: AVError(.unknown)) { try await silent.loadTracks(withMediaType: .audio) }
            if case .failed = silent.status(of: .tracks) {} else { #expect(Bool(false)) }
            page.known = [:]
            page.refused["player.look"] = "NotSupportedError"
            await #expect(throws: AVError(.fileFormatNotRecognized)) { try await AVURLAsset(url: film).load(.tracks) }
        }
        @Test func picturesAtTimes() async throws {
            let page = FakePage(), generator = AVAssetImageGenerator(asset: AVURLAsset(url: film))
            generator.maximumSize = CGSize(width: 100, height: 0)
            #expect(!generator.appliesPreferredTrackTransform)
            generator.appliesPreferredTrackTransform = true
            #expect(generator.appliesPreferredTrackTransform)
            async let made = generator.image(at: seconds(2))
            await soon { !page.asked("player.picture").isEmpty }
            #expect(page.asked("player.picture")[0].values["size"] as? [Double] == [100, 0])
            page.end("player.picture", ["time": 2.04], picture: CGImage(_heldByHost: 7, width: 100, height: 56))
            let (image, time) = try await made
            #expect(image.width == 100 && abs(time.seconds - 2.04) < 1e-6)

            page.refused["player.picture"] = "IndexSizeError"
            var results: [AVError.Code?] = []
            for await result in generator.images(for: [seconds(20), .invalid]) { do { _ = try result.image } catch { results.append((error as? AVError)?.code) } }
            #expect(results == [.noImageAtTime, .noImageAtTime])
            page.refused = [:]
            nonisolated(unsafe) var ends: [AVAssetImageGenerator.Result] = []
            generator.generateCGImagesAsynchronously(forTimes: [NSValue(time: seconds(1)), NSValue(time: seconds(2))]) { _, _, _, result, _ in ends.append(result) }
            await soon { page.asked("player.picture").count == 3 }
            generator.cancelAllCGImageGeneration()
            await soon { ends.count == 2 }
            #expect(ends == [.cancelled, .cancelled])
        }
    }
}
