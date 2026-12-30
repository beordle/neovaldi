import AVFoundation
import Foundation
import HostServices
import Testing

@MainActor private final class Listener: NSObject, AVAudioPlayerDelegate {
    var told: [String] = []
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { told.append("finished \(flag)") }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) { told.append("error") }
}
private final class RecordingListener: NSObject, AVAudioRecorderDelegate, @unchecked Sendable {
    var told: [String] = []
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) { told.append("finished \(flag)") }
    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?) { told.append("error") }
}
private final class Reader: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    var told: [String] = []
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) { told.append("start \(utterance.speechString)") }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) { told.append((utterance.speechString as NSString).substring(with: characterRange)) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) { told.append("pause") }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) { told.append("continue") }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { told.append("finish \(utterance.speechString)") }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { told.append("cancel \(utterance.speechString)") }
}
private func state(_ what: String = "changed", moves: Bool = false) -> [String: Any] { ["what": what, "isReady": true, "duration": 2, "width": 0, "height": 0, "loaded": [[0, 2]], "seekable": [], "isMoving": moves, "isRefused": false] }
@MainActor private func page() -> FakePage {
    let page = FakePage()
    page.known["player.sound"] = { ["duration": 2.0, "channels": 2, "rate": 44100, "bits": 16, "format": "lpcm"] as [String: Any] }
    page.known["player.play"] = { true }
    page.known["player.time"] = { 0.5 }
    page.known["player.level"] = { ["average": [-20, -30], "peak": [-10, -12]] }
    page.known["camera.known"] = { ["microphone": "granted", "microphones": [["id": "m"]]] as [String: Any] }
    page.known["recorder.can"] = { ["can": true] }
    page.known["recorder.time"] = { 1.5 }
    page.known["recorder.level"] = { ["average": [-25], "peak": [-5]] }
    page.known["sound.known"] = { ["rate": 44100] }
    return page
}
private func file(_ name: String) -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(name) }

extension SystemModules {
    @MainActor @Suite struct SoundPlayerTests {
        @Test func aFileSaysAtOnceWhatItIs() throws {
            let page = page(), url = file("a sound.wav")
            try Data([1]).write(to: url)
            let player = try AVAudioPlayer(contentsOf: url)
            #expect(player.duration == 2 && player.numberOfChannels == 2 && player.format.sampleRate == 44100 && player.format.commonFormat == .pcmFormatInt16 && player.url == url)
            #expect(page.asked("player.sound")[0].values["path"] as? String == url.path && page.asked("player.open").isEmpty)
            let other = try AVAudioPlayer(data: Data([5, 6]))
            #expect(other.data == Data([5, 6]) && page.asked("player.sound")[1].content == Data([5, 6]))
        }
        @Test func whatIsNoSoundIsRefused() {
            let page = page()
            func code(_ make: () throws -> AVAudioPlayer) -> Int? { do { _ = try make(); return nil } catch { return (error as NSError).code } }
            #expect(code { try AVAudioPlayer(contentsOf: file("nothing.wav")) } == 0x7768743F && code { try AVAudioPlayer(contentsOf: URL(string: "https://example.com/a.mp3")!) } == 0x7768743F)
            page.refused["player.sound"] = "EncodingError"
            #expect(code { try AVAudioPlayer(data: Data()) } == 0x7479703F)
            page.refused["player.sound"] = "NotSupportedError"
            #expect(code { try AVAudioPlayer(data: Data()) } == 0x666D743F)
        }
        @Test func itPlaysUntilItsEnd() throws {
            let page = page(), listener = Listener(), player = try AVAudioPlayer(data: Data())
            player.delegate = listener
            player.volume = 0.5
            player.numberOfLoops = -1
            player.pan = -3
            player.rate = 1.5
            #expect(player.play() && player.isPlaying && player.currentTime == 0.5)
            let open = page.asked("player.open")[0].values
            // It is not faster if nobody allowed it.
            #expect(open["volume"] as? Double == 0.5 && open["loops"] as? Int == -1 && open["pan"] as? Double == -1 && page.asked("player.play")[0].values["rate"] as? Double == 1)
            player.setVolume(1, fadeDuration: 2)
            #expect(page.asked("player.fade")[0].values["seconds"] as? Double == 2 && player.volume == 1)
            player.pause()
            #expect(!player.isPlaying && page.asked("player.pause").count == 1)
            player.enableRate = true
            player.play()
            #expect(page.asked("player.play")[1].values["rate"] as? Double == 1.5)
            page.tell("player.open", state("ended"))
            #expect(listener.told == ["finished true"] && !player.isPlaying && page.asked("player.pause").count == 2 && page.asked("player.seek").last!.values["time"] as? Double == 0)
            player.play()
            player.stop()
            #expect(page.cancelled.contains(page.asked("player.open")[0].number) && player.currentTime == 0)
        }
        @Test func aLaterStartAndADefect() throws {
            let page = page(), listener = Listener(), player = try AVAudioPlayer(data: Data())
            player.delegate = listener
            #expect(!player.play(atTime: player.deviceCurrentTime - 1) && player.play(atTime: player.deviceCurrentTime + 5))
            #expect(abs((page.asked("player.play")[0].values["delay"] as! Double) - 5) < 0.5)
            page.fail("player.open", "EncodingError")
            #expect(listener.told == ["error", "finished false"] && !player.isPlaying)
        }
        @Test func howLoudItIs() throws {
            let page = page(), player = try AVAudioPlayer(data: Data())
            player.play()
            player.updateMeters()
            #expect(player.averagePower(forChannel: 0) == -160)
            player.isMeteringEnabled = true
            #expect(page.asked("player.set")[0].values["isMeasured"] as? Bool == true)
            player.updateMeters()
            #expect(player.averagePower(forChannel: 1) == -30 && player.peakPower(forChannel: 0) == -10 && player.peakPower(forChannel: 5) == -160)
        }
        @Test func aSessionThatIsGivenUpStopsWhatIsHeard() throws {
            let page = page(), session = AVAudioSession.sharedInstance(), player = try AVAudioPlayer(data: Data())
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker])
            #expect(page.asked("sound.setKind").last!.values["kind"] as? String == "play-and-record" && session.category == .playAndRecord && session.mode == .spokenAudio && session.categoryOptions == .defaultToSpeaker)
            #expect(throws: (any Error).self) { try session.setCategory(.multiRoute) }
            try session.setActive(true)
            try session.setActive(false)
            player.play()
            page.tell("player.open", state(moves: true))
            #expect { try session.setActive(false) } throws: { ($0 as NSError).code == AVAudioSession.ErrorCode.isBusy.rawValue }
            #expect(!player.isPlaying && page.asked("player.pause").count == 1 && session.sampleRate == 44100)
            try session.setActive(false)
        }
        @Test func aSessionThatIsGivenUpStopsWhatHearsAndSpeaks() throws {
            let page = page(), session = AVAudioSession.sharedInstance(), recorder = try AVAudioRecorder(url: file("s.wav"), settings: [:]), synthesizer = AVSpeechSynthesizer()
            page.known["speech.known"] = { ["language": "en-US", "voices": [Any]()] as [String: Any] }
            func isBusy() -> Bool { do { try session.setActive(false); return false } catch { return (error as NSError).code == AVAudioSession.ErrorCode.isBusy.rawValue } }
            recorder.record()
            page.tell("recorder.record", ["what": "running", "rate": 48000, "channels": 1])
            #expect(isBusy() && !recorder.isRecording && page.asked("recorder.finish").count == 1 && !isBusy())
            page.end("recorder.record", ["duration": 1.5])
            // Also while the user is still asked.
            recorder.record()
            #expect(isBusy() && !recorder.isRecording && page.cancelled.contains(page.asked("recorder.record")[1].number) && !isBusy())
            synthesizer.speak(AVSpeechUtterance(string: "Good day"))
            page.tell("speech.speak", ["what": "started"])
            #expect(isBusy() && !synthesizer.isSpeaking && page.cancelled.contains(page.asked("speech.speak")[0].number) && !isBusy())
        }
    }

    @MainActor @Suite struct RecorderTests {
        @Test func oneThatOnlyMeasuresKeepsNothing() throws {
            let page = page()
            let recorder = try AVAudioRecorder(url: URL(fileURLWithPath: "/dev/null"), settings: [AVFormatIDKey: NSNumber(value: kAudioFormatAppleLossless), AVSampleRateKey: 44100.0, AVNumberOfChannelsKey: 1, AVEncoderBitDepthHintKey: 24])
            #expect(page.asked("recorder.can")[0].values["kind"] as? String == "caf" && page.asked("recorder.can")[0].values["format"] as? String == "alac")
            recorder.isMeteringEnabled = true
            #expect(recorder.record())
            let asked = page.asked("recorder.record")[0].values
            #expect(asked["path"] == nil && asked["bits"] as? Int == 24 && recorder.settings[AVEncoderBitDepthHintKey] as? Int == 24 && recorder.settings[AVEncoderBitRateKey] == nil)
            recorder.updateMeters()
            #expect(recorder.averagePower(forChannel: 0) == -25)
            #expect(throws: NSError.self) { try AVAudioRecorder(url: file("note.txt"), settings: [:]) }
        }
        @Test func theUserIsAskedOnce() async {
            let page = FakePage()
            page.known["camera.known"] = { ["microphone": "prompt", "microphones": [Any]()] as [String: Any] }
            #expect(AVAudioApplication.shared.recordPermission == .undetermined && AVAudioSession.sharedInstance().recordPermission == .undetermined && !AVAudioSession.sharedInstance().isInputAvailable)
            async let one = AVAudioApplication.requestRecordPermission()
            nonisolated(unsafe) var other: Bool?
            await soon { !page.asked("camera.ask").isEmpty }
            AVAudioSession.sharedInstance().requestRecordPermission { other = $0 }
            #expect(page.asked("camera.ask").count == 1 && page.asked("camera.ask")[0].values["microphone"] as? Bool == true)
            page.end("camera.ask", true)
            #expect(await one && other == true)
            page.known["camera.known"] = { ["microphone": "unable", "microphones": [Any]()] as [String: Any] }
            #expect(AVAudioApplication.shared.recordPermission == .denied)
        }
        @Test func itWritesWhatItHears() throws {
            let page = page(), listener = RecordingListener(), url = file("notes.m4a")
            let recorder = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 12000, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
            recorder.delegate = listener
            recorder.isMeteringEnabled = true
            #expect(recorder.record() && recorder.isRecording && FileManager.default.fileExists(atPath: url.path))
            let values = page.asked("recorder.record")[0].values
            #expect(values["path"] as? String == url.path && values["kind"] as? String == "mp4" && values["format"] as? String == "aac " && values["rate"] as? Double == 12000 && values["bitrate"] as? Int == 64000)
            page.tell("recorder.record", ["what": "running", "rate": 48000, "channels": 1])
            recorder.updateMeters()
            #expect(recorder.averagePower(forChannel: 0) == -25 && recorder.currentTime == 1.5 && recorder.settings[AVSampleRateKey] as? Double == 48000)
            recorder.pause()
            #expect(!recorder.isRecording && recorder.currentTime == 1.5 && recorder.record() && page.asked("recorder.resume").count == 1 && page.asked("recorder.record").count == 1)
            recorder.stop()
            #expect(!recorder.isRecording && page.asked("recorder.finish").count == 1 && listener.told.isEmpty && !recorder.deleteRecording())
            page.end("recorder.record", ["duration": 1.5])
            #expect(listener.told == ["finished true"] && recorder.currentTime == 0 && recorder.deleteRecording() && !FileManager.default.fileExists(atPath: url.path))
        }
        @Test func aBrowserWithoutACodecSaysSo() throws {
            let page = page()
            page.known["recorder.can"] = { [page] in ["can": page.asked("recorder.can").last!.values["format"] as? String == "opus"] }
            let recorder = try AVAudioRecorder(url: file("b.m4a"), settings: [AVFormatIDKey: kAudioFormatMPEG4AAC])
            #expect(recorder.settings[AVFormatIDKey] as? Int == Int(kAudioFormatOpus))
            #expect(throws: (any Error).self) { try AVAudioRecorder(url: file("b.caf"), settings: [AVFormatIDKey: kAudioFormatAppleLossless]) }
            #expect(throws: (any Error).self) { try AVAudioRecorder(url: file("b.txt"), settings: [:]) }
        }
        @Test func aRefusalAndAnUnheardEnd() throws {
            let page = page(), listener = RecordingListener(), recorder = try AVAudioRecorder(url: file("c.wav"), settings: [:])
            recorder.delegate = listener
            page.known["camera.known"] = { ["microphone": "denied", "microphones": [Any]()] as [String: Any] }
            #expect(!recorder.record() && page.asked("recorder.record").isEmpty)
            page.known["camera.known"] = { ["microphone": "prompt", "microphones": [Any]()] as [String: Any] }
            #expect(recorder.record(forDuration: 3) && page.asked("recorder.record")[0].values["seconds"] as? Double == 3)
            page.fail("recorder.record", "NotAllowedError")
            #expect(listener.told == ["error", "finished false"] && !recorder.isRecording)
            // Stopped before it hears anything: while the user is still asked, or before its time.
            recorder.record()
            recorder.pause()
            #expect(page.asked("recorder.pause").last?.values["recorder"] as? Int == Int(page.asked("recorder.record")[1].number))
            recorder.stop()
            #expect(page.cancelled.contains(page.asked("recorder.record")[1].number) && listener.told.last == "finished false" && page.asked("recorder.finish").isEmpty)
            #expect(recorder.record() && page.asked("recorder.record").count == 3)
        }
    }

    @MainActor @Suite struct SpeechTests {
        private static let voices: [[String: Any]] = [
            ["id": "a", "name": "Anna", "language": "de-DE", "isLocal": true, "isDefault": false], ["id": "k", "name": "Karen", "language": "en-AU", "isLocal": true, "isDefault": false],
            ["id": "s", "name": "Samantha", "language": "en-US", "isLocal": true, "isDefault": true],
        ]
        private func page() -> FakePage {
            let page = FakePage()
            page.known["speech.known"] = { ["language": "en-US", "voices": Self.voices] as [String: Any] }
            return page
        }
        @Test func voices() {
            _ = page()
            #expect(AVSpeechSynthesisVoice.speechVoices().map(\.name) == ["Anna", "Karen", "Samantha"] && AVSpeechSynthesisVoice(language: "en-AU")?.name == "Karen" && AVSpeechSynthesisVoice(language: "en")?.name == "Samantha")
            #expect(AVSpeechSynthesisVoice(language: "en-GB") == nil && AVSpeechSynthesisVoice(language: nil)?.name == "Samantha" && AVSpeechSynthesisVoice(identifier: "a")?.language == "de-DE" && AVSpeechSynthesisVoice.currentLanguageCode() == "en-US")
        }
        @Test func oneTextAfterTheOther() async {
            let page = page(), reader = Reader(), synthesizer = AVSpeechSynthesizer(), first = AVSpeechUtterance(string: "Good day"), second = AVSpeechUtterance(string: "More")
            synthesizer.delegate = reader
            (first.rate, first.pitchMultiplier, first.voice) = (0.75, 5, AVSpeechSynthesisVoice(identifier: "k"))
            synthesizer.speak(first)
            synthesizer.speak(second)
            let values = page.asked("speech.speak")[0].values
            #expect(values["rate"] as? Double == 2 && values["pitch"] as? Double == 2 && values["voice"] as? String == "k" && values["language"] as? String == "en-AU" && synthesizer.isSpeaking)
            page.tell("speech.speak", ["what": "started"])
            page.tell("speech.speak", ["what": "word", "from": 5, "length": 3])
            #expect(synthesizer.pauseSpeaking(at: .word) && !synthesizer.isPaused)
            page.tell("speech.speak", ["what": "word", "from": 5, "length": 3])
            #expect(synthesizer.isPaused && page.asked("speech.pause").map { $0.values["speech"] as? Int } == [Int(page.asked("speech.speak")[0].number)] && synthesizer.isSpeaking && !synthesizer.pauseSpeaking(at: .immediate))
            #expect(synthesizer.continueSpeaking() && page.asked("speech.resume").count == 1)
            page.end("speech.speak")
            #expect(page.asked("speech.speak").count == 2 && reader.told == ["start Good day", "day", "pause", "day", "continue", "finish Good day"])
            page.tell("speech.speak", ["what": "started"])
            #expect(synthesizer.stopSpeaking(at: .immediate) && !synthesizer.isSpeaking && page.cancelled.contains(page.asked("speech.speak")[1].number) && reader.told.last == "cancel More" && !synthesizer.stopSpeaking(at: .immediate))
        }
        @Test func aDelegateMaySayMoreAndABrowserWithoutAVoiceCancels() async {
            let page = page(), reader = Reader(), synthesizer = AVSpeechSynthesizer()
            synthesizer.delegate = reader
            let late = AVSpeechUtterance(string: "Later")
            late.preUtteranceDelay = 0.03
            synthesizer.speak(late)
            #expect(page.asked("speech.speak").isEmpty && synthesizer.isSpeaking && synthesizer.pauseSpeaking(at: .immediate))
            try? await Task.sleep(for: .milliseconds(80))
            #expect(page.asked("speech.speak").isEmpty && synthesizer.continueSpeaking() && page.asked("speech.speak").count == 1)
            page.fail("speech.speak", "NotSupportedError")
            #expect(reader.told == ["pause", "continue", "cancel Later"] && !synthesizer.isSpeaking)
        }
    }
}
